#!/usr/bin/env bash
# Seeds the GitHub backlog: labels, milestones M0–M13, and one issue per task.
# Safe to rerun: existing labels/milestones/issues (matched by title) are skipped.
# Usage (from repo root, after `gh auth login`):  bash scripts/seed-roadmap.sh
set -euo pipefail

repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
echo "Seeding $repo"

for l in "area/ci:1d76db" "area/golden-path:0e8a16" "area/iac:5319e7" "area/aws:fbca04" \
         "area/secrets:b60205" "area/k8s:006b75" "area/supply-chain:c5def5" "area/vuln-mgmt:d93f0b" \
         "area/detection:e99695" "area/ai-review:bfdadc" "area/metrics:c2e0c6" "area/docs:0075ca" \
         "break-it:000000"; do
  gh label create "${l%%:*}" --color "${l##*:}" --force >/dev/null
done

milestones=(
  "M0 Foundation|Repo guardrails, hardened container, owners, dependency updates"
  "M1 Secure CI pipeline|SAST, SCA, secrets, container scanning → SARIF; block only on HIGH/CRITICAL"
  "M2 Golden path|Reusable workflow + service template; a second service consumes it"
  "M3 IaC policy|Terraform scanning, secure-by-default modules, Rego on the plan"
  "M4 AWS identity|OIDC, least privilege, eliminate long-lived keys"
  "M5 Secrets management|Secrets Manager, External Secrets, leaked-secret runbook"
  "M6 Kubernetes policy|Kyverno audit → enforce"
  "M7 Supply chain|SBOM, keyless signing, SLSA provenance, verify at admission"
  "M8 Vuln management|Normalize, dedupe, route to owners, track SLAs in issues"
  "M9 Auto-remediation|Findings become fixes automatically, with a safe blast radius"
  "M10 Posture & telemetry|CloudTrail, GuardDuty, Security Hub, telemetry contract for D&R"
  "M11 AI security review|AI PR review with guardrails and a measured false-positive rate"
  "M12 Security metrics|MTTR, mean time to patch, scan coverage, secrets findings"
  "M13 Enablement|Secure dev standard, build-failure docs, threat model"
)
existing_ms=$(gh api "repos/$repo/milestones?state=all&per_page=100" -q '.[].title')
for m in "${milestones[@]}"; do
  t="${m%%|*}"
  grep -Fxq "$t" <<<"$existing_ms" || gh api "repos/$repo/milestones" -f title="$t" -f description="${m#*|}" >/dev/null
done

existing_issues=$(gh issue list --state all --limit 500 --json title -q '.[].title')
issue() { # milestone | labels | title | body
  local ms="$1" labels="$2" title="$3" body="$4"
  if grep -Fxq "$title" <<<"$existing_issues"; then echo "skip: $title"; return; fi
  gh issue create --title "$title" --milestone "$ms" --label "$labels" --body "$body" >/dev/null
  echo "created: $title"
}

# ---------- M0 ----------
issue "M0 Foundation" "area/ci" "Ruleset on main: require PR + status checks, block force-push and deletion" \
  "Settings → Rules. Solo repo: set required approvals to 0 (you can't approve your own PR); the guardrail is PR + required checks. In a team you'd require 1 approval + CODEOWNERS review. Then try a force-push and save the rejection to the journal."
issue "M0 Foundation" "area/secrets" "Enable secret scanning push protection and Dependabot alerts" \
  "Settings → Code security. Free on public repos."
issue "M0 Foundation" "area/docs" "Review CODEOWNERS ownership map" \
  "Personal account: all paths are @scastellani. Move to org teams if the repo moves into an org. M8 routes findings with this file."
issue "M0 Foundation" "area/supply-chain" "Pin python base image by digest" \
  "Both FROM lines. Confirm Dependabot opens digest-bump PRs."
issue "M0 Foundation" "area/detection" "Trust X-Forwarded-For only from the load balancer (ProxyFix)" \
  "Follow-up from ADR 0003: source_ip is the proxy's IP once deployed."

# ---------- M1 ----------
issue "M1 Secure CI pipeline" "area/ci" "SAST: Semgrep with SARIF upload" "semgrep scan --config p/default --sarif; upload with if: always()."
issue "M1 Secure CI pipeline" "area/ci" "SCA: Trivy fs, fail on HIGH/CRITICAL" "Report everything, block only on HIGH/CRITICAL."
issue "M1 Secure CI pipeline" "area/ci,area/secrets" "Secrets: gitleaks CLI in CI + pre-commit hook" "CLI, not the Action (needs a license for org repos)."
issue "M1 Secure CI pipeline" "area/ci" "Container: Trivy image scan of the built image" "Scan by digest of the image built in the same run."
issue "M1 Secure CI pipeline" "area/ci" "Risk-acceptance baseline (.trivyignore with reasons + expiry)" "Every ignore has: why, who accepted it, review date."
issue "M1 Secure CI pipeline" "area/ci,area/supply-chain" "Harden the workflow: SHA-pinned actions, per-job permissions, <5 min" "Measure duration before and after."
issue "M1 Secure CI pipeline" "break-it" "Plant a fake AWS key, a CVE'd dependency, a vulnerable base image" "Capture the failing → passing runs for the journal."

# ---------- M2 ----------
issue "M2 Golden path" "area/golden-path" "Extract the pipeline into a reusable workflow (workflow_call)" "Versioned with tags; consumers pin a version."
issue "M2 Golden path" "area/golden-path" "Service template (cookiecutter) with pipeline, Dockerfile, CODEOWNERS, ADR stubs" "New service secure on day one."
issue "M2 Golden path" "area/golden-path" "Second service in Go generated from the template" "Proves the template is language-agnostic; gives M12 coverage something to measure."
issue "M2 Golden path" "area/golden-path,break-it" "Ship a fix to the template and roll it out to all services" "'Fix the template, not 40 repos.'"

