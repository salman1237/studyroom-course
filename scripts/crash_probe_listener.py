"""Receives crash reports from apps/mobile/tool/crash_probe.dart (F062, D-061) and checks them.

Run: python3 scripts/crash_probe_listener.py --port 8399 --seconds 180
Listens on 127.0.0.1 (the emulator reaches it as 10.0.2.2), stores every envelope Sentry posts, and when the time
is up (or after the last expected report plus a quiet spell) prints a verdict: probe-1, probe-2 and probe-3 arrived;
probe-0 (before consent) and probe-4 (after a no) did not; no planted email, name, uid, tag, token, phone number or
breadcrumb; only `event` items. Exit code 0 on PASS, 1 on FAIL. Nothing is forwarded anywhere.
"""

from __future__ import annotations

import argparse
import gzip
import json
import sys
import threading
import time
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

RECEIVED: list[str] = []
LOCK = threading.Lock()

MUST_ARRIVE = ["probe-1", "probe-2", "probe-3"]
MUST_NOT_ARRIVE = ["probe-0", "probe-4"]
PLANTED = [
    "test@example.com",
    "Probe Student",
    "probe-uid",
    "probe-tag",
    "probe-token-xyz",
    "01712345678",
    "probe breadcrumb",
]


class Handler(BaseHTTPRequestHandler):
    def do_POST(self) -> None:
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        encoding = (self.headers.get("Content-Encoding") or "").lower()
        if encoding == "gzip":
            body = gzip.decompress(body)
        elif encoding == "deflate":
            body = zlib.decompress(body)
        with LOCK:
            RECEIVED.append(body.decode("utf-8", errors="replace"))
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(b'{"id":"00000000000000000000000000000000"}')

    def log_message(self, format: str, *args: object) -> None:
        sys.stderr.write(f"received {self.command} {self.path}\n")


def say(line: str) -> None:
    sys.stdout.write(line + "\n")
    sys.stdout.flush()


ITEM_HEADER_KEYS = {"type", "length", "content_type", "filename", "attachment_type", "item_count", "platform"}


def item_types(envelope: str) -> list[str]:
    """The `type` of each item header: a JSON line with only item-header keys (the payloads have others)."""
    types = []
    for line in envelope.splitlines()[1:]:
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if isinstance(obj, dict) and "type" in obj and set(obj) <= ITEM_HEADER_KEYS:
            types.append(str(obj["type"]))
    return types


def verdict() -> bool:
    with LOCK:
        envelopes = list(RECEIVED)
    text = "\n".join(envelopes)
    ok = True
    say(f"envelopes received: {len(envelopes)}")
    for marker in MUST_ARRIVE:
        hit = marker in text
        ok &= hit
        say(f"{'PASS' if hit else 'FAIL'}  {marker} arrived")
    for marker in MUST_NOT_ARRIVE:
        hit = marker in text
        ok &= not hit
        say(f"{'FAIL' if hit else 'PASS'}  {marker} did not arrive")
    for secret in PLANTED:
        hit = secret in text
        ok &= not hit
        say(f"{'FAIL' if hit else 'PASS'}  no {secret!r}")
    types = sorted({t for e in envelopes for t in item_types(e)})
    only_events = set(types) <= {"event"}
    ok &= only_events
    say(f"{'PASS' if only_events else 'FAIL'}  item types: {types}")
    say("RESULT: " + ("PASS" if ok else "FAIL"))
    return ok


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8399)
    parser.add_argument("--seconds", type=int, default=180)
    parser.add_argument("--dump", help="write the raw envelopes to this file")
    args = parser.parse_args()
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    say(f"listening on 127.0.0.1:{args.port} for {args.seconds}s")
    time.sleep(args.seconds)
    server.shutdown()
    if args.dump:
        with open(args.dump, "w", encoding="utf-8") as f:
            f.write("\n=====\n".join(RECEIVED))
    return 0 if verdict() else 1


if __name__ == "__main__":
    sys.exit(main())
