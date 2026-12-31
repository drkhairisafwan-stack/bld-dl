# Changelog

## 0.0.1 - 2026-12-31
First release.
- Direct media files and open HLS (m3u8) streams over https; best variant picked; segments fetched in parallel (`-j N`, default 8), written in order, bounded memory.
- `--list` prints media URLs found in a page.
- Rejects non-2xx responses, retries each segment once, 30 min total / 60 s idle timeout, redirects, User-Agent.
- `dl` wrapper: bdl for plain files and open m3u8, yt-dlp for everything else.
- `smoke.sh` (13 checks), `bench.sh`, `docs/FINDINGS.md`.