# ---------- M3 ----------
issue "M3 IaC policy" "area/iac" "Terraform scanning in CI: Trivy config + Checkov" "Compare what each catches; note overlap and noise."
issue "M3 IaC policy" "area/iac" "Secure-by-default S3 module (encryption, public access block, logging)" "The compliant path is the easy one."
issue "M3 IaC policy" "area/iac,break-it" "Rego policy on plan JSON: no public S3, no 0.0.0.0/0 ingress" "conftest test plan.json. Plant a violation first."

# ---------- M4 ----------
issue "M4 AWS identity" "area/aws" "Fresh AWS account with billing alarm and MFA on root" "Do this before anything else in AWS."
issue "M4 AWS identity" "area/aws" "GitHub OIDC role scoped to repo + branch" "Trust policy with aud + sub conditions; no repo:ORG/* wildcards."
issue "M4 AWS identity" "area/aws" "Least-privilege policy generated with IAM Access Analyzer" "From CloudTrail activity of real pipeline runs."
issue "M4 AWS identity" "area/aws,area/secrets" "Long-lived access key inventory script" "Credential report → age, last used, owner → elimination plan."

# ---------- M5 ----------
issue "M5 Secrets management" "area/secrets,area/aws" "API_TOKEN in AWS Secrets Manager with rotation" ""
issue "M5 Secrets management" "area/secrets,area/k8s" "External Secrets Operator syncs the secret into kind" "App code unchanged (ADR 0002)."
issue "M5 Secrets management" "area/secrets,area/docs,break-it" "Leaked-secret runbook + drill" "Rotate → revoke → purge history. Time the drill."

# ---------- M6 ----------
issue "M6 Kubernetes policy" "area/k8s" "kind cluster + payroll-api manifests (probes, limits, securityContext)" ""
issue "M6 Kubernetes policy" "area/k8s" "Kyverno baseline policies in Audit; read PolicyReports" "Disallow privileged, require limits, runAsNonRoot."
issue "M6 Kubernetes policy" "area/k8s,break-it" "Switch to Enforce; bad-pod.yaml rejected" "Write the rollout plan as an ADR."

# ---------- M7 ----------
issue "M7 Supply chain" "area/supply-chain" "SBOM with Syft, attached as a cosign attestation" "By digest, not tag."
issue "M7 Supply chain" "area/supply-chain" "Keyless cosign signing in CI (id-token: write)" ""
issue "M7 Supply chain" "area/supply-chain" "SLSA build provenance with actions/attest-build-provenance" "Verify with gh attestation verify."
issue "M7 Supply chain" "area/supply-chain,area/k8s,break-it" "Kyverno verifyImages checks signer identity at admission" "Unsigned image → rejected."

# ---------- M8 ----------
issue "M8 Vuln management" "area/vuln-mgmt" "vulnrouter: normalize SARIF + Trivy JSON into one finding model" "Python, with tests."
issue "M8 Vuln management" "area/vuln-mgmt" "Fingerprint-based dedupe across scanners and runs" ""
issue "M8 Vuln management" "area/vuln-mgmt" "Route findings to owners via CODEOWNERS → GitHub issues" "Idempotent: update, don't duplicate; auto-close when fixed."
issue "M8 Vuln management" "area/vuln-mgmt" "Severity SLAs (Crit 7d / High 30d) with due dates and breach labels" ""

# ---------- M9 ----------
issue "M9 Auto-remediation" "area/vuln-mgmt" "Dependabot patch auto-merge when all checks pass" "Document what is NOT auto-merged and why."
issue "M9 Auto-remediation" "area/vuln-mgmt" "Fix-PR bot from Trivy FixedVersion" "Findings → PRs: the same loop agentic pentest output would feed."
issue "M9 Auto-remediation" "area/aws,area/detection" "EventBridge + Lambda re-applies S3 public access block" "Discuss blast radius in an ADR."

# ---------- M10 ----------
issue "M10 Posture & telemetry" "area/aws,area/detection" "Multi-region CloudTrail to a locked-down bucket" ""
issue "M10 Posture & telemetry" "area/aws,area/detection" "GuardDuty + Security Hub FSBP trial: triage findings, then disable" "Journal what fired and why."
issue "M10 Posture & telemetry" "area/detection,area/docs" "Telemetry contract doc for Detection & Response" "Builds on ADR 0003."

# ---------- M11 ----------
issue "M11 AI security review" "area/ai-review" "AI security review on PRs, comment-only" "anthropics/claude-code-security-review."
issue "M11 AI security review" "area/ai-review,break-it" "Eval set: planted-vuln PRs + clean PRs → precision/recall" "Measure before anyone trusts it."
issue "M11 AI security review" "area/ai-review" "Guardrails: no secrets on fork PRs, avoid pull_request_target, prompt-injection notes" ""

# ---------- M12 ----------
issue "M12 Security metrics" "area/metrics" "Metrics collector: code scanning, Dependabot, secret scanning APIs" "MTTR by severity, mean time to patch, coverage, secrets findings."
issue "M12 Security metrics" "area/metrics" "Scheduled weekly metrics report" "Trend over time is the point."

# ---------- M13 ----------
issue "M13 Enablement" "area/docs" "SECURE_DEVELOPMENT.md standard" ""
issue "M13 Enablement" "area/docs,area/ci" "'Why did my build fail?' page linked from every gate" ""
issue "M13 Enablement" "area/docs" "STRIDE threat model of payroll-api" "Revisit whenever the architecture changes."

echo "Done."
