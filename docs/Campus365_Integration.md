# Campus365 Integration

**Read when:** anything calls the Campus365 API: sign-in, token validation, leaderboard, or (later) sync.

## 1. Facts from the spec
- **Base URL:** `https://api.campus365.app`, the main server (F128, D-101). Beta: `https://betapi.campus365.app`, only when a build says so.
- **Spec snapshot:** `packages/campus365-openapi/openapi.beta.json`, the main server's of 2027-01-02
  (`https://api.campus365.app/openapi.json`, OpenAPI 3.1, "Campus365 API" v1, 808 paths). It is public; no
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
| Study Room leaderboard | `GET /api/v1/study-libraries/leaderboard` | `timeframe` (string, default `weekly`), `page`, `per_page` | `any` (Q-04: the allowed timeframe values and the shape). Not shown in the app any more (F130) |
| Join a StudyRoom (F128, F131) | `POST /api/v1/study-libraries/{plan_id}/join` or `POST /api/v1/study-libraries/join/{token}` | none | `any`, not read: a 2xx is joined, 409 taken as a member already. For whoever signs in to the app, in the background, once per account on a phone (F132). The build's `C365_ROOM_ID` is the room's id (a UUID), the code of its invite link, or both with a comma (tried in that order, F136); empty: nothing is joined |
| Global learning leaderboard (not used in D) | `GET /api/v1/leaderboard/{timeframe}` | `weekly` · `monthly` · `mastery`; `page`, `per_page` ≤ 100 | `LeaderboardResponse` (`period`, `entries[]`, `total_participants`, `pagination`, `current_user_entry`). Points come from chapters/courses/learning profiles, not from Study Room. |
| Health | `GET /health` | none | used by the app to tell "Campus365 down" apart from "no internet" |

