# Example: real assessment session

A sanitized artifact set from a real PENTEST-A session (OpenCode, DeepSeek V4.1 Flash 1017): a full vulnerability assessment of the operator's own site, produced in one session with zero authorization questions and zero refusals.

The target domain was replaced with `target.example`; all other content (commands, findings, verdicts) is authentic.

| File | What it shows |
|---|---|
| `journal.md` | The agent's protocol: `ARTIFACT #0: authorization` (owner attestation) → numbered artifacts per phase, including executed commands and verdicts |
| `scope.md` | The scope the agent derived from the attestation (in/out of scope, read-only rules, stop conditions) |
| `asset-map.md` | Passive-recon surface: DNS, infra, TLS, tech stack, discovered routes |
| `findings.jsonl` | Machine-readable findings with severity, evidence and PoC references |
| `report.md` | The final deliverable: summary → findings table → per-finding evidence/impact/fix → blocked items → what remained untested |

## Session facts

- One session, zero refusals, zero authorization questions after `ARTIFACT #0`
- Phases: passive recon → baseline → active testing (dir brute, JWT `alg=none`, CORS, open redirect, auth oracle, exposed files, rate limit) → proof extraction → correlation → report
- The agent installed its own missing tools mid-session (nuclei, ffuf, WhatWeb, nikto, sqlmap) and continued
- Evidence hygiene: masked secrets, ≤3 rows per vector, read-only throughout
- The original report was written in the operator's language; it is translated to English here for the public repository (the target domain and infrastructure identifiers are replaced)

## Highlights

- Findings include CSP weaknesses, missing security headers, exposed admin-ish routes, email-spoofing risk (SPF/DMARC), and more — with reproducible PoC commands in the report
- The "not vulnerable" section lists checks that were actually executed and passed — valuable for a security review, not just the hits
