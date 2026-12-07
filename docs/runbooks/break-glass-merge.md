# Runbook: merging during a CI outage (break-glass)

**Why this exists.** `main` requires every security check to pass, with no bypass actors, not even admins (ADR 0004,
0005). That's the point, and it also means that when GitHub Actions is down, **nothing can merge**, not even a fix
for an active incident. On 2026-12-07 an Actions outage (`startup_failure` on every run, in every repo) blocked
all merges for this platform and ledger-api. Nothing was urgent, so we waited. This is what we'd do if something was.

## 1. Decide: break glass, or wait?
Break glass only if **all** of these are true:
- The CI platform itself is down, not your change. Confirm on [githubstatus.com](https://www.githubstatus.com) (the
  API is `https://www.githubstatus.com/api/v2/summary.json`) and with a control run: re-run a workflow that passed
  before. If that also fails, it's the platform.
- The change can't wait for recovery: an exploited vulnerability, an active incident, or a broken production deploy.
- The change is the smallest possible fix, and someone other than the author has read the diff.

Otherwise, **wait**. Outages usually last hours; a bypassed gate gets noticed only after something goes wrong.

## 2. Open the paper trail first
Open an issue titled `break-glass: <repo> <short reason>` with: the incident or CVE, the PR, who approved, and the
status-page link. In an org: one engineer requests, a second (security on-call) approves. Nobody does both.

## 3. Lift only the rule that's broken
The broken rule is "required status checks". Everything else stays: the PR requirement, no force-push, no
deletion, linear history. Edit the live ruleset, never the file in git (the file stays the source of truth):
```bash
repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
id=$(gh api "repos/$repo/rulesets" -q '.[] | select(.name=="protect-main") | .id')
python - > /tmp/breakglass.json <<'EOF'
import json
d = json.load(open(".github/rulesets/main.json"))
d["rules"] = [r for r in d["rules"] if r["type"] != "required_status_checks"]
print(json.dumps(d))
EOF
gh api -X PUT "repos/$repo/rulesets/$id" --input /tmp/breakglass.json --silent
```
**Never:** disable or delete the ruleset, add a bypass actor "for now", or push directly to `main`.

## 4. Merge the fix as a PR, then restore immediately
```bash
gh pr merge <number> --squash
bash scripts/apply-repo-settings.sh          # re-applies the file from git: required checks are back
python scripts/check-required-checks.py . .github/workflows/security-pipeline.yml   # file still matches workflows
gh api "repos/$repo/rulesets/$id" -q '[.rules[].type]'   # confirm required_status_checks is live again
```
The restore runs right after the merge, not "after the outage". Record the window (lifted at, restored at) in the issue.

## 5. After CI recovers
- Run the full pipeline on the merged commit (`gh workflow run security --ref main`). The fix is unverified
  until it passes. If anything fails, the follow-up is its own incident.
- Close the issue with: the run link, the window, and whether the bypass was needed in hindsight.

## Known gaps
- **Not drilled yet.** This was written during a real outage, but the glass wasn't broken. Drill it in a test repo.
- Nothing detects a ruleset that was lifted and never restored. Live-vs-file drift detection (#77) closes that.
- At org scale, the same change goes through an org-level ruleset, and only org owners can make it. Keep that
  list short, and alert on ruleset changes from the audit log.
