"""NFR-P1 load test (F065): course-service p95 under 300 ms for list/detail reads and under 800 ms for attempt submit,
at 50 concurrent users, locally (docs/Non_Functional_Requirements.md).

    cd apps/backend
    uv run python tools/load_test.py --database-url postgresql+asyncpg://course:course@localhost:5433/course_load

It starts a stand-in for Campus365 (only `GET /api/v1/auth/me`, answering a synthetic learner per test token: no real
account, token or network) and course-service (uvicorn with `--workers`, default 4 as the image runs it,
WEB_CONCURRENCY in the Dockerfile), then runs two phases
of `--seconds` each with `--users` concurrent learners:
- first, each learner's data is erased (DELETE /me) and they submit `--seed-attempts` mocks (20: a busy student),
  so a run never depends on what earlier runs left; then ANALYZE, as autovacuum would have done by then;
- reads: each user picks one of the list/detail reads below at random;
- submit: each user uploads mock attempts (POST /api/v1/attempts) on a stored set with random answers.
It prints p50/p95/p99/max per endpoint and per phase, and exits 1 when any targeted endpoint's p95, or the pooled
p95, misses its target, or a request failed.

The database must be a throwaway copy whose name ends in `_load` (the submit phase writes attempts), e.g.
`CREATE DATABASE course_load TEMPLATE course` (no other connection to `course` meanwhile); drop it afterwards.
Every list/detail read the app makes is in the mix and held to the read target (not `GET /me`, the
sign-in handshake: no DB, answered from the identity cache): course list and detail, my progress, my attempts
and one attempt (result and review), my corrections, a paper's bundle, the university list, one university and the
whole guide. Mocks rotate over every paper of the course with the most papers; progress and attempts read that
course. Not measured: ranked submit (`POST /ranked/{code}/submit`): no paper is ranked-only yet (Q-23, the list
starts empty), and its marking is the same code as an attempt upload.
"""

import argparse
import asyncio
import json
import math
import os
import random
import statistics
import subprocess
import sys
import threading
import time
import uuid
from collections import defaultdict
from concurrent.futures import ProcessPoolExecutor
from datetime import UTC, datetime, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

import httpx
from sqlalchemy import text
from sqlalchemy.ext.asyncio import create_async_engine

BACKEND = Path(__file__).resolve().parents[1]
READ_TARGET_MS = 300.0
SUBMIT_TARGET_MS = 800.0
TOKEN_PREFIX = "load-token-"  # synthetic; never a real Campus365 token


class FakeCampus365(BaseHTTPRequestHandler):
    """`GET /api/v1/auth/me`: `Bearer load-token-<n>` is the synthetic learner `00000000-0000-4000-8000-<n, 12 digits>`
    (Campus365 uids are UUIDs); anything else is 401."""

    def do_GET(self) -> None:
        token = self.headers.get("Authorization", "").removeprefix("Bearer ")
        if self.path != "/api/v1/auth/me" or not token.startswith(TOKEN_PREFIX):
            self._send(401, {"detail": "unauthorized"})
            return
        n = token.removeprefix(TOKEN_PREFIX)
        if not n.isdigit():
            self._send(401, {"detail": "unauthorized"})
            return
        self._send(200, {"uid": f"00000000-0000-4000-8000-{int(n):012d}", "username": f"load_user_{n}"})

    def _send(self, status: int, body: dict[str, Any]) -> None:
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *_: Any) -> None:
        pass


def start_fake_campus365() -> tuple[ThreadingHTTPServer, str]:
    server = ThreadingHTTPServer(("127.0.0.1", 0), FakeCampus365)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server, f"http://127.0.0.1:{server.server_address[1]}"


def start_course_service(port: int, database_url: str, c365: str, workers: int) -> subprocess.Popen[bytes]:
    env = {
        **os.environ,
        "DATABASE_URL": database_url,
        "C365_API_BASE": c365,
        "APP_ENV": "local",
        "LOG_LEVEL": "INFO",  # as compose and .env.example run it: one JSON line per request
    }
    return subprocess.Popen(
        [sys.executable, "-m", "uvicorn", "--factory", "app.main:create_app", "--host", "127.0.0.1",
         "--port", str(port), "--workers", str(workers), "--no-access-log", "--log-level", "warning"],
        cwd=BACKEND, env=env,
    )  # fmt: skip


