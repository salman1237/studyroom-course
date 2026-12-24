"""A fake Campus365 for the local end-to-end stack (F045, infra/docker-compose.e2e.yml). Never used outside it.

It answers only what course-service asks Campus365 for (GET /api/v1/auth/me, docs/Campus365_Integration.md §3), with
synthetic values only (§7): the one token it accepts is `e2e-token`, and its user is a fake UUID. Anything else is a
401 or a 404. Standard library only; it logs the method, path and status, never a header.
"""

from __future__ import annotations

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TOKEN = "e2e-token"
# CurrentUserModel in packages/campus365-openapi/openapi.beta.json, every required field, synthetic values only.
USER = {
    "uid": "00000000-0000-4000-8000-0000000000e2",
    "username": "e2e-student",
    "first_name": "E2E",
    "last_name": "Student",
    "email": "e2e@example.com",
    "phone": None,
    "role": "student",
    "is_verified": True,
    "is_active": True,
}
PORT = 8099


class Handler(BaseHTTPRequestHandler):
    def _send(self, status: int, body: object) -> None:
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self) -> None:
        if self.path == "/health":
            self._send(200, {"status": "ok"})
        elif self.path == "/api/v1/auth/me":
            if self.headers.get("Authorization") == f"Bearer {TOKEN}":
                self._send(200, USER)
            else:
                self._send(401, {"detail": "Not authenticated"})
        else:
            self._send(404, {"detail": "Not Found"})

    def log_message(self, format: str, *args: object) -> None:
        status = args[1] if len(args) > 1 else ""
        sys.stderr.write(f"{self.command} {self.path.split('?')[0]} {status}\n")


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()  # noqa: S104 (inside its container only)
