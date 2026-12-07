# Interview prep

Questions I should be able to answer, grouped by area. Add to this every milestone.
Practice out loud; answer with "in my lab I..." and a real receipt from the journal.

## Foundation / containers
- Why a fixed numeric UID instead of a named user? *(runAsNonRoot can only verify numeric UIDs.)*
- Why does the app crash in prod without a secret instead of using a default? *(Fail closed.)*
- What's in your logs that an incident responder needs, and what must never be logged?
- Push protection vs. gitleaks in CI vs. a pre-commit hook: where does each catch a leak, and why use all three?
- Why pin a base image by digest, and how do you keep pinned things from going stale? *(Dependabot bumps digests.)*

## The 30-second pitch (keep updating as the platform grows)
"I run a small security platform for a sample payroll service: every repo starts with a protected main,
owners for every path, dependencies that update themselves, and a non-root container configured from the
environment. Controls are added through PRs with an ADR for each decision."

## Repo guardrails
- Branch protection vs. rulesets: what's the difference? *(Rulesets: multiple can layer, can target many branches/repos by pattern, can be set org-wide, have evaluate mode for dry runs, and are readable by anyone with read access.)*
- Why no bypass actors, even for admins? What's your break-glass plan? *(A bypassed control is a suggestion. Break-glass: temporarily edit the ruleset through a PR or as an org owner, audited, then revert.)*
- Why not require status checks on day one? *(Requiring a check that never runs blocks every merge. Add checks once they exist and are stable.)*
- How would you roll this out to 200 repos? *(Org-level ruleset in evaluate mode first → review insights → active. Same audit-then-enforce pattern as Kyverno.)*
- How do you detect drift? *(Scheduled job diffs live settings against the files in git, and alerts or reapplies.)*
