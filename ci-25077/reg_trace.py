"""Usage: python reg_trace.py <exe> <args...>  - spawn under Frida with reg_trace.js."""
import os, sys, time, frida
here = os.path.dirname(os.path.abspath(__file__))
lines = []
d = frida.get_local_device()
pid = d.spawn(sys.argv[1:])
s = d.attach(pid)
sc = s.create_script(open(os.path.join(here, "reg_trace.js"), encoding="utf-8").read())
sc.on("message", lambda m, data: lines.append(m.get("payload", m.get("description"))))
sc.load()
d.resume(pid)
for _ in range(40):
    time.sleep(0.25)
    try:
        d.get_process(sys.argv[1].split("\\")[-1].split("/")[-1])
    except Exception:
        break
time.sleep(1)
for l in lines:
    print(l)
