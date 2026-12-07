# 0004: CI runs the golden-path security pipeline
- Status: Accepted (inherited from the golden path, {{ cookiecutter.pipeline_version }})
- Date: {% now 'utc', '%Y-%m-%d' %}

## Context
New services start secure by default. This decision comes from the platform; the full reasoning is in
[platform ADR 0006-golden-path-reusable-workflow.md](https://github.com/{{ cookiecutter.platform_repo }}/blob/main/docs/adr/0006-golden-path-reusable-workflow.md).

## Decision
CI calls the platform's reusable security pipeline, pinned by commit SHA. Gates follow [platform ADR 0005](https://github.com/{{ cookiecutter.platform_repo }}/blob/main/docs/adr/0005-ci-security-gate-policy.md): block on secrets, ERROR-level SAST, and HIGH/CRITICAL CVEs with a fix.

## Consequences
To change this for {{ cookiecutter.service_slug }}, write a new ADR here that supersedes this one and get a security
owner's review. Don't change it in passing.
