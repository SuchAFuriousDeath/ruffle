#!/usr/bin/env bash
# Usage: gen_glsl.sh <ruffle checkout> <out dir> <max_transforms>
# Mirrors render/wgpu/src/shaders.rs make_shader: common.wgsl + "const max_transforms = N;" + shader.
set -euo pipefail
src="$1/render/wgpu/shaders"; out="$2"; n="$3"
mkdir -p "$out"
for s in color bitmap gradient alpha_mask; do
  { cat "$src/common.wgsl"; printf '\nconst max_transforms = %s;\n' "$n"; cat "$src/$s.wgsl"; } > "$out/$s.wgsl"
  naga --profile es300 --entry-point main_vertex "$out/$s.wgsl" "$out/$s.vert"
  naga --profile es300 --entry-point main_fragment "$out/$s.wgsl" "$out/$s.frag"
done
