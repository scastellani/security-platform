# Security Platform Roadmap

Goal: a production-shaped security platform, built and operated over time, that maps one-to-one onto the Justworks Senior DevSecOps role.
Every milestone: **scaffold → explain the pattern and tradeoffs → you run and verify → save the receipts.**

Sample app: `payroll-api`, a small Python (Flask) service. It is the target every control runs against.

## Job description → lab coverage

| What the role says | Milestone |
|---|---|
| CI security automation: SAST, SCA, secrets, container scanning that's fast and flags what's worth fixing | M1 |
| Security built into golden-path templates (Go, Rails, Vue) | M2 |
| Supply chain: dependency mgmt, signing, SBOM, provenance | M0 (Dependabot), M7 |
| Terraform scanning + Kubernetes policy enforcement | M3, M6 |
| Eliminate long-lived credentials → short-lived federated identity | M4 |
| Secrets management patterns and tooling | M5 |
| Vuln management automation: route to owners, dedupe, track without spreadsheets | M8 |
| Coordinate remediation across Engineering (code, infra config, patching) | M8, M9 |
| Auto-remediation that turns findings into fixes (incl. agentic pentest output) | M9 |
| Cloud security posture on AWS + telemetry Detection & Response needs | M10 |
| AI-assisted security review of code changes, high signal / low false positives | M11 |
| Measure: time-to-remediate, scan coverage, secrets findings, mean time to patch | M12 |
| Adoption through documentation and developer education; advocate secure dev | M13 (and every milestone) |

## Modules

### M0: Foundation
Repo, sample app, hardened Dockerfile (multi-stage, non-root, pinned base), tests, CODEOWNERS,
repo rulesets (required checks, no force-push to main), Dependabot for pip, Docker and Actions.
*Talking point:* guardrails start at the repo: protected main, owners for every path, dependencies that update themselves.

### M1: Secure CI pipeline (from the PDF)
Semgrep (SAST), Trivy fs (SCA), gitleaks (secrets), Trivy image (container), all reported as SARIF to the Security tab.
Fail only on HIGH/CRITICAL, keep a `.trivyignore` baseline with a written reason for each accepted risk, upload SARIF with `if: always()`.
**Added:** a speed budget (parallel jobs, caching, under 5 min), a gitleaks pre-commit hook (shift left of shift left),
Actions pinned by commit SHA, `permissions:` set per job. Plant: fake AWS key, CVE'd dependency, vulnerable base image.

### M2: Golden-path template (NEW)
Turn the M1 pipeline into a **reusable workflow** (`workflow_call`) plus a **template repo** (cookiecutter), so a new service gets
the whole security pipeline in one line and inherits fixes centrally. Versioned with tags; consumers pin.
Python first, then a Go service generated from it (Vue: `npm audit` / Trivy fs + eslint-plugin-security).
*Talking point:* "fix the template, not 40 repos."

### M3: Terraform scanning + policy as code (from the PDF)
Trivy config + Checkov, Rego/conftest against the **plan JSON**, secure-by-default S3 module.

### M4: AWS least privilege + OIDC (from the PDF)
GitHub OIDC role scoped to repo + branch, Access Analyzer–generated policy, credential report.
**Added:** a Python script that inventories long-lived IAM access keys (age, last used) → an elimination plan.

### M5: Secrets management (NEW)
AWS Secrets Manager with rotation; External Secrets Operator in kind syncs into K8s; app reads config from env only.
**Leaked-secret runbook:** rotate first, then revoke, then purge history. Rewriting history alone isn't remediation.

### M6: Kubernetes admission policy (from the PDF)
kind + Kyverno: no privileged, require limits, runAsNonRoot. Audit → read PolicyReports → Enforce.

### M7: Supply chain: SBOM, signing, provenance (from the PDF, expanded)
Syft SBOM, cosign keyless sign + attest by digest, **SLSA build provenance** (`actions/attest-build-provenance`),
Kyverno `verifyImages` checks the signer identity at admission.

### M8: Vulnerability management automation (expanded from the PDF's script)
Python `vulnrouter`: ingest SARIF + Trivy JSON → normalize → fingerprint to dedupe → route via CODEOWNERS →
open, update or **auto-close** GitHub Issues with fix version, severity SLA labels (Crit 7d / High 30d), due dates.
Tracking lives in issues, not a spreadsheet. Idempotent: rerunning creates no duplicates.

### M9: Auto-remediation (NEW)
- Dependabot patch-level auto-merge when tests and scans pass.
- A bot that reads Trivy's `FixedVersion` and opens a fix PR (the model for "findings → fixes", the same loop agentic pentest output feeds).
- AWS: Security Hub/Config finding → EventBridge → Lambda that re-applies the S3 public access block.
*Tradeoff to discuss:* blast radius. What's safe to auto-fix versus what needs a human.

### M10: Cloud posture + D&R telemetry (NEW, expanded)
CloudTrail (multi-region), GuardDuty, Security Hub FSBP standard (free trials, then off).
App emits structured JSON logs with request ID, actor, action and source IP: the who/what/when/where D&R needs.
Write a "telemetry contract" doc: what Platform guarantees to Detection & Response.

### M11: AI-assisted security review (NEW)
`anthropics/claude-code-security-review` on PRs. **Guardrails:** comment-only (never blocks), diff-scoped, no secrets
on fork PRs (avoid the `pull_request_target` footgun), and measure precision against a set of planted vulns
plus known-clean PRs before anyone trusts it. Treat PR content as untrusted input (prompt injection).

### M12: Security metrics (NEW)
Python script pulls GitHub code scanning, Dependabot and secret scanning alerts via API → MTTR by severity,
mean time to patch, scan coverage (% repos on the golden path), secrets findings over time → scheduled report.

### M13: Enablement + secure-dev standard (NEW)
`SECURE_DEVELOPMENT.md`, a "why did my build fail and how do I fix it" page linked from each gate's failure message,
a STRIDE threat model of payroll-api, and an ADR for each control (why, tradeoff, rollout plan).

## How the work is run
- **Backlog:** every milestone is a GitHub Milestone, and every task is an Issue (`scripts/seed-roadmap.sh`) on a Project board.
- **Flow:** issue → branch → PR → checks → merge, exactly like a platform team.
- **Decisions:** `docs/adr/`. **Operations:** `docs/runbooks/`. **Receipts:** `docs/journal.md`. **Practice:** `docs/interview-prep.md`.

## Ongoing operations (never done)
Milestones add capability; this is the work of *running* it, and it's where the interview stories come from:
- Triage weekly Dependabot PRs and new CVEs from scheduled scans.
- Review `.trivyignore` entries past their review date: renew with a reason or fix.
- Tune noisy rules (Semgrep, Checkov, AI review) and record the false-positive rate before and after.
- Move policies from Audit to Enforce as violations reach zero.
- Upgrade scanners and pinned actions; release new golden-path versions and track adoption.
- Watch the M12 metrics trend: is median time-to-remediate actually going down?
- Add services (Go API, Vue frontend) to widen coverage and stress the golden path.

Nothing goes on the resume until it runs green.
