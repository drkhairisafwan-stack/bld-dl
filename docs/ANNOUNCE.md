# Announcement drafts (post when ready)

**Short (X / Mastodon / Bluesky):**
bld-dl 0.0.3: a small downloader written in Blood. Plain files and open HLS streams, parallel pieces, 8 MB RAM on small files. A companion to yt-dlp, not a replacement. Findings, limits and benchmark script are in the repo. https://github.com/drkhairisafwan-stack/bld-dl

**Show HN / Reddit r/bloodlang style:**
Title: Show HN: bld-dl, a yt-dlp companion in Blood (direct files and HLS)
Body: I wanted a faster path for the simple cases. bld-dl handles direct media files and open m3u8 streams; everything else goes to yt-dlp via a `dl` wrapper. On my laptop a 4 MB file takes 0.9 s vs 4.3 s for yt-dlp (mostly Python start-up), and HLS is on par with `yt-dlp -N 8`, so the real wins are start-up time and memory. Large files use parallel range requests (275 MB: 36.8 s vs curl 43.3 s, but 332 MB RAM). No extractors, no DASH, no cookies on purpose: Blood TLS is unaudited. Everything measured, plus what I did not test, is in docs/FINDINGS.md. Feedback and bug reports welcome, especially on other hosts and CDNs.
