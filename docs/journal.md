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

## 2026-12-07: M1 security pipeline (PRs #63, #64, break-it #65)
**Built:** `.github/workflows/security.yml`: test, Semgrep, Trivy fs, gitleaks (full history), Trivy image, in parallel.
SHA-pinned actions, tool binaries pinned by version + SHA-256 (verified locally before committing), `permissions: {}`
default, Trivy v0.76.2 not v0.77.0 (5 days old, so a cooldown). Gate policy in ADR 0005. Full run: **~40 seconds**.

**First run found 2 real issues before any planting:**
- Container: 7 HIGH in OpenSSL/zstd on the base image I'd pinned that same day (fixes existed in Debian).
  Fix: `apt-get upgrade` in the runtime stage → `libssl3t64 3.5.10`, `libzstd1 deb13u1`.
- gitleaks: `curl-auth-header` in README (`Bearer local-test`, a placeholder). **False positive.** Ignored by exact
  fingerprint in `.gitleaksignore`, not by disabling the rule; README switched to `$API_TOKEN`.

**Required checks:** all 5 jobs added to the ruleset, bound to the GitHub Actions app (`integration_id: 15368`).

**Break-it (#65): each layer tested:**
| Plant | Caught by | Evidence |
|---|---|---|
| Realistic fake AWS key | Push protection (layer 1) | `GH013 … Amazon AWS Access Key ID` + `Secret Access Key`, push rejected |
| Generic API key | pre-commit gitleaks (layer 2) | `RuleID: generic-api-key`, commit blocked |
| Same key, `--no-verify` | push protection **missed it** (no pattern); CI gitleaks (layer 3) | `leaks found: 1` |
| PyYAML 5.3.1 | Trivy fs | `CVE-2020-14343 CRITICAL, fixed 5.4` |
| python:3.12.0-slim, patch step removed | Trivy image | `Total: 96 (HIGH: 83, CRITICAL: 13)` |
| `shell=True` with user input, `yaml.load` | Semgrep | 5 blocking: subprocess-injection, subprocess-shell-true, avoid-pyyaml-load… |
- Unit tests **passed** on the planted branch: functional tests don't catch security bugs.
- Merge: `the base branch policy prohibits the merge`. API: admin `current_user_can_bypass: never`.
- Closed unmerged. Note: the fake key commits still exist on GitHub by SHA after branch deletion; with a real key → rotate.
- Then asked Dependabot to rebase #2, #3, #4, #58 so the new pipeline tests them.

## 2026-12-07: First Dependabot triage with CI + smoke test (#58, #4, #3, #2, #67)
- Rebased Dependabot PRs so the new pipeline tested them. Decisions:
  - **#58 flask 3.1.3** (security fix, patch) → merged.
  - **#4 pytest 9** (major, but dev-only, fixes CVE-2025-71176) → merged.
  - **#3 gunicorn 23 → 27** (major, **production server**) → all 8 checks green, but nothing in CI starts gunicorn.
    Smoke-tested by hand (healthz 200, no token 401, token 200, `Starting gunicorn 27.0.1`) → merged after a rebase
    (it conflicted with #58 on requirements.txt).
  - **#2 group** → Dependabot closed it itself once #58 landed.
- Result: Dependabot alerts 1–3 all **fixed**.
- Gap found → **#67**: smoke test in CI (start the real image with APP_ENV=prod; assert 200/401/200, uid 10001,
  and that prod without a secret refuses to start). Merged in PR #68, green.
- **M1 complete.**

## 2026-12-07: Dependabot #68 (prometheus-client 0.23.1 → 0.26.0)
- Opened at 02:44, before the smoke test merged (02:46), so its green run never started the real server.
  `@dependabot rebase` → reran with the smoke step: healthz 200, 401/200, uid 10001, fail-closed. `/metrics` has a
  unit test (`test_metrics_exposed`). Merged.
- Lesson: a new check doesn't protect PRs that were already green before it existed. Rebase them.

## 2026-12-07: M2 #17 reusable workflow (PR #71, break-it #72)
**Built:** `security-pipeline.yml` (`workflow_call`) owns the scanners, pinned versions and gates. `security.yml` is now
the service's part: triggers, pytest, and one `uses:` line. Smoke test moved to `scripts/smoke-test.sh` (input).
Decision record: ADR 0006 (ownership split, SHA-pinned versions, caller contract).
- Linted before pushing: actionlint 1.7.7 and shellcheck 0.10.0 (via Docker) both clean. Smoke script run locally: passed.
- **Found running it locally:** `set -x` printed `Authorization: Bearer <token>`. CI logs showed `***`, which hid it.
  Fixed: tracing off for that request, header passed with `curl -H @-` (stdin, not argv). Recount: 0 occurrences.
- **Found running it locally:** gunicorn 27 logs `[ERROR] Control server error: [Errno 13] Permission denied: '/home/app'`.
  gunicorn 25.1 added a control socket (on by default) under `$HOME/.gunicorn`. Our user has no home, so it failed
  silently and the smoke test still passed. Fixed in its own follow-up PR.
- **First CI run failed:** `ERROR: no builder "." found`. I'd named the env var `DOCKER_CONTEXT`, which the docker CLI
  reads as its *daemon* context. Renamed it to `BUILD_CONTEXT` → green.
- **Merge gate broke, as expected:** all checks green, PR `BLOCKED`, `the base branch policy prohibits the merge`.
  Checks are now `security / sast (semgrep)` etc.; the ruleset still required `sast (semgrep)`, which never reports
  again. Updated `.github/rulesets/main.json`, ran `apply-repo-settings.sh` → `ruleset updated: protect-main`, and
  read the live required contexts back from the API.
- **Break-it (#72):** planted `pyyaml==5.3.1` → `security / sca (trivy fs)` **and** `security / container (trivy image)`
  failed (`CVE-2020-14343 CRITICAL, fixed 5.4`), PR `BLOCKED`. The gate survived the refactor. Closed unmerged.

## 2026-12-07: #73 gunicorn control socket off; smoke test fails on server errors
- Test first: smoke test now fails on any `[ERROR]` in the server log. Against the current image: exit 1,
  `[ERROR] Control server error: [Errno 13] Permission denied: '/home/app'`.
- Fix: `--no-control-socket` in the Dockerfile CMD (gunicorn ≥25.1 management socket: reload, resize, shut down).
  Rebuilt → `Starting gunicorn 27.0.1`, no errors, smoke test passed.
- Lesson: a major-version bump can add an interface, not just fix bugs. Read the changelog for "new, on by default".
