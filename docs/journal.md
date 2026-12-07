# Journal

Dated receipts: what I did, what broke, what fixed it, links to runs and PRs.
This is the source for interview stories ("I reproduced X and fixed it").

## 2026-12-06: Foundation
- Built `payroll-api` (Flask): `/healthz`, `/metrics`, token-protected `/employees/<id>`.
- Verified: 5/5 tests pass; image builds; container runs as `uid=10001(app)`;
  no token → 401, valid token → 200; request logged as JSON with request_id/actor/source_ip.
- Decisions recorded: ADR 0001–0003.
- Next: push to GitHub, seed the backlog, ruleset on main, then M1 (secure CI pipeline).

## 2026-12-06: Ruleset on main as code (#5, #6, PR #56)
- Added `.github/rulesets/main.json` + `scripts/apply-repo-settings.sh` (ADR 0004). Also enabled Dependabot security updates.
- First push triggered 4 Dependabot PRs (#1–#4) within minutes. Not merged: no CI yet to prove they're safe → M1.
- **Break it on purpose**, all rejected by GitHub:
  - direct push to main → `GH013: Changes must be made through a pull request.`
  - force-push rewriting main → `GH013: Cannot force-push to this branch`
  - delete main → `refusing to delete the current branch` (GitHub's default-branch guard, before our rule even applies)
- Reran the apply script: `ruleset updated`, still exactly 1 ruleset → idempotent.
- Lesson: no bypass actors means I'm locked out too. Even this journal entry went through a PR.

## 2026-12-06: M0 complete (#7, #8, #9)
- **#7 CODEOWNERS (PR #59):** explicit owners for security-sensitive paths; validated with
  `gh api repos/scastellani/security-platform/codeowners/errors` → `{"errors":[]}`.
- **#8 Digest pin (PR #60):** `python:3.12-slim@sha256:5b5fe805…5016` (Python 3.12.16, image builds).
  Closed Dependabot #1 (3.12 → 3.15) with a reason; Dependabot now ignores Python minor/major bumps.
- **#9 ProxyFix (PR #61):** wrote 3 failing tests first → implemented `TRUSTED_PROXY_HOPS` → 8/8 pass.
  Forged `X-Forwarded-For: 6.6.6.6` no longer reaches the logs.
- **Dependabot alerts after enabling security updates:**
  flask CVE-2026-27205 (low, session `Vary: Cookie`, we don't use sessions), pytest CVE-2025-71176 (medium, dev-only).
  Fix PRs #58 / #4 held until M1 CI can test them.
- Researched the March 2026 trivy-action tag compromise; it drives M1's SHA-pinning (see interview-prep).
