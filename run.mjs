import { remote } from "webdriverio"; import http from "http"; import fs from "fs"; import path from "path";
const name = process.argv[2];
const types = { ".html": "text/html", ".js": "text/javascript", ".wasm": "application/wasm", ".swf": "application/x-shockwave-flash" };
const srv = http.createServer((q, r) => { const f = path.join("www", path.normalize(new URL(q.url, "http://x").pathname)); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); return r.end(); } r.writeHead(200, { "content-type": types[path.extname(f)] || "text/plain" }); r.end(d); }); }).listen(4567, "localhost");
await new Promise((r) => srv.on("listening", r));
const gpu = ["--headless", "--no-sandbox", "--enable-unsafe-swiftshader", "--enable-unsafe-webgpu", "--use-webgpu-adapter=swiftshader", "--use-gl=angle", "--use-angle=swiftshader", "--enable-features=Vulkan", "--use-vulkan=swiftshader"];
const ff = { args: ["-headless"], prefs: { "dom.webgpu.enabled": true, "gfx.webgpu.ignore-blocklist": true } };
const caps = { chrome: { browserName: "chrome", "goog:chromeOptions": { args: gpu } }, edge: { browserName: "MicrosoftEdge", "ms:edgeOptions": { args: gpu } }, firefox: { browserName: "firefox", "moz:firefoxOptions": ff } }[name];
const b = await remote({ capabilities: caps, logLevel: "error" });
console.log("RESULT browser", b.capabilities.browserName, b.capabilities.browserVersion);
await b.url("http://localhost:4567/index.html?swf=cab.swf");
console.log("RESULT adapter", await b.executeAsync((done) => { (async () => { if (!navigator.gpu) return "no navigator.gpu"; const a = await navigator.gpu.requestAdapter(); return a ? `yes: ${a.info?.vendor} ${a.info?.architecture} ${a.info?.description}` : "none"; })().then(done, (e) => done("error " + e)); }));
for (let i = 1; i <= 5; i++) for (const lose of [false, true]) {
    await b.url(`http://localhost:4567/index.html?swf=cab.swf${lose ? "&after=4" : ""}`); await b.pause(8000);
    const t = await b.execute(() => document.getElementById("log").textContent);
    const lines = t.split("\n").filter((l) => /Used renderer|device created|calling|device lost|PANIC|no WebGPU|called `Result/.test(l)).map((l) => l.trim().slice(0, 170));
    console.log(`RESULT round ${i} ${lose ? "LOSE" : "control"}: ${lines.join(" | ")}`);
}
await b.deleteSession(); srv.close(); process.exit(0);
