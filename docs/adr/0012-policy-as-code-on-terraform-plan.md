# 0012: Org policy runs as Rego on the Terraform plan, offline until M4
- Status: Accepted
- Date: 2026-12-07

## Context
ADR 0010's scanners missed our own rule: neither flags a non-SSH/RDP port open to `0.0.0.0/0`, and Trivy missed a
public bucket policy. Our rules are short: **no public S3, nothing reachable from the internet**. HCL scanning
also can't see values computed by modules, `for_each` or variables; the plan JSON has them.

## Decision
- `policy/terraform/*.rego` (conftest v0.71.1, Rego v1), evaluated on `terraform show -json` of each root:
  - public access block on every bucket (per module), all four flags true;
  - no bucket policy statement `Allow` to `Principal: "*"` / `{"AWS": "*"}`;
  - no ingress from `0.0.0.0/0` or `::/0` on any port (`aws_security_group`, `aws_security_group_rule`,
    `aws_vpc_security_group_ingress_rule`); egress isn't judged here.
  - **Fail closed on unknowns:** a bucket policy or ingress list that's "known after apply" is denied, because it
    can't be checked. Modules build values that matter from inputs (the S3 module builds its ARN from the name).
- Policy unit tests (`conftest verify`, 13 tests) + CI job `policy (conftest on plan)`: every root under `infra/`
  must pass; the planted fixture (`tests/iac/naive`) must still fail with specific messages (port 8000, access
  block, unknown policy), so a policy edit that stops catching them goes red.
- **Offline plan** (`scripts/plan-json.sh`): a temporary provider override with dummy credentials and every
  validation skipped, `-refresh=false`. That only works without data sources, so `account_id` became a module input
  instead of `aws_caller_identity`.

## Consequences
- The plan is for a fresh account (no state, no refresh). It judges what the code *would create*, not drift.
  M4 (OIDC to AWS) switches CI to a real plan; the policies don't change.
- Fail-closed-on-unknown pushes module authors to make security-relevant values known at plan time. A naive
  config referencing a bucket's real ARN in its policy is denied even if the policy is fine.
- The "access block in the same module" match is per module address. Two buckets in one module would share it;
  the S3 module has one bucket per instance. Trivy's AWS-0094 also checks this.
- No exception mechanism yet. The first legitimate internet-facing thing (a load balancer) brings one, reviewed,
  scoped to that resource and ports 80/443.
- Policies live in this repo; services get them when the reusable pipeline grows a policy step (follow-up).
