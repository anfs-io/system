#!/usr/bin/env python3
"""A leaf node that obeys no rules of its own: what a device's owner could run in place of
nats-server (anfs-u8krt, proposals 8 and 12). It speaks NATS's leaf node protocol to a hub on
its own key, sends whatever it is told and prints what the hub does with it; bus.bats asks the
hub's own checks, not a well-behaved leaf's filtering of itself.

  rawleaf.py <host:port> <seed file> <nats CLI> <command>...
    sub <subject>        ask the hub for a subject (LS+)
    pub <subject> <body> send a message to the hub (LMSG)
    req <subject> <reply> <body>  the same with a reply subject
    wait <seconds>       read what comes for a while

Prints one line per thing the hub says: "msg <subject> <body>", "err <text>", "closed", and
"connected" once the hub answered the CONNECT's PING. Made-up keys only; nothing is printed of
the seed.
"""
import json
import socket
import subprocess
import sys
import tempfile
import time


def main():
    addr, seed, cli = sys.argv[1], sys.argv[2], sys.argv[3]
    cmds = sys.argv[4:]
    host, port = addr.rsplit(":", 1)
    s = socket.create_connection((host, int(port)), timeout=5)
    buf = bytearray()
    closed = False

    def fill(timeout):
        nonlocal closed
        s.settimeout(timeout)
        try:
            d = s.recv(65536)
        except (socket.timeout, TimeoutError):
            return
        except OSError:
            d = b""
        if not d:
            closed = True
        buf.extend(d)

    def take_line(until):
        while b"\r\n" not in buf:
            if closed or time.time() >= until:
                return None
            fill(min(0.2, max(0.01, until - time.time())))
        i = buf.index(b"\r\n")
        l = bytes(buf[:i]).decode(errors="replace")
        del buf[:i + 2]
        return l

    def take(n):
        while len(buf) < n + 2 and not closed:
            fill(1)
        d = bytes(buf[:n])
        del buf[:n + 2]
        return d

    line = take_line(time.time() + 5) or ""
    if not line.startswith("INFO "):
        print("err no INFO: " + line)
        return 1
    info = json.loads(line[5:])
    with tempfile.NamedTemporaryFile() as n:
        n.write(info["nonce"].encode())
        n.flush()
        sig = subprocess.run([cli, "auth", "nkey", "sign", n.name, seed], capture_output=True, text=True, check=True).stdout.strip()
    pub = subprocess.run([cli, "auth", "nkey", "show", seed], capture_output=True, text=True, check=True).stdout.strip()
    conn = {"nkey": pub, "sig": sig, "name": "anfs-rawleaf", "server_id": "NRAWLEAF", "headers": True,
            "compress_mode": "off", "version": "2.15.1"}
    s.sendall(("CONNECT " + json.dumps(conn) + "\r\nPING\r\n").encode())
    connected = False

    def read(until):
        nonlocal connected
        while True:
            l = take_line(until)
            if l is None:
                if closed:
                    print("closed")
                    sys.stdout.flush()
                    return False
                return True
            op = l.split(" ", 1)[0]
            if op == "PING":
                s.sendall(b"PONG\r\n")
            elif op == "PONG":
                if not connected:
                    connected = True
                    print("connected")
            elif op in ("LMSG", "HLMSG"):
                a = l.split(" ")
                body = take(int(a[-1])).decode(errors="replace")
                if op == "HLMSG":
                    body = body[int(a[-2]):]
                print("msg " + a[1] + " " + body)
            elif op == "-ERR":
                print("err " + l[5:])
            elif op == "HMSG":
                # what the hub hands a leaf as a client's message: subject, sid or reply, sizes
                a = l.split(" ")
                body = take(int(a[-1])).decode(errors="replace")
                print("msg " + a[1] + " " + body[int(a[-2]):])
            sys.stdout.flush()

    until = time.time() + 5
    while not connected and time.time() < until:
        if not read(min(until, time.time() + 0.2)):
            return 0
    if not connected:
        print("err no PONG")
        return 1
    for c in cmds:
        w = c.split(" ", 2)
        if w[0] == "sub":
            s.sendall(("LS+ " + w[1] + "\r\n").encode())
        elif w[0] == "pub":
            body = w[2].encode()
            s.sendall(("LMSG " + w[1] + " " + str(len(body)) + "\r\n").encode() + body + b"\r\n")
        elif w[0] == "req":
            subj, reply, body = c.split(" ", 3)[1:]
            body = body.encode()
            s.sendall(("LMSG " + subj + " " + reply + " " + str(len(body)) + "\r\n").encode() + body + b"\r\n")
        elif w[0] == "wait":
            if not read(time.time() + float(w[1])):
                return 0
    read(time.time() + 0.5)
    return 0


if __name__ == "__main__":
    sys.exit(main())
