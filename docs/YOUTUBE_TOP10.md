# Test: top 10 AI videos on YouTube this week (2026-12-31)

**Question:** can bld-dl help with real, popular videos, not only test files?

**Video choice:** YouTube search for "artificial intelligence", "AI news" and "AI tools", filter "this week", sorted by views. Kept the 10 most-viewed videos that are about AI; dropped off-topic results (gaming team "AI Team", tablet adverts, a general politics panel, a full TV broadcast).

**Setup:** HP Pavilion 14 (i5-1155G7, 8 threads), Linux Mint 22.3, home broadband in Malaysia, yt-dlp 2026.12.12, one run per video, each video downloaded once per method and deleted afterwards. Scripts: [`yt_bench.py`](../yt_bench.py) (360p) and [`yt_best_bench.sh`](../yt_best_bench.sh) (best quality).

bld-dl cannot read YouTube pages (no extractor, no JavaScript challenge solver), so the test is a **hybrid**: yt-dlp only *extracts* the media URL (`yt-dlp -g`), then bld-dl downloads it. This is what the `dl` wrapper now does for site links.

## Round 1: same 360p file (format 18), all 10 videos

Run with bld-dl 0.0.3 (16 MiB chunks). Format 18 is a progressive file that YouTube did not throttle, so the chunk bug below did not show here.

Both methods fetch the identical progressive MP4, so bytes are compared with SHA-256.

