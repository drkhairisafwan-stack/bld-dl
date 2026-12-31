# Findings and claims

All numbers: HP Pavilion 14 (i5-1155G7, 8 threads, 7.5 GB RAM), Linux Mint 22.3, kernel 7.0, Blood 0.0.28, yt-dlp 2026.12.12, 2026-12-31. One machine, one network, public test files. Treat as indicative, not general.

## Claims and evidence

| # | Claim | Evidence | Strength |
|---|---|---|---|
| C1 | bld-dl matches curl on a direct file (same bytes, same time) | `smoke.sh` byte compare; 0.97 s vs 0.96 s | Strong (one 4.4 MB file) |
| C2 | bld-dl is faster than yt-dlp on direct files | 0.97 s vs 4.44 s | Mostly yt-dlp start-up cost (Python import, extractor probing); gap shrinks for large files |
| C3 | bld-dl uses far less memory | 8 MB vs 78 MB direct; 25-35 MB vs 96-107 MB HLS | Strong |
| C4 | Parallel segments make HLS about 12-18x faster than serial bld-dl | 126 s (`-j 1`) vs 7-10 s | Strong |
| C5 | bld-dl HLS is faster than yt-dlp | 7-10 s vs 16.1 s default; vs 10.8-12.3 s with `-N 8/16` | Moderate: network noise (observed 7-17 s run to run); advantage over `-N` is about 1.2-1.6x |
| C6 | HLS output is correct | Byte-identical to ordered curl concat; ffprobe duration 1800.1 s, same as yt-dlp's; remuxes with ffmpeg | Strong (one stream) |
| C7 | bld-dl is not a yt-dlp replacement | No extractors, DASH, encryption, merge, cookies | Fact |

## Not claimed / not tested

- Any site other than the plain hosts above. No real-world page with an embedded video was downloaded.
- Large files (over ~50 MB direct). An archive.org test was abandoned because the host was slow for curl too.
- Windows and macOS. Blood Browser/compiler builds exist, but nothing here was run there.
- Security of Blood's TLS. It is marked unaudited by its authors.
- Behaviour behind proxies, with IPv6-only hosts, or with servers that refuse many parallel connections.
- A fair yt-dlp comparison on a multi-GB file. yt-dlp's `--downloader aria2c` was not tried.

## Log of problems found and fixed

1. **Serial HLS took 126 s** (new request per segment, one at a time). Fix: `std.tasks.all_n` with `PoolTasks`, batches of N, order preserved. Sweet spot on this box: 8 jobs (j=4: 10.6 s, j=8: 7.4 s, j=16: 7.2 s, j=32: 10.7 s; memory grows with jobs).
2. **Whole HLS stream buffered in RAM** (366 MB RSS for 340 MB). Fix: append each batch to disk (`OpenHow.Append`). Now bounded by `jobs x segment size`.
3. **Large download died at 60 s.** Blood's client default total timeout. Fix: `ClientTimeout { total 30 min, idle 60 s }`.
4. **HTTP 404 treated as success** (found by `smoke.sh`): an error page could be written into the video. Fix: reject non-2xx for the main request and segments, with one retry per segment, abort on failure.
5. **Lint:** catch-all in the retry, a clone in a loop, a needless clone. All fixed; 0 findings.
6. `http.request_text_tls` in the Blood `http` package only formats request bytes. The sending path is `http.Client` with `http.Client.Live`, `tls.Unaudited`, `http.DnsLookup`.
7. `blood pkg add http.tls --caps ...` did not write the grants for transitive caps in this setup; `package.blood` was written by hand.

## Why bld-dl can be faster (hypotheses, not all verified)

- Native binary, no interpreter start-up (explains C2; start-up not profiled separately).
- No extractor dispatch, no format selection.
- Segments written straight to one file, no per-fragment temp files (yt-dlp writes fragments then concatenates; not verified in its source here).
- Tuned parallelism of 8 on an 8-thread CPU.

## Reproduce

`./smoke.sh ./bld-dl` (13 checks), `./bench.sh 3`. Hosts used: download.blender.org, devstreaming-cdn.apple.com, developer.mozilla.org. They may change or disappear.

## Update 2026-12-31: `dl` wrapper and the network floor

