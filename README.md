# bld-dl

A fast, small downloader written in [Blood](https://github.com/anomalyco/blood). It is a **companion to yt-dlp, not a replacement**: it does the cases it supports (direct files, open HLS streams) faster and with less memory, and tells you to use yt-dlp for everything else.

Status: **0.0.3, pre-alpha**. Blood itself is pre-alpha and its TLS is unaudited (see [SECURITY.md](SECURITY.md)).

## Install

Needs Blood 0.0.28+ and Clang 16+.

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
```

Exit codes: `0` ok, `1` network/HTTP/write error, `2` bad usage (https only), `3` no media found, `4` encrypted HLS, `5` size cap hit.

HLS output is MPEG-TS written in playlist order. Remux if you want MP4: `ffmpeg -i video.ts -c copy video.mp4`.

## What it does not do (use yt-dlp)

| Not supported | Why |
|---|---|
| Site extractors (YouTube, TikTok, Facebook, Instagram, ...) | Out of scope; yt-dlp has thousands |
| Encrypted HLS (AES-128, DRM), DASH | Not implemented (exit 4) |
| Merging separate video and audio | Not implemented |
| Cookies, logins, private links | Deliberately excluded because of unaudited TLS |
| `http://` | Refused on purpose |
| Resume, rate limit, subtitles, metadata | Not implemented |

Caps: 1 GiB per file, 8 GiB per HLS stream.

## Measured results

Machine: HP Pavilion 14, i5-1155G7 (8 threads), Linux 7.0, home broadband. Median of 3 runs unless noted. Network timings vary between runs; full method and raw numbers in [docs/FINDINGS.md](docs/FINDINGS.md). Reproduce with `./bench.sh`.

| Test | bld-dl | yt-dlp | Note |
|---|---|---|---|
| Direct MP4, 4.4 MB: time | 0.97 s | 4.44 s | curl: 0.96 s |
| Direct MP4: peak RSS | 8 MB | 78 MB | |
| HLS, 181 segments, 52 MB: time | 7-13 s (8 jobs), noisy | 16.1 s default, 10.8-12.6 s with `-N 8` | bld-dl serial (`-j 1`): 126 s |
| HLS: peak RSS | 25-35 MB | 96-107 MB | |
| Direct 275 MB file: time / peak RSS | 36.8-41.2 s / 332-356 MB | not measured | curl 43.3 s / 14 MB (one run); gain is within noise |

Claims are limited to what [docs/FINDINGS.md](docs/FINDINGS.md) supports. Output was byte-identical to curl on both direct and HLS (ordered concat) tests.

## Compare with yt-dlp on your own links

```sh
./compare.py urls.txt --runs 3        # one URL per line; writes docs/COMPARISON.md
```

Latest results: [docs/COMPARISON.md](docs/COMPARISON.md).

## Develop

```sh
blood check && blood lint && blood test      # 5 unit tests, lint clean
./smoke.sh ./bld-dl                             # 13 network checks (needs curl, ffprobe)
./bench.sh 3                                 # benchmark vs yt-dlp
```

See [CONTRIBUTING.md](CONTRIBUTING.md), [CHANGELOG.md](CHANGELOG.md), [docs/FINDINGS.md](docs/FINDINGS.md).

## License

MIT, see [LICENSE](LICENSE).

## CI

`docs/ci.yml.example` is an untested GitHub Actions workflow. Copy it to `.github/workflows/ci.yml` to enable it (pushing workflows needs the `workflow` token scope).
