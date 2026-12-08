# Architecture Decision Records

One file per decision: what we chose, why, what it costs, and how we'd roll it out to other teams.
Write an ADR whenever you add or change a security control. Supersede old ones instead of editing history.

| # | Decision | Status |
|---|---|---|
| [0001](0001-containers-run-as-numeric-non-root-uid.md) | Containers run as a numeric non-root UID | Accepted |
| [0002](0002-config-from-environment-fail-closed.md) | Config from the environment; fail closed without secrets | Accepted |
| [0003](0003-structured-logs-telemetry-contract.md) | Structured JSON logs with a fixed field set | Accepted |
| [0004](0004-repo-settings-as-code.md) | Repo security settings as code | Accepted |
| [0005](0005-ci-security-gate-policy.md) | CI security gate policy | Accepted |
| [0006](0006-golden-path-reusable-workflow.md) | Security pipeline ships as a versioned reusable workflow | Accepted |
| [0007](0007-service-template.md) | New services start from a tested cookiecutter template | Accepted |
| [0008](0008-go-services-distroless-govulncheck.md) | Go services: static binary on distroless, govulncheck in CI | Accepted |
| [0009](0009-template-rollout-with-cruft.md) | Template fixes roll out to services as PRs, via cruft | Accepted |
| [0010](0010-iac-scanning-trivy-and-checkov.md) | Terraform is scanned by Trivy (severity gate) and Checkov (gap-filling gate) | Accepted |
| [0011](0011-secure-by-default-s3-module.md) | S3 buckets come from one secure-by-default module | Accepted |
| [0012](0012-policy-as-code-on-terraform-plan.md) | Org policy runs as Rego on the Terraform plan, offline until M4 | Accepted |

## Template
```
# NNNN: Title
- Status: Proposed | Accepted | Superseded by NNNN
- Date: YYYY-MM-DD
## Context      (what problem, what forces)
## Decision     (what we do)
## Consequences (tradeoffs, what gets harder, how we roll it out)
```
