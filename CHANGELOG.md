# Changelog

## 0.0.3 - 2026-12-31
- Renamed from `bdl` to `bld-dl` (binary, repo, docs).
- `compare.py` + `urls.txt`: runs every link through bld-dl and yt-dlp and writes `docs/COMPARISON.md` (time, peak RSS, bytes, ffprobe duration, speedup).
- `dl` wrapper: stops bld-dl when its output stops growing for 45 s (`DL_STALL`) and falls back to yt-dlp. Checks every second, so small files stay about 1 s.
- Found: some hosts stall bld-dl because Blood's resolver waits on a slow IPv6 (AAAA) DNS answer. Documented in `docs/FINDINGS.md`; not fixed in bld-dl itself.

## 0.0.2 - 2026-12-31
- Large direct files are fetched as parallel 16 MiB HTTP range requests, written in order. Falls back to a single request when the server has no range support.
- 275 MB test file: 36.8 and 41.2 s (two runs) vs curl 43.3 s (one run), byte-identical. Peak memory 332 MB (8 jobs x 16 MiB chunks, plus copies); small files stay under 10 MB.
- Known: hosts may rate-limit parallel ranges (one test host returned HTTP 429 after repeated runs).

## 0.0.1 - 2026-12-31
First release.
- Direct media files and open HLS (m3u8) streams over https; best variant picked; segments fetched in parallel (`-j N`, default 8), written in order, bounded memory.
- `--list` prints media URLs found in a page.
- Rejects non-2xx responses, retries each segment once, 30 min total / 60 s idle timeout, redirects, User-Agent.
- `dl` wrapper: bld-dl for plain files and open m3u8, yt-dlp for everything else.
- `smoke.sh` (13 checks), `bench.sh`, `docs/FINDINGS.md`.
