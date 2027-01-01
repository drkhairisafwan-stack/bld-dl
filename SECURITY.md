# Security

- Blood's TLS (`tls.Unaudited`) is unaudited by its authors. bld-dl is meant for **public media**. Cookies and headers (`--cookie`, `--cookies`, `-H`) exist so it can fetch what yt-dlp already extracted, but they travel over that unaudited TLS: do not pass account, payment or private/patient-data cookies or tokens.
- Cookies are sent only to hosts matching their Domain, Secure cookies only over https, cross-origin redirects drop them, and `--write-info-json` never writes them.
- `http://` is accepted only when given on the command line; redirects and DASH BaseURLs from https down to http are refused.
- AES-128 HLS is decrypted by the system `openssl`, not by Blood code. DRM (Widevine, PlayReady, FairPlay, SAMPLE-AES) is not supported.
- ffmpeg and openssl are run with argument lists, not through a shell.
- Caps: 1 GiB per file, 8 GiB per HLS stream, 30 min total and 60 s idle timeout per request.
- Output paths are used as given; bld-dl does not sanitize names taken from URLs beyond the last path component. Use `-o` for untrusted URLs.
- Report issues privately through the repository's security advisory page.
