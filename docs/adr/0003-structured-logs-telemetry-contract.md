# 0003: Structured JSON logs with a fixed field set
- Status: Accepted
- Date: 2026-12-06

## Context
Detection & Response needs to answer who did what, when, from where, during an incident.
Free-text logs can't be queried reliably, and ad-hoc fields differ between services.

## Decision
Every request is logged as one JSON line with `ts, level, msg, request_id, method, path, status, source_ip, actor`.
`X-Request-ID` is honored when given and echoed back, so a request can be traced across services.
**Never logged:** tokens, Authorization headers, request bodies, PII beyond IDs.

## Consequences
- D&R can write detections against stable field names (formalized as the telemetry contract in M10).
- Adding a field is cheap; renaming one is a breaking change for detections, so treat it like an API.
- `source_ip` behind a load balancer: handled by `TRUSTED_PROXY_HOPS` (ProxyFix, #9). Default 0 trusts no `X-Forwarded-For`, so clients can't forge their logged IP; set it to the number of proxies in front of the app.
