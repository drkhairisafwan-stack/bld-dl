<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo/logo-dark.svg">
    <img src="docs/logo/logo-light.svg" alt="bld-dl" width="380">
  </picture>
</p>

# bld-dl

A fast, small downloader written in [Blood](https://github.com/anomalyco/blood). It downloads direct files, HLS (including AES-128), DASH, subtitles and pages that embed their video, merges video and audio with ffmpeg, and writes metadata. It is still a **companion to yt-dlp for big sites**: it has no site-specific extractors, so for YouTube, TikTok, Instagram and the like let yt-dlp find the media URLs (`yt-dlp -J`) and let bld-dl download them (the `dl` wrapper does this).

Status: **0.6.0, pre-alpha**. Blood itself is pre-alpha and its TLS is unaudited (see [SECURITY.md](SECURITY.md)).

## Install

Needs Blood 0.0.28+ and Clang 16+ to build. At run time, `openssl` is needed for AES-128 HLS and `ffmpeg` for merging, embedding subtitles and embedding metadata.

```sh
blood build -o bld-dl      # ~2 MB static-ish binary
sudo install bld-dl /usr/local/bin/
```

## Use

```sh
bld-dl https://host/video.mp4 -o video.mp4      # direct file
bld-dl https://host/stream.m3u8 -o video.ts     # HLS: best variant, parallel segments
bld-dl https://host/stream.m3u8 -j 4 -o v.ts    # choose parallelism (1-64, default 8)
bld-dl https://host/page --list                 # print media URLs found in the page source
bld-dl https://host/x.webm --no-page -o x.webm  # never scan an HTML page; exit 3 instead
bld-dl https://host/big.mp4 --no-resume -o b.mp4 # ignore any partial download and start over
bld-dl https://host/big.mp4 --limit-rate 2M -o b.mp4  # cap speed (bytes/s; K and M are 1024-based)
bld-dl https://host/big.mp4 --sha256 HEX -o b.mp4  # verify the finished file (64 hex chars); mismatch deletes it, exit 7
bld-dl https://host/big.mp4 --retries 5 -o b.mp4   # tries per chunk, segment or small request (1-10, default 3)
bld-dl --version                                # print the version
```

### DASH, separate audio and merging

```sh
bld-dl https://host/manifest.mpd -o video.mp4   # best video + best audio, merged with ffmpeg (-c copy)
bld-dl https://host/master.m3u8 -o video.mp4    # HLS with a separate audio rendition: merged the same way
bld-dl VIDEO_URL --audio AUDIO_URL -o out.mp4   # merge two direct files
bld-dl URL.mpd --merge-format mkv -o out.mkv    # mkv instead of mp4
bld-dl URL.mpd --no-merge -o out.mp4            # keep video and audio as separate files
bld-dl URL.mpd --keep-parts -o out.mp4          # merge but keep the separate files too
```

Static DASH is supported: SegmentTemplate (`$Number$`, `$Time$`, `$RepresentationID$`, `$Bandwidth$`, with or without SegmentTimeline), SegmentList and single-file BaseURL/SegmentBase. AES-128 HLS keys are fetched with the same headers and cookies and segments are decrypted with `openssl`; explicit IVs and sequence-number IVs both work, and resume still works.

### Subtitles, metadata and pages

```sh
bld-dl URL --write-subs                          # subtitles (default languages en.*,en)
bld-dl URL --write-subs --sub-langs all          # every language; or e.g. --sub-langs en,ms
bld-dl URL --embed-subs -o video.mkv             # mux subtitles into the file with ffmpeg
bld-dl URL --write-info-json                     # NAME.info.json (url, title, size, duration, variant, subtitles; never cookies)
bld-dl URL --embed-metadata                      # title and source URL written into the file
bld-dl https://host/article --list               # media found on a page and where it came from
```

Subtitles come from HLS subtitle renditions (WebVTT segments joined into one `.vtt`), DASH text tracks and `<track>` elements. When the URL is an HTML page, bld-dl looks for the video in JSON-LD `VideoObject`, `og:video`, `twitter:player:stream`, `<video>`/`<source>`, then any media link in the page.

### Sites that need headers or cookies (TikTok and others)

Some CDNs refuse a bare request. TikTok returns 403 unless the request carries the session cookies yt-dlp got while extracting. Pass the same request details yt-dlp would use:

```sh
bld-dl URL -H "Referer: https://site/page" -H "Accept: */*"   # any header, repeatable (--add-header)
bld-dl URL --user-agent "Mozilla/5.0 ..." --referer https://site/page
bld-dl URL --cookie "$(jq -r .cookies info.json)"             # yt-dlp's cookies field, or plain "a=1; b=2"
bld-dl URL --cookies cookies.txt                              # Netscape cookies.txt
```

Cookies are only sent to hosts matching their Domain, Secure cookies only over https, and cross-origin redirects drop them. `ytinfo_check.py` runs one `yt-dlp -J` per link, downloads every selected format with bld-dl using those headers and cookies, and checks each file is byte-identical to yt-dlp's (TikTok, Instagram and YouTube pass).

The `dl` wrapper (in this repo) adds batch and search:

```sh
dl -f links.txt              # one link per line, # comments allowed; exit 1 if any failed
dl search:"AI Microdrama" -n 5   # first 5 YouTube results (default 5)
```

Large direct files and HLS streams are written to `FILE.part` and renamed to `FILE` only when complete, so a failed run never leaves a half file under the final name. For large direct files an interrupted run keeps `FILE.part` plus `FILE.part.state` (`TOTAL DONE`); running the same command again resumes from the last completed batch (`--no-resume` starts over). An interrupted HLS run likewise keeps `FILE.part` and `FILE.part.state` (`SEGMENTS AT BYTES`) and resumes at the saved segment. Each chunk, segment or small request is tried up to `--retries` times (default 3; pauses of 1 s, then 3 s). When the server answers 429 or 503, bld-dl waits as long as its `Retry-After` header asks (default 5 s, at most 60 s) and says so. Large direct files are streamed to disk in 256 KiB pieces, so memory stays flat whatever the file size. Progress lines show the average speed, e.g. `bld-dl: 20 / 26 MiB, 8.1 MB/s`.

Exit codes: `0` ok, `1` network/HTTP/write error, `2` bad usage, `3` no media found, `4` not supported (DRM, SAMPLE-AES, live DASH, a bad AES key, or no `openssl`), `5` size cap hit, `6` ffmpeg missing or failed (separate files are kept), `7` `--sha256` mismatch (the output file is deleted).

HLS output is MPEG-TS written in playlist order. Remux if you want MP4: `ffmpeg -i video.ts -c copy video.mp4`.

## What it still does not do

| Not supported | Instead |
|---|---|
| Site-specific extractors (YouTube, TikTok, Instagram, Facebook, ...) | Let yt-dlp extract (`yt-dlp -J`) and pass its URLs, headers and cookies to bld-dl; the `dl` wrapper does this |
| DRM: Widevine, PlayReady, FairPlay, SAMPLE-AES, DASH ContentProtection | Not supported and not planned (exit 4) |
| Live DASH (dynamic MPD) | Exit 4 |
| Logging in to sites | Pass cookies from your browser or yt-dlp (`--cookies`, `--cookie`) |
| Redirects or BaseURLs from https down to http | Refused on purpose |
| Format conversion, audio extraction, thumbnails, SponsorBlock | Use yt-dlp or ffmpeg |

Caps: 1 GiB per file, 8 GiB per HLS stream.

## Measured results

Machine: HP Pavilion 14, i5-1155G7 (8 threads), Linux 7.0, home broadband. Median of 3 runs unless noted. Network timings vary between runs; full method and raw numbers in [docs/FINDINGS.md](docs/FINDINGS.md). Reproduce with `./bench.sh`.

| Test | bld-dl | yt-dlp | Note |
|---|---|---|---|
| Direct MP4, 4.4 MB: time | 0.97 s | 4.44 s | curl: 0.96 s |
| Direct MP4: peak RSS | 8 MB | 78 MB | |
| HLS, 181 segments, 52 MB: time | 7-13 s (8 jobs), noisy | 16.1 s default, 10.8-12.6 s with `-N 8` | bld-dl serial (`-j 1`): 126 s |
| HLS: peak RSS | 25-35 MB | 96-107 MB | |
| Direct 275 MB file (0.0.4): time / peak RSS | 36.8-41.2 s / 332-356 MB | not measured | curl 43.3 s / 14 MB (one run); gain is within noise |
| Direct 372 MB file (0.0.5): peak RSS | 17.5-17.9 MB | not measured | 0.0.4 used 244 MB and then aborted on HTTP 429; curl 13.7 MB. Time not compared: the host rate-limited this IP (one 60 s wait) |

Claims are limited to what [docs/FINDINGS.md](docs/FINDINGS.md) supports. Output was byte-identical to curl on both direct and HLS (ordered concat) tests.

## One command for any link: `dl`

`dl` (shell script in this repo, needs bld-dl, yt-dlp and ffmpeg) picks the path for you:

| Link | Path |
|---|---|
| Direct `.mp4/.webm/.m4a/.mp3/.mkv`, open `.m3u8` | bld-dl alone |
| Site page (YouTube etc.), single video | yt-dlp extracts the media URLs, bld-dl downloads video and audio in parallel, ffmpeg merges (no re-encode) |
| Playlist, live, DASH manifest, any failure, or no progress for 45 s (`DL_STALL`) | plain yt-dlp |

```sh
dl "https://www.youtube.com/watch?v=..."     # hybrid
dl https://host/video.mp4 -o v.mp4           # bld-dl
DL_HYBRID=0 dl "https://..."                 # always plain yt-dlp for site links
```

## Compare with yt-dlp on your own links

```sh
./compare.py urls.txt --runs 3        # one URL per line; writes docs/COMPARISON.md
```

Latest results: [docs/COMPARISON.md](docs/COMPARISON.md).

Real-world test, top 10 AI videos on YouTube this week (yt-dlp extracts, bld-dl downloads): [docs/YOUTUBE_TOP10.md](docs/YOUTUBE_TOP10.md). Best quality: 1.34x faster in total over 5 videos; 360p: 1.19x over 10, all byte-identical.

## Develop

```sh
blood check && blood lint && blood test      # 11 unit tests, lint clean
./smoke.sh ./bld-dl                             # 17 network checks (needs curl, ffprobe)
./bench.sh 3                                 # benchmark vs yt-dlp
```

See [CONTRIBUTING.md](CONTRIBUTING.md), [CHANGELOG.md](CHANGELOG.md), [docs/FINDINGS.md](docs/FINDINGS.md).

## License

MIT, see [LICENSE](LICENSE).

## CI

`docs/ci.yml.example` is an untested GitHub Actions workflow. Copy it to `.github/workflows/ci.yml` to enable it (pushing workflows needs the `workflow` token scope).
