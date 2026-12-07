# 0003: Structured JSON logs with a fixed field set
- Status: Accepted (inherited from the golden path, {{ cookiecutter.pipeline_version }})
- Date: {% now 'utc', '%Y-%m-%d' %}

## Context
New services start secure by default. This decision comes from the platform; the full reasoning is in
[platform ADR 0003-structured-logs-telemetry-contract.md](https://github.com/{{ cookiecutter.platform_repo }}/blob/main/docs/adr/0003-structured-logs-telemetry-contract.md).

## Decision
Every request logs `request_id`, `method`, `path`, `status`, `source_ip`, `actor` as JSON. Never tokens, auth headers or bodies.

## Consequences
To change this for {{ cookiecutter.service_slug }}, write a new ADR here that supersedes this one and get a security
owner's review. Don't change it in passing.
