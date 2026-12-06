# Setup: getting the platform onto GitHub

1. Repo: **https://github.com/scastellani/security-platform** (public, because code scanning SARIF upload
   and rulesets are free on public repos). It's on a personal account, so CODEOWNERS uses `@scastellani`
   instead of teams. If you later create an org and transfer the repo, GitHub redirects the old URL.
2. `winget install GitHub.cli`, then `gh auth login` (add the `project` scope: `gh auth refresh -s project`).
3. Push:
   ```bash
   git init -b main
   git add .
   git status            # check: no .pdf, no .venv, no .env in the list
   git commit -m "Foundation: payroll-api, hardened container, CODEOWNERS, Dependabot"
   git remote add origin https://github.com/scastellani/security-platform.git
   git push -u origin main
   ```
4. Seed the backlog: `bash scripts/seed-roadmap.sh` creates labels, milestones M0–M13 and issues.
5. Create a Project board: `gh project create --owner scastellani --title "Security Platform"`, then in the
   web UI add a workflow "auto-add items from repo security-platform", and group by Milestone.
6. Work the way a real team does: pick an issue → branch → PR → checks → merge → journal entry.
