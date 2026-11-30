// Frida agent injected into Chrome's processes. MODE is prepended by hook_run.py:
//   "none": only log; "fl": cap D3D11CreateDevice to FL 10_1/10_0;
//   "A"/"B"/"C": FL cap + CheckFeatureSupport(D3D10_X_HARDWARE_OPTIONS) reports
//   ComputeShaders_Plus_RawAndStructuredBuffers_Via_Shader_4_x = FALSE, plus
//   A: CreateShaderResourceView on a buffer with format UNKNOWN -> E_INVALIDARG,
//   B: CreateVertexShader with a structured-buffer binding -> E_INVALIDARG,
//   C: same as B but DXGI_ERROR_DEVICE_REMOVED (and GetDeviceRemovedReason reports it).
// Only public API entry points (the D3D11CreateDevice export and ID3D11Device
// vtable slots from d3d11.h) are intercepted.
const E_INVALIDARG = 0x80070057;
const DEVICE_REMOVED = 0x887a0005;
const keep = [];
let deviceHooked = false;
let removed = false;
const log = (m) => send({ pid: Process.id, msg: m });

function hasStructuredBinding(code) {
  // DXBC container: 'DXBC', checksum, version, size, chunk count @28, offsets @32.
  // RDEF chunk: bound resource count @8, offset @12; 32-byte entries, type @4 (D3D_SIT_STRUCTURED = 5).
  if (code.readU32() !== 0x43425844) return false;
  const count = code.add(28).readU32();
  for (let i = 0; i < count; i++) {
    const chunk = code.add(code.add(32 + 4 * i).readU32());
    if (chunk.readU32() !== 0x46454452) continue;
    const data = chunk.add(8);
    const n = data.add(8).readU32();
    const off = data.add(12).readU32();
    for (let j = 0; j < n; j++) {
      if (data.add(off + 32 * j + 4).readU32() === 5) return true;
    }
  }
  return false;
}

function hookDevice(dev) {
  if (deviceHooked) return;
  deviceHooked = true;
  const vt = dev.readPointer();
  const slot = (i) => vt.add(i * Process.pointerSize).readPointer();
  const faking = MODE === "A" || MODE === "B" || MODE === "C";
  log(`hooking ID3D11Device vtable ${vt} (mode ${MODE})`);

  // 33: CheckFeatureSupport(Feature, pData, size)
  Interceptor.attach(slot(33), {
    onEnter(a) { this.f = a[1].toUInt32(); this.p = a[2]; },
    onLeave(r) {
      if (this.f !== 4 || r.toInt32() !== 0) return;
      const real = this.p.readU32();
      if (faking) this.p.writeU32(0);
      log(`CheckFeatureSupport(D3D10_X_HARDWARE_OPTIONS): real=${real} reported=${this.p.readU32()}`);
    },
  });

  // 7: CreateShaderResourceView(pResource, pDesc, ppSRView)
  const srvPtr = slot(7);
  const srvOrig = new NativeFunction(srvPtr, "uint32", ["pointer", "pointer", "pointer", "pointer"]);
  const srvCb = new NativeCallback((self, res, desc, out) => {
    if (!desc.isNull()) {
      const fmt = desc.readU32();
      const dim = desc.add(4).readU32();
      if (fmt === 0 && (dim === 1 || dim === 11)) {
        if (MODE === "A") {
          if (!out.isNull()) out.writePointer(ptr(0));
          log(`CreateShaderResourceView(buffer, format UNKNOWN, dim ${dim}) -> E_INVALIDARG (faked)`);
          return E_INVALIDARG;
        }
        const hr = srvOrig(self, res, desc, out);
        log(`CreateShaderResourceView(buffer, format UNKNOWN, dim ${dim}) -> 0x${(hr >>> 0).toString(16)}`);
        return hr;
      }
    }
    return srvOrig(self, res, desc, out);
  }, "uint32", ["pointer", "pointer", "pointer", "pointer"]);
  keep.push(srvOrig, srvCb);
  Interceptor.replace(srvPtr, srvCb);

  // 12: CreateVertexShader(pBytecode, length, pClassLinkage, ppVertexShader)
  const vsPtr = slot(12);
  const vsOrig = new NativeFunction(vsPtr, "uint32", ["pointer", "pointer", "size_t", "pointer", "pointer"]);
  const vsCb = new NativeCallback((self, code, len, link, out) => {
    let sb = false;
    try { sb = hasStructuredBinding(code); } catch (e) { log("DXBC parse error: " + e); }
    if (sb && (MODE === "B" || MODE === "C")) {
      if (!out.isNull()) out.writePointer(ptr(0));
      if (MODE === "C") removed = true;
      log(`CreateVertexShader(${len} bytes, structured-buffer binding) -> ${MODE === "B" ? "E_INVALIDARG" : "DXGI_ERROR_DEVICE_REMOVED"} (faked)`);
      return MODE === "B" ? E_INVALIDARG : DEVICE_REMOVED;
    }
    const hr = vsOrig(self, code, len, link, out);
    if (sb) log(`CreateVertexShader(${len} bytes, structured-buffer binding) -> 0x${(hr >>> 0).toString(16)}`);
    return hr;
  }, "uint32", ["pointer", "pointer", "size_t", "pointer", "pointer"]);
  keep.push(vsOrig, vsCb);
  Interceptor.replace(vsPtr, vsCb);

  // 38: GetDeviceRemovedReason()
  if (MODE === "C") {
    const rrPtr = slot(38);
    const rrOrig = new NativeFunction(rrPtr, "uint32", ["pointer"]);
    const rrCb = new NativeCallback((self) => (removed ? DEVICE_REMOVED : rrOrig(self)), "uint32", ["pointer"]);
    keep.push(rrOrig, rrCb);
    Interceptor.replace(rrPtr, rrCb);
  }
}

function hookModule(m) {
  const create = m.getExportByName("D3D11CreateDevice");
  log(`d3d11.dll loaded at ${m.base}`);
  Interceptor.attach(create, {
    onEnter(a) {
      this.ppDev = a[7];
      this.pFL = a[8];
      this.driver = a[1].toUInt32();
      if (MODE !== "none") {
        const levels = Memory.alloc(8);
        levels.writeU32(0xa100);
        levels.add(4).writeU32(0xa000);
        keep.push(levels);
        a[4] = levels;
        a[5] = ptr(2);
      }
    },
    onLeave(r) {
      const fl = this.pFL.isNull() ? "?" : "0x" + this.pFL.readU32().toString(16);
      log(`D3D11CreateDevice(driverType ${this.driver}) -> 0x${(r.toUInt32()).toString(16)}, FL ${fl}`);
      if (r.toInt32() === 0 && !this.ppDev.isNull() && !this.ppDev.readPointer().isNull()) hookDevice(this.ppDev.readPointer());
    },
  });
}

let moduleHooked = false;
function maybeHook(m) {
  if (moduleHooked || m.name.toLowerCase() !== "d3d11.dll") return;
  moduleHooked = true;
  hookModule(m);
}
const existing = Process.findModuleByName("d3d11.dll");
if (existing) maybeHook(existing);
Process.attachModuleObserver({ onAdded: maybeHook });
log(`agent loaded, mode ${MODE}`);
