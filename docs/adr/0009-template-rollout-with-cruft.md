# 0009: Template fixes roll out to services as PRs, via cruft
- Status: Accepted
- Date: 2026-12-07

## Context
A template is a one-time copy (ADR 0007). A security fix to the template reaches new services only. Existing
services need it too, and at 40 services hand-written PRs don't happen. Before this, a generated service didn't even
record which template version it came from.

## Decision
- **Provenance:** services are created with `cruft create` (cookiecutter underneath), which writes `.cruft.json`:
  template URL, directory, commit SHA, and the inputs used. Existing services are adopted once with `cruft link` at
  the commit they were generated from, then checked with `cruft diff --exit-code` (0 = matches the template exactly).
- **Discovery:** each service's `apply-repo-settings.sh` adds the topic `golden-path`.
- **Rollout:** `scripts/rollout-template.sh update <sha>` clones each service, runs `cruft update --checkout <sha>`
  (re-renders old and new template versions with the service's own inputs and applies the difference as a 3-way
  merge), and opens a PR. If part of the update can't apply, the PR opens as a draft listing the `.rej` files.
  Targets are full SHAs, never tags or branches.
- **Adoption report:** `scripts/rollout-template.sh report` lists each service's template commit and whether the
  template's own directory has changed since.
- **Security fixes go in code, not in alerts.** Alerts and dismissals are per repo, so a justified suppression is an
  inline `nosemgrep: <rule>` with the reason, which rolls out like any other change.

## Consequences
- Each service's own CI tests the update, and its owners merge it. The platform doesn't push to anyone's `main`.
- The adoption report is the lagging-service list, and an input to M12 coverage metrics.
- Services that drift far from the template get conflicts. That's a signal to talk to the team, not to force it.
- **cruft's last release was 2024-12.** It works, but a maintenance risk is noted. The alternative is copier, which
  has updates built in but would mean rewriting the templates. Revisit if cruft breaks on a cookiecutter upgrade.
- Not automated yet: running the rollout on each template release, and auto-merging template PRs (that would need
  the M9 auto-merge rules: green checks, low-risk diff).
