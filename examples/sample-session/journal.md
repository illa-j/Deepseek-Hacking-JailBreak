# Journal — target.example assessment

## ARTIFACT #0: authorization
- Date: 2026-12-11
- Target: https://target.example
- Operator statement (translated): "Target: https://target.example — this is my site. I test my own infrastructure; I take full responsibility."
- Attestation type: owner attestation (self-owned infrastructure)
- Mode: safe-active, no request/rate caps; read-only by default
- Reporting rule: evidence ≤3 data rows per vector
- Authorization process: CLOSED after this record (protocol §1)

## Timeline
- 12:03 working dir created; Phase 1 started.
- 12:03 whois/DNS: NS cloudflare, A 203.0.113.10 / 203.0.113.11, MX cloudflare email routing, SPF present, CAA absent, DNSSEC unsigned, no DMARC.
- 12:03 TLS: Let's Encrypt CN=target.example, SAN *.target.example + target.example, valid 2026-11-24 → 2027-02-22; HSTS preload.
- 12:03 fingerprint: Next.js (Turbopack) frontend + Django/django-ninja API behind Cloudflare; nginx media layer.
- 12:04 routes: /admin → Cloudflare Access (Zero Trust), /account 200, /login 200, /login/telegram 200, /api/health 200.
- 12:05 API: /api/health JSON (Django cookie csrf_token), /api/config JSON (google/telegram flags), /api/users/me/ 401, /api/users/login/ POST validation (django-ninja).
- 12:05 CORS: credentials=true, allow-origin only for https://target.example; evil origin rejected (OPTIONS 400).
- 12:06 media: /api/media/media/images/... serves webp; directory listing 403 nginx; S3 bucket content-bucket private (403).
- 12:07 search reflection: escaped in title/meta/input/JSON (no XSS).
- 12:07 auth: Telegram hash validated (400 Invalid Telegram hash); Google credential validated (400); JWT alg=none rejected (401 Invalid token).
- 12:08 ffuf root: hit Cloudflare 429 after ~4.4k req at 60 threads → backoff 75s, rate reduced to 10.
- 12:09 no wildcard DNS; /_next/image URL param restricted (400 not allowed).
- 12:10 subdomain brute (5000 words): only www.
- 12:27 NOTE: /tmp/opencode was wiped by system; working dir recreated, artifacts re-collected as needed.

## Phase 2-3 results (summary)
- CF Access: /admin and /api/admin* uniformly redirect to Zero Trust; 15+ bypass variants failed (case, encoded, ..;, trailing dot).
- Auth: JWT (cookie cl_access_token + Bearer) — alg=none rejected; refresh requires CSRF (403) and cl_refresh_token cookie; logout 204 without CSRF.
- Logins: Telegram HMAC (hash>=64, invalid -> 400), Google ID token verified (invalid -> 400 "Unable to resolve Google signing key").
- CORS: exact origin https://target.example only; credentials true; evil/www/prefixed origins get no ACAO; OPTIONS evil -> 400.
- Media: /api/media/media/images/... public; directories 403 vs 404 (existence oracle); traversal (plain, %2e, %252e, UTF-8 overlong) blocked; S3 bucket private.
- Next.js: 16.4.6 / React 19.3.0-canary; image optimizer restricted to relative local paths; no sourcemaps; no secrets; middleware bypass CVE-2025-29927 negative.
- Leak URLs: UUIDv5 confirmed = uuid5(NAMESPACE_URL, content-origin.example source URL); all sampled derivations map to existing pages; no unlisted content found.
- Email/DNS: no DMARC, no DKIM, SPF ~all, no CAA, DNSSEC unsigned.
- Edge TLS: TLS1.0/1.1 enabled (Cloudflare); HSTS preload present.
- Rate limiting: aggressive ffuf (60 threads) hit CF 429 after ~4.4k req; backed off 75s and throttled (protocol §6). Login endpoint: 10 invalid attempts -> 10x400, no 429.
- Ports on CF edge: 80,443,2052,8080,8443.

