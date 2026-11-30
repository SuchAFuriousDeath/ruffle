// Frida agent: log registry keys/values the process opens or queries
// (public Win32/NT registry APIs only), to find where Direct3D reads
// DirectX Control Panel settings.
const log = (m) => send(m);
function hookExport(mod, name, cb) {
  const m = Process.findModuleByName(mod);
  if (!m) return;
  const p = m.findExportByName(name);
  if (p) Interceptor.attach(p, cb);
}
const wstr = (p) => (p.isNull() ? "" : p.readUtf16String());
const ustr = (u) => (u.isNull() ? "" : u.add(8).readPointer().readUtf16String(u.readU16() / 2));
for (const mod of ["kernelbase.dll", "advapi32.dll"]) {
  hookExport(mod, "RegOpenKeyExW", { onEnter(a) { log(`${mod}!RegOpenKeyExW ${a[0]} ${wstr(a[1])}`); } });
  hookExport(mod, "RegQueryValueExW", { onEnter(a) { log(`${mod}!RegQueryValueExW ${a[0]} ${wstr(a[1])}`); } });
  hookExport(mod, "RegGetValueW", { onEnter(a) { log(`${mod}!RegGetValueW ${a[0]} ${wstr(a[1])} ${wstr(a[2])}`); } });
}
hookExport("ntdll.dll", "NtOpenKey", { onEnter(a) { log(`NtOpenKey ${ustr(a[2].add(16).readPointer())}`); } });
hookExport("ntdll.dll", "NtOpenKeyEx", { onEnter(a) { log(`NtOpenKeyEx ${ustr(a[2].add(16).readPointer())}`); } });
hookExport("ntdll.dll", "NtQueryValueKey", { onEnter(a) { log(`NtQueryValueKey ${a[0]} ${ustr(a[1])}`); } });
log("reg_trace loaded");