| # | Video (channel) | Length | Size | yt-dlp | yt-dlp extract + bld-dl | Faster | Same bytes |
|---|---|---|---|---|---|---|---|
| 1 | 2027 Will Be Brutal. You Need To Be Ready! (Dhruv Rathee) | 24:12 | 95.9 MB | 27.3 s | 7.8 + 16.1 = 23.9 s | 1.14x | yes |
| 2 | AI is breaking the internet. Here’s how. (CNN) | 8:25 | 25.3 MB | 14.3 s | 7.5 + 4.0 = 11.5 s | 1.24x | yes |
| 3 | AI-powered Cyberattacks Being Used To Rob Banks?  (The Deshbhakt) | 20:53 | 62.9 MB | 19.9 s | 7.5 + 9.4 = 16.8 s | 1.18x | yes |
| 4 | Google’s secret AI code was just stolen. What now?  (BBC News) | 8:50 | 28.5 MB | 32.7 s | 7.6 + 4.1 = 11.7 s | 2.79x | yes |
| 5 | No More Phones?  (throughcut) | 8:00 | 22.5 MB | 15.6 s | 11.5 + 3.7 = 15.1 s | 1.03x | yes |
| 6 | AI reports from 2026  (60 Minutes) | 106:48 | 382.4 MB | 63.4 s | 7.6 + 64.0 = 71.6 s | 0.88x | yes |
| 7 | ‘We can create beings that aren't the results of evolution’: (ABC News) | 10:48 | 32.1 MB | 13.6 s | 7.3 + 5.6 = 12.9 s | 1.06x | yes |
| 8 | Complete AI Engineer Roadmap 2027 (Zero to Job in 6 Months) (CodeWithHarry) | 31:37 | 91.7 MB | 35.4 s | 7.9 + 15.7 = 23.6 s | 1.50x | yes |
| 9 | No more AI tricks in apartment listings (NYC Mayor's Office) | 0:35 | 2.6 MB | 17.6 s | 11.2 + 0.5 = 11.7 s | 1.49x | yes |
| 10 | AI in 2027: faster than anyone expects  (The Economist) | 9:59 | 27.9 MB | 16.9 s | 11.9 + 4.8 = 16.8 s | 1.01x | yes |
| | **Total** | | | **257 s** | **216 s** | **1.19x** | 10/10 |

## Round 2: best quality (separate video + audio, merged), first 5 videos

Run with bld-dl 0.0.4 (10 MiB chunks), after the throttling fix.

yt-dlp default: downloads video, then audio, then merges. Hybrid: one extraction, bld-dl fetches video and audio **in parallel**, `ffmpeg -c copy` merges.

| Video | Length | Size | yt-dlp (default) | extract + bld-dl x2 + merge | Faster | Duration match |
|---|---|---|---|---|---|---|
| 2027 Will Be Brutal (Dhruv Rathee) | 24:12 | 492 MB | 124.7 s | 7.7 + 66.8 + 1.2 = 75.8 s | 1.65x | yes |
| AI is breaking the internet (CNN) | 8:24 | 170 MB | 46.3 s | 7.4 + 25.5 + 0.4 = 33.4 s | 1.39x | yes |
| AI-powered Cyberattacks (The Deshbhakt) | 20:53 | 648 MB | 95.5 s | 7.6 + 81.1 + 1.3 = 90.0 s | 1.06x | yes |
| Google's secret AI code stolen (BBC News) | 8:50 | 44 MB | 13.6 s | 7.4 + 5.4 + 0.4 = 13.3 s | 1.02x | yes |
| No More Phones? Elon Musk (throughcut) | 8:00 | 148 MB | 48.0 s | 11.3 + 20.2 + 0.4 = 31.9 s | 1.50x | yes |
| **Total (5)** | | | **328 s** | **244 s** | **1.34x** | 5/5 |

Videos 6-10 could not be run at best quality: after about 5 GB of downloads from one home IP, YouTube answered "Sign in to confirm you're not a bot" to **both** tools. yt-dlp did finish video 6 (60 Minutes, 1:46:47, 2.40 GB) in 512 s before the block. Working around the block needs browser cookies, which this project will not pass through Blood's unaudited TLS.

## What we learned

1. **The bug that mattered: YouTube throttles large range requests.** Before the fix, one 24 MB video took **324 s** with bld-dl vs 12 s with yt-dlp. Measured with curl on a googlevideo URL: a 10 MiB range took 3.7 s, a 16 MiB range 19.6 s, and a request without a range only got 1.5 MB in 60 s. bld-dl used 16 MiB chunks. **Fix in 0.0.4: chunk size 10 MiB** (the same size yt-dlp uses). Same video afterwards: **3.3 s**. Side effect: peak memory on large files falls (8 x 10 MiB in flight instead of 8 x 16 MiB).
2. **Extraction is the floor.** yt-dlp needs 7-12 s and about 400 MB of RAM just to find the media URL (it solves YouTube's JavaScript challenge). The hybrid cannot go below that, so short videos gain almost nothing (1.0x) and memory is no longer an advantage on YouTube.
3. **The download part is where bld-dl wins.** At best quality, parallel video+audio download gave 1.02x-1.65x, **1.34x in total** over 5 videos. At 360p (single file, nothing to parallelise) the total gain was 1.19x, and the 106-minute video was slower (0.88x).
4. **YouTube's best format is sometimes HLS**, not a plain file. bld-dl's HLS support handled it (24-minute video: 75.8 s vs 124.7 s), so the `dl` wrapper now passes HLS URLs to bld-dl too and only sends DASH (`.mpd`) manifests to yt-dlp.
5. **Rate limits are shared.** The bot check hit both tools equally; speed does not help once a site decides the IP is busy. Heavy batch downloading from YouTube should be spaced out.

6. **`dl` now uses this hybrid for site links** and keeps yt-dlp as the fallback for playlists, live streams, DASH manifests, failures and stalls. On a small file from another site (Wikimedia Commons, 5.2 MB) it was *slower* than yt-dlp (6.2 s vs 4.4 s, byte-identical): two program start-ups cost more than the parallel download saves. The hybrid pays off on large videos.
7. **Two more bugs found by testing `dl` on other sites, both fixed in 0.0.4:**
   - A page whose URL ends in `.webm` (a Wikimedia Commons file page) was treated as a direct file; bld-dl then scanned the page and saved an 83 KB preview as the "video". New `--no-page` flag (used by `dl`) refuses HTML instead, and `dl` hands the page to yt-dlp's extractor.
   - On this network IPv6 connections currently hang. curl falls back to IPv4 after 15 s; Blood's client gave up (`example.com` failed). bld-dl now resolves through an IPv4-first layer: `example.com` went from a 15 s failure to 0.15 s.

## Limits of this test

- One run per video on one home connection; network noise is large. Treat speed-ups as indicative.
- Only YouTube. Other sites are untested with the hybrid path (one archive.org check, see FINDINGS).
- yt-dlp was run with default settings. `-N 8` speeds up yt-dlp's HLS/DASH fragment downloads, but YouTube's best formats here were mostly plain files, where `-N` does not apply.
- Round 2 covers 5 videos, not 10.
