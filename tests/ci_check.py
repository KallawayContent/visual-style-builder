"""ci_check.py: the end-to-end check of an installed Visual Style Builder (the GitHub Actions install test runs it).

  python tests/ci_check.py [--port 5190] [--clip tests/test-clip.mp4] [--out ci-artifacts]

It waits for the running site (start.cmd / start.sh), sends the test clip to POST /api/analyze exactly as the page does, reads the
streamed progress until "done <id>", then checks the result files in data/<id>/ and copies the log, the results and the part
pictures into --out. It also takes a screenshot of the page with a headless Chrome or Edge when one is installed (best effort).
Exit code 0 = the analysis worked. Only the Python standard library is used.

tests/test-clip.mp4 is made for this test (ffmpeg colour fields + drawn shapes + text, and a computer voice): free to use.
"""
import argparse, glob, json, os, shutil, subprocess, sys, time, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def wait_for_site(base, seconds):
    t0 = time.time()
    while time.time() - t0 < seconds:
        try:
            with urllib.request.urlopen(base + "/api/videos", timeout=5) as r:
                if r.status == 200: return True
        except Exception:
            time.sleep(3)
    return False


def screenshot(base, out):
    names = ["chrome", "google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "msedge"]
    paths = [r"C:\Program Files\Google\Chrome\Application\chrome.exe", r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
             r"C:\Program Files\Microsoft\Edge\Application\msedge.exe", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"]
    exe = next((p for p in paths if os.path.exists(p)), None) or next((shutil.which(n) for n in names if shutil.which(n)), None)
    if not exe: print("screenshot: no Chrome or Edge found (skipped)"); return
    shot = os.path.abspath(os.path.join(out, "page.png"))
    try:
        subprocess.run([exe, "--headless=new", "--disable-gpu", "--no-sandbox", "--hide-scrollbars", "--window-size=1440,900",
                        "--virtual-time-budget=15000", f"--screenshot={shot}", base + "/"], timeout=120, capture_output=True)
        print("screenshot:", shot if os.path.exists(shot) else "not made")
    except Exception as e:
        print("screenshot: failed", e)


def main():
    for s in (sys.stdout, sys.stderr):   # a Windows console or pipe may not take every character of a headline
        try: s.reconfigure(errors="replace")
        except Exception: pass
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", default=os.environ.get("PORT", "5190"))
    ap.add_argument("--clip", default=os.path.join(ROOT, "tests", "test-clip.mp4"))
    ap.add_argument("--out", default=os.path.join(ROOT, "ci-artifacts"))
    ap.add_argument("--wait", type=int, default=300, help="seconds to wait for the site to answer")
    a = ap.parse_args()
    base = f"http://127.0.0.1:{a.port}"
    os.makedirs(a.out, exist_ok=True)
    print("waiting for", base, flush=True)
    if not wait_for_site(base, a.wait):
        print("FAIL: the site did not answer at", base); return 1
    print("the site answers", flush=True)

    body = open(a.clip, "rb").read()
    req = urllib.request.Request(base + "/api/analyze", data=body, method="POST",
                                 headers={"x-filename": os.path.basename(a.clip), "Content-Type": "application/octet-stream"})
    t0 = time.time(); lines = []
    with urllib.request.urlopen(req, timeout=1800) as r:
        for raw in r:
            line = raw.decode("utf-8", "replace").rstrip("\n")
            lines.append(line); print(f"[{time.time() - t0:6.1f}s] {line}", flush=True)
    open(os.path.join(a.out, "analyze-stream.log"), "w", encoding="utf-8").write("\n".join(lines) + "\n")
    last = lines[-1] if lines else ""
    if not last.startswith("done "):
        print("FAIL: the analysis did not end with 'done <id>'. Last line:", last); return 1
    vid = last.split()[1]
    d = os.path.join(ROOT, "data", vid)
    need = ["analysis.json", "style.json", "w.mp4", "words.json", "text.jsonl"]
    missing = [f for f in need if not os.path.isfile(os.path.join(d, f))]
    for f in ["job.log", "analysis.json", "style.json", "words.json", "meta.json"]:
        if os.path.isfile(os.path.join(d, f)): shutil.copy(os.path.join(d, f), a.out)
    parts = sorted(glob.glob(os.path.join(d, "parts", "*")))
    os.makedirs(os.path.join(a.out, "parts"), exist_ok=True)
    for p in parts[:40]:
        if os.path.isfile(p): shutil.copy(p, os.path.join(a.out, "parts"))
    if missing:
        print("FAIL: result files missing in data/%s: %s" % (vid, ", ".join(missing))); return 1
    style = json.load(open(os.path.join(d, "style.json"), encoding="utf-8"))
    comps = style.get("components", {})
    if len(comps) < 5:
        print("FAIL: style.json has only", len(comps), "components"); return 1
    words = json.load(open(os.path.join(d, "words.json"), encoding="utf-8")).get("transcription", [])
    print(f"PASS: done {vid} in {time.time() - t0:.0f} s; {len(comps)} style parts; {len(words)} spoken words; {len(parts)} part files")
    for k, v in comps.items(): print(f"  {k}: {v.get('headline', '')}")
    screenshot(base, a.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