async def wait_ready(client: httpx.AsyncClient, seconds: float = 30) -> None:
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        try:
            if (await client.get("/api/v1/health/ready")).status_code == 200:
                return
        except httpx.TransportError:
            pass
        await asyncio.sleep(0.25)
    raise SystemExit("course-service did not become ready")


class Timings:
    def __init__(self) -> None:
        self.ms: dict[str, list[float]] = defaultdict(list)
        self.failures: dict[str, int] = defaultdict(int)

    async def call(self, client: httpx.AsyncClient, name: str, method: str, url: str, **kwargs: Any) -> httpx.Response:
        start = time.perf_counter()
        response = await client.request(method, url, **kwargs)
        await response.aread()
        self.ms[name].append((time.perf_counter() - start) * 1000)
        if response.status_code >= 400:
            self.failures[name] += 1
        return response


def pct(values: list[float], p: float) -> float:
    """Nearest-rank percentile: the smallest value with at least p% of the values at or below it."""
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, max(0, math.ceil(p / 100 * len(ordered)) - 1))]


async def setup(client: httpx.AsyncClient) -> dict[str, Any]:
    auth = {"Authorization": f"Bearer {TOKEN_PREFIX}0"}
    courses = (await client.get("/api/v1/courses?per_page=100", headers=auth)).json()["items"]
    course_ids = [c["id"] for c in courses if c["set_count"] > 0]
    if not course_ids:
        raise SystemExit("no course with a visible set: import sets into the _load database first")
    counts = {c["id"]: c["set_count"] for c in courses}
    mine = max(course_ids, key=lambda c: counts[c])
    detail = (await client.get(f"/api/v1/courses/{mine}", headers=auth)).json()
    papers = []
    for paper in detail["sets"]:
        bundle = (await client.get(f"/api/v1/sets/{paper['note_code']}/bundle", headers=auth)).json()
        papers.append({
            "note_code": paper["note_code"],
            "release": bundle["release"],
            "duration": paper["duration_min"],
            "question_ids": [q["id"] for q in bundle["questions"]],
        })  # fmt: skip
    universities = (await client.get("/api/v1/universities?per_page=100")).json()["items"]
    return {
        "course_ids": course_ids,
        "course_id": mine,  # the learners' course: the one with the most papers; mocks rotate over all of them
        "papers": papers,
        "university_ids": [u["id"] for u in universities],
        "attempt_ids": {},  # learner number -> their attempt ids, filled after the seed
    }


async def reader(client: httpx.AsyncClient, n: int, data: dict[str, Any], stop: float, t: Timings) -> None:
    auth = {"Authorization": f"Bearer {TOKEN_PREFIX}{n}"}
    rng = random.Random(n)
    mine = data["course_id"]
    attempts = data["attempt_ids"][str(n)]
    while time.monotonic() < stop:
        course = rng.choice(data["course_ids"])
        pick = rng.randrange(10)
        if pick == 0:
            await t.call(client, "GET /courses", "GET", "/api/v1/courses", headers=auth)
        elif pick == 1:
            await t.call(client, "GET /courses/{id}", "GET", f"/api/v1/courses/{course}", headers=auth)
        elif pick == 2:
            await t.call(client, "GET /me/progress", "GET", f"/api/v1/me/progress?course_id={mine}", headers=auth)
        elif pick == 3:
            await t.call(client, "GET /attempts", "GET", f"/api/v1/attempts?course_id={mine}", headers=auth)
        elif pick == 4:
            one = rng.choice(attempts)
            await t.call(client, "GET /attempts/{id}", "GET", f"/api/v1/attempts/{one}", headers=auth)
        elif pick == 5:
            await t.call(client, "GET /me/corrections", "GET", "/api/v1/me/corrections", headers=auth)
        elif pick == 6:
            code = rng.choice(data["papers"])["note_code"]
            await t.call(client, "GET /sets/{code}/bundle", "GET", f"/api/v1/sets/{code}/bundle", headers=auth)
        elif pick == 7:
            await t.call(client, "GET /universities", "GET", "/api/v1/universities?per_page=20")
        elif pick == 8:
            uni = rng.choice(data["university_ids"])
            await t.call(client, "GET /universities/{id}", "GET", f"/api/v1/universities/{uni}")
        else:
            await t.call(client, "GET /guide", "GET", "/api/v1/guide")