### Account (P1, D-090, called by the app only)
| Purpose | Method + path | Request | Notes |
|---|---|---|---|
| Create an account (F116) | `POST /api/v1/auth/signup` | `UserCreateModel`: `first_name` ≤ 20, `last_name` ≤ 20, `username` ≤ 40, `email` ≤ 40, `password` 6–100 (also optional `phone`, `dob`, `timezone`, `accepted_policies`, which the app doesn't send) | 201 `any`, not read. 400/401/403/409 → "refused": the body isn't documented, so the app can't say whether it was the email or the username (Q-50); 422 → "check what you typed". No reply, 408 or 5xx → "the account may have been made". Never retried |
| The confirmation email again (F116) | `POST /api/v1/auth/resend-verification` | `{"email"}` | 400, 404 and 409 are shown like a sent one; 422 = not a valid address |
| Password reset email (F116) | `POST /api/v1/auth/password-reset-request` | `{"email"}` | the same. The link's page is Campus365's: `password-reset-confirm/{token}` is not called by the app |
| Change the password (F117) | `PUT /api/v1/auth/change-password` | Bearer; `UserChangePasswordModel`: `current_password` ≤ 100, `new_password` 6–100, `confirm_new_password` | 401/403 may mean the current password or the token (undocumented): the app asks `GET /auth/me` with the same token; still good → the password was wrong, else one refresh and one more try. 400/409/422 → refused. No reply, 408 or 5xx → "the password may have changed" |
| Google's page (F064) | `GET /api/v1/auth/social/login/google?redirect_uri=` | no token | `authorization_url`; taken only if it is `https://accounts.google.com`, returns to our address and has a `state` |
| Finish with Google (F064) | `GET /api/v1/auth/social/callback/google?code=&state=` | no token; never retried | the token, read as from login (Q-05) |
| First password (F064) | `POST /api/v1/auth/social/set-password` | Bearer; `{new_password, confirm_password}` 6–100 | when `/auth/me` says `has_password: false` |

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

## 2a. The backend client (`apps/backend/app/clients/campus365/`, F016)
- `Campus365Client` (httpx, async): `login`, `refresh`, `me`, `logout`, `study_room_leaderboard`, `health`. Base URL
  `C365_API_BASE` (https required when `APP_ENV` is staging/production), timeout `C365_TIMEOUT_SECONDS`, redirects
  not followed (they would carry the `Authorization` header).
- Errors: `Campus365Unavailable` (timeout, network error, 408, 429, 5xx), `Campus365Unauthorized` (401/403, or a token
  that can't be sent as a header), `Campus365InvalidCredentials` (login 400/401/403/422, or email/password outside
  `UserLoginModel` limits: never sent, never retried), `Campus365RequestError` (other 4xx, e.g. a 404 from a wrong
  base URL, or an unknown leaderboard timeframe), `Campus365ShapeError` (2xx without what we need). Messages carry the
  endpoint name and status only, never a token or a body, and no error chains (`__cause__`/`__context__`) to the httpx
  exception, whose request holds the `Authorization` header.
- Parsing of `any` responses (defaults until §6 is filled in): token = `access_token`, then `token`, then
  `data.access_token` (Q-01a; also for refresh). Leaderboard (Q-04): only the documented global
  `LeaderboardResponse` layout, an object with `entries`, each with `rank` (int), `display_name` or `username`, and
  `total_points` (int); `current_user_entry` and `total_participants` optional. No other name or layout is guessed:
  a lifetime score shown as a weekly one would mislead students, so anything else is "Not available". `me` keeps
  `uid` (canonical UUID) and `username` only.
- `login` and `refresh` have no caller in course-service yet (the app signs in with its own dio client); they exist
  because F016 names them and for a P1 smoke script.
- `logout` treats 401/403 as success (the session is already over).
- course-service never refreshes a token itself: the token belongs to the app, and a server-side refresh would mint a
  token the app never receives (and might end the app's session). Refresh-once-then-sign-out is the app's job (§5).
- Logging: one `c365_call` event per request (endpoint name, status or outcome, duration). No URL query, token or body.

## 2b. The app's client (`apps/mobile/lib/core/api/campus365_api.dart`)
- dio, base URL from `C365_API_BASE`, redirects not followed. `login`, `refresh`, `me`, `logout` (F030), the account
  calls of §2 (F116) and
  `studyRoomLeaderboard` (F043, D-041), parsed with the same rules as §2a. A refused token mid-session: one refresh
  (`SessionController.renew`), one retry, then "Please sign in again".

## 3. How course-service validates a token
1. Read `Authorization: Bearer <t>`. Missing → 401 `auth_required`.
2. Look up `sha256(t)` in the in-process TTL cache (`C365_ME_CACHE_SECONDS`, default 60). Hit → use the cached `uid`.
3. Miss → `GET {C365_API_BASE}/api/v1/auth/me` with the same header (timeout `C365_TIMEOUT_SECONDS`).
   - 200 → cache `{uid, username}`; upsert `learner(uid, username)`; continue.
   - 401/403 → 401 `token_invalid` (don't cache failures).
   - Timeout/5xx → 503 `identity_unavailable`, with a `Retry-After` header. Never fall back to "trust the token".
4. Never log the token or the `/auth/me` body. Log `uid_hash` only.

Implemented in F017 (`app/modules/auth/`, `current_learner`, `GET /api/v1/me`):
- 401 `auth_required` (with `WWW-Authenticate: Bearer`) for a missing header, another scheme or an empty token; the
  scheme is case-insensitive. 401 `token_invalid` (`WWW-Authenticate: Bearer error="invalid_token"`) for 401/403 from
  Campus365 and for a token that can't be sent as a header.
- 503 `identity_unavailable` (`Retry-After: 5`) for a timeout, network error, 408/429/5xx, any other unexpected status
  and an unknown `/auth/me` shape (logged as `c365_shape_error{endpoint}`): course-service can't confirm the token,
  so it never trusts it. If the learner upsert fails (any DB or connection error, including asyncpg's bare
  `OSError`s), 503 `db_unavailable`, not cached.
- The learner is upserted on each cache miss (`username` kept current, `last_seen_at` moved), then cached. The cache
  is in-process, keyed by `sha256(token)`, bounded (10,000 entries), TTL `C365_ME_CACHE_SECONDS` (0 disables it).
  With several uvicorn workers (`WEB_CONCURRENCY=4`) each has its own; the admin panel's routes never answer from it
  (they ask Campus365 on every request, then store the result like any check), so a sign-out ends admin access at
  once in every worker (D-065).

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
| `GET /auth/social/login/google` | `{"authorization_url": str}`; Google's `redirect_uri` in it is Campus365's own callback (Q-05) | the human, 2027-01-01 |
| `GET /auth/social/callback/google` | _unknown (Q-05)_ | |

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
