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
