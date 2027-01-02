# Changelog

## 0.6.0 - 2027-01-02
- New: `--sha256 HEX` (64 hex digits, either case, else exit 2). After a successful download (not `--list`) the output file is hashed with `openssl dgst -sha256 -r` (Blood has no audited SHA-256; same subprocess approach as AES-128 HLS). Mismatch: the file is deleted, `bld-dl: sha256 mismatch (expected X, got Y)` goes to stderr, exit 7 (new code). The check runs on the downloaded bytes, before `--embed-subs`/`--embed-metadata` rewrite the file. Exit 1 when openssl cannot hash the file or the download produced no single output file (e.g. `--no-merge`); the file is kept.
- New: `--retries N` (1 to 10, default 3, else exit 2): tries per chunk, HLS segment, small request (subtitles, key, playlist text) and 429/503 wait loop. It replaces the fixed `3` in `fetch_seg`, `chunk_to`, `fetch_text` and `download`, carried in `Opts`. Default behaviour and the 0 s / 1 s / 3 s backoff are unchanged (tries beyond the third wait 3 s).
- Tests: valid_sha256, parse_retries, backoff, and a real hash/mismatch check on a temp file (needs openssl) in `blood_dl_tests.blood`.
- No change to output bytes, existing flags or existing exit codes.

## 0.5.1 - 2027-01-02
- Fixed: `blood lint` exited 1 on 10 warnings (empty `catch` arms, needless clones, unused bindings), so `make test` failed. Clones removed in `join_vtt`; the two `req_strict` validation calls in `main` keep their `?` under `_chk`/`_chk2`. `blood-lint.json` allows `empty_catch_swallow` because those arms return a fallback on purpose (empty text for a retry, missing file ignored). Lint now exits 0 with advice only.
- No change to downloads, output bytes, flags or exit codes.

## 0.5.0 - 2027-01-01
- Changed: resolved addresses are cached per host for the life of one run (`http.HostLookup.Cached`, stacked between `http.DnsLookup` and `Ipv4First`). HLS and ranged downloads no longer repeat the DNS lookup on every new connection, which matters where the AAAA query waits up to 10 s (0.0.3 note in docs/FINDINGS.md). IPv4-first ordering, errors, output bytes, flags and exit codes are unchanged; failed lookups are not cached.
- Tests: new `blood_dl_tests.blood` (resolve called once per host across several calls, IPv4 still first).

## 0.4.0 - 2027-01-01
- New: subtitles. `--write-subs`, `--sub-langs LIST` (comma list, `all`, patterns like `en.*`; default `en.*,en`), `--embed-subs` (ffmpeg; mov_text for mp4, copy for mkv). Sources: HLS `TYPE=SUBTITLES` renditions (WebVTT segments joined, one header), DASH text AdaptationSets, HTML `<track>`.
- New: `--write-info-json` (url, final_url, title, ext, filesize, content_type, duration, width/height/bandwidth, subtitles, headers without Cookie, version) and `--embed-metadata` (title and source URL via ffmpeg `-c copy`).
- New: generic page extractor: JSON-LD `VideoObject` (incl. `@graph`), `og:video`, `twitter:player:stream`, `<video>`/`<source>` (entities decoded), then the old media-link scan; title from og:title or `<title>`. `--list` shows where each URL came from.
- Exit 6 (new) when ffmpeg is missing or fails to merge or embed; the separate files are kept. Exit 5 stays "size cap hit".
- Tests: 58 unit tests; `e2e_local.sh` 13 local checks; Hermes acceptance scripts (DASH/merge 7, subtitles/metadata/pages 12) all pass; smoke 32/32; TikTok and Instagram byte-identical to yt-dlp (YouTube skipped: yt-dlp extraction was bot-checked on this network).

## 0.3.0 - 2027-01-01
- New: static DASH (`.mpd`): SegmentTemplate with `$Number$` (incl. `%0Nd`), `$Time$`, `$RepresentationID$`, `$Bandwidth$`, SegmentTimeline or duration-based counts, SegmentList, single-file BaseURL/SegmentBase; BaseURL chain resolved. Best video (height, then bandwidth) and best audio (bandwidth). ContentProtection or dynamic MPD: exit 4.
- New: ffmpeg merge (`-c copy`) for DASH, for HLS variants with a separate `EXT-X-MEDIA:TYPE=AUDIO` rendition, and for `--audio URL`. `--merge-format mp4|mkv`, `--no-merge`, `--keep-parts`.
- Real stream: Shaka "angel-one" DASH merged to 60.0 s h264+aac in 7.5 s (yt-dlp 6.6 s, chose VP9).

