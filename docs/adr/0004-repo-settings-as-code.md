# 0004: Repo security settings as code
- Status: Accepted
- Date: 2026-12-06

## Context
Branch protection and security features toggled in the web UI drift silently: someone disables a rule "for a minute"
and nobody notices. There's no review, no history, and no way to apply the same baseline to the next repo.

## Decision
Rulesets live in `.github/rulesets/*.json` and are applied by `scripts/apply-repo-settings.sh` through the GitHub API.
The `main` ruleset: no deletion, no force-push, linear history, changes only through PRs with resolved review threads.
**No bypass actors**, including the admin. Required approvals are 0 because this is a solo repo (GitHub won't let
you approve your own PR); in a team this becomes 1 approval + CODEOWNERS review.

## Consequences
- A change to protection goes through a PR like any other change, and git history shows who changed it and why.
- The same files can be applied to every repo, which becomes part of the golden path in M2.
- Required status checks are **not** set yet: requiring a check that never runs blocks every merge.
  They're added in M1 once the security pipeline exists.
- Drift isn't detected automatically yet. Follow-up: a scheduled job that compares live settings to the files.
