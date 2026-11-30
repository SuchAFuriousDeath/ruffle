// Usage: node angle_probe.mjs <glsl root with master/ fix/> <out dir> <flagset name> -- <chrome args...>
import { chromium } from "playwright";
import fs from "node:fs";
import path from "node:path";

const [root, outDir, flagName, sep, ...chromeArgs] = process.argv.slice(2);
fs.mkdirSync(outDir, { recursive: true });
const browser = await chromium.launch({ headless: process.env.HEADLESS === "1", args: chromeArgs });
const page = await browser.newPage();
page.on("console", (m) => console.log("[console]", m.text()));
await page.goto("about:blank");

const info = await page.evaluate(() => {
  const gl = document.createElement("canvas").getContext("webgl2");
  if (!gl) return { error: "no webgl2" };
  const dri = gl.getExtension("WEBGL_debug_renderer_info");
  const dbg = gl.getExtension("WEBGL_debug_shaders");
  return {
    renderer: dri ? gl.getParameter(dri.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER),
    vendor: dri ? gl.getParameter(dri.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR),
    debugShaders: !!dbg,
    maxUniformBlockSize: gl.getParameter(gl.MAX_UNIFORM_BLOCK_SIZE),
  };
});
console.log(flagName, JSON.stringify(info));
const summary = { flagName, chromeArgs, info, results: {} };

for (const variant of ["master", "fix"]) {
  for (const s of ["color", "bitmap", "gradient", "alpha_mask"]) {
    const vs = fs.readFileSync(path.join(root, variant, `${s}.vert`), "utf8");
    const fs_ = fs.readFileSync(path.join(root, variant, `${s}.frag`), "utf8");
    const r = await page.evaluate(([vs, fsrc]) => {
      const gl = document.createElement("canvas").getContext("webgl2");
      const dbg = gl.getExtension("WEBGL_debug_shaders");
      const mk = (type, src) => {
        const sh = gl.createShader(type);
        gl.shaderSource(sh, src);
        gl.compileShader(sh);
        return {
          sh,
          ok: gl.getShaderParameter(sh, gl.COMPILE_STATUS),
          log: gl.getShaderInfoLog(sh),
          translated: dbg ? dbg.getTranslatedShaderSource(sh) : null,
        };
      };
      const v = mk(gl.VERTEX_SHADER, vs);
      const f = mk(gl.FRAGMENT_SHADER, fsrc);
      const p = gl.createProgram();
      gl.attachShader(p, v.sh);
      gl.attachShader(p, f.sh);
      gl.linkProgram(p);
      const linkOk = gl.getProgramParameter(p, gl.LINK_STATUS);
      const linkLog = gl.getProgramInfoLog(p);
      return {
        vert: { ok: v.ok, log: v.log, translated: v.translated },
        frag: { ok: f.ok, log: f.log, translated: f.translated },
        linkOk, linkLog, glError: gl.getError(),
      };
    }, [vs, fs_]);
    const base = path.join(outDir, `${flagName}.${variant}.${s}`);
    fs.writeFileSync(`${base}.vert.hlsl`, r.vert.translated ?? "");
    fs.writeFileSync(`${base}.frag.hlsl`, r.frag.translated ?? "");
    summary.results[`${variant}/${s}`] = {
      vertOk: r.vert.ok, vertLog: r.vert.log, fragOk: r.frag.ok, fragLog: r.frag.log,
      linkOk: r.linkOk, linkLog: r.linkLog, glError: r.glError,
    };
    console.log(variant, s, JSON.stringify(summary.results[`${variant}/${s}`]));
  }
}
// What wgpu-hal gles sees if the context is lost between compile and link.
summary.contextLossDuringLink = await page.evaluate(([vs, fsrc]) => {
  const gl = document.createElement("canvas").getContext("webgl2");
  const mk = (type, src) => { const sh = gl.createShader(type); gl.shaderSource(sh, src); gl.compileShader(sh); return sh; };
  const v = mk(gl.VERTEX_SHADER, vs), f = mk(gl.FRAGMENT_SHADER, fsrc);
  const compileOk = [gl.getShaderParameter(v, gl.COMPILE_STATUS), gl.getShaderParameter(f, gl.COMPILE_STATUS)];
  const p = gl.createProgram();
  gl.attachShader(p, v); gl.attachShader(p, f);
  gl.getExtension("WEBGL_lose_context").loseContext();
  gl.linkProgram(p);
  return { compileOk, linkStatus: gl.getProgramParameter(p, gl.LINK_STATUS), infoLog: gl.getProgramInfoLog(p), isContextLost: gl.isContextLost() };
}, [fs.readFileSync(path.join(root, "master", "color.vert"), "utf8"), fs.readFileSync(path.join(root, "master", "color.frag"), "utf8")]);
console.log("contextLossDuringLink", JSON.stringify(summary.contextLossDuringLink));
fs.writeFileSync(path.join(outDir, `${flagName}.summary.json`), JSON.stringify(summary, null, 2));
await browser.close();
