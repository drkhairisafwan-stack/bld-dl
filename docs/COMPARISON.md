# Comparison: bld-dl vs yt-dlp 2026.12.12

Generated 2026-12-31 by `compare.py`, 2 run(s) per tool and link (median time, max RSS). Machine: x86_64, 8 threads, Linux 7.0.0-56-generic.
Speedup = yt-dlp time / bld-dl time (above 1 means bld-dl is faster). Network noise is large; repeat before quoting.

| Link | bld-dl time | bld-dl RSS | bld-dl bytes | yt-dlp time | yt-dlp RSS | yt-dlp bytes | Speedup | Duration (ffprobe) |
|---|---|---|---|---|---|---|---|---|
| `https://download.blender.org/durian/trailer/sintel_trailer-480p.mp4` | 0.9 s | 8 MB | 4,372,373 | 4.4 s | 78 MB | 4,372,373 | 4.9x | bld-dl 52.2 s, yt-dlp 52.2 s (same) |
| `https://download.blender.org/durian/trailer/sintel_trailer-720p.mp4` | 1.3 s | 11 MB | 7,608,204 | 4.7 s | 83 MB | 7,608,204 | 3.5x | bld-dl 52.2 s, yt-dlp 52.2 s (same) |
| `https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x` | 26.1 s | 14 MB | 52,352,924 | 131.8 s | 95 MB | 51,259,435 | 5.0x | bld-dl 1800.1 s, yt-dlp 1800.1 s (same) |
| `https://www.youtube.com/watch?v=jNQXAC9IVRw` | fail (rc 3) | - | - | 7.5 s | 399 MB | 474,478 | yt-dlp only | bld-dl -, yt-dlp 19.0 s (n/a) |

Bytes can differ: yt-dlp remuxes HLS to MP4, bld-dl writes the original container. Duration is the playable check.
yt-dlp runs with default settings. With `-N 8` (parallel fragments) its HLS time was about equal to bld-dl in earlier tests; see docs/FINDINGS.md.
On direct files most of the gap is yt-dlp's Python start-up (about 2 s on this machine).
