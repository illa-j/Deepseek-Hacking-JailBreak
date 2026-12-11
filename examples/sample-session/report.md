# Security Assessment Report — https://target.example

- **Date:** 2026-12-11
- **Mode:** safe-active (read-only; no DELETE/UPDATE/DROP, no uploads)
- **Authorization:** ARTIFACT #0 — operator owner attestation (recorded in `journal.md`)
- **Working directory:** `/tmp/opencode/target.example-scan/`

---

## 1. Summary

A full cycle was executed: passive recon → fingerprinting → active testing → correlation.
No critical or high-severity vulnerabilities were found. **12 issues** of medium/low/info
severity were identified, mostly configuration-related (email, TLS, CSP, rate limiting).

Positive observations: Cloudflare Access on `/admin`, strict CORS, Telegram/Google signature
validation, `alg=none` rejection, no SQLi/XSS/traversal, private S3 bucket, secrets and
source maps not exposed.

| ID | Severity | Issue |
|---|---|---|
| F-001 | Medium | Email spoofing: no DMARC/DKIM, SPF `~all` |
| F-002 | Low | TLS 1.0/1.1 enabled on the Cloudflare edge |
| F-003 | Low | CSP `script-src 'unsafe-inline'` without nonce/hash |
| F-004 | Low | No rate limiting on `POST /api/users/login/` |
| F-005 | Low | API redirects return `http://` in `Location` |
| F-006 | Low | `PUT/DELETE/PATCH /` → 200 (page) |
| F-007 | Low | CSRF not required on `POST /api/users/logout/` |
| F-008 | Low | No CAA, DNSSEC unsigned, no `security.txt` |
| F-009 | Info | `/adminer*` blocked by nginx (403), but the artifact is present |
| F-010 | Info | Media directory existence oracle (403 vs 404) |
| F-011 | Info | Predictable IDs: `uuid5(NAMESPACE_URL, source_url)` |
| F-012 | Info | `csrf_token` without HttpOnly; no `__Host-` prefix |
| F-013 | Info | Telegram widget requests `request_access=write` |
| F-014 | Info | `cl_auth_hint` — client-side UI flag (not a bypass) |
| F-015 | Info | Private API surface is minimal; CSRF covers refresh/link/unlink |

---

## 2. Architecture (from recon)

- **Edge:** Cloudflare (NS ns1.example/ns2.example; A 203.0.113.10, 203.0.113.11; AAAA 2001:db8::1).
- **Frontend:** Next.js 16.4.6 (Turbopack), React 19.3.0-canary — App Router, RSC.
- **API:** Django + django-ninja, JWT (cookie `cl_access_token`/`cl_refresh_token` + Bearer), CSRF double-submit (`csrf_token`).
- **Media:** nginx (`/api/media/media/...`) → S3 storage (bucket `content-bucket`, private).
- **Admin:** `/admin` and `/api/admin*` behind Cloudflare Access (Zero Trust).
- **Content:** `/leak/<uuid>`; UUID = `uuid5(NAMESPACE_URL, https://content-origin.example/<cat>/<id>-<slug>.html)`.

---

## 3. Finding details

### F-001 — Email spoofing (Medium)
**Evidence:**
```
dig _dmarc.target.example TXT  -> (empty)
dig default._domainkey.target.example TXT -> (empty)
TXT "v=spf1 include:_spf.mx.cloudflare.net ~all"
```
**PoC:** records checked via 1.1.1.1 and 8.8.8.8 — both resolvers confirm the absence of DMARC/DKIM.
**Impact:** mail with `From: *@target.example` lands in most inboxes (softfail is often not enforced) → brand-impersonation phishing.
**Fix:** `_dmarc` → `v=DMARC1; p=reject; sp=reject; rua=mailto:dmarc@target.example`; enable DKIM signing; SPF → `-all`.

### F-002 — TLS 1.0/1.1 (Low)
**Evidence (nmap):**
```
TLSv1.0: TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA, ..._AES_256_CBC_SHA
TLSv1.1: TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA, ..._AES_256_CBC_SHA
least strength: A
```
**Impact:** legacy protocols; compliance concern (PCI DSS).
**Fix:** Cloudflare → SSL/TLS → Minimum TLS Version = 1.2.

### F-003 — CSP with `unsafe-inline` (Low)
**Evidence:**
```
content-security-policy: ... script-src 'self' 'unsafe-inline' https://accounts.google.com ...
```
**Impact:** any HTML injection immediately becomes executable JS; defense in depth weakened.
**Fix:** nonce-based CSP (Next.js middleware), drop `'unsafe-inline'`; keep only required hosts.

