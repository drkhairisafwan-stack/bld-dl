#!/usr/bin/env python3
"""Benchmark: yt-dlp alone vs yt-dlp (extract only) + bld-dl (download), per YouTube video.
Usage: ./yt_bench.py ids.txt WORKDIR [--format 18] [--out results.jsonl]
Both paths fetch the same format, so bytes must be identical (sha256 checked).
Downloaded videos are deleted after each test."""
import hashlib, json, os, shutil, subprocess, sys, time

def timed(cmd, cwd, capture=False):
    tf = os.path.join(cwd, ".time")
    t = time.time()
    p = subprocess.run(["/usr/bin/time", "-f", "%M", "-o", tf] + cmd, cwd=cwd,
                       stdout=subprocess.PIPE if capture else subprocess.DEVNULL,
                       stderr=subprocess.PIPE, text=True, timeout=1800)
    el = time.time() - t
    try: mb = int(open(tf).read().split()[-1]) // 1024
    except Exception: mb = 0
    return p, round(el, 2), mb

def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""): h.update(b)
    return h.hexdigest()

def main():
    a = sys.argv[1:]
    ids = [l.strip() for l in open(a[0]) if l.strip() and not l.startswith("#")]
    work = os.path.abspath(a[1]); os.makedirs(work, exist_ok=True)
    fmt = a[a.index("--format") + 1] if "--format" in a else "18"
    out = a[a.index("--out") + 1] if "--out" in a else os.path.join(work, "results.jsonl")
    for vid in ids:
        url = "https://www.youtube.com/watch?v=" + vid
        d = os.path.join(work, vid); shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
        r = {"id": vid}
        # A: yt-dlp end to end
        p, r["ytdlp_s"], r["ytdlp_mb"] = timed(["yt-dlp", "-q", "--no-warnings", "-f", fmt, "-o", "y.mp4", url], d)
        r["ytdlp_rc"] = p.returncode
        # B: yt-dlp extract + bld-dl download
        p, r["extract_s"], r["extract_mb"] = timed(["yt-dlp", "--no-warnings", "-f", fmt, "-g", url], d, capture=True)
        media = (p.stdout or "").strip().splitlines()
        if p.returncode == 0 and media:
            p2, r["bld_s"], r["bld_mb"] = timed(["bld-dl", media[0], "-o", "b.mp4"], d)
            r["bld_rc"] = p2.returncode; r["bld_err"] = (p2.stderr or "").strip()[-200:]
        else:
            r["bld_rc"] = -1; r["bld_err"] = "extract failed: " + (p.stderr or "")[-200:]
        y, b = os.path.join(d, "y.mp4"), os.path.join(d, "b.mp4")
        r["ytdlp_bytes"] = os.path.getsize(y) if os.path.exists(y) else 0
        r["bld_bytes"] = os.path.getsize(b) if os.path.exists(b) else 0
        r["identical"] = bool(r["ytdlp_bytes"] and r["ytdlp_bytes"] == r["bld_bytes"] and sha(y) == sha(b))
        shutil.rmtree(d, ignore_errors=True)
        with open(out, "a") as f: f.write(json.dumps(r) + "\n")
        print(json.dumps(r), flush=True)

main()