## 0.2.0 - 2027-01-01
- New: AES-128 HLS (RFC 8216): key per `EXT-X-KEY` (fetched once with the same headers/cookies, must be 16 bytes), explicit IV or media-sequence IV, METHOD=NONE; decrypted with `openssl` (no AES in Blood; std.crypto is unaudited). SAMPLE-AES or non-identity KEYFORMAT: exit 4. Resume works for encrypted streams.
- New: `--limit-rate RATE` (e.g. `500K`, `2M`) across all workers for direct, ranged and HLS downloads.
- New: small single-response files resume with `Range: bytes=N-` (206 appends, 200 restarts, 416 with matching size = done).
- Tests: 28 unit tests; `e2e_local.sh` with a local Range-capable server (13 checks).

## 0.1.0 - 2027-01-01
- New: request details from yt-dlp. `-H/--add-header "Name: value"` (repeatable, sent on every request incl. range chunks and HLS), `--user-agent`, `--referer`, `--cookie STR` (plain `a=1; b=2` or yt-dlp's cookies field with Domain/Path/Secure/Expires attributes, quotes stripped), `--cookies FILE` (Netscape cookies.txt, `#HttpOnly_` ok). A user `User-Agent` replaces the default; a header without a colon is rc 2.
- Cookies are sent per request URL: Domain must equal the host or be a parent (`.domain`), Secure only over https, a cookie without Domain only to the command-line host, expired ones dropped. Cookies with non-ASCII or control bytes are skipped (not sent). Cross-origin redirects still strip Cookie.
- New: `http://` URLs are accepted (other schemes rc 2). `http.Client.Live` refuses cleartext, so the client is now `http.ClientFetch` with `allow_http` set only for an `http://` command-line URL; https->http redirects are still refused.
- Verified: TikTok, Instagram reel (video + audio) and YouTube short (video + audio) byte-identical to yt-dlp; smoke 32/32.
- Tests: 21 unit tests (new: cookie parsing/matching, Netscape, headers, user agent, non-ASCII); `ytinfo_check.py` compares against yt-dlp.

## 0.0.9 - 2027-01-01
- `dl`: the stall watchdog checked bld-dl once a second, so every download took at least 1 s even when bld-dl finished in 0.3 s. It now checks for exit every 0.1 s (stall still measured per second, `DL_STALL` unchanged). Instagram reel (2 MB, video + audio), 5 alternating runs: old `dl` 5.45-5.90 s, new 3.51-3.97 s (with the yt-dlp onedir build, below), plain yt-dlp 5.01-5.87 s. Decoded output identical (ffmpeg md5).
- Host note: yt-dlp startup was 2.1 s of every extraction (the onefile binary unpacks itself each run). The onedir build of the same release starts in 1.0 s; `~/.local/bin/yt-dlp` now points to it (`~/.hermes/tools/yt-dlp-fast/update.sh` updates it; `yt-dlp -U` does not work on onedir).
- Tests: smoke test 30 checks (new: dl returns as soon as bld-dl ends, under 800 ms; a hung bld-dl is still stopped by `DL_STALL`). The first check fails on 0.0.8 (1019 ms).

## 0.0.8 - 2026-12-31
- New: HLS downloads resume. `NAME.part.state` holds `SEGMENTS AT BYTES`, saved after each batch; running the same command again continues at segment AT (`resuming at segment N/M`). A state written for a different playlist size, or larger than the `.part` file, is ignored. `--no-resume` starts over. The `.part` is cut back to the saved size first, so bytes from an unfinished batch are never kept. Tested: killed at segment 6 and at segment 40 (twice in a row), resumed each time, output byte-identical to an uninterrupted run (181 segments, 52 MB).
- `dl`: when bld-dl fails, `dl` runs it once more before falling back (bld-dl resumes from the kept partial file, so a dropped connection costs the missing part, not the whole download). The stall killer no longer deletes the partial file. `DL_RETRY=0` turns the retry off. Tested with a stand-in bld-dl that is killed on its first call: 2 calls, result 1800.06 s, no yt-dlp run.
- Measured, not changed: direct file speed. 28 MB file, 5 alternating runs: curl 5.1-5.4 s, bld-dl `-j 8` 6.0-7.0 s, `-j 4` 6.1-6.9 s, `-j 2` 6.1-7.5 s. bld-dl is slower than curl on small files here because 10 MiB ranges on this server take 2-5 s each and three parallel ranges took 5.7 s (the server does not give more speed for parallel requests). The faster-than-curl claim is limited to HLS and to yt-dlp comparisons.
- Tests: 12 unit tests (new: `parse_hls_state`). Smoke test: 28 checks (new: HLS killed run, resume, byte-identical, wrong-playlist state).

## 0.0.7 - 2026-12-31
- New: `dl -f LINKS.txt` downloads a list, one link per line (blank lines and `#` comments skipped). Each link runs with stdin closed, a failure does not stop the rest, and the run ends with `done, N ok, M failed` and exit 1 if any failed.
- New: `dl search:"words" -n COUNT` downloads the first COUNT YouTube search results (default 5, via `yt-dlp ytsearch`). `DL_DRY=1` prints the links without downloading.
- Fix: `dl` now fetches `.ogg` and `.mov` links directly with bld-dl (they went through the slower yt-dlp lookup first).
- Tested: list of 3 (comment, good, 404, good): 2 ok, 1 failed, rc 1; search "AI Microdrama" -n 5 gave 5 links; "me at the zoo" downloaded and probed at 19.0 s. Smoke test: 24 checks (new: list with a bad link, missing list file, bad `-n`, search).
- Not changed: bld-dl itself (only `--version` and the user-agent show 0.0.7).

## 0.0.6 - 2026-12-31
- New: `--version` and `-h`/`--help` (exit 0). Before, `--help` printed usage and exited 2.
- Fix: unknown options (e.g. `--bogus`, `-x`) are refused with exit 2. Before, they were taken as the URL, so a typo silently changed which link was downloaded.
- Measured, not changed: on a 27.9 MB direct file `-j 1/2/4/8/16` took 5.5/6.5/5.3/6.3/7.8 s (one run each) against curl 4.9-5.1 s. `-j` does not speed up files under 2 chunks; it matters for HLS.
- Checked and not reproduced: a `dl` call inside `while read` loops did not eat the loop's stdin on direct links or YouTube links (3 runs). The two clipped IDs in the AI-microdrama run (`Incomplete YouTube ID`) came from the caller's loop, so callers should still use `</dev/null` for yt-dlp.
- Smoke test: 20 checks (new: `--version`, `--help`, unknown option).

## 0.0.5 - 2026-12-31
- Memory: large direct files are streamed. Each parallel range is read in 256 KiB pieces and written at its offset as it arrives (`write_at`), with no whole-chunk buffer. 372 MB file: peak RSS 17.5-17.9 MB (0.0.4: 244 MB before it aborted); 27.9 MB file: 14.6 MB at `-j 8` (0.0.4: 43.4 MB). Output byte-identical to curl.
- Direct ranged downloads and HLS write to `NAME.part` and rename to `NAME` only on success; a failed run never leaves a half file under the final name.
- Resume for large direct files: `NAME.part.state` holds `TOTAL DONE`, updated after each batch; running the same command again continues from DONE (`resuming at X MiB`). `--no-resume` starts fresh. HLS does not resume. Tested by killing a 372 MB download at 90 MiB and resuming twice; result byte-identical to curl.
- Rate limits: on HTTP 429/503 bld-dl waits for the server's `Retry-After` (default 5 s, cap 60 s) and prints `HTTP 429 (rate limited), waiting N s`; the first request is retried too. 0.0.4 aborted in this case.
- Retries: chunks and HLS segments are tried 3 times, with 1 s then 3 s pauses (`backoff_ms`). A short disk write counts as a failed chunk.
- On abort, the message says how much is kept in `NAME.part` and that rerunning resumes.
- Progress lines show average speed: `A / B MiB, S MB/s` and `segment a/b, S MB/s`.
- `dl` wrapper: the stall check now counts disk blocks of `FILE`, `FILE.part` and the temp file (it watched only `FILE`, so any bld-dl download over 45 s would have been killed); bld-dl's partial files are removed when `dl` falls back to yt-dlp.
- Tests: 11 unit tests (new: `parse_state`, `backoff_ms`, `speed_str`, `retry_after_ms`). Smoke test: 17 checks (new: multi-chunk file, resume from state file, no final file on failure).

## 0.0.4 - 2026-12-31
- Fix: range chunks are now 10 MiB (was 16 MiB). YouTube's media servers throttle larger range requests; one 24 MB video took 324 s before and 3.3 s after. Also lowers peak memory on large files.
- Fix: IPv4 addresses are tried first (`Ipv4First` resolver layer). On a network with a broken IPv6 route, `example.com` failed after a 15 s connect timeout; now 0.15 s.
- New: `--no-page` refuses HTML pages instead of scanning them for media links.
- `dl`: site links (YouTube etc.) now use yt-dlp only to extract media URLs; bld-dl downloads video and audio in parallel, ffmpeg merges without re-encoding. Playlists, live streams, DASH manifests, failures and stalls still go to yt-dlp. `DL_HYBRID=0` turns this off.
- New test: top 10 AI videos on YouTube this week, `docs/YOUTUBE_TOP10.md`, with `yt_bench.py` and `yt_best_bench.sh`. Best quality, 5 videos: 244 s vs 328 s for yt-dlp (1.34x), all durations match. 360p, 10 videos: 216 s vs 257 s (1.19x), all byte-identical.
- Smoke test: 14 checks (added `--no-page`).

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