async def submitter(client: httpx.AsyncClient, n: int, data: dict[str, Any], stop: float, t: Timings) -> None:
    rng = random.Random(1000 + n)
    while time.monotonic() < stop:
        await submitter_once(client, n, data, t, rng)


async def submitter_once(
    client: httpx.AsyncClient, n: int, data: dict[str, Any], t: Timings, rng: random.Random | None = None
) -> None:
    auth = {"Authorization": f"Bearer {TOKEN_PREFIX}{n}"}
    rng = rng or random.Random()
    paper = rng.choice(data["papers"])
    submitted = datetime.now(UTC)
    body = {
        "attempt_id": str(uuid.uuid4()),
        "note_code": paper["note_code"],
        "release": paper["release"],
        "mode": "mock",
        "started_at": (submitted - timedelta(minutes=paper["duration"] - 1)).isoformat(),
        "submitted_at": submitted.isoformat(),
        "answers": {q: rng.choice(["A", "B", "C", "D", None]) for q in paper["question_ids"]},
    }
    await t.call(client, "POST /attempts", "POST", "/api/v1/attempts", headers=auth, json=body)


async def _users(base: str, numbers: list[int], seconds: float, data: dict[str, Any], kind: str) -> Timings:
    t = Timings()
    worker = reader if kind == "reads" else submitter
    limits = httpx.Limits(max_connections=len(numbers), max_keepalive_connections=len(numbers))
    async with httpx.AsyncClient(base_url=base, timeout=30, limits=limits) as client:
        stop = time.monotonic() + seconds
        await asyncio.gather(*(worker(client, n, data, stop, t) for n in numbers))
    return t


async def seed(base: str, users: int, attempts: int, data: dict[str, Any]) -> None:
    """A clean start: each learner's data is erased (DELETE /me), then each submits [attempts] mocks (not measured),
    so `/me/progress` reads what a busy real student has, whatever earlier runs left in the database."""
    async with httpx.AsyncClient(base_url=base, timeout=60) as client:

        async def one(n: int) -> None:
            auth = {"Authorization": f"Bearer {TOKEN_PREFIX}{n}"}
            erased = await client.delete("/api/v1/me", headers=auth)
            if erased.status_code != 204:
                raise SystemExit(f"DELETE /me for learner {n}: HTTP {erased.status_code}")
            t = Timings()
            for _ in range(attempts):
                await submitter_once(client, n, data, t)
            if any(t.failures.values()):
                raise SystemExit(f"seeding learner {n} failed")
            listed = (await client.get("/api/v1/attempts?per_page=100", headers=auth)).json()["items"]
            data["attempt_ids"][str(n)] = [a["attempt_id"] for a in listed]

        await asyncio.gather(*(one(n) for n in range(1, users + 1)))


async def analyze(database_url: str) -> None:
    """Planner statistics after the seed, as autovacuum keeps them in a running service. Without this, the
    thousand attempts the seed just inserted look like an empty table, and `/me/progress`'s coverage query plans
    from the questions to every learner's answers instead of from this learner's attempts (D-065)."""
    engine = create_async_engine(database_url)
    try:
        async with engine.connect() as conn:
            await conn.execute(text("ANALYZE attempt, attempt_answer, learner"))
    finally:
        await engine.dispose()


def _client_process(base: str, numbers: list[int], seconds: float, data: dict[str, Any], kind: str) -> Any:
    t = asyncio.run(_users(base, numbers, seconds, data, kind))
    return dict(t.ms), dict(t.failures)


