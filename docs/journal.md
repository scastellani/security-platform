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
