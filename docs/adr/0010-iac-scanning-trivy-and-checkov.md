# 0010: Terraform is scanned by Trivy (severity gate) and Checkov (gap-filling gate)
- Status: Accepted
- Date: 2026-12-07

## Context
Infrastructure arrives in M3 (payroll exports bucket, network rules). Misconfigured IaC is one of the commonest cloud
breach causes (public buckets, world-open ports), and it's cheapest to stop in the PR that introduces it. Two
mainstream free scanners: Trivy (`trivy config`, already pinned in the pipeline for SCA and images) and Checkov.

We compared them on a fixture of planted violations (`tests/iac/naive/main.tf`: public-access block off, bucket
policy `Principal: "*"`, SSH and the API port open to `0.0.0.0/0`, egress to anywhere):

| Violation | Trivy 0.76.2 | Checkov 3.4.14 |
|---|---|---|
| Public access block off (4 flags) | HIGH ×4 | ×4 |
| Bucket policy `Principal: "*"` (the actual public read) | **missed** | CKV_AWS_70 |
| SSH from `0.0.0.0/0` | HIGH (AWS-0107) | CKV_AWS_24 |
| **API port 8000 from `0.0.0.0/0`** | **missed** | **missed** |
| Egress anywhere / no versioning / no logging / no CMK | CRITICAL / MEDIUM / LOW / HIGH | yes ×4 |
| Replication, event notifications, lifecycle, "SG not attached" | – | yes (noise here) |

- Checkov finds more, including the one finding that matters most (the policy that makes the bucket public).
- **Checkov OSS reports no severities** (every check `None`), so it can't drive a severity gate.
- **Neither catches a non-SSH/RDP port open to the world.** Generic scanners check famous ports; our policy
  ("nothing public except via the load balancer") needs our own rule. That's #23 (Rego on the plan JSON).

## Decision
- Pipeline job `iac (trivy config + checkov)`, enabled by the `iac-dir` input; skipped when empty (a skipped job
  satisfies the required check, so services without Terraform aren't blocked).
- Both tools upload SARIF (report everything); new findings become PR review threads that must be resolved.
- **Gate 1:** Trivy HIGH/CRITICAL fails the job (same rule as the other scanners, ADR 0005).
- **Gate 2:** Checkov fails only on a short, named list of checks Trivy misses (`CHECKOV_HARD_FAIL`, now
  `CKV_AWS_70`). Each addition needs a reason, like any rule change.
- Central skip list (`CHECKOV_SKIP`) with reasons: replication, event notifications and lifecycle rules don't fit
  every bucket; CKV2_AWS_5 (SG not attached) is a false positive for module-only code. A team that needs them
  turns them on locally; the platform doesn't make everyone fight them.
- Checkov runs from its image pinned by digest; Trivy reuses the version + checksum pin.

## Consequences
- Two tools, two rule sets, overlapping findings: a public-access block problem appears as both AWS-0086 and
  CKV_AWS_53 threads. Accepted for now; revisit after measuring noise on real PRs (M12).
- Trivy's IaC SARIF paths are relative to the scanned dir; the job rewrites them repo-relative, otherwise code
  scanning pins alerts to a nonexistent file and posts no PR thread (found in the break-it, PR #84).
- Static scans see the HCL, not the values computed at plan time (module outputs, `for_each`). #23 scans the plan JSON.
- Services get the job when they bump to pipeline-v1.2.0; the template check now reads the pipeline at the SHA the
  service pins (`scripts/pinned-pipeline.sh`), so adding a job here doesn't break the template's required checks.
