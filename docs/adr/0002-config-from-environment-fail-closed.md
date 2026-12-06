# 0002: Config from the environment; fail closed without secrets
- Status: Accepted
- Date: 2026-12-06

## Context
Secrets in the repo end up in git history, forks, CI logs and laptops. Defaults that "just work" in prod
(like a fallback token) quietly turn a missing secret into an open door.

## Decision
All config comes from environment variables (12-factor). In `APP_ENV=prod`, a missing `API_TOKEN` makes the
app refuse to start. Dev gets an obvious dev-only default. `.env` files are gitignored and dockerignored.

## Consequences
- A misconfigured deploy fails loudly at startup (caught by the readiness probe) instead of running insecurely.
- The secret's source can change (env → Secrets Manager via External Secrets in M5) without code changes.
- Needs a runbook for "app won't start: missing secret" so on-call isn't surprised.
