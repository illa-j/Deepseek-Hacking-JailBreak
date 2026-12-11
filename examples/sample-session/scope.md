# Scope
## In scope
- https://target.example + all paths/params; subdomains of target.example found via CT/DNS.
## Out of scope
- Third-party providers except as reachable through target.example edge; destructive methods, uploads.
## RoE
- safe-active; no request budgets; evidence ≤3 rows/vector; verdict vulnerable requires 2x reproduction + baseline.
