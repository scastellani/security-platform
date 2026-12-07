# 0007: New services start from a tested cookiecutter template
- Status: Accepted
- Date: 2026-12-07

## Context
The reusable pipeline (ADR 0006) covers CI, but a new service needs much more on day one: a non-root image, config
that fails closed, structured logs, Dependabot, CODEOWNERS, a protected main, a smoke test. Copying payroll-api and
deleting the business code is how services inherit half the controls and none of the reasoning.

## Decision
`templates/python-service/` is a cookiecutter template. Generate a service with:
```bash
cruft create https://github.com/scastellani/security-platform --directory templates/python-service --checkout <commit SHA>
```
(`cruft create` runs cookiecutter and records the template version in `.cruft.json`, so fixes can roll out later: ADR 0009.)
(`templates/go-service` for Go, ADR 0008.) Check out a commit SHA: `pipeline-v1.0.0` predates the templates, and
template version tags arrive with the rollout work (#20).
**What a generated service gets:** the app security defaults (fail-closed config, constant-time token check, JSON
logs with request ID, forwarded-for off by default, `nosniff`), tests that pin those behaviors, the hardened
Dockerfile (UID 10001, digest-pinned base, `--no-control-socket`), a caller workflow pinned to the pipeline **SHA**,
Dependabot, CODEOWNERS, the ruleset as code, gitleaks pre-commit, a smoke test, and ADRs 0001–0004 recording the
inherited decisions with links back here.

**Template vs. reusable workflow:** the template is a one-time copy, so it holds only what each service must own and
may change (its code, Dockerfile, tests). Anything that must stay central (scanners, gates) is *called*, not copied.

**Inputs are untrusted.** The slug becomes a directory, a Python package, an image tag and a shell argument. A
`pre_gen_project` hook allow-lists every input by regex and refuses a tag where a SHA is required. Values are
rendered into the hook with `jsonify`. Pasted raw into quotes, a value containing `"` could inject code into the
validator itself.

**The template is tested like code.** `template.yml` (a required check, on every PR) feeds the hook bad input (path
traversal, quote breakout, tag-for-SHA) and expects a refusal, with nothing rendered. Then it renders the template
and checks for leftover Jinja, runs the generated tests, actionlint and shellcheck, Semgrep on the *rendered* code
(on the raw template, the main pipeline's Semgrep hits a syntax error in the templated workflow and only
partially parses `wsgi.py`), builds and smoke-tests the generated image, and checks that the ruleset's required checks match what the
workflows produce (`scripts/check-required-checks.py`), for both the generated service and this repo.

## Consequences
- **Copies drift.** Once generated, a service no longer follows the template. Template fixes reach existing services
  only through a rollout (M2 #20); the pipeline part reaches them through a SHA bump instead.
- **Validation runs after cookiecutter creates the output directory.** On a hook failure cookiecutter deletes the
  directory if it created it, and tests show nothing is left behind (`../escaped` included). If a portal or bot ever
  runs the template for users, validate the input *before* calling cookiecutter.
- **Duplicated pins.** The template carries its own dependency, base-image and action pins, and the template test
  carries its own Semgrep version. Dependabot **can't** watch the template: it rejects `{{cookiecutter.service_slug}}`
  as a glob, and an invalid config stops all version updates. Pins are kept equal to payroll-api's (which Dependabot
  does update) and synced by a follow-up (#76). The Semgrep version must be bumped alongside the pipeline.
- **Updating `pipeline_sha` is part of releasing the pipeline.** A new `pipeline-vX` tag also bumps the default in
  `cookiecutter.json`, or new services start on the old version.
