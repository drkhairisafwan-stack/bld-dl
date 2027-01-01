#!/usr/bin/env python3
"""End-to-end check: bld-dl downloads every format yt-dlp selects, byte-identical to yt-dlp.

For each URL: one `yt-dlp -J` extraction, then per requested format
  bld-dl URL -o A -H 'K: V'... [--cookie '<yt-dlp cookies field>']
and `yt-dlp --load-info-json --fixup never -f ID -o B` (fixups such as FixupM4a rewrite the container after download, so they are off to compare the downloaded bytes); A and B must be identical (cmp).
Usage: ytinfo_check.py [--bld PATH] [URL ...]   (default: TikTok, Instagram reel, YouTube short)
Exit 0 only when every format matches.
"""
import json, os, subprocess, sys, tempfile, filecmp, time

YTDLP = os.path.expanduser("~/.local/bin/yt-dlp")
DEFAULT_URLS = [
    "https://www.tiktok.com/@andixiongai/video/7724899724641275149",
    "https://www.instagram.com/reel/DhHq-Ojpyeq/",
    "https://www.youtube.com/watch?v=jNQXAC9IVRw",
]


def bld_args(fmt, info):
    """bld-dl flags that reproduce what yt-dlp would send for this format."""
    args = []
    for k, v in (fmt.get("http_headers") or info.get("http_headers") or {}).items():
        args += ["-H", f"{k}: {v}"]
    ck = fmt.get("cookies") or info.get("cookies")
    if ck:
        args += ["--cookie", ck]
    return args


def main():
    argv = sys.argv[1:]
    bld = os.path.abspath("bld-dl")
    if argv[:1] == ["--bld"]:
        bld, argv = os.path.abspath(argv[1]), argv[2:]
    urls = argv or DEFAULT_URLS
    node = subprocess.run(["sh", "-c", "command -v node || echo ~/.local/bin/node"], capture_output=True, text=True).stdout.strip()
    base = [YTDLP, "--no-playlist", "--js-runtimes", f"node:{node}", "-q", "--no-warnings"]
    bad = 0
    with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as t:
        for u in urls:
            r = subprocess.run(base + ["-f", "bv*+ba/b", "-S", "res:1080", "-J", u], capture_output=True, text=True)
            if r.returncode:
                print(f"SKIP {u}: yt-dlp extraction failed: {r.stderr.strip()[-200:]}")
                bad += 1
                continue
            info = json.loads(r.stdout)
            ij = os.path.join(t, "info.json")
            json.dump(info, open(ij, "w"))
            for n, f in enumerate(info.get("requested_formats") or [info]):
                a, b = os.path.join(t, f"a{n}"), os.path.join(t, f"b{n}")
                s = time.time()
                rb = subprocess.run([bld, f["url"], "-o", a, "--no-page"] + bld_args(f, info), capture_output=True, text=True)
                tb = time.time() - s
                s = time.time()
                ry = subprocess.run(base + ["--load-info-json", ij, "--fixup", "never", "-f", f["format_id"], "-o", b], capture_output=True, text=True)
                ty = time.time() - s
                same = rb.returncode == 0 and ry.returncode == 0 and os.path.exists(a) and os.path.exists(b) and filecmp.cmp(a, b, shallow=False)
                size = os.path.getsize(a) if os.path.exists(a) else 0
                tag = "PASS" if same else "FAIL"
                print(f"{tag} {info.get('extractor')} {f['format_id']} {f.get('protocol')} {size} B  bld-dl {tb:.1f}s  yt-dlp {ty:.1f}s"
                      + ("" if same else f"  bld rc={rb.returncode} {rb.stderr.strip()[-200:]} | ytdlp rc={ry.returncode}"))
                bad += 0 if same else 1
                for p in (a, b):
                    if os.path.exists(p):
                        os.remove(p)
    print("all formats identical" if bad == 0 else f"{bad} failure(s)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
