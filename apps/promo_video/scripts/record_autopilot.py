#!/usr/bin/env python3
"""Record the real dev app on a clean simulator, driven by the promo autopilot.

  python3 scripts/record_autopilot.py --device <udid> [--fresh] [--no-build]

--fresh  erases the simulator and seeds it with GPS/date-tagged photos made
         from the Veo b-roll (never personal photos), via the app's
         tools/seed_simulator_photos.py.

Writes assets/app/raw.mp4, assets/app/marks.json and assets/app/record.log.
Then cut the clips with scripts/cut_app.py.
"""
import argparse, json, shutil, pathlib, queue, signal, subprocess, sys, tempfile, threading, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = ROOT.parent / "mobile_flutter"
BUNDLE = "com.roavvy.dev"
TARGET = "integration_test/promo/promo_autopilot.dart"
DEFINES = ["ROAVVY_ENV=dev", "ROAVVY_COMMERCE=true", "ROAVVY_HIDE_ENV_BANNER=true"]


def sh(*cmd, **kw):
    print("$", " ".join(cmd), flush=True)
    return subprocess.run(cmd, check=True, **kw)


def seed(device):
    src = pathlib.Path(tempfile.mkdtemp(prefix="promo_seed_src_"))
    out = pathlib.Path(tempfile.mkdtemp(prefix="promo_seed_out_"))
    for clip in sorted((ROOT / "assets/broll").glob("*.mp4")):
        for t in (0.5, 1.1, 1.6, 2.2, 2.7, 3.3, 3.8, 4.4, 4.9, 5.5, 6.0, 6.6, 7.1):
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(t), "-i", str(clip),
                            "-frames:v", "1", "-q:v", "2", str(src / f"{clip.stem}_{t}.jpg")], check=True)
    sh("python3", "tools/seed_simulator_photos.py", "--source", str(src), "--out", str(out),
       "--udid", device, cwd=APP)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--device", required=True)
    ap.add_argument("--fresh", action="store_true")
    ap.add_argument("--no-build", action="store_true")
    a = ap.parse_args()

    if a.fresh:
        subprocess.run(["xcrun", "simctl", "shutdown", a.device], check=False)
        sh("xcrun", "simctl", "erase", a.device)
        sh("xcrun", "simctl", "boot", a.device)
        sh("xcrun", "simctl", "bootstatus", a.device, "-b", stdout=subprocess.DEVNULL)
        seed(a.device)
    if not a.no_build:
        sh("flutter", "build", "ios", "--simulator", "--debug", "--flavor", "dev", "-t", TARGET,
           *[f"--dart-define={d}" for d in DEFINES], cwd=APP)

    app_path = APP / "build/ios/iphonesimulator/Runner.app"
    subprocess.run(["xcrun", "simctl", "terminate", a.device, BUNDLE], check=False,
                   stderr=subprocess.DEVNULL)
    # Fresh first-launch state without uninstalling: iOS 17+ ignores
    # `simctl privacy grant photos`, so the one-time "Allow Full Access" tap must
    # survive between takes. Wipe the app's data container and keychain instead.
    data = subprocess.run(["xcrun", "simctl", "get_app_container", a.device, BUNDLE, "data"],
                          capture_output=True, text=True).stdout.strip()
    if data:
        for sub in ("Documents", "Library", "tmp"):
            shutil.rmtree(pathlib.Path(data) / sub, ignore_errors=True)
            (pathlib.Path(data) / sub).mkdir(exist_ok=True)
        # The map's "New countries may be waiting" sheet would pop over the live
        # scan; it stays away on a day it was already dismissed.
        prefs = pathlib.Path(data) / "Library/Preferences"
        prefs.mkdir(parents=True, exist_ok=True)
        import datetime, plistlib
        (prefs / f"{BUNDLE}.plist").write_bytes(plistlib.dumps(
            {"flutter.scan_prompt_dismissed_at": datetime.datetime.now().isoformat()}))
    subprocess.run(["xcrun", "simctl", "keychain", a.device, "reset"], check=False)
    sh("xcrun", "simctl", "install", a.device, str(app_path))
    # Photos access as a real "Allow Full Access" tap writes it (reason 2,
    # version 2, flags 16). `simctl privacy
    # grant` writes auth_reason 4, which iOS 17+ PhotoKit still prompts for.
    tcc = pathlib.Path.home() / f"Library/Developer/CoreSimulator/Devices/{a.device}/data/Library/TCC/TCC.db"
    sh("xcrun", "simctl", "shutdown", a.device)
    sh("sqlite3", str(tcc), "INSERT OR REPLACE INTO access (service, client, client_type, auth_value,"
       " auth_reason, auth_version, flags) VALUES ('kTCCServicePhotos', '" + BUNDLE + "', 0, 2, 2, 2, 16)")
    sh("xcrun", "simctl", "boot", a.device)
    sh("xcrun", "simctl", "bootstatus", a.device, "-b", stdout=subprocess.DEVNULL)
    time.sleep(5)
    sh("xcrun", "simctl", "status_bar", a.device, "override", "--time", "9:41",
       "--batteryState", "charged", "--batteryLevel", "100", "--cellularMode", "active",
       "--cellularBars", "4", "--wifiBars", "3", "--dataNetwork", "wifi")

    raw = ROOT / "assets/app/raw.mp4"
    raw.unlink(missing_ok=True)
    rec = subprocess.Popen(["xcrun", "simctl", "io", a.device, "recordVideo", "--codec=h264",
                            "--force", str(raw)], stderr=subprocess.PIPE, text=True)
    t0 = None
    for line in rec.stderr:
        if "Recording started" in line:
            t0 = time.monotonic()
            break
    if t0 is None:
        sys.exit("recordVideo did not start")

    marks = {}
    # Flutter print() goes to the unified log, not to the launch console.
    stream = subprocess.Popen(
        ["xcrun", "simctl", "spawn", a.device, "log", "stream", "--style", "compact",
         "--predicate", 'process == "Runner" AND eventMessage CONTAINS "flutter"'],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    lines = queue.Queue()
    threading.Thread(target=lambda: [lines.put(l) for l in stream.stdout], daemon=True).start()
    time.sleep(2)
    # Rendering stalls if the device window is hidden or occluded: show it on top.
    subprocess.run(["open", "-a", "Simulator", "--args", "-CurrentDeviceUDID", a.device])
    time.sleep(3)
    subprocess.run(["osascript", "-e", 'tell application "Simulator" to activate'])
    for attempt in range(10):  # SpringBoard can refuse launches just after boot
        if subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process",
                           a.device, BUNDLE]).returncode == 0:
            break
        time.sleep(3)
    else:
        rec.send_signal(signal.SIGINT)
        sys.exit("app did not launch")
    deadline = time.monotonic() + 600
    with open(ROOT / "assets/app/record.log", "w") as log:
        while time.monotonic() < deadline:
            try:
                line = lines.get(timeout=1)
            except queue.Empty:
                continue
            log.write(line)
            log.flush()
            if "PROMO_MARK:" in line:
                name = line.split("PROMO_MARK:", 1)[1].strip()
                marks[name] = round(time.monotonic() - t0, 2)
                print(f"{marks[name]:7.2f}s  {name}", flush=True)
                if name == "end":
                    time.sleep(1.5)
                    break
            elif "PROMO_DUMP" in line or "Exception" in line:
                print(line.rstrip()[:500], flush=True)
        else:
            print("TIMEOUT", flush=True)
    stream.terminate()

    rec.send_signal(signal.SIGINT)
    rec.wait(timeout=60)
    (ROOT / "assets/app/marks.json").write_text(json.dumps(marks, indent=2))
    takes = ROOT / "assets/app/takes"
    takes.mkdir(exist_ok=True)
    stamp = time.strftime("%H%M%S")
    shutil.copy(raw, takes / f"raw_{stamp}.mp4")
    (takes / f"marks_{stamp}.json").write_text(json.dumps(marks, indent=2))
    pts = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries",
                          "packet=pts_time", "-of", "csv=p=0", str(raw)],
                         capture_output=True, text=True).stdout.split()
    if marks:
        lo, hi = min(marks.values()), max(marks.values())
        n = sum(1 for t in pts if lo <= float(t) <= hi)
        print(f"footage: {n} frames over {hi - lo:.0f}s ({n / max(hi - lo, 1):.1f} fps)")
    print("marks:", marks)


if __name__ == "__main__":
    main()
