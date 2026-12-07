#!/usr/bin/env bash
# Roll golden-path template changes out to services, as PRs (ADR 0009). "Fix the template, not 40 repos."
#
#   bash scripts/rollout-template.sh report                      # which template commit is each service on?
#   bash scripts/rollout-template.sh update <commit-sha> [repo]  # open a PR in each service updating it to <sha>
#   CRUFT_VARS='{"pipeline_sha": "<sha>", "pipeline_version": "pipeline-vX.Y.Z"}' bash scripts/rollout-template.sh update ...
#     also changes inputs stored in each .cruft.json. Needed for a pipeline bump: cruft re-renders with the service's
#     stored inputs, so a new default in cookiecutter.json alone never reaches existing services.
#
# Services: repos with the GitHub topic "golden-path" (set by each service's apply-repo-settings.sh), or listed.
# Each service records its template + commit in .cruft.json; `cruft update` re-renders both versions with the
# service's own inputs and applies the difference as a 3-way merge, so the service's own edits survive.
# Every change lands as a PR, tested by that service's CI. Nothing is pushed to a service's main.
set -euo pipefail
owner=$(gh api user -q .login)
platform="$owner/security-platform"
cruft=${CRUFT:-cruft}

repos() {
  if [ $# -gt 0 ]; then printf '%s\n' "$@"; return; fi
  gh search repos --owner "$owner" --topic golden-path --json fullName -q '.[].fullName'
}

cruft_field() { # repo field → value from the service's .cruft.json on its default branch; empty if there is none
  local out
  # On a 404, gh prints the error JSON to stdout: discard it rather than mistake it for a value.
  out=$(gh api "repos/$1/contents/.cruft.json" -H "Accept: application/vnd.github.raw" -q ".$2" 2>/dev/null) || return 0
  printf '%s' "$out"
}

report() {
  printf '%-32s %-14s %-10s %s\n' REPO TEMPLATE COMMIT STATUS
  for r in $(repos "$@"); do
    commit=$(cruft_field "$r" commit)
    dir=$(cruft_field "$r" directory)
    if [ -z "$commit" ]; then printf '%-32s %-14s %-10s %s\n' "$r" "-" "-" "NOT LINKED (no .cruft.json)"; continue; fi
    # Behind only if the template's own directory changed after the service's commit.
    latest=$(gh api "repos/$platform/commits?path=$dir&per_page=1" -q '.[0].sha')
    status=$(gh api "repos/$platform/compare/$commit...$latest" -q .status)
    case $status in
      identical|behind) state="up to date" ;;
      ahead) state="BEHIND: $(gh api "repos/$platform/compare/$commit...$latest" -q .ahead_by) commit(s), template now ${latest:0:7}" ;;
      *) state="unknown ($status)" ;;
    esac
    printf '%-32s %-14s %-10s %s\n' "$r" "${dir#templates/}" "${commit:0:7}" "$state"
  done
}

update() {
  target=$1; shift
  [[ $target =~ ^[0-9a-f]{40}$ ]] || { echo "target must be a full commit SHA (tags can move)" >&2; exit 1; }
  work=$(mktemp -d)
  for r in $(repos "$@"); do
    echo "=== $r"
    gh repo clone "$r" "$work/${r#*/}" -- -q
    cd "$work/${r#*/}"
    branch="template/update-${target:0:7}"
    git switch -q -c "$branch"
    vars=()
    [ -n "${CRUFT_VARS:-}" ] && vars=(--variables-to-update "$CRUFT_VARS")
    "$cruft" update --skip-apply-ask --checkout "$target" "${vars[@]}"
    if git diff --quiet && [ -z "$(git ls-files --others --exclude-standard)" ]; then
      echo "already up to date"; cd - >/dev/null; continue
    fi
    rejects=$(git ls-files --others --exclude-standard -- '*.rej')
    git add -A
    git commit -q -m "Update to golden-path template ${target:0:7}

$platform@$target"
    git push -q -u origin "$branch"
    body="Golden-path template update to [\`${target:0:7}\`](https://github.com/$platform/commit/$target), opened by \`scripts/rollout-template.sh\`.
Changes: https://github.com/$platform/compare/$(git show HEAD~1:.cruft.json | sed -n 's/.*\"commit\": \"\([0-9a-f]*\)\".*/\1/p')...$target"
    if [ -n "$rejects" ]; then
      body="$body

**Conflicts:** cruft couldn't apply part of the update. Resolve the \`.rej\` files below, delete them, then mark ready:
$rejects"
      gh pr create --draft --title "Golden-path template update (${target:0:7}): needs conflict resolution" --body "$body"
    else
      gh pr create --title "Golden-path template update (${target:0:7})" --body "$body"
    fi
    cd - >/dev/null
  done
  rm -rf "$work"
}

case ${1:-} in
  report) shift; report "$@" ;;
  update) shift; update "$@" ;;
  *) sed -n 2,11p "$0"; exit 1 ;;
esac
