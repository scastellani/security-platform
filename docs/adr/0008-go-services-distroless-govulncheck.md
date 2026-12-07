# 0008: Go services ship as static binaries on distroless, with govulncheck in CI
- Status: Accepted
- Date: 2026-12-07

## Context
The second golden-path language (#19). Go compiles to a single static binary, so the runtime image doesn't need a
language runtime, a libc, a shell or a package manager. Go also has its own vulnerability database and a
reachability-aware scanner (govulncheck).

## Decision
- **Image:** multi-stage. `golang` builder (pinned by digest), `CGO_ENABLED=0`, `-trimpath`, then
  `gcr.io/distroless/static-debian13` (pinned by digest) with `USER 10001:10001`. No shell means no `HEALTHCHECK` via
  curl, so the binary probes itself (`/app -healthcheck`), and the smoke test reads the UID from the host (`docker top`).
- **Dependencies:** standard library only in the template (log/slog, net/http routing patterns). Every third-party
  module is supply-chain surface, so a service adds them deliberately.
- **SCA, two lenses:** the pipeline's Trivy fs reports and gates on everything *present* in `go.mod`. The service's
  own `sca (govulncheck)` job reports only what's *reachable* through the call graph, including the Go stdlib. Both
  are required checks. govulncheck is language-specific, so it lives in the caller, not the shared pipeline.
- **Secure defaults in code:** fail-closed config, constant-time auth on fixed-length hashes with the `Bearer` scheme
  required, validated request IDs, server timeouts, metric labels from a bounded set, graceful SIGTERM shutdown.

## Consequences
- 17.4 MB image, and Trivy image found **0** results on the first scan, against dozens of open alerts on the
  Debian-based Python image. Less to patch, and nothing for an attacker to `exec` into.
- No shell also means no `docker exec … sh` for debugging. Use ephemeral debug containers (`kubectl debug`) instead.
- Presence and reachability disagree on purpose (break-it, ledger-api PR #1): an unreachable vulnerable module blocks
  on Trivy and passes govulncheck. Use reachability to *prioritize* and to justify an expiring `.trivyignore` entry.
  Don't use it to skip upgrading: code paths change, and the next PR can make it reachable.
- Go's module proxy and checksum database (`sum.golang.org`) make a module version pin also a content pin, unlike
  pip without `--require-hashes`.
