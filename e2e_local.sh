#!/usr/bin/env bash
# End-to-end check for bld-dl on localhost only: AES-128 HLS, --limit-rate, Range resume of small files.
# usage: ./e2e_local.sh [path/to/bld-dl]      (builds nothing; needs ffmpeg, openssl, python3)
# Set KEEP=1 to keep the temp dir under ./.scratch.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$HERE" || exit 1
BIN=${1:-./bld-dl}
[ -x "$BIN" ] || { echo "no executable at $BIN (build it first)"; exit 2; }
BIN=$(realpath "$BIN")
for t in ffmpeg openssl python3 cmp; do
    command -v "$t" >/dev/null || { echo "missing tool: $t"; exit 2; }
done

mkdir -p .scratch
W=$(realpath "$(mktemp -d .scratch/e2e.XXXXXX)")
WWW=$W/www
OUT=$W/out
mkdir -p "$WWW" "$OUT"
SRV_PID=""
cleanup() {
    [ -n "$SRV_PID" ] && kill "$SRV_PID" 2>/dev/null && wait "$SRV_PID" 2>/dev/null
    [ "${KEEP:-0}" = 1 ] || rm -rf "$W"
}
trap cleanup EXIT

FAILS=0
pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; FAILS=$((FAILS + 1)); }
now() { date +%s.%N; }
# secs_since START -> seconds with 2 decimals
secs_since() { awk -v a="$1" -v b="$(now)" 'BEGIN { printf "%.2f", b - a }'; }
ge() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'; }
hex2bin() { python3 -I -c 'import sys; sys.stdout.buffer.write(bytes.fromhex(sys.argv[1]))' "$1"; }

# ---------------------------------------------------------------- server
cat > "$HERE/testsrv.py" <<'PYEOF'
#!/usr/bin/env python3
"""Tiny static file server for bld-dl tests: 127.0.0.1, free port, Range (a-, a-b, -n) with 206 and 416.
usage: testsrv.py ROOT PORTFILE LOGFILE [BLOCKFILE]
BLOCKFILE: while it exists, any path containing its text answers 500 (used to break a download half way)."""
import os, sys, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

root, portfile, logfile = sys.argv[1], sys.argv[2], sys.argv[3]
blockfile = sys.argv[4] if len(sys.argv) > 4 else ""
lock = threading.Lock()
TYPES = {".m3u8": "application/vnd.apple.mpegurl", ".ts": "video/mp2t", ".bin": "application/octet-stream", ".key": "application/octet-stream"}


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def note(self, code):
        with lock, open(logfile, "a") as f:
            f.write("%s %s range=%s -> %s\n" % (self.command, self.path, self.headers.get("Range", "-"), code))

    def reply(self, code, headers, body=b""):
        self.note(code)
        self.send_response(code)
        for k, v in headers.items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        rel = self.path.split("?", 1)[0].lstrip("/")
        if blockfile and os.path.exists(blockfile):
            pat = open(blockfile).read().strip()
            if pat and pat in rel:
                return self.reply(500, {}, b"blocked")
        path = os.path.realpath(os.path.join(root, rel))
        if not path.startswith(os.path.realpath(root) + os.sep) or not os.path.isfile(path):
            return self.reply(404, {}, b"not found")
        data = open(path, "rb").read()
        size = len(data)
        ctype = TYPES.get(os.path.splitext(path)[1], "application/octet-stream")
        hdr = {"Content-Type": ctype, "Accept-Ranges": "bytes"}
        rng = self.headers.get("Range")
        if not rng or not rng.startswith("bytes="):
            return self.reply(200, hdr, data)
        spec = rng[6:].split(",")[0].strip()
        a, _, b = spec.partition("-")
        try:
            if a == "":
                n = int(b)
                start, end = max(0, size - n), size - 1
            else:
                start = int(a)
                end = int(b) if b else size - 1
        except ValueError:
            return self.reply(200, hdr, data)
        if start >= size or start > end:
            hdr["Content-Range"] = "bytes */%d" % size
            return self.reply(416, hdr, b"")
        end = min(end, size - 1)
        hdr["Content-Range"] = "bytes %d-%d/%d" % (start, end, size)
        return self.reply(206, hdr, data[start:end + 1])


srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
with open(portfile + ".tmp", "w") as f:
    f.write(str(srv.server_address[1]))
os.rename(portfile + ".tmp", portfile)
srv.serve_forever()
PYEOF
chmod +x "$HERE/testsrv.py"

