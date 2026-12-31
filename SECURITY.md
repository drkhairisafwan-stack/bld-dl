# Security

- Blood's TLS (`tls.Unaudited`) is unaudited by its authors. bdl is for **public media only**. Do not use it with logins, tokens, cookies, payment pages or private/patient data. It has no cookie or auth support on purpose.
- https only. `http://` is refused (exit 2).
- Caps: 1 GiB per file, 8 GiB per HLS stream, 30 min total and 60 s idle timeout per request.
- Output paths are used as given; bdl does not sanitize names taken from URLs beyond the last path component. Use `-o` for untrusted URLs.
- Report issues privately through the repository's security advisory page.
