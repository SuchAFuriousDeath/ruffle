# PoC patcher: turns selected raw-dylib imports of windows-core/windows-result
# into runtime GetProcAddress lookups, and moves combase imports to ole32.
import re, sys, os
import glob, shutil
ROOT = sys.argv[1]
P = os.path.join(ROOT, "win7-patches")
CARGO_HOME = os.environ.get("CARGO_HOME", os.path.join(os.path.expanduser("~"), ".cargo"))
REG = glob.glob(os.path.join(CARGO_HOME, "registry", "src", "*"))
CRATES = ["windows-core-0.62.2", "windows-core-0.54.0", "windows-result-0.4.1",
          "windows-result-0.1.2", "arboard-3.7.0", "windows-sys-0.61.2", "windows-0.62.2"]
os.makedirs(P, exist_ok=True)
for c in CRATES:
    src_dir = next(os.path.join(r, c) for r in REG if os.path.isdir(os.path.join(r, c)))
    shutil.rmtree(os.path.join(P, c), ignore_errors=True)
    shutil.copytree(src_dir, os.path.join(P, c))

SHIM_MOD = '''
#[allow(dead_code)]
mod win7_shim {
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn LoadLibraryA(name: *const u8) -> *mut core::ffi::c_void;
        fn GetProcAddress(module: *mut core::ffi::c_void, name: *const u8) -> *mut core::ffi::c_void;
    }
    pub unsafe fn proc(lib: &[u8], name: &[u8]) -> *mut core::ffi::c_void {
        unsafe {
            let module = LoadLibraryA(lib.as_ptr());
            if module.is_null() {
                return core::ptr::null_mut();
            }
            GetProcAddress(module, name.as_ptr())
        }
    }
}
'''

def dynamize(path, name, lib, fallback):
    src = open(path, encoding='utf-8').read()
    pat = re.compile(r'(?:::)?windows_(?:link|targets)::link!\("([^"]+)" "system" fn ' + name + r'\((.*?)\)(?: -> ([^)]+?))?\);')
    m = pat.search(src)
    assert m, (path, name)
    params, ret = m.group(2), m.group(3)
    names = [p.split(':')[0].strip() for p in params.split(',') if p.strip()]
    types = [p.split(':', 1)[1].strip() for p in params.split(',') if p.strip()]
    ret_s = f" -> {ret}" if ret else ""
    shim = (f'pub unsafe fn {name}({params}){ret_s} {{\n'
            f'    type F = unsafe extern "system" fn({", ".join(types)}){ret_s};\n'
            f'    unsafe {{\n'
            f'        let f = win7_shim::proc(b"{lib}\\0", b"{name}\\0");\n'
            f'        if f.is_null() {{\n'
            f'            return {fallback};\n'
            f'        }}\n'
            f'        core::mem::transmute::<*mut core::ffi::c_void, F>(f)({", ".join(names)})\n'
            f'    }}\n}}')
    src = src[:m.start()] + shim + src[m.end():]
    if "mod win7_shim" not in src:
        src += SHIM_MOD
    open(path, "w", encoding="utf-8").write(src)

def subst(path, old, new):
    src = open(path, encoding='utf-8').read()
    assert old in src, (path, old)
    open(path, "w", encoding="utf-8").write(src.replace(old, new))

E_NOTIMPL = "0x80004001u32 as i32"
CLASS_NA = "0x80040111u32 as i32"

c = f"{P}/windows-core-0.62.2/src/imp"
subst(f"{c}/bindings.rs", '"combase.dll" "system" fn CoTaskMemAlloc', '"ole32.dll" "system" fn CoTaskMemAlloc')
subst(f"{c}/bindings.rs", '"combase.dll" "system" fn CoTaskMemFree', '"ole32.dll" "system" fn CoTaskMemFree')
subst(f"{c}/marshaler.rs", '"combase.dll" "system" fn CoCreateFreeThreadedMarshaler', '"ole32.dll" "system" fn CoCreateFreeThreadedMarshaler')
dynamize(f"{c}/bindings.rs", "CoIncrementMTAUsage", "ole32.dll", E_NOTIMPL)
dynamize(f"{c}/bindings.rs", "RoGetActivationFactory", "combase.dll", CLASS_NA)

c = f"{P}/windows-core-0.54.0/src/imp"
dynamize(f"{c}/bindings.rs", "CoIncrementMTAUsage", "ole32.dll", E_NOTIMPL)
dynamize(f"{c}/bindings.rs", "RoGetActivationFactory", "combase.dll", CLASS_NA)

for v in ("0.4.1", "0.1.2"):
    dynamize(f"{P}/windows-result-{v}/src/bindings.rs", "RoOriginateErrorW", "combase.dll", "0")

a = f"{P}/arboard-3.7.0/src/platform/windows.rs"
subst(a, "let hr = unsafe { PathCchStripPrefix(wide.as_mut_ptr(), wide.len()) };",
      "let hr = win7_strip_prefix(&mut wide);")
subst(a, "UI::Shell::{PathCchStripPrefix, DROPFILES},", "UI::Shell::DROPFILES,")
src = open(a, encoding='utf-8').read()
src += '''
// Win7 PoC: PathCchStripPrefix is Windows 8+.
fn win7_strip_prefix(wide: &mut Vec<u16>) -> windows_sys::core::HRESULT {
\tlet unc: Vec<u16> = "\\\\\\\\?\\\\UNC\\\\".encode_utf16().collect();
\tlet plain: Vec<u16> = "\\\\\\\\?\\\\".encode_utf16().collect();
\tif wide.starts_with(&unc) {
\t\twide.drain(2..unc.len());
\t\treturn S_OK;
\t}
\tif wide.starts_with(&plain) {
\t\twide.drain(0..plain.len());
\t\treturn S_OK;
\t}
\t1
}
'''
open(a, "w", encoding="utf-8").write(src)

for c in ("windows-sys-0.61.2", "windows-0.62.2"):
    for dirpath, _, files in os.walk(os.path.join(P, c, "src")):
        for f in files:
            fp = os.path.join(dirpath, f)
            s = open(fp, encoding="utf-8").read()
            if '"combase.dll"' in s:
                open(fp, "w", encoding="utf-8").write(s.replace('"combase.dll"', '"ole32.dll"'))

with open(os.path.join(ROOT, "Cargo.toml"), "a") as f:
    f.write("""
# win7 PoC (research only)
[patch.crates-io]
windows-core = { path = "win7-patches/windows-core-0.62.2" }
windows-core-054 = { path = "win7-patches/windows-core-0.54.0", package = "windows-core" }
windows-result = { path = "win7-patches/windows-result-0.4.1" }
windows-result-012 = { path = "win7-patches/windows-result-0.1.2", package = "windows-result" }
arboard = { path = "win7-patches/arboard-3.7.0" }
windows-sys = { path = "win7-patches/windows-sys-0.61.2" }
windows = { path = "win7-patches/windows-0.62.2" }
""")
print("patched")