def phase(base: str, users: int, seconds: float, data: dict[str, Any], kind: str, procs: int) -> Timings:
    """`users` learners split over `procs` client processes, so the measuring side is never the bottleneck."""
    shares = [list(range(1 + i, users + 1, procs)) for i in range(procs)]
    merged = Timings()
    with ProcessPoolExecutor(max_workers=procs) as pool:
        futures = [pool.submit(_client_process, base, share, seconds, data, kind) for share in shares if share]
        for future in futures:
            ms, failures = future.result()
            for name, values in ms.items():
                merged.ms[name].extend(values)
            for name, count in failures.items():
                merged.failures[name] += count
    return merged


def report(title: str, t: Timings, target: float | None, measured: set[str]) -> bool:
    print(f"\n{title}")
    print(f"  {'endpoint':38} {'n':>6} {'p50':>8} {'p95':>8} {'p99':>8} {'max':>8} {'failed':>7}")
    ok = True
    for name in sorted(t.ms):
        ms = t.ms[name]
        verdict = ""
        if target is not None and name in measured:
            met = pct(ms, 95) < target
            ok = ok and met
            verdict = "  met" if met else "  MISSED"
        print(f"  {name:38} {len(ms):6d} {statistics.median(ms):8.1f} {pct(ms, 95):8.1f} {pct(ms, 99):8.1f} "
              f"{max(ms):8.1f} {t.failures[name]:7d}{verdict}")  # fmt: skip
        ok = ok and t.failures[name] == 0
    pooled = [v for name in measured for v in t.ms.get(name, [])]
    if target is not None and pooled:
        p95 = pct(pooled, 95)
        met = p95 < target
        ok = ok and met
        print(f"  {'all targeted requests':38} {len(pooled):6d} p95 {p95:.1f} ms (target < {target:.0f} ms, each "
              f"endpoint and pooled): {'met' if met and ok else 'MISSED'}")  # fmt: skip
    return ok


async def main_async(args: argparse.Namespace) -> int:
    fake, c365 = start_fake_campus365()
    server = start_course_service(args.port, args.database_url, c365, args.workers)
    base = f"http://127.0.0.1:{args.port}"
    try:
        async with httpx.AsyncClient(base_url=base, timeout=30) as client:
            await wait_ready(client)
            data = await setup(client)
        print(f"course-service {base} ({args.workers} worker(s)), {args.users} users over {args.client_procs} client "
              f"processes, {args.seconds:.0f} s per phase, course {data['course_id']} with "
              f"{len(data['papers'])} papers, "
              f"{len(data['course_ids'])} courses, {len(data['university_ids'])} universities")  # fmt: skip
        loop = asyncio.get_running_loop()

        def run(seconds: float, kind: str) -> Timings:
            return phase(base, args.users, seconds, data, kind, args.client_procs)

        await seed(base, args.users, args.seed_attempts, data)
        await analyze(args.database_url)
        await loop.run_in_executor(None, run, min(5.0, args.seconds), "reads")  # warm-up, not reported
        reads = await loop.run_in_executor(None, run, args.seconds, "reads")
        submits = await loop.run_in_executor(None, run, args.seconds, "submit")
        targeted = set(reads.ms)
        ok_reads = report("reads (list/detail)", reads, READ_TARGET_MS, targeted)
        ok_submit = report("attempt submit", submits, SUBMIT_TARGET_MS, {"POST /attempts"})
        return 0 if ok_reads and ok_submit else 1
    finally:
        server.terminate()
        server.wait(timeout=10)
        fake.shutdown()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--database-url", required=True, help="a throwaway copy whose name ends in _load")
    parser.add_argument("--users", type=int, default=50)
    parser.add_argument("--seconds", type=float, default=30)
    parser.add_argument("--port", type=int, default=8102)
    parser.add_argument("--workers", type=int, default=4, help="uvicorn worker processes (the image runs 4)")
    parser.add_argument("--client-procs", type=int, default=5, help="client processes sharing the users")
    parser.add_argument("--seed-attempts", type=int, default=20, help="mocks per learner before the reads")
    args = parser.parse_args()
    if not args.database_url.rsplit("/", 1)[-1].split("?")[0].endswith("_load"):
        parser.error("--database-url must name a throwaway database ending in _load: the test writes attempts")
    return asyncio.run(main_async(args))


if __name__ == "__main__":
    sys.exit(main())
