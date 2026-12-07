"""Fail if a ruleset's required checks don't match the check names the workflows actually produce.

A required check nobody reports blocks every merge; a job missing from the list isn't enforced. Both happened in
this repo (PR #71 → #75), so derive the expected names from the workflows instead of trusting a hand-kept list.

Usage: python check-required-checks.py <repo-root> <path to security-pipeline.yml>
Job names: a normal job reports its `name`; a job that calls the pipeline reports "<job id> / <called job name>".
"""
import json
import pathlib
import sys

import yaml

root, pipeline = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
called = [j["name"] for j in yaml.safe_load(pipeline.read_text())["jobs"].values()]

produced = set()
for wf in (root / ".github/workflows").glob("*.yml"):
    doc = yaml.safe_load(wf.read_text())
    triggers = doc.get("on", doc.get(True))  # YAML 1.1 reads a bare `on:` key as boolean True
    if isinstance(triggers, dict) and set(triggers) == {"workflow_call"}:
        continue  # a reusable workflow reports nothing by itself; its callers do
    for job_id, job in doc["jobs"].items():
        if str(job.get("uses", "")).split("@")[0].endswith("/security-pipeline.yml"):
            produced |= {f"{job_id} / {name}" for name in called}
        else:
            produced.add(job.get("name", job_id))

ruleset = json.loads((root / ".github/rulesets/main.json").read_text())
required = {c["context"] for r in ruleset["rules"] if r["type"] == "required_status_checks"
            for c in r["parameters"]["required_status_checks"]}

never_reported = required - produced
not_required = produced - required
for name in sorted(never_reported):
    print(f"::error::required check never reported by any workflow (blocks every merge): {name}")
for name in sorted(not_required):
    print(f"::error::workflow job not in required checks (not enforced): {name}")
print(f"required={sorted(required)}")
sys.exit(1 if never_reported or not_required else 0)
