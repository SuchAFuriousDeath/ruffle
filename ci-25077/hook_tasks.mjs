// Usage: node hook_tasks.mjs <out.json> probe <probe.html>
//        node hook_tasks.mjs <out.json> ruffle <site root> <swf rel path>
// Connects to the Chromium started by hook_run.py, runs the task, then checks
// WebGL2 in a fresh tab and dumps chrome://gpu.
import { chromium } from "playwright";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { pathToFileURL } from "node:url";

const [outFile, task, ...rest] = process.argv.slice(2);
const result = { task, rest };
const browser = await chromium.connectOverCDP("http://127.0.0.1:9222");
result.browserVersion = browser.version();
const context = browser.contexts()[0];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function withTimeout(p, ms, what) {
  return Promise.race([p, sleep(ms).then(() => { throw new Error(`timeout: ${what}`); })]);
}

try {
  if (task === "probe") {
    const page = await context.newPage();
    await page.goto(pathToFileURL(path.resolve(rest[0])).href);
    await page.click("#run");
    await page.waitForFunction(() => document.getElementById("out").value.includes("done."), null, { timeout: 150000 }).catch(() => {});
    result.probe = await page.$eval("#out", (e) => e.value);
  } else if (task === "ruffle") {
    const root = path.resolve(rest[0]);
    const server = http.createServer((req, res) => {
      const url = decodeURIComponent(req.url.split("?")[0]);
      if (url === "/page.html") {
        res.writeHead(200, { "content-type": "text/html" });
        res.end(`<!doctype html><body style="margin:0"><script>window.RufflePlayer={config:{autoplay:"on",splashScreen:false,unmuteOverlay:"hidden",logLevel:"info",letterbox:"off"}};</script>
<script src="/ruffle/ruffle.js"></script><div id="c"></div><script>
const p = window.RufflePlayer.newest().createPlayer(); p.style.width="550px"; p.style.height="400px";
document.getElementById("c").appendChild(p); p.ruffle().load(${JSON.stringify("/" + rest[1])});</script></body>`);
        return;
      }
      const file = path.join(root, url);
      if (!file.startsWith(root) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); res.end(); return; }
      const types = { ".js": "text/javascript", ".wasm": "application/wasm" };
      res.writeHead(200, { "content-type": types[path.extname(file)] ?? "application/octet-stream" });
      fs.createReadStream(file).pipe(res);
    });
    await new Promise((r) => server.listen(8123, "127.0.0.1", r));
    const page = await context.newPage();
    const logs = [];
    const t0 = Date.now();
    page.on("console", (m) => logs.push(`+${Date.now() - t0}ms [${m.type()}] ${m.text()}`));
    page.on("pageerror", (e) => logs.push(`+${Date.now() - t0}ms [pageerror] ${e}`));
    page.on("crash", () => logs.push(`+${Date.now() - t0}ms [page crash]`));
    await page.goto("http://127.0.0.1:8123/page.html");
    await sleep(20000);
    await page.screenshot({ path: outFile.replace(/\.json$/, ".png") }).catch((e) => logs.push("screenshot failed: " + e));
    result.ruffleLogs = logs;
    server.close();
  }
} catch (e) {
  result.taskError = String(e);
}

// WebGL in a fresh tab afterwards.
try {
  await sleep(3000);
  const page = await context.newPage();
  await page.goto("about:blank");
  result.webglAfter = await withTimeout(page.evaluate(() => {
    const c = document.createElement("canvas");
    let msg = "";
    c.addEventListener("webglcontextcreationerror", (e) => { msg = e.statusMessage; });
    const gl = c.getContext("webgl2");
    if (!gl) return { ok: false, creationError: msg };
    gl.clearColor(1, 0, 0, 1);
    gl.clear(gl.COLOR_BUFFER_BIT);
    const px = new Uint8Array(4);
    gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
    const dri = gl.getExtension("WEBGL_debug_renderer_info");
    return { ok: !gl.isContextLost(), pixel: Array.from(px), renderer: dri ? gl.getParameter(dri.UNMASKED_RENDERER_WEBGL) : null };
  }), 20000, "webgl check");
} catch (e) {
  result.webglAfter = { error: String(e) };
}

try {
  const page = await context.newPage();
  await page.goto("chrome://gpu");
  await sleep(4000);
  result.chromeGpu = await withTimeout(page.evaluate(() => {
    const iv = document.querySelector("info-view");
    return (iv && iv.shadowRoot ? iv.shadowRoot.textContent : document.body.innerText) || "";
  }), 20000, "chrome://gpu");
} catch (e) {
  result.chromeGpu = "error: " + e;
}

fs.writeFileSync(outFile, JSON.stringify(result, null, 1));
console.log(JSON.stringify({ task, browserVersion: result.browserVersion, webglAfter: result.webglAfter,
  taskError: result.taskError, ruffle: (result.ruffleLogs || []).filter((l) => /error|ERROR|renderer|Shader|panic|lost/i.test(l)).slice(0, 15),
  probe: (result.probe || "").split("\n").filter((l) => /renderer:|: vertex|link log|events|FAILED/.test(l)).slice(0, 40) }, null, 1));
await browser.close().catch(() => {});
