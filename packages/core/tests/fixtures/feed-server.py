"""A fixture HTTP server for feed.bats (rhino, nz6w7f3k91): a list's pages, as a public API serves
them, on the loopback.

  GET /<file>            <dir>/<file>'s bytes, a strong ETag (its content's hash): a request whose
                         If-None-Match is that ETag is 304, no body
  GET /<file>?page=<n>   <dir>/<file>.<n> (1 is <file>.1), with Link: <...?page=n+1>; rel="next"
                         while <file>.<n+1> is there
  <dir>/status           a status every request answers with instead (a 503: the network down)

Every request is a line of <dir>/requests.log: the path and its If-None-Match ("-" for none). It
prints "port <n>" when it listens.

Usage: python3 feed-server.py <dir>
"""

import hashlib
import http.server
import os
import sys
import urllib.parse

DIR = sys.argv[1]


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        url = urllib.parse.urlsplit(self.path)
        inm = self.headers.get("If-None-Match") or "-"
        with open(os.path.join(DIR, "requests.log"), "a") as log:
            log.write("%s %s\n" % (self.path, inm))
        status = os.path.join(DIR, "status")
        if os.path.exists(status):
            self.send_response(int(open(status).read().strip()))
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        name = url.path.lstrip("/")
        query = urllib.parse.parse_qs(url.query)
        link = None
        if "page" in query:
            n = int(query["page"][0])
            path = os.path.join(DIR, "%s.%d" % (name, n))
            if os.path.exists(os.path.join(DIR, "%s.%d" % (name, n + 1))):
                link = '<http://127.0.0.1:%d/%s?page=%d>; rel="next"' % (self.server.server_port, name, n + 1)
        else:
            path = os.path.join(DIR, name)
        if not name or "/" in name or not os.path.isfile(path):
            self.send_response(404)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        body = open(path, "rb").read()
        etag = '"%s"' % hashlib.sha256(body).hexdigest()[:16]
        if inm == etag:
            self.send_response(304)
            self.send_header("ETag", etag)
            self.end_headers()
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("ETag", etag)
        if link:
            self.send_header("Link", link)
        self.end_headers()
        self.wfile.write(body)


server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
print("port %d" % server.server_port, flush=True)
server.serve_forever()