# ---------------------------------------------------------------- media
echo "-- making test media"
ffmpeg -v error -y -f lavfi -i testsrc=size=320x240:rate=25 -t 20 \
    -c:v mpeg2video -b:v 1200k -minrate 1200k -maxrate 1200k -bufsize 1200k -g 50 -pix_fmt yuv420p \
    -f hls -hls_time 2 -hls_playlist_type vod -hls_list_size 0 \
    -hls_segment_filename "$WWW/seg%03d.ts" "$WWW/plain.m3u8" || { echo "ffmpeg failed"; exit 2; }
mapfile -t SEGS < <(grep -v '^#' "$WWW/plain.m3u8" | grep -v '^$')
N=${#SEGS[@]}
[ "$N" -ge 4 ] || { echo "too few segments ($N)"; exit 2; }
: > "$W/expected.ts"
for s in "${SEGS[@]}"; do cat "$WWW/$s" >> "$W/expected.ts"; done
echo "   $N segments, $(wc -c < "$W/expected.ts") bytes"

# encrypted copy: first half key A + explicit IV; second half key B, no IV (IV = media sequence number)
MS=7
HALF=$((N / 2))
KA=$(openssl rand -hex 16); KB=$(openssl rand -hex 16); IVA=$(openssl rand -hex 16)
hex2bin "$KA" > "$WWW/keyA.key"
hex2bin "$KB" > "$WWW/keyB.key"
{
    echo "#EXTM3U"
    echo "#EXT-X-VERSION:3"
    echo "#EXT-X-TARGETDURATION:3"
    echo "#EXT-X-MEDIA-SEQUENCE:$MS"
    echo "#EXT-X-KEY:METHOD=AES-128,URI=\"keyA.key\",IV=0x$IVA"
    for ((j = 0; j < N; j++)); do
        if [ "$j" -eq "$HALF" ]; then echo "#EXT-X-KEY:METHOD=AES-128,URI=\"keyB.key\""; fi
        if [ "$j" -lt "$HALF" ]; then
            openssl enc -aes-128-cbc -K "$KA" -iv "$IVA" -in "$WWW/${SEGS[$j]}" -out "$WWW/enc$j.ts"
        else
            openssl enc -aes-128-cbc -K "$KB" -iv "$(printf '%032x' $((MS + j)))" -in "$WWW/${SEGS[$j]}" -out "$WWW/enc$j.ts"
        fi
        echo "#EXTINF:2.0,"
        echo "enc$j.ts"
    done
    echo "#EXT-X-ENDLIST"
} > "$WWW/enc.m3u8"

# SAMPLE-AES playlist (segments are not really encrypted: it must be refused before any fetch)
{
    echo "#EXTM3U"
    echo "#EXT-X-TARGETDURATION:3"
    echo "#EXT-X-KEY:METHOD=SAMPLE-AES,URI=\"keyA.key\",IV=0x$IVA"
    echo "#EXTINF:2.0,"
    echo "${SEGS[0]}"
    echo "#EXT-X-ENDLIST"
} > "$WWW/sample.m3u8"

# playlist whose key is not 16 bytes
head -c 7 /dev/urandom > "$WWW/short.key"
sed 's/keyA.key/short.key/' "$WWW/enc.m3u8" > "$WWW/shortkey.m3u8"

head -c 3145728 /dev/urandom > "$WWW/direct.bin"     # 3 MiB, below the chunk size
head -c 12582912 /dev/urandom > "$WWW/big.bin"       # 12 MiB, above it (ranged, chunked path)
head -c 1000000 /dev/urandom > "$WWW/small.bin"      # small file for resume

# ---------------------------------------------------------------- serve
LOG=$W/server.log
BLOCK=$W/block.txt
: > "$LOG"
python3 -I "$HERE/testsrv.py" "$WWW" "$W/port" "$LOG" "$BLOCK" &
SRV_PID=$!
for _ in $(seq 100); do [ -s "$W/port" ] && break; sleep 0.1; done
[ -s "$W/port" ] || { echo "server did not start"; exit 2; }
PORT=$(cat "$W/port")
BASE=http://127.0.0.1:$PORT
echo "-- server on $BASE"

# ---------------------------------------------------------------- 1. encrypted HLS
rm -f "$OUT/enc.ts"
"$BIN" -j 4 "$BASE/enc.m3u8" -o "$OUT/enc.ts" 2> "$OUT/enc.err"; rc=$?
if [ $rc -eq 0 ] && cmp -s "$OUT/enc.ts" "$W/expected.ts"; then
    pass "1  encrypted HLS (2 keys, explicit IV then sequence IV from $MS) == plain segments"
else
    fail "1  encrypted HLS (exit $rc)"; tail -5 "$OUT/enc.err"
fi
ls "$OUT"/enc.ts.* >/dev/null 2>&1 && fail "1b temp or state files left behind: $(ls "$OUT"/enc.ts.* | tr '\n' ' ')" || pass "1b no temp/part/state files left"

# ---------------------------------------------------------------- 2. SAMPLE-AES and a bad key
rm -f "$OUT/sample.ts"
"$BIN" "$BASE/sample.m3u8" -o "$OUT/sample.ts" 2> "$OUT/sample.err"; rc=$?
if [ $rc -eq 4 ] && grep -q "DRM/SAMPLE-AES HLS is not supported" "$OUT/sample.err" && [ ! -e "$OUT/sample.ts" ]; then
    pass "2  SAMPLE-AES playlist -> exit 4"
else
    fail "2  SAMPLE-AES playlist (exit $rc)"; cat "$OUT/sample.err"
fi
"$BIN" "$BASE/shortkey.m3u8" -o "$OUT/shortkey.ts" 2> "$OUT/shortkey.err"; rc=$?
if [ $rc -eq 4 ] && [ ! -e "$OUT/shortkey.ts" ]; then
    pass "2b key that is not 16 bytes -> exit 4"
else
    fail "2b short key (exit $rc)"; cat "$OUT/shortkey.err"
fi

# ---------------------------------------------------------------- 3. --limit-rate
rm -f "$OUT/capped.bin" "$OUT/free.bin"
t=$(now); "$BIN" "$BASE/direct.bin" -o "$OUT/free.bin" 2> "$OUT/free.err"; rc0=$?; free=$(secs_since "$t")
t=$(now); "$BIN" --limit-rate 1M "$BASE/direct.bin" -o "$OUT/capped.bin" 2> "$OUT/capped.err"; rc=$?; capped=$(secs_since "$t")
if [ $rc -eq 0 ] && [ $rc0 -eq 0 ] && cmp -s "$OUT/capped.bin" "$WWW/direct.bin" && ge "$capped" 2.0 && ! ge "$free" "$capped"; then
    pass "3  --limit-rate 1M on 3 MiB: ${capped}s (>= 2.0), uncapped ${free}s, output matches"
else
    fail "3  --limit-rate 1M on 3 MiB: capped ${capped}s uncapped ${free}s exit $rc/$rc0"; cat "$OUT/capped.err"
fi
# ranged (chunked) path: 12 MiB at 6 MiB/s must take about 2 s
rm -f "$OUT/big.out"
t=$(now); "$BIN" -j 2 --limit-rate 6M "$BASE/big.bin" -o "$OUT/big.out" 2> "$OUT/big.err"; rc=$?; bigt=$(secs_since "$t")
if [ $rc -eq 0 ] && cmp -s "$OUT/big.out" "$WWW/big.bin" && ge "$bigt" 1.8; then
    pass "3b --limit-rate 6M on 12 MiB ranged download: ${bigt}s (>= 1.8), output matches"
else
    fail "3b ranged --limit-rate: ${bigt}s exit $rc"; cat "$OUT/big.err"
fi
# HLS path: whole playlist at 1 MiB/s takes about size/1MiB seconds
SIZE=$(wc -c < "$W/expected.ts")
WANT=$(awk -v s="$SIZE" 'BEGIN { printf "%.2f", s / 1048576 - 0.4 }')
rm -f "$OUT/hlsrate.ts"
t=$(now); "$BIN" -j 4 --limit-rate 1M "$BASE/plain.m3u8" -o "$OUT/hlsrate.ts" 2> "$OUT/hlsrate.err"; rc=$?; hlst=$(secs_since "$t")
if [ $rc -eq 0 ] && cmp -s "$OUT/hlsrate.ts" "$W/expected.ts" && ge "$hlst" "$WANT"; then
    pass "3c --limit-rate 1M on HLS ($SIZE bytes): ${hlst}s (>= ${WANT}), output matches"
else
    fail "3c HLS --limit-rate: ${hlst}s want >= ${WANT}, exit $rc"; cat "$OUT/hlsrate.err"
fi
# bad values -> exit 2
badok=1
for v in bad 0 5G 1.5M ""; do
    "$BIN" --limit-rate "$v" "$BASE/direct.bin" -o "$OUT/never.bin" 2>/dev/null; [ $? -eq 2 ] || badok=0
done
"$BIN" "$BASE/direct.bin" --limit-rate 2>/dev/null; [ $? -eq 2 ] || badok=0
[ -e "$OUT/never.bin" ] && badok=0
[ $badok -eq 1 ] && pass "3d bad --limit-rate values -> exit 2" || fail "3d bad --limit-rate values"

# ---------------------------------------------------------------- 4. small-file resume
: > "$LOG"
rm -f "$OUT/small.out"
head -c 400000 "$WWW/small.bin" > "$OUT/small.out.part"
"$BIN" "$BASE/small.bin" -o "$OUT/small.out" 2> "$OUT/small.err"; rc=$?
if [ $rc -eq 0 ] && grep -q "range=bytes=400000- -> 206" "$LOG" && cmp -s "$OUT/small.out" "$WWW/small.bin" && [ ! -e "$OUT/small.out.part" ]; then
    pass "4  small-file resume: server saw Range bytes=400000-, output identical, .part gone"
else
    fail "4  small-file resume (exit $rc)"; cat "$LOG"; cat "$OUT/small.err"
fi
# .part already holds the whole file -> 416 -> complete
: > "$LOG"
rm -f "$OUT/small2.out"
cp "$WWW/small.bin" "$OUT/small2.out.part"
"$BIN" "$BASE/small.bin" -o "$OUT/small2.out" 2> "$OUT/small2.err"; rc=$?
if [ $rc -eq 0 ] && grep -q "range=bytes=1000000- -> 416" "$LOG" && cmp -s "$OUT/small2.out" "$WWW/small.bin" && [ ! -e "$OUT/small2.out.part" ]; then
    pass "4b full .part -> 416 -> treated as complete, output identical"
else
    fail "4b 416 case (exit $rc)"; cat "$LOG"; cat "$OUT/small2.err"
fi
# --no-resume ignores the .part and still writes the right bytes, no Range with an offset
: > "$LOG"
rm -f "$OUT/small3.out"
head -c 400000 "$WWW/small.bin" > "$OUT/small3.out.part"
"$BIN" --no-resume "$BASE/small.bin" -o "$OUT/small3.out" 2> "$OUT/small3.err"; rc=$?
if [ $rc -eq 0 ] && ! grep -q "range=bytes=400000-" "$LOG" && cmp -s "$OUT/small3.out" "$WWW/small.bin"; then
    pass "4c --no-resume does not ask for an offset, output identical"
else
    fail "4c --no-resume (exit $rc)"; cat "$LOG"
fi

# ---------------------------------------------------------------- 5. plain HLS still works
rm -f "$OUT/plain.ts"
"$BIN" -j 4 "$BASE/plain.m3u8" -o "$OUT/plain.ts" 2> "$OUT/plain.err"; rc=$?
if [ $rc -eq 0 ] && cmp -s "$OUT/plain.ts" "$W/expected.ts"; then
    pass "5  plain HLS == cat of segments"
else
    fail "5  plain HLS (exit $rc)"; tail -5 "$OUT/plain.err"
fi

# ---------------------------------------------------------------- 6. encrypted HLS resume
rm -f "$OUT/res.ts"
LAST=$((N - 2))
echo "enc$LAST.ts" > "$BLOCK"
"$BIN" -j 4 "$BASE/enc.m3u8" -o "$OUT/res.ts" 2> "$OUT/res1.err"; rc1=$?
had_state=0; [ -e "$OUT/res.ts.part.state" ] && had_state=1
rm -f "$BLOCK"
"$BIN" -j 4 "$BASE/enc.m3u8" -o "$OUT/res.ts" 2> "$OUT/res2.err"; rc2=$?
if [ $rc1 -ne 0 ] && [ $had_state -eq 1 ] && [ $rc2 -eq 0 ] && grep -q "resuming at segment" "$OUT/res2.err" && cmp -s "$OUT/res.ts" "$W/expected.ts"; then
    pass "6  encrypted HLS resume: first run failed (exit $rc1) with state kept, second resumed, output identical"
else
    fail "6  encrypted HLS resume (exit $rc1/$rc2, state $had_state)"; cat "$OUT/res1.err" "$OUT/res2.err" | tail -8
fi

echo
if [ "$FAILS" -eq 0 ]; then echo "ALL PASS"; exit 0; fi
echo "$FAILS FAILED"
exit 1
