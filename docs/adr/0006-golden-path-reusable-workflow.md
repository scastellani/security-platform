# 0006: Security pipeline ships as a versioned reusable workflow
- Status: Accepted
- Date: 2026-12-07

## Context
The M1 pipeline (ADR 0005) lived in one service's `security.yml`. A second service would mean copying it, and by the
tenth copy every service runs a different scanner version, a different gate, and a different set of fixes. A scanner
upgrade or a gate fix would become 40 PRs written by hand.

## Decision
**Split by ownership.**
| Platform owns: `.github/workflows/security-pipeline.yml` (`on: workflow_call`) | Service owns: its caller workflow |
|---|---|
| Scanners, pinned versions + SHA-256, gate thresholds, SARIF upload | Triggers (PR, push, schedule) |
| Least-privilege `permissions:` per job | Language-specific tests |
| | An optional smoke-test script, passed in as an input |

**Interface (inputs):** `image-name`, `docker-context`, `build-image`, `smoke-test`, `semgrep-config`. Small on
purpose: every input is a way for a service to weaken the gate, so gate thresholds are **not** inputs.

**Contract for callers:**
- Call it from a job with the id `security`. Required checks are named `security / <job>`, so the id is part of the
  merge gate.
- Grant `contents: read` + `security-events: write` on that job. A called workflow can't exceed the caller's grant.
- Pass no secrets (`secrets: inherit` is never needed; the pipeline uses only the job token).

**Versioning:** tags `pipeline-vX.Y.Z` on this repo. Callers in other repos pin the **commit SHA**, with the tag in a
comment (`@<sha> # pipeline-v1.0.0`), the same rule as for third-party actions (ADR 0005). Dependabot's
`github-actions` ecosystem updates reusable-workflow refs, so a new pipeline version arrives in each service as a PR
that the new pipeline itself tests. This repo calls it by local path, so a PR that changes the pipeline is tested
by that same PR.

**Security hygiene inside the pipeline:** inputs reach shell steps only through `env:`, never through `${{ }}`
interpolation in `run:` (that's a script-injection sink).

## Consequences
- **Fix once, roll out by PR.** A scanner bump or gate fix is one change here plus a Dependabot PR per service.
  Adoption isn't instant, and some teams will lag. Track version adoption as a coverage metric (M12).
- **Rejected: floating `@main`.** Every service would get changes instantly, but one bad commit breaks every
  pipeline at once, and anyone who can push to `main` can run code in every service's CI (the trivy-action lesson).
- **Renaming a required check is a breaking change.** Moving the jobs into a called workflow renamed every check
  (`sast (semgrep)` → `security / sast (semgrep)`). The old names never reported again, so merges were blocked until
  the ruleset changed. Rollout order: run the new pipeline on a PR → read the real check names → update and apply the
  ruleset → merge. Other open PRs need a rebase to pick up the new names.
- **Not enforced yet.** A service could stop calling the pipeline. At org scale, an org ruleset that requires the
  workflow (or the `security / *` checks) on every repo closes that gap; this lab has one repo.
- **A skipped job satisfies a required check.** `build-image: false` skips the container job and GitHub treats the
  skip as passing. That's intended for repos with no image, but it's also a way to opt out, so changes to that input
  should get security review (CODEOWNERS on `.github/`).
