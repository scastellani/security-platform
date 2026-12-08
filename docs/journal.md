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

## 2026-12-07: M2 #18 service template (PR #75)
**Built:** `templates/python-service/` (cookiecutter 2.7.1, published 2026-03-04, past the cooldown). It renders a service
with the app security defaults, hardened Dockerfile, caller workflow pinned to the pipeline SHA (`8a8036c…`, pipeline-v1.0.0),
Dependabot, CODEOWNERS, ruleset, pre-commit, smoke test and inherited ADRs 0001–0004. Decision record: ADR 0007.
- **Rendered locally** (`cookiecutter --no-input … service_name="Inventory API"`): no leftover Jinja, `8 passed`,
  actionlint + shellcheck clean, image built, smoke test passed (`Starting gunicorn 27.0.1`, no `[ERROR]`).
- **Caught myself:** the first version of the validation hook pasted inputs into Python string literals, so a `"`
  in an input could run code inside the validator. Switched to `| jsonify`. Break-it: `owner=@x", open(…pwned.txt…)…`
  → `must be an @user or @org/team handle`, no `pwned.txt`.
- **Break-it on inputs:** `../escaped` → rejected, and cookiecutter removed the directory it had created (validation runs
  *after* the output dir exists; `generate.py:378` only deletes what it created). `pipeline_sha=pipeline-v1.0.0` →
  `must be a full 40-character commit SHA`. A slug with `/` crashed before the hook and left an empty `api;touch` dir.
- **Template CI** (`template (python-service)`, 47s): bad-input refusals, render, generated tests, lint, Semgrep on
  the rendered code, build + smoke test. Added as a required check.
- **Checked a claim before writing it down:** "Semgrep can't parse the template". Ran Semgrep 1.186.0 on `templates/`:
  `main.py` / `config.py` parse fine, the templated workflow is a syntax error, `wsgi.py` partially parses. So scanning
  the rendered output is needed, but my first wording overstated it.
- **Semgrep finding I'd been ignoring:** `dependabot-missing-cooldown` on every Dependabot entry. Alerts #247–249 had
  been open on main since M1 (WARNING, so non-blocking by design), next to ~20 other open alerts nobody triaged.
  We cool down tool binaries for 2 weeks but let Dependabot propose same-day releases. Fixed: `cooldown: { default-days: 7 }`
  on all entries, in the repo and the template. Unread alerts are the case for M8 routing.
- **Dependabot rejected the template directory:** a new check, `.github/dependabot.yml`, failed with
  `The property '#/updates/3/directory' must not include a glob pattern`. `{{ }}` reads as a glob, and an invalid config
  stops *all* version updates. Removed those entries. Confirmed the template's pins are identical to payroll-api's
  (requirements, base digest, action SHAs). Sync follow-up: #76.
- **Regression I caused in #71, found at merge time:** `gh pr merge 75` → `BLOCKED`. The live ruleset required
  `sast (semgrep)` again. Cause (from `git reflog` and `git log -- .github/rulesets/main.json`): in #71 I edited the
  ruleset, applied it live, then created the break-it branch and committed with `git commit -am`, which swept the
  uncommitted ruleset change into the throwaway commit `6b6c3f8`. The #71 commit message still said "ruleset check
  names", and that was false. So live was right and git was wrong for about an hour, until this PR re-applied the stale file.
- **Same bug, worse, in the template:** its `main.json` was copied from that stale file, so every generated service
  would have required checks that never report: unmergeable on day one. Template CI couldn't see it.
- **Fix:** restored the `security / …` names in both files and re-applied (read back from the API).
  New `scripts/check-required-checks.py` derives the check names the workflows actually produce (including
  `<job id> / <called job>` for the reusable pipeline) and fails on any mismatch in either direction. Tested on 3 cases:
  this repo (pass), the stale file from main (fails: 4 "never reported", 5 "not enforced"), and the rendered template (pass).
  Runs in template CI on both. Live-vs-file drift detection: #77.
- Process change: stage explicit paths and review `git diff --cached` before committing. No more `-a` on
  branches that carry unrelated changes.

## 2026-12-07: M2 #19 Go service, second repo (PR #78, scastellani/ledger-api)
**Built:** `templates/go-service/`, stdlib only. Same defaults as Python, plus: `Bearer` scheme required, auth compares
fixed-length SHA-256 hashes (no length leak), validated request IDs, server timeouts, graceful SIGTERM. Static binary
on distroless (17.4 MB, no shell), UID 10001, self-probing healthcheck. Caller adds `sca (govulncheck)`. ADR 0008.
Pins past the cooldown: setup-go v7.1.0 (2026-11-17), govulncheck v1.10.0 (2026-11-17), golang/distroless by digest.
- **Local, before pushing** (Go in Docker, no local toolchain): gofmt clean, vet ok, `go test -race` ok, govulncheck
  "No vulnerabilities found", actionlint/shellcheck clean.
