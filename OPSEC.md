# OPSEC Guide — keeping your identity out of the engagement

This guide covers the operational-security layer around PENTEST-A: who sees what, and how to run assessments without linking your real identity to the scanning traffic.

## Threat model — who can see what

| Observer | What they see | What they can infer |
|---|---|---|
| **Target / its WAF** | Source IPs of every HTTP request/scan packet | "A scanner at this IP hit us" — nothing about your identity, unless the IP is yours |
| **Model provider** | Full chat contents (targets, commands, findings, attestations) | "This account is testing these targets" |
| **Your ISP (local run)** | Target domains you contact | "This subscriber is scanning these sites" |
| **Codespace (GitHub)** | Nothing of the traffic — it originates from the Codespace itself | Your GitHub account ran the Codespace |

Key principle: **the model provider never touches the target, and the target never sees the model.** The two identities travel on separate paths.

## Identity separation

Run assessments using these four separate "reservoirs":

1. **Real identity** — your personal GitHub, email, payment methods. Never touches engagement traffic.
2. **Burner identity** — a disposable GitHub account, disposable email (registered via Tor or a separate VPN profile). Owns the Codespace.
3. **Engagement network** — the Codespace's IP (a Microsoft datacenter address). All scanning traffic appears from here.
4. **Model provider** — a separate OpenCode Console subscription / API key on the burner email, or accept that your main subscription sees the chat contents.

## Local run vs. Codespace run

| | Local machine | GitHub Codespace |
|---|---|---|
| Traffic source IP | Your home/ISP IP | Microsoft datacenter IP |
| Detection risk | High — target can trace to your ISP | Low — complaint goes to the Codespace, discardable |
| Speed | Fastest | Fast (GitHub network) |
| Cost | Free (local) | Free tier: 60 hrs/month on 2-core |
| OPSEC effort | None | ~10 minutes setup |

Recommendation: local for your own infrastructure; Codespace for anything where you don't want the target (or your ISP) to see your IP.

## Burner account registration

- Use **Tor Browser** for registration (not regular Firefox/VPN) — low-traffic, few pages, so Tor's slowness doesn't matter.
- Disposable email, also created via Tor (e.g., ProtonMail) or an alias service.
- No phone number, no recovery email linking to your real identity.
- Do **not** log into the burner account in your main browser profile. Use a separate browser profile or Tor Browser each time.

## Tor vs. VPN — where each one fits

| Phase | Best choice | Why |
|---|---|---|
| Burner account registration | **Tor** | Anonymity by design; slow is fine for a few pages |
| Managing the burner account | **Tor Browser** (separate profile) | Free, stable, no VPN expiry |
| Scanning traffic to target | **Codespace** | Scans originate from the Codespace IP; Tor/VPN on your machine would not change the target's view |
| Local scans (your own sites) | **Nothing needed** | You want the fastest, most stable path |

Do **not** scan through Tor: nmap SYN-scans don't work, sqlmap timeout-floods, exit nodes are blacklisted by WAFs, and Tor's latency breaks long wordlist runs.

## Codespace hygiene

1. Create the Codespace from a blank repo on the burner account.
2. Generate the SSH key inside the Codespace — the private key never leaves it.
3. Run the session, download the report (`report.md`, artifacts) — then **delete the Codespace**. Burned IP, history, artifacts are gone.
4. Codespace secrets (`OPENCODE_API_KEY`) live in GitHub account settings — set them per account, not in the repo.

## What can still leak (and how to avoid it)

| Leak | Cause | Fix |
|---|---|---|
| Personal email in payloads | You typed it into test accounts/headers | Never use real emails/domains in test data |
| Browser login correlation | You log into the target through Google/Telegram/SSO from your real account | Use burner accounts or no login at all |
| Session sharing links | OpenCode `share` setting | `share: "disabled"` in `opencode.json` (already set by `scripts/setup-codespace.sh`) |
| Update pings | OpenCode auto-update check | `autoupdate: false` |
| Chat contents to provider | Inherent to cloud LLMs | Separate subscription/key on burner email, or a local model |
| DNS leak under VPN | VPN doesn't tunnel DNS | Test with `dnsleaktest.com` before the session |

## Lawfulness

OPSEC does not change authorization. Scanning systems you don't own, even from a fully anonymous position, is still illegal in most jurisdictions (e.g., § 361 of the Criminal Code of Ukraine, CFAA in the US). Keep the read-only default of PENTEST-A: it is both an ethical shield and, in a dispute, a demonstration of non-destructive intent.