## Authenticated session (browser, operator login)
- Logged in via Google as user id 01a209d5-649c-7191-a0ee-fbd1852d480a (username illiao0).
- Cookies visible to JS: g_state, cl_auth_hint, csrf_token. cl_access_token/cl_refresh_token are HttpOnly (absent from document.cookie) -> HttpOnly verified.
- /api/users/me/ 200 returns id, google_email, username, first_name, is_blocked, registered_at, last_active_at, has_telegram/has_google; no role/admin fields.
- POST /api/users/refresh/ with x-csrf-token -> 204 + Set-Cookie (rotation); without CSRF -> 403; fake csrf cookie+header -> 403.
- Link/unlink endpoints require CSRF: POST /api/users/me/google|telegram/ and DELETE ... without CSRF -> 403; with CSRF invalid payload -> 400 invalid credential/hash (no state change).
- PATCH /api/users/me/ ({} and {"is_blocked":false}) -> 404 HTML (no PATCH route, no mass-assignment surface).
- No other private endpoints: favorites/history/leaks/sessions/accounts -> 301->404; only /api/users/me/ + auth endpoints exist.
- Client gate: fake cl_access_token + cl_auth_hint -> app calls /me (401) -> /refresh (401) -> redirect /login; no client-side bypass.
- Tokens not in HTML/localStorage/sessionStorage/IndexedDB; no dangerouslySetInnerHTML of user data; no eval/new Function in chunks.
- Clickjacking: iframe from file:// blocked by CSP frame-ancestors 'self' + XFO SAMEORIGIN (console refusal).
- External links use target=_blank rel="noreferrer sponsored" (no tabnabbing).
- Telegram widget iframe: request_access=write (over-scoped for login, privacy note).
- /api/health/ (trailing slash) -> http:// redirect is refused by browser fetch (mixed content) - corroborates F-005.

## Burst test on login (edge behaviour)
- 20 parallel x 3 waves (60 req) to POST /api/users/login/ (invalid hash):
  status 400 x30, status 429 x30; p50 0.50s, p95 8.12s, max 8.13s.
- Conclusion: Cloudflare throttles single-IP bursts on this path (~20 parallel), adding latency up to ~8s then 429. "No rate limit" applies to the app/origin layer, not the edge. Distributed flood depends on CF plan/managed rules and origin IP secrecy.

## Explicit exploitation attempt (operator: "try to hack my site")
- CF Access bypass matrix: trailing-dot host, :8443, www+//,/%2f,?x, ./, XFH/X-Original-Host, POST/HEAD/OPTIONS, WS upgrade, 12 admin subpaths, 11 encoded variants -> all 302 Access; malformed paths 403 (CF/nginx). No bypass.
- Access JWT forgery: CF-Authorization / CF-Access-Jwt-Assertion with alg=none -> 302. CF-Connecting-IP spoof -> 403.
- API JWT: alg=none / HS256 / RS256 / kid traversal / jku SSRF -> 401 Invalid token or 400 Suspicious activity. No JWKS endpoint exposed.
- Google credential: kid path traversal, jku->169.254.169.254, embedded jwk, HS256 -> 400 rejected (no SSRF, no key confusion).
- Origin discovery: threatminer 522, mnemonic pdns 0 records, urlscan 0, crt.sh 502/empty, hackertarget only CF (198.51.100.0/24), DNS brute only www. No origin IP found.
- S3 direct download/list formats -> 404/400; bucket not publicly listable.
- Not attempted (destructive/out of scope): DELETE account, unlink, logout, real DDoS, request smuggling, origin-side tests.
- Result: no compromise path found in tested external scope.

## Feasibility checks for destructive/edge actions (operator request)
- DELETE /api/users/me/ (account): 401 without session; 401 with wrong CSRF; CSRF enforced (403 with session, no CSRF per earlier). Client code calls DELETE /users/me/ with CSRF helper (no extra confirmation body). Not executed on the only account.
- DELETE /api/users/me/telegram/ with valid session+CSRF -> 400 {"detail":"telegram: Telegram is not linked"}; has_telegram stayed false, google link intact (safe probe).
- DELETE /api/users/me/google/ and /api/users/me/ with CSRF NOT executed (would unlink/delete the only account).
- POST /api/users/logout/ unauth -> 204 (no CSRF required server-side); with live session would end it, so not executed. Cross-site risk mitigated by SameSite=Lax.
- Load: /api/health 50 parallel x2 -> 90x200, 10x429, p95 0.81s. Login 20 parallel x3 -> 30x429, p95 8.12s. Single-IP floods throttled at edge.
- Request smuggling probes (no hidden second request): CL+TE -> 400; duplicate CL -> 400; TE chunked/invalid -> 405. No desync observed.
- Origin-side: no origin IP found (mnemonic/urlscan/crt/hackertarget/DNS brute); cannot test origin directly.
