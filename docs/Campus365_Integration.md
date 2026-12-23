# Campus365 Integration

**Read when:** anything calls the Campus365 API: sign-in, token validation, leaderboard, or (later) sync.

## 1. Facts from the spec
- **Base URL (demo):** `https://betapi.campus365.app` (beta). Production URL: Q-01.
- **Spec snapshot:** `packages/campus365-openapi/openapi.beta.json`, fetched 2026-12-23 from
  `https://betapi.campus365.app/openapi.json` (OpenAPI 3.1, "Campus365 API" v1, 804 paths). It is public; no
  sign-in is needed to read it. Refresh it with `bash scripts/refresh_campus365_spec.sh` and review the diff.
- **Auth scheme:** HTTP Bearer (`AccessTokenBearer`). Send `Authorization: Bearer <access token>`.
- **Many responses are typed `any`** in the spec (login, refresh, study-room endpoints). Their shape is **not
  documented**. Rule I2 applies: parse defensively, and record the confirmed shape in §6.

## 2. Endpoints we use

### Phase D (read-only)
| Purpose | Method + path | Request | Response (from spec) |
|---|---|---|---|
| Sign in | `POST /api/v1/auth/login` | `{"email": str ≤40, "password": str 6–100}` | `any`: the token field name is **unknown** (Q-01a) |
| Refresh | `POST /api/v1/auth/refresh` | Bearer (a still-valid token) | `any`. "Sliding session: exchange a still-valid access token for a fresh one." An expired token cannot be refreshed. |
| Current user | `GET /api/v1/auth/me` | Bearer | `CurrentUserModel`: `uid*`, `username*`, `first_name*`, `last_name*`, `email*`, `role*`, `is_verified*`, `phone`, `address`, `dob`, `is_active`, `has_password`, `timezone`, `profile_picture` |
| Sign out | `POST /api/v1/auth/logout` | Bearer | `any` |
| Study Room leaderboard | `GET /api/v1/study-libraries/leaderboard` | `timeframe` (string, default `weekly`), `page`, `per_page` | `any` (Q-04: the allowed timeframe values and the shape) |
| Global learning leaderboard (not used in D) | `GET /api/v1/leaderboard/{timeframe}` | `weekly` · `monthly` · `mastery`; `page`, `per_page` ≤ 100 | `LeaderboardResponse` (`period`, `entries[]`, `total_participants`, `pagination`, `current_user_entry`). Points come from chapters/courses/learning profiles, not from Study Room. |
| Health | `GET /health` | none | used by the app to tell "Campus365 down" apart from "no internet" |

### Phase P1 candidates (not allowed in D, Rule I3)
| Purpose | Path | Note |
|---|---|---|
| Study-room MCQ/mock submit | `POST /api/v1/study-sets/{mcq,mock}/{set_id}/submit` | only for sets generated inside a Campus365 study library; our imported sets aren't study sets. Not a fit for XP sync (Q-02). |
| Telemetry | `POST /api/v1/telemetry/log` (`{"events": [...], "token"?}`) | identity from the token, never from the payload |
| My engagement | `GET /api/v1/me/engagement/self` | possible source for minutes studied |
| CampusMate | `POST /api/v1/campusmate/message`, `/campusmate/conversations*` | "Explain this question" (FR-13, Q-09) |
| Doubts | `/api/v1/study-libraries/{plan_id}/doubts*` | needs a library `plan_id` per course (Q-08) |
| Study-room subscription | `POST /api/v1/study-libraries/{plan_id}/subscribe` | paid access (Q-03) |
| Wallet | `GET /api/v1/wallet/balance` | show the Campus Credits balance (Q-03) |
| Social sign-in | `/api/v1/auth/social/login/{provider}` | web redirect flow; mobile support unknown (Q-05) |

## 3. How course-service validates a token
1. Read `Authorization: Bearer <t>`. Missing → 401 `auth_required`.
2. Look up `sha256(t)` in the in-process TTL cache (`C365_ME_CACHE_SECONDS`, default 60). Hit → use the cached `uid`.
3. Miss → `GET {C365_API_BASE}/api/v1/auth/me` with the same header (timeout `C365_TIMEOUT_SECONDS`).
   - 200 → cache `{uid, username}`; upsert `learner(uid, username)`; continue.
   - 401/403 → 401 `token_invalid` (don't cache failures).
   - Timeout/5xx → 503 `identity_unavailable`, with a `Retry-After` header. Never fall back to "trust the token".
4. Never log the token or the `/auth/me` body. Log `uid_hash` only.

## 4. Guest demo mode (phase D only)
- The app runs without any Campus365 call. Content comes from the demo bundles shipped in
  `apps/mobile/assets/demo/` (a copy of `content/bundles/` for the demo sets, made by `verify.sh sync`).
- Attempts stay on the phone and are never sent. Leaderboard and sync screens show "Sign in to see this".
- A visible "Demo" badge. Guest mode is removed or hidden behind `DEMO_MODE=false` in production builds.

## 5. Errors the app must handle
| Case | Behaviour |
|---|---|
| Wrong email/password (login 4xx) | "Email or password is incorrect." No retry loop. |
| 401 on any call | refresh once → retry once → sign out with "Please sign in again." |
| Campus365 down (`/health` fails) | sign-in disabled with a message; downloaded sets still work |
| No internet | offline banner; exams continue; attempts queue |
| Unknown response shape | show a generic error and record a non-PII `c365_shape_error{endpoint}` event |

## 6. Confirmed response shapes
Fill in **only** after a human confirms with a real response from the beta API (paste a redacted example: no
tokens, no personal data). Until then the client treats these as unknown.

| Endpoint | Confirmed shape | Confirmed by / date |
|---|---|---|
| `POST /auth/login` | _unknown (Q-01a)_ | |
| `POST /auth/refresh` | _unknown_ | |
| `GET /study-libraries/leaderboard` | _unknown (Q-04)_ | |

## 7. Testing
- All tests mock Campus365 with `respx` (backend) or a fake `Campus365Client` (mobile). **No test calls the real API.**
- Recorded examples for mocks live in `content/fixtures/campus365/*.json`. They must be synthetic or redacted (no real
  emails, names, tokens).
- An optional manual smoke test (`scripts/c365_smoke.py`, P1) may call the beta API using credentials that a human types
  at runtime. It must never read credentials from a file in the repo or print them.

## 8. Known Campus365 issues seen on the web app (Dec 2026)
- The web Study Room weekly leaderboard appeared to show all-time totals (same XP for weekly, monthly and all time). If
  the API shows the same, report it (Q-04); don't "fix" it client-side.
- Study set titles showed `??` (encoding). If names from Campus365 contain `?` replacement characters, display them as
  they are and report it.
