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
