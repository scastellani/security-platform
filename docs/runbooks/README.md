# Runbooks

How to operate each control: what it does, what an alert or failure means, and what to do about it.
Every control we ship gets a runbook. Planned: leaked secret (M5), pipeline gate failure (M1/M13),
admission policy rejection (M6), signature verification failure (M7), GuardDuty finding triage (M10).

| Runbook | When |
|---|---|
| [Break-glass merge](break-glass-merge.md) | CI platform outage blocks a merge that can't wait |
