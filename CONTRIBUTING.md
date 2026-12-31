# Contributing

1. `blood check && blood lint && blood test` must pass with 0 lint findings.
2. `./smoke.sh ./bld-dl` must pass (needs network).
3. Any performance claim needs a row in `docs/FINDINGS.md` with method and machine, and a re-run of `./bench.sh`.
4. Keep the scope: fast paths for what yt-dlp does slowly. Site extractors belong in yt-dlp.
5. Never add cookie/login support while Blood TLS is unaudited.
