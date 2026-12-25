"""Smoke test of the deployed admin console image (F081): build infra/deploy/admin.Dockerfile, run it next to a stub
course-service that echoes each request, and check what nginx does: the single-page app, caching, security headers,
gzip, and the /api/ proxy (URI passed through unchanged, cookies dropped, Authorization and X-Forwarded-Proto kept).

    python scripts/smoke_admin.py        (needs docker; run by `bash scripts/verify.sh smoke`)

Everything it starts is removed afterwards. Stdlib only."""

from __future__ import annotations

import json
import subprocess
import sys
import time
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TAG = f"aa-admin-smoke-{uuid.uuid4().hex[:8]}"
STUB_IMAGE = "python:3.12.16-slim"  # the backend's base image (D-012), so usually already pulled

# The stub course-service: answers every request with what it received.
STUB = r"""
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
class H(BaseHTTPRequestHandler):
    def _echo(self):
        body = json.dumps({"method": self.command, "path": self.path,
                           "headers": {k.lower(): v for k, v in self.headers.items()}}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    do_GET = do_POST = do_DELETE = _echo
    def log_message(self, *a):
        pass
ThreadingHTTPServer(("0.0.0.0", 8100), H).serve_forever()
"""

# Runs inside the stub container against http://admin/ and prints one JSON result per probe.
PROBE = r"""
import json, sys, urllib.request, urllib.error, re
def get(path, headers=None):
    req = urllib.request.Request("http://admin" + path, headers=headers or {})
    try:
        r = urllib.request.urlopen(req, timeout=10)
        status, h, body = r.status, r.headers, r.read()
    except urllib.error.HTTPError as e:
        status, h, body = e.code, e.headers, e.read()
    return {"status": status, "headers": {k.lower(): v for k, v in h.items()}, "body": body.decode("utf-8", "replace")}
out = {}
out["healthz"] = get("/healthz")
out["index"] = get("/")
out["deep"] = get("/students/abc")
m = re.search(r'/assets/index-[^"]+\.js', out["index"]["body"])
out["asset"] = get(m.group(0)) if m else {"status": 0, "headers": {}, "body": ""}
out["asset_gzip"] = get(m.group(0), {"Accept-Encoding": "gzip"}) if m else {"status": 0, "headers": {}, "body": ""}
out["missing_asset"] = get("/assets/nope.js")
out["api"] = get("/api/v1/x%20y/z?a=1&b=%2F&c=%E0%A6%95", {"Cookie": "s=1", "Authorization": "Bearer test-token",
                                                           "X-Forwarded-Proto": "https"})
for k in ("asset", "asset_gzip"):
    out[k]["body"] = str(len(out[k]["body"]))
print(json.dumps(out))
"""


def sh(*args: str, check: bool = True, capture: bool = True) -> subprocess.CompletedProcess[str]:
    return subprocess.run(list(args), cwd=ROOT, check=check, text=True, capture_output=capture)


def main() -> int:
    failures: list[str] = []

    def expect(ok: bool, what: str) -> None:
        print(("  ok    " if ok else "  FAIL  ") + what)
        if not ok:
            failures.append(what)

    net, stub, admin, image = f"{TAG}-net", f"{TAG}-course", f"{TAG}-admin", f"{TAG}:latest"
    try:
        print(f"building {image} from infra/deploy/admin.Dockerfile …")
        built = sh("docker", "build", "-q", "-f", "infra/deploy/admin.Dockerfile", "-t", image, ".", check=False)
        if built.returncode != 0:
            print(built.stderr[-3000:])
            return 1
        sh("docker", "network", "create", net)
        sh("docker", "run", "-d", "--name", stub, "--network", net, "--network-alias", "course-service",
           STUB_IMAGE, "python", "-c", STUB)
        sh("docker", "run", "-d", "--name", admin, "--network", net, "--network-alias", "admin", image)
        for _ in range(40):
            ready = sh("docker", "exec", stub, "python", "-c",
                       "import urllib.request; urllib.request.urlopen('http://admin/healthz', timeout=2)", check=False)
            if ready.returncode == 0:
                break
            time.sleep(0.5)
        result = sh("docker", "exec", stub, "python", "-c", PROBE, check=False)
        if result.returncode != 0:
            print(result.stderr[-3000:])
            return 1
        r = json.loads(result.stdout)

        expect(r["healthz"]["status"] == 200, "/healthz answers 200")
        index = r["index"]
        expect(index["status"] == 200 and '<div id="root">' in index["body"], "/ serves the app")
        csp = index["headers"].get("content-security-policy", "")
        expect("default-src 'self'" in csp and "frame-ancestors 'none'" in csp and "'unsafe-inline'" not in csp,
               "/ has the strict CSP")
        for header in ("strict-transport-security", "x-content-type-options", "x-frame-options", "referrer-policy"):
            expect(header in index["headers"], f"/ has {header}")
        expect(index["headers"].get("cache-control") == "no-cache", "/ is revalidated (no-cache)")
        expect("nginx/" not in index["headers"].get("server", ""), "nginx doesn't announce its version")
        expect(r["deep"]["status"] == 200 and '<div id="root">' in r["deep"]["body"], "a deep link serves the app")
        expect(r["asset"]["status"] == 200 and "immutable" in r["asset"]["headers"].get("cache-control", ""),
               "hashed assets are cached for a year")
        expect("content-security-policy" in r["asset"]["headers"], "assets carry the security headers")
        expect(r["asset_gzip"]["headers"].get("content-encoding") == "gzip", "scripts are gzipped when asked")
        expect(r["missing_asset"]["status"] == 404, "a missing asset is 404, not the app")
        api = r["api"]
        echoed = json.loads(api["body"]) if api["status"] == 200 else {}
        expect(echoed.get("path") == "/api/v1/x%20y/z?a=1&b=%2F&c=%E0%A6%95",
               f"/api/ reaches course-service with the URI unchanged (got {echoed.get('path')!r})")
        heard = echoed.get("headers", {})
        expect("cookie" not in heard, "cookies are not forwarded")
        expect(heard.get("authorization") == "Bearer test-token", "Authorization is forwarded")
        expect(heard.get("x-forwarded-proto") == "https", "X-Forwarded-Proto from Traefik is kept")
        expect("content-security-policy" in api["headers"], "API answers carry the security headers")
        logs = sh("docker", "logs", admin, check=False)
        expect("/api/v1/x" not in logs.stdout + logs.stderr, "no request line in the container log")
    finally:
        for name in (admin, stub):
            sh("docker", "rm", "-f", name, check=False)
        sh("docker", "network", "rm", net, check=False)
        sh("docker", "image", "rm", "-f", image, check=False)

    print(f"smoke_admin: {'OK' if not failures else f'{len(failures)} failure(s)'}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
