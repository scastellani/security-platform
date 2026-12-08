# 0011: S3 buckets come from one secure-by-default module
- Status: Accepted
- Date: 2026-12-07

## Context
Scanners (ADR 0010) catch an insecure bucket after someone writes it. The better outcome is that the easiest way to
get a bucket is already the secure one, so the scanner rarely has anything to say. Payroll exports hold PII.

## Decision
`infra/modules/s3-bucket`: callers give a `name` and an `access_log_bucket`; there are no switches to turn the
defaults off.
- Public access block: all four flags on. ACLs disabled (`BucketOwnerEnforced`): access is IAM + bucket policy only.
- Bucket policy denies any request without TLS, and is applied after the access block, so a policy mistake can't
  make the bucket public.
- Versioning on. Server access logs required for data buckets (input validation refuses a data bucket without one).
- Encryption: data buckets get their own customer-managed KMS key, rotation on, 30-day deletion window.
- `kind = "access-logs"` buckets: the destination for other buckets' logs. They use SSE-S3, because S3 server access
  log delivery doesn't support SSE-KMS on the target. They don't log to themselves (AWS-0089 suppressed in code with
  the reason). Their policy allows `logging.s3.amazonaws.com` from this account only.
- Tests: `terraform test` with a mocked AWS provider (no credentials, nothing created): the defaults, the
  refusals (no logging, bad name) and the log-bucket variant. A root config also gets a mocked plan test, because
  `terraform validate` skips input validations that a plan runs (a data bucket without logging passed validate).
- Root configs commit `.terraform.lock.hcl`; CI inits with `-lockfile=readonly` (provider checksums). Module lock
  files aren't committed: the root's lock is the one that counts.

## Consequences
- One KMS key per data bucket (~$1/month each). Per-bucket keys keep key-policy blast radius small; revisit if
  bucket count grows.
- No escape hatches: a team needing a public bucket (e.g. static website) needs a different, reviewed module.
- Not applied yet: no backend, no AWS account until M4. The scans and mocked tests prove the code, not the cloud.
- Lifecycle rules and replication stay out (skipped centrally in ADR 0010); a team that needs them adds them.
