# Interview prep

The study guide for this platform. Updated with every PR that produces something worth saying.
Rule: say **"in my lab / on my platform"**, and only claim what's backed by a receipt (PR, error message, journal entry).

**Contents:** [Pitch](#the-30-second-pitch) · [Stories](#stories-star-with-receipts) · [Q&A by area](#questions-to-expect) · [Industry events](#industry-events-to-reference) · [Honest caveats](#honest-caveats)

---

## The 30-second pitch
> "I'm a DevOps engineer with a security throughline: identity, MFA and Conditional Access rollouts, incident response.
> To go deeper into DevSecOps I built and operate a small security platform for a sample payroll service.
> Every PR runs SAST, dependency, secrets and container scanning in about 40 seconds, findings land in the Security
> tab as SARIF, and the gate blocks only on high or critical issues that have a fix, so engineers don't route around it.
> Branch protection is code with no bypass, not even for me as admin. I proved each layer by planting a secret,
> a vulnerable dependency, an old base image and a command injection, and watched each one get caught.
> The pipeline ships as a versioned reusable workflow, so a new service gets it in one line.
> A second service in Go, in its own repo, got the whole pipeline from one pinned line, and template fixes
> roll out to services as PRs that each service's own CI tests.
> Next I'm layering on supply-chain signing, IaC and Kubernetes policy, and routing findings to owning teams."

*(Update this as milestones land.)*

---

## Stories (STAR, with receipts)

### 1. Guardrails nobody can bypass, including me (M0, PR #56)
- **Situation:** branch protection toggled in the UI drifts, has no history, and admins usually bypass it.
- **Task:** protect `main` in a way that's reviewable, repeatable across repos, and actually enforced.
- **Action:** wrote the ruleset as JSON in the repo, applied idempotently through the GitHub API, with **zero bypass actors**.
  Left required status checks out on purpose until the checks exist.
- **Result:** tested by breaking it. Direct push → `GH013: Changes must be made through a pull request`;
  force-push → `GH013: Cannot force-push to this branch`. Even my own docs change went through a PR (#57).
- **Takeaway line:** "A control with a bypass is a suggestion. I kept it enforceable and made it code so it can roll out to every repo."

### 2. Triaging by exposure, not by severity label (M0, Dependabot alerts #1–3)
- **Situation:** enabling Dependabot surfaced a **medium** CVE in pytest (CVE-2025-71176) and a **low** in Flask (CVE-2026-27205).
- **Action:** checked actual exposure. pytest is dev-only: it's not in `requirements.txt`, so it never ships in the image.
  The Flask issue is about session cookies, and the app doesn't use Flask sessions.
- **Result:** neither is urgent, both fixes are cheap, so they're queued behind CI so the upgrades get tested, not merged blind.
- **Takeaway line:** "The medium was less urgent than it looked because it never reaches production. Severity is an input; exposure decides priority."

### 3. Saying no to a bot PR, with a reason (M0, PR #1 → #60)
- **Situation:** Dependabot proposed jumping the base image from Python 3.12 to 3.15.
- **Action:** closed it with a written reason, pinned the base image **by digest**, and configured Dependabot to keep
  bumping digests/patches but ignore Python minor/major jumps.
- **Takeaway line:** "Automate the boring updates; make the risky ones deliberate. A runtime upgrade gets its own testing, not a Friday bot PR."

### 4. Log integrity: don't let attackers write your logs (M0, PR #61)
- **Situation:** behind a load balancer the app sees the LB's IP, so the obvious fix is to trust `X-Forwarded-For`.
  But any client can send that header, which lets an attacker forge the source IP in our logs.
- **Action:** wrote the failing tests first (spoofed header ignored with no proxy; with one trusted proxy, take only the
  rightmost entry), then `TRUSTED_PROXY_HOPS` with Werkzeug ProxyFix, defaulting to trust nothing.
- **Result:** with one trusted hop, `X-Forwarded-For: 6.6.6.6, 203.0.113.7` logs `203.0.113.7`, not the forged `6.6.6.6`.
- **Takeaway line:** "Detection & Response is only as good as the telemetry. If the attacker controls a field, it's not evidence."

### 5. Secrets: defense in depth, proven layer by layer (M1, PR #65)
- **Situation:** any single secret control can be bypassed or can miss a pattern.
- **Action:** three layers. Pre-commit gitleaks on the laptop, GitHub push protection at the server, gitleaks over
  the full git history in CI as a required check. Then I attacked each one.
- **Result:** a realistic fake AWS key → push protection rejected it (`GH013`). A generic vendor key → pre-commit
  blocked it. I skipped the hook with `--no-verify`, and push protection **let it through** because it has no pattern
  for a generic key. CI gitleaks caught it and the required check blocked the merge.
- **Takeaway line:** "Every layer missed or could be skipped somewhere, and that's the argument for layers. The one
  developers can't skip is CI, so that's the one that's required."

### 6. The pipeline's first run found real problems (M1, PR #63)
- **Situation:** I'd pinned the base image by digest that morning, so it felt "current."
- **Result:** first container scan: 7 HIGH CVEs in OpenSSL and zstd with Debian fixes available. Pinning gives
  reproducibility, not freshness.
- **Action:** apply OS security updates in the runtime stage; the tradeoff (less reproducible builds vs. hours instead
  of weeks of patch latency) is in the Dockerfile and ADR 0005.
- **Takeaway line:** "A digest pin tells you exactly what you shipped. It doesn't tell you it's safe. That's what the weekly rescan is for."

### 7. Tuning a false positive the right way (M1, PR #63)
- **Situation:** gitleaks flagged `Bearer local-test` in a README curl example, a placeholder, not a secret.
- **Action:** ignored that **one finding** by its fingerprint (commit:file:rule:line) in `.gitleaksignore` with a
  written reason, and changed the README to use `$API_TOKEN` so the pattern doesn't come back.
- **Not done:** disabling the `curl-auth-header` rule, or allowlisting all of README.md. Either would hide real leaks.
- **Takeaway line:** "Suppress the finding, never the rule, and leave a paper trail."

### 8. Gates that block on what matters (M1, ADR 0005)
- Block: Semgrep ERROR; Trivy HIGH/CRITICAL **with a fix**; any secret. Report everything else as SARIF.
- On the break-it branch the old base image had **96** HIGH/CRITICAL OS findings; the dependency scan had exactly one,
  with a one-line fix (`PyYAML 5.4`). The gate's message tells the developer the fixed version.
- **Takeaway line:** "If the gate blocks on things developers can't fix, they'll get it disabled. Unfixed CVEs are
  tracked centrally and rescanned weekly. They're visible, just not blocking."

### 9. Green CI isn't the same as safe to merge (M1, Dependabot #3 → #67)
- **Situation:** Dependabot proposed gunicorn 23 → 27, a major upgrade of the production web server. All 8 checks were green.
- **Insight:** the unit tests use Flask's test client, so **gunicorn never ran in CI**. Green meant "the scanners are
  happy", not "the server works".
- **Action:** smoke-tested by hand, merged, then closed the gap: CI now starts the real image in prod mode and asserts
  health, auth (401/200), non-root UID, and fail-closed startup.
- **Takeaway line:** "Before you auto-merge anything, know what your checks actually exercise. That smoke test is the
  prerequisite for auto-merging patch updates safely."

### 10. Triage decisions on real dependency PRs (M1)
- Security patch (flask 3.1.3) → merge. Dev-only major with a CVE fix (pytest 9) → merge on green tests.
  Runtime major (gunicorn 27) → verify behavior first. Python 3.12 → 3.15 base → close, deliberate upgrade later.
- **Takeaway line:** "Same bot, four different decisions. The rules are written down, so they can eventually be automated."

### 11. Fix the template, not 40 repos (M2, PR #71, ADR 0006)
- **Situation:** the security pipeline lived in one service's workflow. Every new service would copy it, and copies drift:
  different scanner versions, different gates, fixes that land in one repo and never reach the others.
- **Task:** make the pipeline something services *call*, not copy, without giving up control of the gate.
- **Action:** moved scanners, pinned versions and gates into a reusable workflow (`workflow_call`). The service keeps
  only triggers, its own tests and a smoke-test script. Kept the inputs small on purpose: gate thresholds are **not**
  inputs, because every input is a way to weaken the gate. Callers pin a commit SHA; Dependabot delivers new versions
  as PRs that the new pipeline itself tests.
- **Result:** the caller went from 185 lines to 48. I proved the gate survived the refactor by planting a CRITICAL CVE:
  two jobs failed and the PR was blocked (#72).
- **Takeaway line:** "Central ownership of the gate, local ownership of the tests. A scanner upgrade is one change
  plus a bot PR per repo, not 40 hand-written PRs."

### 12. Renaming a check broke the merge gate, on purpose and in order (M2, PR #71)
- **Situation:** jobs inside a called workflow are reported as `caller-job / job`, so every required check got renamed.
- **What happened:** all checks green, PR still `BLOCKED`: the ruleset waited for `sast (semgrep)`, a name that would
  never report again.
- **Action:** predicted it, confirmed it, then rolled out in order: run the new pipeline on the PR → read the real
  check names from the API → update the ruleset file → apply it → verify the live contexts → merge.
- **Takeaway line:** "Required check names are an API. Changing one is a breaking change for every open PR, so it
  gets a rollout plan, not a surprise."

### 13. The smoke test passed, and the logs still had an error in them (M2, PR #71 → #73)
- **Situation:** running the smoke script locally instead of only in CI.
- **Found two things CI was hiding:** (1) `set -x` printed the bearer token. The CI log happened to show `***`, so it
  looked fine there. (2) gunicorn 27 logged `[ERROR] Control server error: Permission denied: '/home/app'`.
  gunicorn 25.1 had added a **runtime control socket, on by default** (adjust workers, reload, shut down). Our non-root
  user has no home directory, so it failed, and the server ran anyway.
- **Action:** token passed via stdin with tracing off (0 occurrences after). The control socket is disabled explicitly
  (`--no-control-socket`, #73), and the smoke test now fails on server `[ERROR]` lines (shown red first, then green).
- **Takeaway line:** "A major upgrade quietly added a management interface. Our hardening blocked it by accident.
  I'd rather block it on purpose, and have a test that notices the next time."

### 14. A new service is secure on day one, and the template is tested like code (M2, PR #75, ADR 0007)
- **Situation:** new services were going to be "copy payroll-api, delete the business code". That's how services
  inherit half the controls and none of the reasoning.
- **Action:** a cookiecutter template that renders the app security defaults, hardened image, pinned pipeline call,
  Dependabot, CODEOWNERS, ruleset and inherited ADRs. Then a required CI check that renders it on every PR and
  runs the *generated* service's tests, linters, Semgrep, image build and smoke test.
- **Split:** the template holds what a service owns and may change; the reusable workflow holds what must stay
  central. Copies drift; calls don't.
- **Takeaway line:** "A template that renders a broken or insecure service is worse than no template, so the
  template has its own CI, and that CI is a merge gate."

### 15. My input validator was itself injectable (M2, PR #75)
- **What happened:** the cookiecutter hook validating the service name pasted the inputs into Python string
  literals. An input with a `"` could break out and run code inside the validator.
- **Fix:** render the values with `jsonify` (a properly escaped literal), then allow-list each input by regex.
  Break-it: a quote-breakout payload was rejected and wrote nothing; `../escaped` rejected and cleaned up;
  a tag passed where a SHA is required was rejected.
- **Nuance:** cookiecutter creates the output directory *before* the hook runs. It cleans up on failure, but if a
  portal ever runs templates for users, validate before calling cookiecutter.
- **Takeaway line:** "Every place user input is rendered into code is an injection sink, including the code that
  checks the input. Same lesson as `${{ }}` in GitHub Actions `run:` steps."

### 16. The Security tab had findings nobody read (M2, Semgrep alerts #247–249)
- **What happened:** Semgrep flagged `dependabot-missing-cooldown`. Those alerts had been open since M1. WARNING
  severity, so non-blocking by design, sitting next to ~20 other open alerts.
- **Why it mattered:** I cooled down scanner binaries for 2 weeks but let Dependabot propose same-day releases.
  That's an inconsistent supply-chain policy, and the template was about to copy it into every new service.
- **Action:** `cooldown: { default-days: 7 }` on every Dependabot entry. Security updates aren't delayed by it.
- **Takeaway line:** "Report-don't-block only works if someone reads the report. That's why findings need routing
  to owners with SLAs (M8), not just a Security tab."

### 17. Settings as code drifted anyway, and I was the cause (M2, PR #71 → #75)
- **Situation:** the ruleset lives in git and is applied by a script, specifically so live settings can't drift from code.
- **What happened:** in #71 I changed the required check names and applied them live, then made a break-it branch and
  committed with `git commit -am`. The ruleset change went into the throwaway commit. Live was right, git was wrong.
  An hour later, #75 re-applied the file from git, and every PR was blocked. The template had also copied the stale
  file, so every new service would have been born unmergeable.
- **How I found the cause:** `git log -- .github/rulesets/main.json` (no commit since #64), then `git reflog` showed
  the sequence.
- **Action:** fixed both files, then made the class of bug impossible to merge: a script derives the check names the
  workflows actually produce and fails if the ruleset requires one nobody reports or misses one. Tested against the
  stale file: it fails with the exact errors. Opened #77 for live-vs-file drift detection.
- **Takeaway line:** "Settings as code only works if the apply step runs from what's merged. Mine ran from my
  working copy. Now there's a test for the file, and the next step is a drift check on the live state."
- **Why tell this one:** it shows root-cause analysis, owning a mistake, and fixing the class of bug, not just the instance.

### 18. Same pipeline, new language, new repo: zero changes (M2 #19, scastellani/ledger-api)
- **Situation:** "reusable" was a design claim with one caller.
- **Action:** a Go template (stdlib only, distroless), then generated `ledger-api` from GitHub and pushed it as a new
  repo. Its CI calls the pipeline by pinned SHA.
- **Result:** first run green on all 6 jobs, with no pipeline changes. SARIF landed in the new repo's own Security tab.
  The image is 17.4 MB with **0** Trivy findings, against dozens on the Debian-based Python image.
- **Takeaway line:** "The platform owns the gate, the service owns its language. Go adds govulncheck in its own
  workflow; everything shared came from one pinned line."

### 19. Presence vs. reachability, shown on one PR (ledger-api PR #1)
- Planted `golang.org/x/net v0.17.0`, calling only `html.EscapeString`: Trivy blocked on 9 HIGH, govulncheck
  passed (0 of 21 known vulns reachable), and Trivy *image* passed because the linker dropped x/net from the binary.
- Then called `html.Parse`: govulncheck failed with a call trace to the exact line.
- **Takeaway line:** "Presence tells you what to upgrade eventually; reachability tells you what's urgent. I gate on
  both, and use reachability to prioritize and to justify a time-boxed exception, never to skip the upgrade."

### 20. A false positive hid a real DoS (PR #78, code scanning #810)
- Semgrep flagged an XSS on the `/metrics` write. It was false (text/plain + nosniff), and the ruleset wouldn't let
  me merge until the review thread was resolved, so I had to actually look.
- On the same line: the metric's `method` label came from the client. 200 junk methods → 202 series in Go, 85 in
  the Python service, never freed. Memory growth inside the service, and cardinality explosion in Prometheus.
- Fixed in the template with a test that fails without the fix; the Python rollout is #20.
- **Takeaway line:** "Triaging a false positive is still reading the code. Dismiss the finding, keep looking."

### 21. Fix the template, roll it out to existing services (M2 #20, PR #80, ADR 0009)
- **Situation:** three fixes found while building the Go service needed to reach payroll-api, both templates and
  ledger-api. A template is a one-time copy, so editing it alone fixes only future services.
- **Action:** fixed centrally with tests red first. Writing those tests exposed a fourth bug: `Bearer é` crashed with
  a 500 (`hmac.compare_digest` raises on non-ASCII str). Then gave services provenance: `.cruft.json` records the
  template commit and inputs, and `cruft update` re-renders old and new template versions and 3-way merges the
  difference. A script finds services by a `golden-path` topic, reports who's behind, and opens one PR per service.
- **Proof before trusting it:** linked ledger-api at the commit it came from, then `cruft diff --exit-code` = 0, so the
  recorded inputs reproduce it exactly. The rehearsed update touched exactly the 3 intended files.
- **Takeaway line:** "The platform opens the PR; the service's CI tests it; the service team merges it. That scales to
  40 repos without anyone pushing to someone else's main."
- **What the rollout exposed:** after the update merged, the alert I expected to close stayed open. The SARIF still
  carried the suppressed finding (`suppressions: [{state: accepted}]`), and code scanning ignores that. I'd verified the
  suppression with Semgrep's JSON output, but CI uploads SARIF. So the pipeline got a fix (pipeline-v1.1.0), and the
  pin bump rolled out through the same PR mechanism, with the stored inputs updated.
- **Second takeaway:** "Verify with the same artifact the system consumes. JSON said 0 findings; the SARIF GitHub
  ingested said 1."

### 22. Diagnosing a CI platform outage before the status page did (M2 #20)
- **What happened:** PR events produced no runs, then runs ended in `startup_failure`.
- **How I narrowed it:** ruled out the workflow reference (same pipeline SHA as passing runs). Control 1: re-ran a
  previously green run with identical code → failed. Control 2: dispatched a workflow in a *different* repo → failed.
  So it was account-wide, not our change. GitHub declared an Actions major outage about 15 minutes after our first failure.
- **Decision:** nothing was urgent, so I didn't break glass. I wrote the runbook for when something is: lift only
  the required-checks rule, merge via PR, re-apply the ruleset from git immediately, verify after recovery.
- **Takeaway line:** "No-bypass gates have a cost: when CI is down, nothing ships. You need a written, logged,
  minimal break-glass path, and the discipline not to use it when you don't need to."

### 23. Two IaC scanners, and what neither catches (M3 #21, ADR 0010)
- **Situation:** payroll infrastructure was about to arrive as Terraform. Which scanner, and what should block?
- **Action:** planted violations first, then compared. Trivy missed the bucket policy with `Principal: "*"` (the
  thing that actually makes the bucket public). Checkov caught it, but Checkov OSS has no severities. Neither caught
  the API port open to `0.0.0.0/0`: both only know SSH/RDP. So: Trivy gates on HIGH/CRITICAL, Checkov gates only on
  a named list of checks Trivy misses, the noise is skipped centrally with reasons, and our own network rule
  goes to Rego (#23).
- **Break-it caught a bug:** the gate went red, but none of Trivy's 9 findings showed up on the PR. Trivy wrote file
  paths relative to the scanned folder, so code scanning pinned the alerts to a file that doesn't exist. I fixed
  the paths before upload: 9 Trivy threads appeared, and code scanning's own check went red too.
- **Takeaway line:** "Scanners catch famous mistakes. Your org's own rule ('nothing public except via the load
  balancer') needs your own policy. And test the whole path to the developer, not just the exit code."

### 24. Make the secure path the easy path: an S3 module (M3 #22, ADR 0011)
- **Action:** one module, two inputs (name, log bucket), no switches to turn off the defaults: access block, no ACLs,
  TLS-only policy, versioning, mandatory access logging, a customer-managed key with rotation. Tested with
  `terraform test` against a mocked AWS provider, so CI proves it with no credentials and no cost.
- **What testing found:** `terraform validate` accepted a data bucket with no logging; the rule lives in an input
  validation that only a plan evaluates. So root configs get a mocked plan test too. And one real AWS constraint
  shaped the design: log buckets can't use SSE-KMS, so the "log bucket" variant is SSE-S3 with that exception
  suppressed in code, with the reason.
- **Takeaway line:** "Scanners tell you what's wrong after you wrote it. A paved-road module means you never wrote
  it. The scanner then mostly confirms the module is in use."

### 25. Policy as code on the plan, not the code (M3 #23, ADR 0012)
- **Situation:** both scanners missed a payroll API port open to the internet. Our rule is simple: nothing is
  reachable from the internet, and no bucket is public.
- **Action:** Rego (conftest) on `terraform show -json`, which has the values modules compute. Planted fixture: 7
  violations caught, including port 8000. The real config passes, and I checked the pass wasn't vacuous (the bucket
  policies were actually readable in the plan). CI requires the fixture to keep failing, so the policy can't quietly regress.
- **The interesting part:** in the plan, the naive bucket policy is "known after apply": it references the
  bucket's ARN. A policy engine can't judge what it can't see, so the policy denies unknowns (fail closed), and the
  module builds its ARN from the name so its policy is checkable.
- **Constraint handled:** no AWS account yet, so plans run offline (dummy credentials, provider skip flags, no data
  sources). M4 swaps in a real plan through OIDC; the policies don't change.
- **Takeaway line:** "Scanners know famous mistakes; Rego encodes *your* rules. Run it on the plan, and fail closed
  on what the plan can't tell you."

---

## Questions to expect

### Foundation / containers
- **Why a fixed numeric UID instead of a named user?** Kubernetes `runAsNonRoot` can only verify a numeric UID.
- **Why crash in prod without a secret instead of defaulting?** Fail closed: a loud startup failure beats silently running with a known token.
- **What goes in security logs, and what never does?** Who/what/when/where (request_id, actor, source_ip, path, status). Never tokens, auth headers, bodies, or PII beyond IDs.
- **Push protection vs. gitleaks in CI vs. pre-commit?** Pre-commit catches it on the laptop (but can be skipped); push protection blocks at GitHub for known patterns; CI gitleaks catches custom patterns and gives a SARIF record. Layers, because each one can be bypassed or missed alone.
- **Why pin by digest? Doesn't that go stale?** Tags are mutable; a digest is the exact bytes. Dependabot bumps the digest, so you get updates *through review* instead of silently.

### Repo guardrails
- **Branch protection vs. rulesets?** Rulesets layer (several can apply), target branches/repos by pattern, can be set org-wide, have an *evaluate* (dry-run) mode, and are visible to anyone with read access.
- **No bypass even for admins: what's break-glass?** Change the ruleset through a PR, or an org owner edits it with the audit log as the record, then reverts. Break-glass should be rare, logged, and annoying.
- **Why not require status checks on day one?** A required check that never runs blocks every merge. Add them once they exist and are stable.
- **How would you roll this out to 200 repos?** Org-level ruleset in **evaluate** mode → read rule insights → fix the outliers → **active**. Same audit-then-enforce pattern as Kyverno.
- **How do you detect drift?** A scheduled job diffs live settings against the files in git and alerts or reapplies.
- **Solo vs. team approvals?** Solo: 0 approvals (you can't approve your own PR); the guardrail is PR + checks. Team: 1 approval + CODEOWNERS review on security-sensitive paths.

### CI security pipeline
- **Why report everything but block on little?** Blocking is for things the developer can and should fix now. Everything
  else goes to the Security tab for central triage. Noise in the gate destroys trust in the gate.
- **Why `--ignore-unfixed`? Isn't that hiding CRITICALs?** They still appear in SARIF and the Security tab; they just
  don't block a PR the developer can't fix. The weekly scheduled scan catches the day a fix ships.
- **Why upload SARIF with `if: always()`?** The gate step fails the job; without `always()` the findings that explain
  the failure never reach the Security tab.
- **Why `permissions: {}` at the top?** The default token can be write-all. Each job declares only what it needs
  (`contents: read`, `security-events: write`), so a compromised step steals a token that can't push code.
- **Why pin actions by SHA instead of tag?** Tags are mutable, as the March 2026 trivy-action compromise showed.
  A SHA is immutable. Dependabot updates SHAs and keeps the version in a comment.
- **You download tool binaries. How do you trust them?** Version pinned + SHA-256 stored in the workflow (not fetched
  from the same release, since a compromised release ships a matching checksum), verified with `sha256sum -c`.
  Plus a ~2-week cooldown before adopting new releases.
- **Why bind required checks to `integration_id`?** Without it, anything with `statuses: write` could post a passing
  status named "sast (semgrep)". Binding to the GitHub Actions app means only a real Actions run satisfies it.
- **Why scan full git history for secrets?** A secret deleted in a later commit is still in history and still leaked.
  The fix is rotation, not deletion.
- **Why also run on a schedule?** New CVEs are published against code that hasn't changed. Without a rescan, a quiet repo looks clean forever.
- **How fast is it, and why does that matter?** ~40s, parallel jobs. A slow gate becomes the reason people skip it.

### Golden path / reusable workflows
- **Reusable workflow vs. composite action vs. template repo?** A composite action is a set of *steps* inside the
  caller's job, so the caller still owns jobs, permissions and runners. A reusable workflow is whole *jobs* the platform
  owns, including permissions and timeouts. A template repo is a one-time copy: good for a starting point, but it
  drifts. I use a template for the skeleton (M2 #18) and a reusable workflow for anything that must stay central.
- **Pin the reusable workflow, or float on `@main`?** Pin a SHA. Floating gives instant rollout, but one bad commit
  breaks every repo at once, and anyone who can push to `main` runs code in everyone's CI. Pinning plus Dependabot
  gives you rollout by PR, tested by the new version itself.
- **Then how do you make sure fixes actually land everywhere?** Measure adoption (which version each repo is on) as a
  coverage metric (M12) and chase the laggards. At org scale, an org ruleset can *require* the workflow on every repo.
- **What do callers get to configure?** As little as possible: image name, build context, a smoke script. Thresholds
  aren't inputs. Every knob you expose is a way to turn the gate off.
- **Permissions in a reusable workflow?** The caller's job grants the ceiling; the called jobs can only narrow it. No
  `secrets: inherit`: the pipeline needs only the job token.
- **Script injection?** Never put `${{ inputs.x }}` or `${{ github.event.* }}` directly into `run:`. Pass them through
  `env:` and quote them, so they're data rather than shell code.
- **What breaks when you move jobs into a reusable workflow?** The check names (`caller / job`), and with them every
  required-check rule. Update the rules in the same rollout, and rebase open PRs.

- **Template vs. reusable workflow: what goes where?** Template: what each service owns and will change (app code,
  Dockerfile, tests, smoke script). Reusable workflow: what must stay identical everywhere (scanners, gates). A
  template copy drifts the day it's generated, so nothing central belongs in it.
- **How do you know the template works?** CI renders it on every PR and runs the generated service's own tests,
  linters, SAST, image build and smoke test. It's a required check.
- **How do template fixes reach existing services?** They don't automatically. The pipeline part reaches them by a
  SHA bump (Dependabot). For the copied parts, run a rollout: open PRs to each service (M2 #20), or use a tool like
  cruft that tracks the template version and diffs updates.
- **How do you keep required checks in sync with workflows?** Derive them, don't hand-maintain them: a script reads the
  workflows (including `<job> / <called job>` names from reusable workflows) and fails CI if the ruleset requires a
  check nobody reports (blocks every merge) or omits one (not enforced).
- **How do template fixes reach existing services?** Provenance + PRs. Each service records its template commit
  (`.cruft.json`); `cruft update` applies the template diff as a 3-way merge; a script opens a PR per service, found
  by a repo topic, and reports who's behind. Conflicts open as draft PRs: that's a conversation, not a force-push.
- **Where do you suppress a false positive?** In code (`nosemgrep: <rule>` + reason), not by dismissing alerts.
  Alerts are per repo; code suppressions ship with the template, get reviewed, and can be audited with `--disable-nosem`.
- **Your gate has no bypass. What happens when CI is down?** Nothing merges. Break-glass: confirm the platform is down
  (status page + a control re-run), open a ticket with a second approver, lift *only* the required-checks rule, merge
  via PR, re-apply the ruleset from git immediately, re-run CI after recovery. Never delete the ruleset or add a
  standing bypass.
- **Trivy or Checkov for Terraform?** Both, with different jobs. Trivy has severities, so it drives the severity gate.
  Checkov finds more (it caught a public bucket policy Trivy missed) but OSS has no severities, so it blocks only on a
  short named list of checks Trivy misses. Neither knows your network policy: write that in Rego on the plan JSON.
- **How do you keep IaC scanning from drowning teams?** Skip list owned centrally, each entry with a reason; block
  only on what matters; everything else is a visible finding, not a red build. Measure the noise before tuning more.
- **How do you test Terraform without an AWS account?** `terraform test` with `mock_provider`: assertions on the
  planned/applied values, `expect_failures` for the guardrails, zero credentials. It proves the code's intent, not
  the cloud's behavior (e.g. it can't prove log delivery works with the bucket policy): that needs a sandbox apply.
- **Is `terraform validate` enough in CI?** No: it skipped an input validation that a plan caught. Run a mocked plan.
- **Why run OPA on the plan JSON instead of the .tf files?** The plan has the computed values (modules, variables,
  `for_each`). But it also has unknowns: decide what to do with them. I deny unknowns that decide exposure.
- **How do you stop a policy from silently regressing?** Unit tests for each rule, plus a fixture of planted
  violations that CI requires to keep failing, with the specific messages checked.
- **Dependabot cooldown?** Version updates wait N days after a release, because malicious or broken releases are
  usually pulled within days. Security updates aren't delayed. Same idea as a cooldown before adopting new scanner versions.
- **Can Dependabot keep a cookiecutter template current?** Not directly: `{{cookiecutter.x}}` in the directory reads as
  a glob, and the whole config is rejected, which stops *all* version updates. I keep the template's pins equal to a
  reference service that Dependabot does watch, and sync from there.

- **Why distroless?** No shell, no package manager, almost nothing to patch: 0 Trivy findings vs dozens on a
  Debian slim base. Cost: no `exec sh` debugging (use `kubectl debug` ephemeral containers), healthchecks built into the binary.
- **Trivy vs govulncheck?** Trivy: everything *present* (manifests, images, any language). govulncheck: only what's
  *reachable* in Go via the call graph, including the stdlib. Gate on presence (fixable HIGH/CRIT), triage by reachability.
- **Why does a new PR finding block merge if your gate only blocks on ERROR?** Code scanning comments on new findings
  in the diff, and the ruleset requires resolved threads. So nothing new merges *unseen*: a human resolves it (fix,
  or dismiss with a reason). Findings on `main` from scheduled scans don't get that, which is why they need routing (M8).
- **Do dismissals carry across repos?** No. Alerts are per repo. Put justified suppressions in the code
  (`// nosemgrep: rule -- reason`) so they ship with the template and get reviewed.
- **Why stdlib-only in the Go template?** Every module is supply-chain surface (and Dependabot/SCA work). Go's stdlib
  covers HTTP, JSON logging and crypto. Add dependencies deliberately.

### Dependencies / vulnerability triage
- **A medium CVE in a dev dependency vs. a low in a runtime one: which first?** Depends on reachability and exposure. A dev-only dependency that never ships is lower risk. Prioritize by: is it in prod, is the vulnerable code path reachable, is it internet-facing, is there a known exploit (CISA KEV, EPSS).
- **Why group Dependabot PRs?** One PR per package floods teams and trains them to ignore PRs. Group minor/patch; keep majors separate because they break things.
- **What do you auto-merge?** Patch updates with green tests and scans (M9). Never majors, never base-runtime upgrades.

---

## Industry events to reference

### Trivy GitHub Action compromise (March 2026)
Attackers with stolen credentials **force-pushed 76 of 77 version tags** of `aquasecurity/trivy-action` (and all 7 of
`setup-trivy`) to malicious commits that harvested CI secrets: cloud credentials, SSH keys, K8s tokens. Anyone using
`uses: aquasecurity/trivy-action@v0.x` ran the attacker's code during the ~12-hour window (Mar 19–20). The one
unaffected version was protected by GitHub's **immutable releases**. Tracked as CVE-2026-33634 / GHSA-69fq-xp46-6x23.

**What to say:** "The security scanner itself became the attack vector. That's why my workflows pin every action to a
full commit SHA, scope `permissions:` per job, and keep cloud credentials short-lived through OIDC. A stolen token
from a run is worth minutes, not months. Dependabot keeps the SHAs current, so pinning doesn't mean going stale."

Sources: [Aqua Security](https://www.aquasec.com/blog/trivy-supply-chain-attack-what-you-need-to-know/) ·
[GitHub advisory](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23) ·
[Socket](https://socket.dev/blog/trivy-under-Attack-again-github-actions-compromise)

---

## Honest caveats
- This is a lab platform, not production at scale. Say "in my lab."
- App security experience is the thin spot. Don't claim years of scanner tuning; claim what you built, measured and fixed here.
- The "delete main" rejection came from GitHub's default-branch guard, not my ruleset rule. Know the difference.
- I didn't actually run an admin-override merge (the automated agent I worked with refused, correctly). The proof is
  the API: `current_user_can_bypass: never` for an admin user, with zero bypass actors.
- `apt-get upgrade` in the Dockerfile trades reproducibility for patch speed. Be ready to defend it, or to describe the
  alternative (rebuild nightly from a fresh upstream digest, or a distroless/minimal base with fewer packages to patch).
- The golden path has two consumers (payroll-api, ledger-api), both mine. Real adoption problems (teams lagging on
  pins, wanting to opt out) haven't happened to me, so describe them as expected, not experienced.
- I named an env var `DOCKER_CONTEXT` and broke the first CI run (`no builder "." found`): the docker CLI reads that
  variable itself. Small, but a true story about why you run the pipeline before trusting it.
- Dependabot can't watch the template directory (`{{ }}` reads as a glob), so the template's pins are synced from
  payroll-api; that sync isn't automated yet (#76).
- The break-glass runbook was written during a real outage, but I didn't break glass (nothing was urgent), so it's
  undrilled. Say that.
- The template rollout has one generated service to roll out to (ledger-api). The mechanics are real; the scale isn't.
- IaC scanning so far has run on a fixture of planted violations, not on real infra (that's #22). The comparison
  table is one fixture, not a benchmark.
- The plan-time policy runs on an offline plan of a fresh account (no state, no drift) until M4 adds real AWS access.
