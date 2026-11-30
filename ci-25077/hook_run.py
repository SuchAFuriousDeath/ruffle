"""Spawn Chromium under Frida, inject d3d11_hook.js into it and every child
process (child gating), run one hook_tasks.mjs task over CDP, then record what
happened to the processes.

Usage: python hook_run.py <mode> <chrome.exe> <out prefix> <task args...>
"""
import json
import os
import queue
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request

import frida

mode, chrome, prefix = sys.argv[1], sys.argv[2], sys.argv[3]
task = sys.argv[4:]
here = os.path.dirname(os.path.abspath(__file__))
src = f"const MODE = {json.dumps(mode)};\n" + open(os.path.join(here, "d3d11_hook.js"), encoding="utf-8").read()

events = []
lock = threading.Lock()
t0 = time.time()


def ev(**kw):
    with lock:
        events.append({"t": round(time.time() - t0, 3), **kw})


device = frida.get_local_device()
pending = queue.Queue()
sessions = []


def instrument(pid, label):
    s = device.attach(pid)
    s.enable_child_gating()
    s.on("detached", lambda reason, crash: ev(pid=pid, label=label, detached=reason, crash=str(crash) if crash else None))
    sc = s.create_script(src)

    def on_message(msg, data):
        if msg["type"] == "send":
            ev(pid=pid, label=label, **msg["payload"])
        else:
            ev(pid=pid, label=label, script_error=msg.get("description"))

    sc.on("message", on_message)
    sc.load()
    sessions.append((s, sc))


def worker():
    while True:
        child = pending.get()
        if child is None:
            return
        argv = " ".join(child.argv or [])
        kind = "gpu-process" if "--type=gpu-process" in argv else ("renderer" if "--type=renderer" in argv else "other")
        ev(child=child.pid, kind=kind, argv=argv[:300])
        try:
            instrument(child.pid, kind)
        except Exception as e:  # noqa: BLE001
            ev(child=child.pid, instrument_error=str(e))
        try:
            device.resume(child.pid)
        except Exception as e:  # noqa: BLE001
            ev(child=child.pid, resume_error=str(e))


threading.Thread(target=worker, daemon=True).start()
device.on("child-added", lambda child: pending.put(child))

profile = tempfile.mkdtemp(prefix="cr25077-")
args = [
    chrome, "--remote-debugging-port=9222", f"--user-data-dir={profile}", "--no-sandbox",
    "--use-angle=d3d11", "--ignore-gpu-blocklist", "--enable-privileged-webgl-extensions",
    "--no-first-run", "--no-default-browser-check", "--disable-features=Translate", "about:blank",
]
pid = device.spawn(args)
instrument(pid, "browser")
device.resume(pid)

for _ in range(120):
    try:
        info = json.load(urllib.request.urlopen("http://127.0.0.1:9222/json/version", timeout=2))
        ev(cdp=info.get("Browser"))
        break
    except Exception:  # noqa: BLE001
        time.sleep(0.5)

r = subprocess.run(["node", os.path.join(here, "hook_tasks.mjs"), prefix + ".task.json", *task], capture_output=True, text=True, timeout=600)
ev(task_exit=r.returncode, task_stderr=r.stderr[-2000:])
print(r.stdout[-4000:])
try:
    device.kill(pid)
except Exception as e:  # noqa: BLE001
    ev(kill_error=str(e))
time.sleep(2)
pending.put(None)
subprocess.run(["taskkill", "/F", "/T", "/IM", "chrome.exe"], capture_output=True)
with open(prefix + ".frida.json", "w", encoding="utf-8") as f:
    json.dump(events, f, indent=1)
gpu = [e for e in events if e.get("kind") == "gpu-process"]
print(f"[{mode}] gpu processes spawned: {len(gpu)}")
for e in events:
    if "msg" in e or "detached" in e or "script_error" in e or "instrument_error" in e:
        print(json.dumps(e)[:400])
