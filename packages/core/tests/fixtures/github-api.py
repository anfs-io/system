"""A fake GitHub API for git-credential.bats (mesa, anfs-zud2s): the two calls an app's token takes.

  GET  /orgs/<owner>/installation               -> 200 {"id": 4242} for the owner it serves
  POST /app/installations/4242/access_tokens    -> 201 {"token": "ghs_fake<n>", "expires_at": ...}

Each checks the request's JWT as GitHub does: RS256, its signature good for the public key given
(openssl dgst -verify), iss the client id given, exp after now and at most 10 minutes after iat.
A bad one is 401 {"message": "A JSON web token could not be decoded"}. Every request is a line of
<dir>/requests.log (method, path, the body's permissions, ok or why); a token's lifetime is
<dir>/ttl's seconds (3600 unless there), and <dir>/refuse holds a status the token call answers
with instead (a refusal, "Bad credentials"). It prints "port <n>" when it listens.

Usage: python3 github-api.py <dir> <public key pem> <client id> <owner>
"""

import base64
import datetime
import http.server
import json
import os
import subprocess
import sys
import tempfile
import time

DIR, PUB, ISS, OWNER = sys.argv[1:5]
COUNT = [0]


def b64u(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def jwt_ok(auth):
    if not auth.startswith("Bearer "):
        return "no bearer"
    parts = auth[7:].split(".")
    if len(parts) != 3:
        return "not a JWT"
    try:
        head = json.loads(b64u(parts[0]))
        claims = json.loads(b64u(parts[1]))
        sig = b64u(parts[2])
    except Exception:
        return "undecodable"
    if head.get("alg") != "RS256":
        return "alg " + str(head.get("alg"))
    with tempfile.TemporaryDirectory() as d:
        with open(os.path.join(d, "in"), "w") as f:
            f.write(parts[0] + "." + parts[1])
        with open(os.path.join(d, "sig"), "wb") as f:
            f.write(sig)
        r = subprocess.run(["openssl", "dgst", "-sha256", "-verify", PUB, "-signature",
                            os.path.join(d, "sig"), os.path.join(d, "in")],
                           capture_output=True)
        if r.returncode != 0:
            return "bad signature"
    now = int(time.time())
    if claims.get("iss") != ISS:
        return "iss " + str(claims.get("iss"))
    if not (claims.get("exp", 0) > now and claims["exp"] - claims.get("iat", 0) <= 600
            and claims.get("iat", now + 1) <= now):
        return "times"
    return None


class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def answer(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def note(self, what):
        with open(os.path.join(DIR, "requests.log"), "a") as f:
            f.write("%s %s %s\n" % (self.command, self.path, what))

    def do_GET(self):
        why = jwt_ok(self.headers.get("Authorization", ""))
        if why:
            self.note("refused " + why)
            return self.answer(401, {"message": "A JSON web token could not be decoded"})
        if self.path != "/orgs/%s/installation" % OWNER:
            self.note("refused not found")
            return self.answer(404, {"message": "Not Found"})
        self.note("ok")
        self.answer(200, {"id": 4242, "account": {"login": OWNER}})

    def do_POST(self):
        n = int(self.headers.get("Content-Length", "0") or 0)
        body = self.rfile.read(n) if n else b""
        why = jwt_ok(self.headers.get("Authorization", ""))
        if why:
            self.note("refused " + why)
            return self.answer(401, {"message": "A JSON web token could not be decoded"})
        if self.path != "/app/installations/4242/access_tokens":
            self.note("refused not found")
            return self.answer(404, {"message": "Not Found"})
        try:
            perms = json.dumps(json.loads(body or b"{}").get("permissions"), sort_keys=True)
        except Exception:
            perms = "unreadable"
        refuse = os.path.join(DIR, "refuse")
        if os.path.exists(refuse):
            self.note("refused %s" % perms)
            return self.answer(int(open(refuse).read().strip() or 401), {"message": "Bad credentials"})
        ttl = 3600
        if os.path.exists(os.path.join(DIR, "ttl")):
            ttl = int(open(os.path.join(DIR, "ttl")).read().strip())
        COUNT[0] += 1
        exp = datetime.datetime.fromtimestamp(int(time.time()) + ttl, datetime.timezone.utc)
        self.note("minted %s" % perms)
        self.answer(201, {"token": "ghs_fake%d" % COUNT[0],
                          "expires_at": exp.strftime("%Y-%m-%dT%H:%M:%SZ")})


s = http.server.HTTPServer(("127.0.0.1", 0), H)
print("port %d" % s.server_address[1], flush=True)
s.serve_forever()
