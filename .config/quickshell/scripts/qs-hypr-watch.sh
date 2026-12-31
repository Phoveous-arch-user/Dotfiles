#!/usr/bin/env python3
import os, socket, subprocess, time

state_script = os.path.expanduser("~/.config/quickshell/scripts/qs-hypr-state.sh")
runtime_dir = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
sock_path = os.path.join(runtime_dir, "hypr", sig, ".socket2.sock") if sig else ""

def emit_state():
    subprocess.run([state_script], check=False)

emit_state()
if not sock_path or not os.path.exists(sock_path):
    raise SystemExit(0)

triggers = (
    "workspacev2>>",
    "focusedmonv2>>",
    "activewindowv2>>",
    "closewindow>>",
    "createworkspacev2>>",
    "destroyworkspacev2>>",
)

while True:
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(30.0)
            s.connect(sock_path)
            buf = b""
            while True:
                try:
                    chunk = s.recv(4096)
                except socket.timeout:
                    continue
                if not chunk:
                    break
                buf += chunk
                while b"\n" in buf:
                    line, buf = buf.split(b"\n", 1)
                    text = line.decode("utf-8", errors="replace")
                    if text.startswith(triggers):
                        emit_state()
    except OSError:
        time.sleep(1.0)
