"""A fixture of skills.sh's API for search.bats (herring, anfs-bk802), on the loopback.

  GET /api/search?q=<words>[&owner=<o>]    <dir>/search/<words, spaces as _>[@<o>].json, else
                                           {"query": ..., "skills": []}
  GET /api/v1/skills/audit/<source>/<skill>
                                           <dir>/audit/<source and skill, / as _>.json, else 404
  <dir>/status         a status every request answers with instead (a 503: down)
  <dir>/status-audit   the same, for the audit requests only (a 429)

Every request is a line of <dir>/requests.log: the path as asked, then its User-Agent, then
whether it sent a Cookie or an Authorization header (cookie=-, auth=-: none). It prints
"port <n>" when it listens.

Usage: python3 skills-server.py <dir>
"""

import http.server
import json
import os
import sys
import urllib.parse

DIR = sys.argv[1]


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def answer(self, code, body=b""):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def status(self, name):
        path = os.path.join(DIR, name)
        return int(open(path).read().strip()) if os.path.exists(path) else None

    def do_GET(self):
        url = urllib.parse.urlsplit(self.path)
        with open(os.path.join(DIR, "requests.log"), "a") as log:
            log.write("%s ua=%s cookie=%s auth=%s\n" % (
                self.path, self.headers.get("User-Agent") or "-",
                "yes" if self.headers.get("Cookie") else "-",
                "yes" if self.headers.get("Authorization") else "-"))
        code = self.status("status")
        if code:
            return self.answer(code)
        if url.path == "/api/search":
            query = urllib.parse.parse_qs(url.query)
            q = query.get("q", [""])[0]
            name = q.replace(" ", "_")
            if "owner" in query:
                name += "@" + query["owner"][0]
            path = os.path.join(DIR, "search", name + ".json")
            if os.path.isfile(path):
                return self.answer(200, open(path, "rb").read())
            return self.answer(200, json.dumps({"query": q, "skills": []}).encode())
        prefix = "/api/v1/skills/audit/"
        if url.path.startswith(prefix):
            code = self.status("status-audit")
            if code:
                return self.answer(code)
            rest = urllib.parse.unquote(url.path[len(prefix):])
            path = os.path.join(DIR, "audit", rest.replace("/", "_") + ".json")
            if os.path.isfile(path):
                return self.answer(200, open(path, "rb").read())
        return self.answer(404, b'{"error":"not_found"}')


server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
print("port %d" % server.server_port, flush=True)
server.serve_forever()
