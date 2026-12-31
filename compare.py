#!/usr/bin/env python3
"""Run every URL in a file through bld-dl and yt-dlp and write a markdown comparison.
Usage: ./compare.py urls.txt [--runs 3] [--out docs/COMPARISON.md]   (one URL per line, # comments ok)
Needs: bld-dl, yt-dlp, ffprobe (FFPROBE env to override). Time = median of runs; RSS = max of runs."""
import os, sys, subprocess, tempfile, time, resource, statistics, platform, shutil, glob, re

def run(cmd, cwd):
    t = time.time(); r0 = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
    p = subprocess.run(cmd, cwd=cwd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=900)
    return p.returncode, time.time() - t

def peak_rss(cmd, cwd):  # per-run peak via /usr/bin/time
    f = os.path.join(cwd, "t.txt")
    t = time.time()
    p = subprocess.run(["/usr/bin/time", "-f", "%M", "-o", f] + cmd, cwd=cwd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=900)
    el = time.time() - t
    try: kb = int(open(f).read().split()[-1])
    except Exception: kb = 0
    return p.returncode, el, kb // 1024

def probe(path):
    ff = os.environ.get("FFPROBE", "ffprobe")
    try:
        o = subprocess.run([ff, "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path], capture_output=True, text=True, timeout=60).stdout.strip()
        return float(o)
    except Exception: return None

def one(tool, url, runs):
    ts, rss, rc, size, dur = [], 0, 0, 0, None
    for _ in range(runs):
        d = tempfile.mkdtemp(prefix="cmp")
        cmd = ["bld-dl", url, "-o", "out.bin"] if tool == "bld-dl" else ["yt-dlp", "-q", "--no-warnings", "-o", "out.%(ext)s", url]
        rc, el, kb = peak_rss(cmd, d)
        files = [f for f in glob.glob(d + "/out.*") if not f.endswith(".part")]
        size = os.path.getsize(files[0]) if files else 0
        if files and rc == 0: dur = probe(files[0])
        if rc == 0: ts.append(el)
        rss = max(rss, kb); shutil.rmtree(d, ignore_errors=True)
        if rc != 0: break
    return dict(rc=rc, t=statistics.median(ts) if ts else None, rss=rss, size=size, dur=dur)

def fmt(r):
    if r["rc"] != 0: return f"fail (rc {r['rc']})", "-", "-", "-"
    return f"{r['t']:.1f} s", f"{r['rss']} MB", f"{r['size']:,}", (f"{r['dur']:.1f} s" if r["dur"] else "n/a")

def main():
    a = sys.argv[1:]; runs = int(a[a.index("--runs") + 1]) if "--runs" in a else 3
    out = a[a.index("--out") + 1] if "--out" in a else "docs/COMPARISON.md"
    urls = [l.strip() for l in open(a[0]) if l.strip() and not l.startswith("#")]
    rows = []
    for u in urls:
        b, y = one("bld-dl", u, runs), one("yt-dlp", u, runs)
        if b["rc"] == 0 and y["rc"] == 0: v = f"{y['t'] / b['t']:.1f}x" if b["t"] else "-"
        elif b["rc"] != 0 and y["rc"] == 0: v = "yt-dlp only"
        elif b["rc"] == 0: v = "bld-dl only"
        else: v = "both fail"
        same = "same" if (b["dur"] and y["dur"] and abs(b["dur"] - y["dur"]) < 1) else ("n/a" if not (b["dur"] and y["dur"]) else "differs")
        rows.append((u, b, y, v, same)); print(u, v, flush=True)
    ver = subprocess.run(["yt-dlp", "--version"], capture_output=True, text=True).stdout.strip()
    L = [f"# Comparison: bld-dl vs yt-dlp {ver}", "",
         f"Generated {time.strftime('%Y-%m-%d')} by `compare.py`, {runs} run(s) per tool and link (median time, max RSS). Machine: {platform.machine()}, {os.cpu_count()} threads, {platform.system()} {platform.release()}.",
         "Speedup = yt-dlp time / bld-dl time (above 1 means bld-dl is faster). Network noise is large; repeat before quoting.", "",
         "| Link | bld-dl time | bld-dl RSS | bld-dl bytes | yt-dlp time | yt-dlp RSS | yt-dlp bytes | Speedup | Duration (ffprobe) |", "|---|---|---|---|---|---|---|---|---|"]
    for u, b, y, v, same in rows:
        bt, br, bb, bd = fmt(b); yt, yr, yb, yd = fmt(y)
        L.append(f"| `{u[:70]}` | {bt} | {br} | {bb} | {yt} | {yr} | {yb} | {v} | bld-dl {bd}, yt-dlp {yd} ({same}) |")
    L += ["", "Bytes can differ: yt-dlp remuxes HLS to MP4, bld-dl writes the original container. Duration is the playable check.",
          "yt-dlp runs with default settings. With `-N 8` (parallel fragments) its HLS time was about equal to bld-dl in earlier tests; see docs/FINDINGS.md.",
          "On direct files most of the gap is yt-dlp's Python start-up (about 2 s on this machine)."]
    open(out, "w").write("\n".join(L) + "\n"); print("wrote", out)
main()
