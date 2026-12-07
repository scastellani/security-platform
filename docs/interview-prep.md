# Interview prep

The study guide for this platform. Updated with every PR that produces something worth saying.
Rule: say **"in my lab / on my platform"**, and only claim what's backed by a receipt (PR, error message, journal entry).

**Contents:** [Pitch](#the-30-second-pitch) · [Stories](#stories-star-with-receipts) · [Q&A by area](#questions-to-expect) · [Industry events](#industry-events-to-reference) · [Honest caveats](#honest-caveats)

---

## The 30-second pitch
> "I'm a DevOps engineer with a security throughline: identity, MFA and Conditional Access rollouts, incident response.
> To go deeper into DevSecOps I built and operate a small security platform for a sample payroll service. Branch
> protection is code with no bypass, every change goes through a PR, dependencies are pinned and patched
> automatically, and I triage findings by real exposure, not just CVSS. I'm layering on a CI security pipeline,
> supply-chain signing, IaC and Kubernetes policy, and vulnerability routing to owners, and keeping every
> decision as an ADR."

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