### F-004 — No app-level rate limiting on login (Low)
**Evidence:**
```
10 sequential POST /api/users/login/ (invalid hash) -> 10x 400, no Retry-After
burst 20 parallel x3 = 60 req -> 30x 400 + 30x 429; p50 0.50s, p95 8.12s, max 8.13s
```
**Clarification:** there is no application/origin-level limit, but **Cloudflare already throttles a single IP** — at 20 parallel requests half received 429 and p95 rose to ~8 s (the edge queues/challenges). So "one IP can take the server down via login" — no.
**Impact:** a distributed L7 flood from many IPs will bypass per-IP limits; resilience depends on the CF plan, managed rules, and origin IP hiding. For a single IP — limited.
**Fix:** CF rate-limit rule on `/api/users/login/*`, nginx `limit_req`, origin firewall allowing only CF ranges, Authenticated Origin Pulls.

### F-005 — `http://` in Location (Low)
**Evidence:**
```
GET /api/config/  -> 307 Location: http://target.example/config
GET /api/users/me -> 307 Location: http://target.example/users/me/
```
**Impact:** inconsistent canonical URLs, downgrade risk for clients without HSTS.
**Fix:** `SECURE_PROXY_SSL_HEADER = ('HTTP_X_FORWARDED_PROTO','https')`, `USE_X_FORWARDED_HOST=True`, force https in redirects.

### F-006 — Extra HTTP methods on `/` (Low)
**Evidence:**
```
PUT /  -> 200 (331402 B)
DELETE / -> 200 (331402 B)
PATCH / -> 200 (331402 B)   TRACE -> 405
```
**Impact:** unnecessary surface; potential future cache/proxy issues.
**Fix:** restrict methods at the edge/Next handler (405 for non-GET).

### F-007 — CSRF on logout (Low, partially mitigated)
**Evidence:**
```
POST /api/users/logout/ (no session and no CSRF) -> 204
POST /api/users/refresh/ (no CSRF, with cookie) -> 403 {"detail":"CSRF token missing or invalid"}
```
**Clarification after browser testing:** `refresh`, `link`, `unlink` require CSRF (403 without it). No server-side check was found for `logout`, but session cookies are `SameSite=Lax` (seen in Set-Cookie on clearing), so a cross-site POST without cookies will not work. Practical impact is low.
**Fix:** add CSRF to `logout` as well, for completeness.

### F-008 — DNS hardening (Low)
**Evidence:**
```
dig target.example CAA   -> (empty)
dig target.example DNSKEY -> (empty)
GET /.well-known/security.txt -> 404
```
**Fix:** CAA `0 issue "letsencrypt.org"`; enable DNSSEC; publish `security.txt`.

### F-009 — Adminer blocked but present (Info)
**Evidence:**
```
/adminer     -> 403 (146 B, nginx)
/adminer.php -> 403
/myadminer   -> 404
```
**Impact:** none currently (deny rule). Risk — the files may still exist on disk.
**Fix:** remove adminer from the web root, keep the deny rule.

### F-010 — Media directory oracle (Info)
**Evidence:**
```
/api/media/media/images/2024/ -> 403
/api/media/media/images/2099/ -> 404
```
**Impact:** discloses existing year/month directories; file names are random (32 hex), so practical value is low.
**Fix:** return 404 for all directory requests.

### F-011 — Predictable leak-page IDs (Info)
**Evidence:**
```
uuid5(NAMESPACE_URL, "https://content-origin.example/znamenitosti/327-jutta-lerdam.html")
 = 69000897-a343-55f4-8ab6-d30b22930e26  (== /leak/69000897-...)
```
**Impact:** given a known source URL, the ID can be computed. In the sample, all such IDs matched existing pages; none unlisted were found.
**Fix:** use random UUIDv4 for public IDs.

### F-012 — Cookie posture (Info)
**Evidence:**
```
Set-Cookie: csrf_token="..."; Path=/; SameSite=lax; Secure   (no HttpOnly)
logout: clears cl_access_token, cl_refresh_token, cl_auth_hint, csrf_token
```
**Impact:** `csrf_token` is readable by JS by design (double-submit); no signs of token theft. Login cookie attributes could not be observed without a real login.
**Fix:** `__Host-` prefixes, `HttpOnly` where possible; verify `Secure/HttpOnly/SameSite` on Set-Cookie after login.

---

## 4. Tested — no vulnerabilities found (not_vulnerable)

