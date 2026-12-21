"""Build the Windows exe: build/Echo Tag.exe (one file).
usage: python tools/build_exe.py"""
import os, shutil, subprocess, sys, time
from pathlib import Path

GODOT = r"D:\AI\tools\godot\Godot_v4.7.2-stable_win64_console.exe"
root = Path(__file__).resolve().parent.parent
out = root / "build" / "Echo Tag.exe"
out.parent.mkdir(exist_ok=True)
env = dict(os.environ)
# export templates live under this APPDATA copy (see the Lyrian Tablet notes)
if Path(r"D:\AI\scratch\tmp\appdata_real\Godot\export_templates").exists():
    env["APPDATA"] = r"D:\AI\scratch\tmp\appdata_real"
env["TEMP"] = env["TMP"] = r"D:\AI\scratch\tmp"


def running() -> bool:
    """True while the game exe is open (Windows cannot replace it then)."""
    r = subprocess.run(["tasklist", "/FI", "IMAGENAME eq Echo Tag.exe"], capture_output=True, text=True)
    return "Echo Tag.exe" in r.stdout


if running():
    print("Echo Tag is open - waiting for it to be closed...", flush=True)
    for _ in range(360):
        time.sleep(5)
        if not running():
            break
    else:
        sys.exit("still open after 30 minutes")
subprocess.run([GODOT, "--headless", "--path", str(root), "--import"], capture_output=True, timeout=600, env=env)
r = subprocess.run([GODOT, "--headless", "--path", str(root), "--export-release", "Windows", str(out)],
                   capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900, env=env)
errors = [l for l in (r.stdout + r.stderr).splitlines() if "ERROR" in l and "user://" not in l and "app_userdata" not in l
          and "dir_access" not in l and "os.cpp" not in l and "AppData" not in l]
if not out.exists() or errors:
    print("\n".join(errors) or "export failed")
    print((r.stdout + r.stderr)[-2000:])
    sys.exit(1)
print(f"built {out} ({out.stat().st_size // 1024 // 1024} MB)")
