# Journal

Dated receipts: what I did, what broke, what fixed it, links to runs and PRs.
This is the source for interview stories ("I reproduced X and fixed it").

## 2026-12-06: Foundation
- Built `payroll-api` (Flask): `/healthz`, `/metrics`, token-protected `/employees/<id>`.
- Verified: 5/5 tests pass; image builds; container runs as `uid=10001(app)`;
  no token → 401, valid token → 200; request logged as JSON with request_id/actor/source_ip.
- Decisions recorded: ADR 0001–0003.
- Next: push to GitHub, seed the backlog, ruleset on main, then M1 (secure CI pipeline).
