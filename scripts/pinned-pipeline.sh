#!/usr/bin/env bash
# Print security-pipeline.yml as it is at the commit a service pins (its `uses: …/security-pipeline.yml@<sha>` line).
# Run from a checkout of this repo. Used so a service's required checks are compared with the jobs of the pipeline
# version it actually calls, not with this branch's (which may add a job the service doesn't get until it bumps).
# Usage: bash scripts/pinned-pipeline.sh <service dir>
set -euo pipefail
sha=$(grep -rhoE 'security-pipeline\.yml@[0-9a-f]{40}' "$1/.github/workflows" | head -1 | cut -d@ -f2)
[ -n "$sha" ] || { echo "::error::no SHA-pinned security-pipeline.yml call in $1/.github/workflows" >&2; exit 1; }
git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch -q --depth 1 origin "$sha"
echo "pinned pipeline: $sha" >&2
git show "$sha:.github/workflows/security-pipeline.yml"
