#!/usr/bin/env python3
"""Captures raw store screenshots and a preview video from an iOS simulator.

    python3 tool/store/capture.py --device "iPhone 17 Pro Max" --out store/raw/phone
    python3 tool/store/capture.py --device "iPad Pro 13-inch (M5)" --out store/raw/tablet

Runs integration_test/store_shots_test.dart against the server at --api
(default: the local one on port 8000), screenshots each `CHECKPOINT <name>`,
screenshots repeatedly during `burst-*` checkpoints (pick the best frame in
tool/store/shots.json), and records the screen from the lobby onwards. The
times of `PREVIEW start` / `PREVIEW end` go to timings.json for build.py.
Run from app/.
"""
import argparse
import json
import re
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path


def udid_for(name: str) -> str:
    if re.fullmatch(r"[0-9A-F-]{36}", name):
        return name
    out = subprocess.run(["xcrun", "simctl", "list", "devices", "available", "-j"], capture_output=True, text=True, check=True).stdout
    for devices in json.loads(out)["devices"].values():
        for d in devices:
            if d["name"] == name:
                return d["udid"]
    sys.exit(f"No available simulator named {name!r}")


def simctl(*args, check=True):
    return subprocess.run(["xcrun", "simctl", *args], capture_output=True, text=True, check=check)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--device", required=True, help="simulator name or UDID")
    ap.add_argument("--out", required=True)
    ap.add_argument("--api", default="http://127.0.0.1:8000")
    ap.add_argument("--burst-seconds", type=float, default=9)
    a = ap.parse_args()

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    for f in list(out.glob("*.png")) + list(out.glob("*.mov")):
        f.unlink()
    udid = udid_for(a.device)

    simctl("boot", udid, check=False)
    simctl("bootstatus", udid, "-b")
    subprocess.run(["open", "-a", "Simulator"], check=False)
    simctl("status_bar", udid, "override", "--time", "9:41", "--batteryState", "charged", "--batteryLevel", "100",
           "--wifiBars", "3", "--cellularBars", "4", "--dataNetwork", "wifi", check=False)

    def shot(name: str):
        simctl("io", udid, "screenshot", "--type=png", str(out / f"{name}.png"), check=False)

    def burst(name: str):
        end = time.time() + a.burst_seconds
        k = 0
        while time.time() < end:
            shot(f"{name}-{k:02d}")
            k += 1

    recorder = None
    t0 = None
    timings = {"events": {}}
    cmd = ["flutter", "test", "integration_test/store_shots_test.dart", "-d", udid, f"--dart-define=API_BASE={a.api}"]
    print("$", " ".join(cmd), flush=True)
    test = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
    threads = []
    try:
        for line in test.stdout:
            sys.stdout.write(line)
            m = re.search(r"CHECKPOINT (\S+)", line)
            if m:
                name = m.group(1)
                if t0 is not None:
                    timings["events"][name] = round(time.time() - t0, 2)
                if recorder is None:
                    recorder = subprocess.Popen(["xcrun", "simctl", "io", udid, "recordVideo", "--codec=h264", "--force",
                                                 str(out / "preview.mov")], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    t0 = time.time()
                t = threading.Thread(target=burst if name.startswith("burst-") else shot, args=(name,))
                t.start()
                threads.append(t)
            m = re.search(r"PREVIEW (start|end)", line)
            if m and t0 is not None:
                timings[m.group(1)] = round(time.time() - t0, 2)
    finally:
        for t in threads:
            t.join()
        if recorder:
            recorder.send_signal(signal.SIGINT)
            recorder.wait(timeout=30)
        simctl("status_bar", udid, "clear", check=False)
    (out / "timings.json").write_text(json.dumps(timings, indent=2))
    test.wait()
    print(f"\nCaptured {len(list(out.glob('*.png')))} screenshots into {out}; preview {timings.get('start')}-{timings.get('end')}s")
    # The test can still fail at teardown (audioplayers leaves a frame
    # callback behind); once the preview has ended everything was captured.
    sys.exit(0 if "end" in timings else test.returncode or 1)


if __name__ == "__main__":
    main()
