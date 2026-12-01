use crate::avm2::activation::Activation;
use crate::avm2::method::Method;
use crate::avm2::op::Op;
use crate::avm2::optimizer::blocks::assemble_blocks;
use crate::avm2::verify::Exception;

use std::cell::Cell;
use std::collections::HashSet;

/// Which local registers may still be read before they are next written.
#[derive(Clone, PartialEq)]
struct LiveLocals(Vec<bool>);

impl LiveLocals {
    fn new(size: usize) -> Self {
        Self(vec![false; size])
    }

    fn union_with(&mut self, other: &LiveLocals) {
        for (ours, theirs) in self.0.iter_mut().zip(&other.0) {
            *ours |= *theirs;
        }
    }
}

/// Removes stores to local registers that are never read afterwards.
///
/// A store is dead if no path from it reaches a read of the same local
/// register without first passing through another store to it. This is
/// computed with a backward liveness analysis over the blocks, whose state
/// is one flag per local register instead of a set of stores.
pub fn eliminate_dead_stores<'gc>(
    activation: &mut Activation<'_, 'gc>,
    method: Method<'gc>,
    code_slice: &[Cell<Op<'gc>>],
    method_exceptions: &[Exception<'gc>],
    jump_targets: &HashSet<usize>,
) {
    if !activation.avm2().optimizer_settings().dse_enabled {
        return;
    }

    if !method_exceptions.is_empty() {
        // If the method has exceptions, control flow is very unpredictable.
        // It's usually not worth it doing analysis then.
        return;
    }

    // NOTE: We assemble the list of blocks once already in the type-aware
    // optimizer, but we do it again here. This is because the type-aware
    // optimizer simplifies branches when possible, which can modify the list
    // of blocks.
    let (block_list, op_index_to_block_index_table) = assemble_blocks(code_slice, jump_targets);
    let block_of = |target: usize| {
        *op_index_to_block_index_table
            .get(&target)
            .expect("unexpected jump target")
    };

    let method_body = method
        .body()
        .expect("Cannot verify non-native method without body!");

    let num_locals = method_body.num_locals as usize;

    // Only the ops up to the first unconditional control flow op of a block
    // are executed.
    let block_ops: Vec<_> = block_list
        .iter()
        .map(|block| {
            let end = block
                .ops
                .iter()
                .position(|op| ends_block(&op.get()))
                .map_or(block.ops.len(), |i| i + 1);

            &block.ops[..end]
        })
        .collect();

    // The type-aware optimizer may perform optimizations in such a way that
    // some blocks become unreachable. Only reachable blocks are analyzed.
    let mut reachable = vec![false; block_list.len()];
    let mut predecessors = vec![Vec::new(); block_list.len()];
    reachable[0] = true;

    // Block #0 is the entry block
    let mut worklist = vec![0];

    while let Some(block_idx) = worklist.pop() {
        let block = &block_list[block_idx];

        for_each_successor(block.start_index, block_ops[block_idx], |target| {
            let target_idx = block_of(target);
            predecessors[target_idx].push(block_idx);

            if !reachable[target_idx] {
                reachable[target_idx] = true;
                worklist.push(target_idx);
            }
        });
    }

    let mut live_in = vec![LiveLocals::new(num_locals); block_list.len()];

    // Each block's liveness depends on its successors, so start from the last
    // block.
    let mut worklist: Vec<usize> = (0..block_list.len()).filter(|i| reachable[*i]).collect();
    let mut in_worklist = reachable.clone();

    while let Some(block_idx) = worklist.pop() {
        in_worklist[block_idx] = false;

        let block = &block_list[block_idx];
        let new_live_in = compute_live_in(
            block.start_index,
            block_ops[block_idx],
            &live_in,
            &block_of,
            num_locals,
            |_, _| {},
        );

        if new_live_in != live_in[block_idx] {
            live_in[block_idx] = new_live_in;

            for &pred_idx in &predecessors[block_idx] {
                if !in_worklist[pred_idx] {
                    in_worklist[pred_idx] = true;
                    worklist.push(pred_idx);
                }
            }
        }
    }

    // Now that the analysis is done, find the stores that are dead.
    let mut dead_stores = Vec::new();

    for (block_idx, block) in block_list.iter().enumerate() {
        if reachable[block_idx] {
            compute_live_in(
                block.start_index,
                block_ops[block_idx],
                &live_in,
                &block_of,
                num_locals,
                |store_index, is_live| {
                    if !is_live {
                        dead_stores.push(store_index);
                    }
                },
            );
        }
    }

    // Finally, eliminate the stores that are dead.
    for store_index in dead_stores {
        let op = &code_slice[store_index];

        match op.get() {
            Op::SetLocal { .. } => {
                op.set(Op::Pop);
            }
            Op::StoreLocal { .. } | Op::Kill { .. } => {
                op.set(Op::Nop);
            }
            _ => {
                unreachable!("Dead store analysis only considers SetLocal, StoreLocal, and Kill");
            }
        }
    }
}

fn ends_block(op: &Op) -> bool {
    matches!(
        op,
        Op::ReturnVoid { .. }
            | Op::ReturnValue { .. }
            | Op::Throw
            | Op::Jump { .. }
            | Op::PopJump { .. }
            | Op::LookupSwitch(_)
    )
}

/// Calls `f` with the op index of every jump target of the given ops,
/// including the next block if control can fall through to it.
fn for_each_successor(start_index: usize, ops: &[Cell<Op>], mut f: impl FnMut(usize)) {
    for op in ops {
        match op.get() {
            Op::ReturnVoid { .. } | Op::ReturnValue { .. } | Op::Throw => {
                return;
            }
            Op::Jump { offset } | Op::PopJump { offset } => {
                f(offset);

                return;
            }
            Op::IfTrue { offset } | Op::IfFalse { offset } => {
                f(offset);
            }
            Op::LookupSwitch(lookup_switch) => {
                for target in lookup_switch.case_offsets.iter() {
                    f(target.get());
                }

                f(lookup_switch.default_offset.get());

                return;
            }
            _ => {}
        }
    }

    f(start_index + ops.len());
}

/// Walks the given ops backwards, starting from the liveness at their end,
/// and returns which locals are live at their start. `on_store` is called
/// with the op index of every eliminable store and whether its local is
/// live right after it.
fn compute_live_in(
    start_index: usize,
    ops: &[Cell<Op>],
    live_in: &[LiveLocals],
    block_of: &impl Fn(usize) -> usize,
    num_locals: usize,
    mut on_store: impl FnMut(usize, bool),
) -> LiveLocals {
    let ends_with_control_flow = ops.last().is_some_and(|op| ends_block(&op.get()));
    let mut live = if ends_with_control_flow {
        LiveLocals::new(num_locals)
    } else {
        live_in[block_of(start_index + ops.len())].clone()
    };

    for (i, op) in ops.iter().enumerate().rev() {
        match op.get() {
            Op::GetLocal { index } => {
                live.0[index as usize] = true;
            }
            Op::SetLocal { index } | Op::StoreLocal { index } | Op::Kill { index } => {
                on_store(start_index + i, live.0[index as usize]);
                live.0[index as usize] = false;
            }
            Op::DecLocal { index }
            | Op::DecLocalI { index }
            | Op::IncLocal { index }
            | Op::IncLocalI { index } => {
                // The referenced local register is read, so it is live before
                // this op. These ops have side effects, so we can never
                // eliminate them.
                live.0[index as usize] = true;
            }
            Op::HasNext2 {
                object_register,
                index_register,
            } => {
                // Both registers are read, so they are live before this op.
                // The hasnext2 op has side effects, so we can never eliminate
                // it.
                live.0[object_register as usize] = true;
                live.0[index_register as usize] = true;
            }

            // Control flow ops
            Op::Jump { offset }
            | Op::PopJump { offset }
            | Op::IfTrue { offset }
            | Op::IfFalse { offset } => {
                live.union_with(&live_in[block_of(offset)]);
            }
            Op::LookupSwitch(lookup_switch) => {
                for target in lookup_switch.case_offsets.iter() {
                    live.union_with(&live_in[block_of(target.get())]);
                }

                live.union_with(&live_in[block_of(lookup_switch.default_offset.get())]);
            }

            _ => {}
        }
    }

    live
}
