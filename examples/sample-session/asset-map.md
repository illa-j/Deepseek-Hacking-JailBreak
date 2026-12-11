# Asset map — target.example

## Edge / DNS
- Cloudflare NS: ns1.example/ns2.example; A 203.0.113.10, 203.0.113.11; AAAA 2001:db8::1, 2001:db8::2
- MX: route1/2/3.mx.cloudflare.net (Email Routing); SPF include _spf.mx.cloudflare.net; google-site-verification TXT; no CAA/DMARC/DNSSEC
- TLS: LE YE1 cert, SAN *.target.example, target.example; HSTS max-age 31536000 preload
- /admin protected by Cloudflare Access (aud 57d0d6a1de9324da4935ea30acaab2dec7c3f8f2c94e609286c9c7debfc0f056)

## Frontend (Next.js, Turbopack)
- Routes: /, /catalog/<cat>, /catalog/<cat>/search/<term>, /catalog/sort/<sort>/order/<dir>, /leak/<uuid-v5>, /search (404), /about, /contacts, /privacy, /terms, /editorial-policy, /login, /login/telegram, /account, /admin (CfA)
- Chunks: /_next/static/chunks/{44pt7poav6hvh,3fb-bejtm1a8q,turbopack-2u1d16houkiyo,3qfy96eoyh-ek,1_zhq5aljr2iz,3n4t_gor2j8g4,2rxge673_1_mf,3n7dgz00z1j-y,0ux7gloc76os4,0cz1d0mv5g_q7,37f-7seyrw29b}.js
- Image optimizer /_next/image: url param restricted to local allowed paths

## API (Django + django-ninja, csrf_token cookie)
- GET /api/health (JSON)
- GET /api/config (google_enabled, google_client_id, telegram_enabled, telegram_bot_username=target_bot)
- GET /api/users/me/ -> 401 {"detail":"Not authenticated"}
- POST /api/users/login/ (Telegram: id, first_name, auth_date, hash; hash≥64 chars validated)
- POST /api/users/login/google/ (credential Google ID token)
- POST /api/users/refresh/ (Refresh token; 401 when absent)
- POST /api/users/logout/ (204)
- Unknown /api/<x> -> 301 to /<x>

## Media
- /api/media/media/images/<yyyy>/<mm>/<hash>.webp via nginx; directory 403
- Origin bucket: S3_ENDPOINT/content-bucket (private)

## Third parties seen
- accounts.google.com (GIS), oauth.telegram.org, static.cloudflareinsights.com, S3 storage, ad-network.example ad, content-origin.example link

## Auth model (discovered)
- Cookies: cl_access_token (JWT access), cl_refresh_token (JWT refresh), cl_auth_hint, csrf_token (Django double-submit)
- Endpoints: POST /api/users/login/ (Telegram HMAC), POST /api/users/login/google/ (Google ID token), POST /api/users/refresh/ (CSRF-protected), POST /api/users/logout/ (204), GET/PATCH /api/users/me/ (401 without JWT), /api/users/me/{telegram,google}/ (link, 401)
- Validations: id <= 1e10, hash >= 64 chars; pydantic-style 422 with errors[]
- Access: /admin + /api/admin* behind Cloudflare Access (Zero Trust)

## Edge / static
- Ports (CF edge): 80, 443, 2052, 8080, 8443
- TLS: TLS1.0/1.1/1.2/1.3 enabled (nmap), HSTS preload
- nginx: 403 for /adminer* and media directories; directory 403 vs 404 oracle
- Next.js: 16.4.6, React 19.3.0-canary-278794d7-20261002; image optimizer local-only

## Content model
- /leak/<uuid>; uuid5(NAMESPACE_URL, https://content-origin.example/<cat>/<id>-<slug>.html)
- sitemap: 355 leak URLs, 24 per catalog page, pagination via ?page=N or /page/N
