# 0001: Containers run as a numeric non-root UID
- Status: Accepted
- Date: 2026-12-06

## Context
A process running as root inside a container is one kernel or runtime bug away from root on the node.
Kubernetes `runAsNonRoot: true` can only verify a *numeric* UID; with a named user (`USER app`) the kubelet refuses to start the pod.

## Decision
Every image creates a user with a fixed UID (`10001`) and ends with `USER 10001`. Images are multi-stage, so
compilers and pip caches never ship in the runtime layer.

## Consequences
- Works with Kyverno's `require-run-as-nonroot` (M6) with no per-service exceptions.
- Apps can't bind ports below 1024; we use 8080 and let the Service or load balancer map 80/443.
- Files the app writes must live in a directory owned by 10001 (or a mounted emptyDir).
- Rollout: baked into the golden-path template (M2), so new services comply by default.