- Things that broke locally: gofmt map alignment; `docker top -o uid` → `Couldn't find PID field in ps output`
  (fixed: `-eo uid,pid`); Git Bash rewrote `/app` into a Windows path, exit 127 (fixed: `MSYS_NO_PATHCONV=1` in
  the script); a Python heredoc turned `\1` into a control character in the apply script.
- Proved the fail-closed check can fail: a server that starts instead of refusing gives `timeout` rc 124, not 1.
- `check-required-checks.py` caught the missing ruleset entry for `template (go-service)` before I added it.
- **Merge BLOCKED with all checks green:** code scanning posted Semgrep `no-direct-write-to-responsewriter` (WARNING) as a
  review thread, and the ruleset requires resolved threads. Triage: XSS is a false positive (text/plain + nosniff),
  dismissed #810 with the reason. **But on the same line:** the `method` metric label was client-controlled. 200 junk
  methods → ledger-api 1 → 202 series, payroll-api 0 → 85. Fixed in the Go template (`OTHER`), test red (200 series)
  then green. Python fix → #20.
- **Generated for real from GitHub:** `cookiecutter gh:scastellani/security-platform --directory templates/go-service
  --checkout b4cd2b1…` → `gh repo create scastellani/ledger-api --public --source . --push`.
- **First cross-repo run, pipeline unchanged:** all 6 jobs green (govulncheck 37s, test 45s, trivy fs 21s, image 56s,
  gitleaks 14s, semgrep 33s). SARIF in ledger-api's own Security tab: trivy-image **0**, trivy-fs 0, gitleaks 0,
  semgrep 1 (the same /metrics false positive: **dismissals don't travel across repos** → inline nosemgrep, #20).
- `bash scripts/apply-repo-settings.sh` in ledger-api → `ruleset created: protect-main`, active, no bypass, 6 required.
- **Break-it (ledger-api PR #1), reachability vs presence**, golang.org/x/net v0.17.0:
  | Plant | trivy fs | govulncheck | trivy image |
  |---|---|---|---|
  | A: only `html.EscapeString` | **fail**: 9 HIGH, all fixed | pass: 0 of 21 known reachable | pass: x/net not linked into the binary |
  | B: calls `html.Parse` | **fail** | **fail**: 10 vulns, trace `render.go:15 render.Parse calls html.Parse` | pass |
  Merge BLOCKED throughout; closed unmerged.

## 2026-12-07: M2 #20 fix the template, roll it out (PR #80, ledger-api PR #2)
**Fixes, tests red first in payroll-api** (11 tests: 3 failed, then 11 passed):
- `Authorization: Bearer té…` → **500**, `TypeError: comparing strings with non-ASCII characters is not supported`
  (`hmac.compare_digest` on str). Found while writing the tests. Now: compare SHA-256 digests of bytes → 401.
- Bare token without `Bearer ` → **200**. Now 401. Junk HTTP methods → new series each. Now `OTHER`.
- Same fixes in the Python template (11 passed after rendering; I didn't separately watch these go red).
- Go template: Semgrep `/metrics` false positive suppressed inline (`// nosemgrep: <rule>` + reason). Semgrep 1.186.0
  on the rendered service: 0 findings; with `--disable-nosem`: still found at server.go:178 (auditable).
**Rollout tooling (ADR 0009):** cruft 2.16.0 (last release 2024-12: maintenance risk noted). Services carry
`.cruft.json`; `scripts/rollout-template.sh report|update <sha>` finds them by the `golden-path` topic.
- Rehearsal on a ledger-api clone: `cruft link … --checkout b4cd2b1` → `cruft diff --exit-code` = 0 (repo matches the
  template exactly) → `cruft update --checkout <branch sha>` applied exactly server.go, server_test.go and
  apply-repo-settings.sh, no conflicts.
- Merged PR #80, tagged `template-v1.0.0` (b4cd2b1, what ledger-api came from) and `template-v1.1.0` (6a81e48).
- `report`, first real run, failed with `Get "repos/…commits?path={\"message\":\"Not Found\"…`: on a 404, `gh api`
  prints the error JSON to stdout and my `|| true` kept it. Fixed → `NOT LINKED (no .cruft.json)`.
- ledger-api PR #2 (`cruft link` adoption) opened, and CI never started.
**GitHub Actions outage, diagnosed before the status page showed it:**
- PR opened/reopened → 0 runs, 0 check suites for the head commit. A `synchronize` push did create a run, and it ended
  in `startup_failure` ("This run likely failed because of a workflow file issue").
- Runs referenced the same pipeline SHA as runs that had passed, so it wasn't the reference.
- **Control 1:** re-ran ledger-api's main run that was green at 18:52 (identical commit) → `startup_failure`.
- **Control 2:** dispatched security-platform's own workflow (green at 19:12) → `startup_failure`. Account-wide.
- githubstatus.com, a few minutes later: `Actions -> major_outage`, "Disruption with GitHub Actions", opened 19:29 UTC.
  Our first failures were at ~19:15.
- Effect: no bypass + required checks = nothing can merge anywhere. Nothing was urgent, so I waited, and wrote
  `docs/runbooks/break-glass-merge.md` (not drilled).

## 2026-12-07: #20 resumed after the outage: rollout done, plus a pipeline fix it exposed
- Background watch on githubstatus.com: Actions operational at 19:56 UTC (incident "monitoring"). Control run:
  dispatched security-platform's workflow → all jobs success. Only then resumed.
- ledger-api PR #2 (cruft link): reopened → run created, all 9 checks green → merged.
- `rollout-template.sh report` → `scastellani/ledger-api  go-service  b4cd2b1  BEHIND: 2 commit(s), template now 6a81e48`
  (the count is all platform commits in the range, not only template ones: wording nit).
- `rollout-template.sh update 6a81e48…` → ledger-api PR #3 "Golden-path template update (6a81e48)": .cruft.json,
  README, server.go, server_test.go, apply-repo-settings.sh. ledger-api's own CI green → merged → report: `up to date`.
- **But alert #1 stayed open.** Its newest instance was on `main@49addff` at server.go:178 (the suppressed line, shifted
  by the comment). The analysis still had results=1. Downloaded the SARIF (`Accept: application/sarif+json`): the
  result was there with `suppressions: [{'state': 'accepted'}]`. My earlier check used Semgrep's **JSON** output, which
  drops suppressed findings; CI uploads **SARIF**, which keeps them. GitHub's SARIF docs don't mention `suppressions`.
- Fix (PR #81, `pipeline-v1.1.0` = dd1607b): move suppressed results into the job summary before upload. Tested by
  extracting the exact step from the YAML and running it on ledger-api's real SARIF: 1 → summary, 0 left.
  (First attempt broke the YAML: `
` in a Python-written f-string became real newlines. actionlint caught it.)
- Pipeline pin rollout: cruft re-renders with stored inputs, so new `pipeline_sha` defaults alone don't reach
  ledger-api. Added `CRUFT_VARS` (`--variables-to-update`). Rehearsed: `uses: …@8a8036c # pipeline-v1.0.0` →
  `@dd1607b # pipeline-v1.1.0`, plus the inherited ADRs' status line. The `{% now %}` dates don't change (both renders same day).
- Rolled out from the merged template (d8a54db) with `CRUFT_VARS` → ledger-api PR #4: the same 7 files as the
  rehearsal (pipeline pin `@8a8036c` → `@dd1607b`, .cruft.json, README, 4 inherited ADR status lines). ledger-api CI
  green; its sast log: `suppressed in code: 1`. Merged.
- **Result:** ledger-api alert #1 `fixed` at 20:12:46 UTC, 0 open alerts; `report` → `go-service d8a54db up to date`.
  #20 closed. Not done: no separate break-it test for the SARIF filter (a non-suppressed finding should still reach
  code scanning). The step only removes results that carry `suppressions`, but I didn't prove that in CI.

## 2026-12-07: #20 break-it for the SARIF filter (ledger-api PR #5, closed)
- Added an unsuppressed `w.Write([]byte(r.URL.Query().Get("q")))` next to the suppressed `/metrics` write.
- Result: semgrep analysis on the PR had results=1 (only the new one); summary `suppressed in code: 1`;
  alert #23 at server.go:195; a review thread from github-advanced-security; PR `BLOCKED`. The filter hides only
  what the code suppresses. All CI checks still passed (WARNING severity, gate blocks on ERROR); the block is the thread.

## 2026-12-07: M3 #21 Terraform scanning in CI (break-it PR #84, closed)
- Fixture with planted violations: `tests/iac/naive/main.tf` (public bucket via policy + access block off,
  SSH and port 8000 from 0.0.0.0/0, egress anywhere). Local scans, pinned: Trivy 0.76.2, Checkov 3.4.14 (digest).
- Trivy: 9 failures: 6 HIGH, 1 CRITICAL (egress), 1 MEDIUM, 1 LOW. Checkov: 15 failed / 10 passed.
  **Trivy missed the `Principal: "*"` bucket policy; both missed port 8000 open to the world** (both only check
  SSH/RDP). Checkov OSS: severity `None` on every check.
- Pipeline job `iac (trivy config + checkov)`, input `iac-dir` (skipped when empty). Gate: Trivy HIGH/CRITICAL;
  Checkov `--soft-fail --hard-fail-on CKV_AWS_70` (tested: exit 1 with it failing, 0 with an unrelated ID).
  Skip list with reasons: CKV_AWS_144, CKV2_AWS_62, CKV2_AWS_61, CKV2_AWS_5. Semgrep p/default on the .tf: 0 results.
- Side fix: the template check compared the rendered service with *this branch's* pipeline. Adding a job would
  have failed it ("not enforced: security / iac", reproduced locally). `scripts/pinned-pipeline.sh` now reads
  the pipeline at the SHA the service pins (dd1607b) → passes.
- Break-it PR #84 (caller `iac-dir: tests/iac/naive`): both gate steps `failure`. **But only 11 Checkov review
  threads, 0 Trivy**: trivy-config alerts pointed at `main.tf:21` (uri relative to the scanned dir, uriBaseId
  ROOTPATH). Fix: rewrite uris repo-relative before upload. Re-run: 11 Checkov + 9 Trivy threads, and code
  scanning's own "Trivy" check now fails too (it passed before because no alert mapped onto the diff).
- Escaping slips again (Python heredocs ate `\` continuations twice); switched to the Edit tool for those lines.

## 2026-12-07: M3 #22 secure-by-default S3 module
- `infra/modules/s3-bucket` (ADR 0011) + `infra/payroll-api` (exports bucket + access-log bucket). Terraform 1.17.3
  (digest-pinned image), AWS provider ~> 6.75.
- `terraform test` with `mock_provider "aws"`: first attempt failed: "Condition expression could not be evaluated"
  (ARNs unknown at plan). With a mocked provider `command = apply` creates nothing, so the assertion runs use apply.
- First design used a `terraform_data` precondition for "data buckets must log": the provider rejected the
  logging resource's null `target_bucket` first. Moved to a cross-variable validation (TF >= 1.9) → clean error.
- Tests: 4 passed. Mutation: `block_public_policy = false` → "all four public access block flags must be on", 3/1.
- **Negative control surprise:** payroll-api with `access_log_bucket = null` → `terraform validate`: "Success!".
  Validate doesn't evaluate those input validations; a plan does. Added a mocked plan test on the root config:
  same change → "access_log_bucket is required for kind = "data"", 0 passed 1 failed.
- Scans on `infra/`: Trivy 0 HIGH/CRITICAL, 1 LOW (AWS-0089, the log bucket not logging to itself: correct exception,
  suppressed in code with the reason) → 0 after. Checkov: 35 passed, 0 failed.
- CI: `terraform (fmt, test)` job (required), the caller sets `iac-dir: infra`, root lock file committed and
  `-lockfile=readonly`.
- Correction to #21's ADR: "a skipped job satisfies the required check" is GitHub's documented behavior; not yet
  observed here (this repo's iac job runs from now on).

## 2026-12-07: M3 #23 Rego on the plan JSON (conftest v0.71.1)
- Decision with the user: offline plan now (dummy credentials, provider skip flags), real plan in M4.
- Offline plan of the naive fixture worked, and showed the catch: `aws_s3_bucket_policy.exports` policy unknown at
  plan (it references the bucket ARN, assigned at apply). Policy can't judge what it can't see → fail closed.
- Module change: ARN built from the name (`local.bucket_arn`); `account_id` input replaces `aws_caller_identity`
  (a data source would need an API call). Module tests 4/4, root 1/1 after. Checkov on infra: 33 passed / 0 failed
  (was 35/0; not investigated). Trivy: 0 HIGH/CRITICAL.
- My edit script tripped its own assertion: the new comment contained the string it asserted was gone.
- `conftest verify`: 13 passed. Planted fixture: **7 failures**: 4 access-block flags, unknown policy, port 22,
  **port 8000 (both scanners missed it)**, exit 1. payroll-api: 8 passed, exit 0, and both bucket policies were
  known in its plan (Sids DenyInsecureTransport, S3ServerAccessLogDelivery), so the pass isn't vacuous.
- CI job `policy (conftest on plan)` (required): unit tests; every root passes; the fixture must still fail with the
  port-8000, access-block and unknown-policy messages.
