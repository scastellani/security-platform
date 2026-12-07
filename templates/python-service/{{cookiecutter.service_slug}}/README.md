# {{ cookiecutter.service_slug }}

{{ cookiecutter.description }}

Generated from the [security-platform](https://github.com/{{ cookiecutter.platform_repo }}) golden path
({{ cookiecutter.pipeline_version }}). It's secure by default; the defaults are recorded in [`docs/adr/`](docs/adr/).

## Run it
```bash
python -m venv .venv && . .venv/bin/activate
pip install -r requirements-dev.txt
pytest -q
docker build -t {{ cookiecutter.service_slug }}:dev . && IMAGE={{ cookiecutter.service_slug }}:dev bash scripts/smoke-test.sh
```

## First-day setup (once, after creating the GitHub repo)
```bash
pip install pre-commit && pre-commit install   # gitleaks before every commit
bash scripts/apply-repo-settings.sh             # after the first push to main: protected main + required checks
```

## What you get
| Control | Where |
|---|---|
| SAST, SCA, secrets, container scan → Security tab, gate on fixable HIGH/CRITICAL | `.github/workflows/security.yml` → platform pipeline |
| Smoke test of the real server (auth, non-root, fail closed, no server errors) | `scripts/smoke-test.sh` |
| Non-root UID 10001, pinned base digest, multi-stage image | `Dockerfile` |
| Config from env, refuses to start in prod without a secret | `app/{{ cookiecutter.package_name }}/config.py` |
| JSON logs with request ID, actor, source IP | `app/{{ cookiecutter.package_name }}/main.py` |
| Dependency, base image and action updates | `.github/dependabot.yml` |
| Protected main, required checks, no bypass | `.github/rulesets/main.json` |

## Template updates
`.cruft.json` records which golden-path template version this service came from. The platform team rolls template
fixes out as PRs (`cruft update`). Review and merge them like any other PR; don't edit `.cruft.json` by hand.

## Accepting a risk
Never disable a scanner. Add a reasoned, expiring entry to `.trivyignore.yaml` or a fingerprint to `.gitleaksignore`,
in a PR that the security owners review.
