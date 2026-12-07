#!/usr/bin/env bash
# Repo security settings as code. Idempotent: safe to rerun; updates rulesets in place by name.
# Usage (repo root, after `gh auth login`):  bash scripts/apply-repo-settings.sh
set -euo pipefail
repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
echo "Applying settings to $repo"

# Dependabot: alerts (find vulnerable deps) + security updates (open fix PRs automatically)
gh api -X PUT "repos/$repo/vulnerability-alerts" --silent
gh api -X PUT "repos/$repo/automated-security-fixes" --silent
echo "dependabot alerts + security updates: enabled"

# Discoverable as a golden-path service: the platform's rollout and adoption report find repos by this topic.
gh repo edit "$repo" --add-topic golden-path >/dev/null
echo "topic: golden-path"

# Rulesets: create, or update the existing one with the same name
for f in .github/rulesets/*.json; do
  name=$(sed -n 's/^  "name": "\(.*\)",$/\1/p' "$f")   # top-level name; no python/jq needed in a Go repo
  id=$(gh api "repos/$repo/rulesets" -q ".[] | select(.name==\"$name\") | .id")
  if [ -n "$id" ]; then
    gh api -X PUT "repos/$repo/rulesets/$id" --input "$f" --silent && echo "ruleset updated: $name"
  else
    gh api -X POST "repos/$repo/rulesets" --input "$f" --silent && echo "ruleset created: $name"
  fi
done