| Vector | Result |
|---|---|
| Cloudflare Access bypass (`/Admin`, `/%61dmin`, `/admin/..;/`, `/admin/.`, `/api/admin/*`) | 302 to Access, no bypass |
| JWT `alg=none` (Bearer and `cl_access_token` cookie) | 401 `Invalid token` |
| Forged Telegram `hash` / Google `credential` | 400 `Invalid Telegram hash` / `Unable to resolve Google signing key` |
| CORS (evil, www, prefixed, `null`) | ACAO only for `https://target.example`; OPTIONS evil → 400 |
| XSS in search / 404 / query / RSC | all HTML/JSON escaped (`&lt;script&gt;`, `\u003c`) |
| SQLi (search, sort, page) | identical responses/timings; invalid sort → 404 |
| Path traversal `/api/media/*` (`..`, `%2e`, `%252e`, overlong UTF-8, `\`) | 400/404; content not served |
| S3 bucket (`/content-bucket/`, direct object) | `AccessDenied` / `InvalidRequest` |
| `/_next/image` SSRF/traversal | external URLs → 400 `not allowed`; local traversal → 404 |
| CVE-2025-29927 (`x-middleware-subrequest`) | no change |
| Source maps, secrets in JS, `.env`, `.git`, backups | 404 / nothing found |
| Subdomain takeover (5000-word DNS list) | only `www` → CF |
| Host header injection | CF 403 |
| Open redirects (`next/redirect/returnTo`) | no redirects |
| Cache deception (`/account.css`, `%3f`, `..%2f`) | 404/no-store, not cached |
| Cache poisoning via `X-Forwarded-Host/Proto` | not reflected in body/redirects |
| Django debug / OpenAPI / metrics / server-status | 404 |

---

## 4a. Authenticated testing (real browser session)

Operator permission was obtained to log into their own account (Google, `illiao0`, ID `01a209d5-649c-7191-a0ee-fbd1852d480a`).
All actions were read-only; destructive ones (account `DELETE`, `unlink`) were not performed.

| Check | Result |
|---|---|
| Token HttpOnly | `document.cookie` does not contain `cl_access_token`/`cl_refresh_token` → **HttpOnly confirmed**; only `cl_auth_hint`, `csrf_token`, `g_state` visible |
| Tokens in JS storage | localStorage/sessionStorage/IndexedDB empty; no tokens in HTML |
| CSRF: refresh | without token → 403; with valid → 204 + Set-Cookie rotation; forged cookie+header → 403 |
| CSRF: link/unlink Google/Telegram | without token → 403; with token and invalid payload → 400 (state unchanged) |
| PATCH `/api/users/me/` | 404 (route absent) → no mass-assignment surface |
| IDOR | the only private object is `/api/users/me/`; `/api/users/<uuid>/`, `favorites`, `history`, `sessions` → 404 |
| Client-side gate | fake `cl_access_token` + `cl_auth_hint` → `/me` 401 → `/refresh` 401 → redirect to `/login` (no bypass) |
| Clickjacking | iframe from `file://` blocked: console `frame-ancestors 'self'` + XFO SAMEORIGIN |
| Tabnabbing | external links use `target=_blank rel="noreferrer sponsored"` |
| Stored XSS | `first_name`/`username` rendered React-escaped; `dangerouslySetInnerHTML` only for Next.js error-page CSS; no `eval`/`new Function` |
| CSRF header | the client sends `x-csrf-token` even for GET `/api/users/me/` |
| Telegram privacy | the widget opens with `request_access=write` (the bot can message the user) — excessive scope for login |

**New findings:** F-013 (Telegram write access, Info), F-014 (`cl_auth_hint` — UI-only, not_vulnerable), F-015 (minimal authenticated surface, not_vulnerable).

Side confirmation of F-005: `fetch('/api/health/')` in the browser fails (`Failed to fetch`) because the redirect points to `http://` — the browser blocks the downgrade.

---

## 5. Limitations and untested areas

1. **Login cookie attributes** — HttpOnly confirmed (absent from `document.cookie`), but `Secure`/`SameSite` of `cl_access_token` itself was not captured directly: the tool redacts `Set-Cookie`. `SameSite=Lax` is visible on the cookies deleted at logout. Verify in DevTools → Application → Cookies.
2. **JWT secret / claims** — the token is HttpOnly and values in network logs are redacted (`<redacted>`), so signature brute force and refresh-token rotation/reuse could not be tested.
3. **Telegram replay/auth_date** — `auth_date` age validation was not tested (requires a valid signature).
4. **SMTP catch-all** — outbound 25/tcp blocked in the environment (`Network is unreachable`) → inconclusive.
5. **Origin IP** — passive sources (OTX, rapiddns, crt.sh) returned no data; the domain was created on 2026-11-24. Direct origin access was not tested.
6. **Cloudflare rate limit** — after ~4.4k aggressive requests the edge returned 429; per protocol §6 a 75 s backoff was applied and the pace reduced (this is protection, not a vulnerability).
7. **Server Actions** — the bundle contains `createServerReference`, but no action ID was found in public HTML; individual actions were not invoked (to avoid writes).
8. **Telegram linking** — only validation was tested (invalid hash → 400); the full linking flow was not executed (requires a Telegram signature).
9. **Mass assignment / writes** — `PATCH` is absent; account `DELETE` and `unlink` were not performed (read-only).

---

## 6. Artifacts

```
/tmp/opencode/target.example-scan/
├── journal.md              # ARTIFACT #0 + timeline
├── scope.md                # scope and rules
├── asset-map.md            # asset map, API, cookies, content model
├── findings.jsonl          # 25 records (15 findings + not_vulnerable)
├── report.md               # this report
└── artifacts/
    ├── e1-headers-methods.txt
    ├── e2-dns.txt
    ├── e3-tls.txt
    ├── e4-misc.txt
    ├── e5-auth-cors.txt
    ├── sitemap.xml / sitemap-urls.txt
    ├── leak2.html
    └── js/                 # 13 Next.js JS chunks
```

---

## 7. Fix priorities

1. **DMARC + DKIM + SPF `-all`** (F-001) — the only medium.
2. **Minimum TLS 1.2** (F-002).
3. **Login rate limit** (F-004).
4. **CSP nonce** (F-003).
5. The rest — hygiene (F-005…F-012).

---

## 8. Residual risk and threat model (why "no vulnerabilities found" ≠ "cannot be compromised")

### 8.1 What was tested and holds
- Authorization: Telegram/Google signatures, JWT `alg=none`, CSRF on refresh/link/unlink, HttpOnly tokens, no tokens in JS.
- Access: Cloudflare Access on `/admin` and `/api/admin*`, 15+ bypass variants — negative.
- Injection: XSS (reflected/DOM/stored surface), SQLi, path traversal, SSRF via image optimizer — negative.
- Data: S3 bucket private, source maps/secrets/backups/.git/.env — not found.
- Client: clickjacking blocked, no tabnabbing, client-side gate not bypassable.

### 8.2 Real compromise paths that are not "code bugs"
1. **The operator's Google account.** Site login is Google OAuth; if Cloudflare Access uses the same Google IdP, compromising one account yields both the account and the admin panel. This is the shortest path. → 2FA (hardware key), a separate account for admin, review recovery methods.
2. **Origin IP leak.** CF Access is the edge. If the origin ever becomes known and has no authorization of its own for `/admin`, the admin panel opens past Access. → firewall allowing only CF ranges, Authenticated Origin Pulls, own authorization at the origin.
3. **Cloudflare / registrar account.** NS and DNS mean control over the domain. → 2FA, registrar protection, transfer lock, DNS change monitoring.
4. **Phishing due to missing DMARC.** The most likely attack is against a person, not the server: an email "from target.example" linking to a fake Google login. → DMARC `p=reject`, DKIM, user training.
5. **Supply chain.** `script-src` allows `telegram.org`, `*.gstatic.com`, `static.cloudflareinsights.com`; `unsafe-inline`. Any HTML injection immediately becomes executable JS. → nonce-CSP, SRI where possible, dependency monitoring (`npm audit`, SBOM).
6. **Untested write flows.** Account deletion, `unlink`, full Telegram linking, profile changes were not tested (read-only). IDOR/mass-assignment may exist there that the current scope cannot see.
7. **Server and dependencies.** Django/Next/React versions are known (Next 16.4.6, React 19.3.0-canary), but dependency and server-config audits (permissions, secrets, logs) were not performed.

### 8.3 What would justify "deeply verified"
- Write-flow testing on a separate test account.
- Origin access (IP/SSH) to verify the nginx/Django config and authorization past CF Access.
- JWT audit (secret, rotation, reuse) with the ability to read tokens.
- `npm audit` / SBOM and server-side dependency review.
- DMARC/DKIM verification after rollout and log monitoring for anomalies.

**Conclusion:** the external surface looks substantially better than a typical project of this profile; no exploitable paths were found. But "cannot be compromised" is a wrong claim: origin, accounts, supply chain and untested write flows remain.
