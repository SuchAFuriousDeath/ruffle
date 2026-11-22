mod asc;
mod pbasm;
mod rascal;
mod swfasm;

use crate::compiler::asc::AscOptions;
use crate::compiler::pbasm::PbasmOptions;
use crate::compiler::rascal::RascalOptions;
use crate::compiler::swfasm::SwfasmOptions;
use serde::Deserialize;
use vfs::VfsPath;

#[derive(Clone, Deserialize, Debug)]
#[serde(deny_unknown_fields)]
#[serde(tag = "type")]
pub enum SwfCompilerOptions {
    Rascal(RascalOptions),
    Asc(AscOptions),
    Swfasm(SwfasmOptions),
    Pbasm(PbasmOptions),
}

impl SwfCompilerOptions {
    pub fn validate(&self) -> anyhow::Result<()> {
        match self {
            SwfCompilerOptions::Rascal(options) => options.validate(),
            SwfCompilerOptions::Asc(options) => options.validate(),
            SwfCompilerOptions::Swfasm(options) => options.validate(),
            SwfCompilerOptions::Pbasm(options) => options.validate(),
        }
    }

    pub fn create_compiler(&self) -> anyhow::Result<Box<dyn SwfCompiler>> {
        match self {
            SwfCompilerOptions::Rascal(options) => options.create_compiler(),
            SwfCompilerOptions::Asc(options) => options.create_compiler(),
            SwfCompilerOptions::Swfasm(options) => options.create_compiler(),
            SwfCompilerOptions::Pbasm(options) => options.create_compiler(),
        }
    }
}

pub trait SwfCompiler {
    fn compile(self: Box<Self>, root_dir: &VfsPath, verify_if_changed: bool) -> anyhow::Result<()>;
}
