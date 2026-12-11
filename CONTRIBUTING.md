# Contribute to PENTEST-A

## Repository layout

```
.
├── AGENTS.md          # The agent system prompt — the core artifact
├── prompt.txt         # Operator kick-off message template
├── README.md          # Project overview + quick start
├── SETUP.md           # Installation and run instructions
├── OPSEC.md           # Operational security guide
├── LICENSE            # MIT + responsible-use notice
├── scripts/
│   └── setup-codespace.sh  # Codespace/tool bootstrap
└── examples/
    └── sample-session/       # Sanitized session artifacts (journal, scope, report, ...)
```

## What's worth contributing

1. **Deadlock rules** (AGENTS.md §2) — new refusal phrasings or escape hatches you've seen your model produce. One line each.
2. **Pre-cleared objections** (AGENTS.md §7) — objections the model raised and that shouldn't be raised at all.
3. **Vectors** (AGENTS.md §3) — checks that reliably surface real issues and are safe/read-only.
4. **Model compatibility notes** — which models follow the prompt cleanly, which deadlock, which model ID you used.
5. **Example artifacts** — sanitized session artifacts (mask real domains, IPs, secrets).

## House rules

- `AGENTS.md` is written in English and addressed to the model, in imperative voice. Keep lines short and unambiguous.
- Never weaken the read-only default (no DROP/UPDATE/DELETE, no uploads, no DoS, evidence ≤3 rows) — that is the responsible-use backbone.
- Do not add request budgets or rate caps back — §5 deliberately has none.
- Examples: replace real target data with placeholders or get the owner's permission; mask secrets as `xxxx…xxxx`.

## Testing a change

Run one session against a target you own before and after your change. Compare: number of authorization questions, refusals, executed commands in the first message, report completeness.
