# 0005: CI security gate policy
- Status: Accepted
- Date: 2026-12-06

## Context
Security gates that block on everything get bypassed, disabled, or ignored. Gates that block on nothing are just reports.
The pipeline itself is also an attack surface: in March 2026 the trivy-action tags were force-pushed to a credential stealer.

## Decision
**What runs:** Semgrep (SAST), Trivy fs (SCA), gitleaks (secrets, full history), Trivy image (container), plus unit tests.
Parallel jobs, on every PR, on push to main, and weekly (new CVEs appear in unchanged code).

**What blocks:**
| Scanner | Blocks on | Reports |
|---|---|---|
| Semgrep | `ERROR` severity | everything, as SARIF |
| Trivy fs / image | HIGH or CRITICAL **with a fix available** (`--ignore-unfixed`) | everything, including unfixed |
| gitleaks | any secret | everything |

Secrets block on anything, because a leaked credential is exploitable immediately and there's no "low severity" leak.
Unfixed CVEs don't block, because the developer can't act on them; they stay visible in the Security tab and the
weekly scan picks up the fix when it ships.

**Accepted risk:** `.trivyignore.yaml` entries need a statement (why it's safe, who accepted it, PR link) and an
`expired_at` date. Expired entries automatically stop being ignored.

**Pipeline hardening:**
- `permissions: {}` at the top; each job requests only `contents: read` (+ `security-events: write` to upload SARIF).
- Every action pinned to a full commit SHA (with the tag in a comment, so Dependabot can bump it).
- Tool binaries pinned by version **and** SHA-256 stored in the workflow, verified before running.
- ~2-week cooldown before adopting new tool releases.
- `persist-credentials: false` on checkout; jobs time out.
- SARIF uploaded with `if: always()` so findings reach the Security tab even when the gate fails.

## Consequences
- Developers see one blocking reason per failure, with a file and line (Semgrep annotations), and everything else is triaged centrally.
- `--ignore-unfixed` means a CRITICAL with no patch ships. That's a conscious tradeoff: it's tracked, not hidden,
  and the alternative (blocking until upstream ships a fix) just teaches teams to disable the gate.
- Tool upgrades need a PR that changes version + checksum together. That's slower, and that's the point.
- Next: required status checks in the ruleset; extract into a reusable workflow for the golden path (M2).