- `dl URL [-o FILE]` (in repo as `dl`): plain media or open `.m3u8` goes to bld-dl (HLS remuxed to MP4 with `ffmpeg -c copy`, about 1 s), everything else or any bld-dl failure goes to yt-dlp.
- Direct MP4 through `dl`: 0.85-0.92 s vs yt-dlp 4.2-4.3 s (3 runs each). `yt-dlp --version` alone takes 1.9 s, so about half of yt-dlp's time here is start-up.
- HLS to MP4 through `dl`, 3 runs: 21.6, 14.3, 24.6 s vs yt-dlp -N 8: 12.6, 12.6, 12.0 s. bld-dl alone ranged 8.1-13.1 s in that window plus 1 s remux. **Not a reliable win**: on this link bld-dl at best matches yt-dlp -N 8, and its best runs (7.0-7.4 s) equal `curl --parallel` (7.04 s), the network floor.
- Tried batching 16x more segments per round to remove batch barriers: 8.5-9.0 s and 49 MB vs 7-9 s and 25-35 MB. Reverted.
- Corrected claim C5: bld-dl HLS is "about equal to yt-dlp -N 8, sometimes faster, sometimes slower"; bld-dl's wins are start-up time and memory, not raw HLS throughput.

## Update 2026-12-31 (0.0.2): ranged parallel download

- Test: 275,524,128 B file on download.blender.org, single run each. curl 43.3 s / 14 MB RSS; bld-dl `-j 8` 36.8 s / 332 MB RSS. Output byte-identical (`cmp`).
- A second run of the same test took 41.2 s / 356 MB, so two runs give 36.8 and 41.2 s against one curl run of 43.3 s: a gain of 5-15%, within network noise. Not a proven speed-up.
- Gain is about 15% at best on this link; it is a single run on a link where one stream already gets ~8 MB/s, so treat it as indicative only. Memory is about 23x curl's, so for big files bld-dl trades RAM for speed. Reducing chunk size or writing chunks as they arrive is future work.
- A first attempt with 4 MiB chunks got HTTP 429 (rate limit) from the host after many earlier test runs from the same IP; 16 MiB chunks complete. Parallel ranges can trigger limits on some hosts; use `-j 1` or yt-dlp then.
- Extra requests per file: 1 + ceil(size/16 MiB).
- Claim C3 (low memory) now applies to small files and HLS only, not to large ranged downloads.

## Update 2026-12-31 (0.0.3): DNS stall found while comparing

- `test-streams.mux.dev` HLS streams hung in bld-dl (0 bytes in 40 s, even with `-j 1`) while curl took about 1 s per segment. On this network the AAAA (IPv6) DNS query for that host times out after 10 s (`dig AAAA` 10.07 s, `dig A` 0.06 s). bld-dl's resolver (Blood `http.DnsLookup`) appears to wait for it on every new connection; curl uses the A answer. Strace shows the stall begins at a DNS socket to 127.0.0.53.
- Not fixed in 0.0.3: it needs a resolver option in Blood's `http` package (A-first, or a per-record timeout). Workaround: use yt-dlp for such hosts (the `dl` wrapper now gives bld-dl a time limit and then falls back).
- The mux link is left out of `urls.txt` because the comparison would measure the DNS fault, not the downloaders.
- A chunk-size experiment (8 and 4 MiB) was discarded: three of four runs failed at once from a test-setup fault, and the one finished run wrote only 209,715,200 of 275,524,128 bytes. 16 MiB stays.

## Update 2026-12-31 (0.0.4): real YouTube videos, three bugs fixed

Full tables and method: [YOUTUBE_TOP10.md](YOUTUBE_TOP10.md).

- **C7 (new, moderate):** for YouTube, "yt-dlp extracts, bld-dl downloads" was faster than yt-dlp alone at best quality on 5 of 5 videos (1.02x-1.65x, 1.34x total, one run each), and at 360p on 9 of 10 (1.19x total; the 106-minute video was 0.88x). Extraction (7-12 s, about 400 MB RAM, yt-dlp's JavaScript challenge solving) is a fixed cost the hybrid cannot remove, so short videos gain little and the memory advantage disappears on YouTube.
- **YouTube throttling (fixed):** googlevideo answered a 10 MiB range in 3.7 s, a 16 MiB range in 19.6 s, and a request without a range at about 25 KB/s. Chunk size is now 10 MiB, the same as yt-dlp's `http_chunk_size` for YouTube.
- **IPv6 connect (fixed in bld-dl):** the HTTP client does not fall back between address families, so a broken IPv6 route made hosts fail. bld-dl now orders resolved addresses IPv4 first. The separate slow-AAAA DNS stall (0.0.3 note) is inside Blood's resolver and is only partly helped: the mux test stream now downloads (64 MB in 120 s) instead of stalling at 0 bytes, but every new connection still waits on the slow lookup.
- **Page scanning (fixed for `dl`):** scanning an HTML page takes the first media link, which can be a small preview. `dl` now runs bld-dl with `--no-page` and gives pages to yt-dlp's extractor.
- **Rate limits:** after about 5 GB from one IP in a few hours, YouTube asked both tools to sign in. Not a tool difference; heavy batches need spacing.
- **Small files on other sites:** the hybrid was slower (6.2 s vs 4.4 s on a 5.2 MB Commons video) because of two program start-ups.
