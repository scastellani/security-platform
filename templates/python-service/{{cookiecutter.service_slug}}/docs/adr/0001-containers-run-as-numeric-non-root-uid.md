# 0001: Containers run as a numeric non-root UID
- Status: Accepted (inherited from the golden path, {{ cookiecutter.pipeline_version }})
- Date: {% now 'utc', '%Y-%m-%d' %}

## Context
New services start secure by default. This decision comes from the platform; the full reasoning is in
[platform ADR 0001-containers-run-as-numeric-non-root-uid.md](https://github.com/{{ cookiecutter.platform_repo }}/blob/main/docs/adr/0001-containers-run-as-numeric-non-root-uid.md).

## Decision
The image runs as UID 10001 (`USER 10001`), multi-stage, base pinned by digest. Kubernetes `runAsNonRoot` can verify it.

## Consequences
To change this for {{ cookiecutter.service_slug }}, write a new ADR here that supersedes this one and get a security
owner's review. Don't change it in passing.
