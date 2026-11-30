// Usage: node ruffle_probe.mjs <site root> <out dir> <label> <swf rel path...> -- <chrome args...>
// Site root must contain ruffle/ (selfhosted dist) and the SWFs. Served over http on 127.0.0.1:8123.
import { chromium } from "playwright";
import http from "node:http";
import fs from "node:fs";
import path from "node:path";

const argv = process.argv.slice(2);
const sep = argv.indexOf("--");
const [rootArg, outDir, label, ...swfs] = argv.slice(0, sep);
const root = path.resolve(rootArg);
const chromeArgs = argv.slice(sep + 1);
fs.mkdirSync(outDir, { recursive: true });

const types = { ".js": "text/javascript", ".wasm": "application/wasm", ".swf": "application/x-shockwave-flash", ".html": "text/html" };
const server = http.createServer((req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  if (url === "/page.html") {
    const swf = new URL(req.url, "http://x").searchParams.get("swf");
    res.writeHead(200, { "content-type": "text/html" });
    res.end(`<!doctype html><html><body style="margin:0;background:#888">
<script>window.RufflePlayer={config:{autoplay:"on",splashScreen:false,unmuteOverlay:"hidden",logLevel:"info",preferredRenderer:"wgpu-webgl",letterbox:"off"}};</script>
<script src="/ruffle/ruffle.js"></script>
<div id="c"></div>
<script>
const p = window.RufflePlayer.newest().createPlayer();
p.style.width="550px"; p.style.height="400px";
document.getElementById("c").appendChild(p);
p.ruffle().load("/" + new URLSearchParams(location.search).get("swf"));
</script></body></html>`);
    return;
  }
  const file = path.join(root, url);
  if (!file.startsWith(root) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    res.writeHead(404); res.end(); return;
  }
  res.writeHead(200, { "content-type": types[path.extname(file)] ?? "application/octet-stream" });
  fs.createReadStream(file).pipe(res);
});
await new Promise((r) => server.listen(8123, "127.0.0.1", r));

const browser = await chromium.launch({ headless: process.env.HEADLESS === "1", args: chromeArgs });
const summary = { label, chromeArgs, swfs: {} };
for (const swf of swfs) {
  const page = await browser.newPage({ viewport: { width: 600, height: 450 } });
  const logs = [];
  const t0 = Date.now();
  page.on("console", (m) => logs.push(`+${Date.now() - t0}ms [${m.type()}] ${m.text()}`));
  page.on("pageerror", (e) => logs.push(`[pageerror] ${e}`));
  await page.goto(`http://127.0.0.1:8123/page.html?swf=${encodeURIComponent(swf)}`);
  await page.waitForTimeout(15000);
  const webgl = await page.evaluate(() => {
    const gl = document.createElement("canvas").getContext("webgl2");
    const dri = gl && gl.getExtension("WEBGL_debug_renderer_info");
    return dri ? gl.getParameter(dri.UNMASKED_RENDERER_WEBGL) : null;
  });
  logs.push(`[probe] WebGL2 renderer in this page: ${webgl}`);
  const name = swf.replace(/[\\/]/g, "_");
  await page.screenshot({ path: path.join(outDir, `${label}.${name}.png`), clip: { x: 0, y: 0, width: 550, height: 400 } });
  fs.writeFileSync(path.join(outDir, `${label}.${name}.log.txt`), logs.join("\n"));
  summary.swfs[swf] = {
    rendererLines: logs.filter((l) => /renderer|Shader|shader|wgpu|panic|error|probe/i.test(l)).slice(0, 40),
  };
  console.log(label, swf, JSON.stringify(summary.swfs[swf], null, 1));
  await page.close();
}
fs.writeFileSync(path.join(outDir, `${label}.summary.json`), JSON.stringify(summary, null, 2));
await browser.close();
server.close();
