# security-platform

A production-shaped security platform, built and operated over time: secure CI, golden-path templates, IaC + Kubernetes policy, AWS OIDC,
secrets management, supply chain (SBOM, signing, provenance), vulnerability routing, auto-remediation and security metrics.

- **Roadmap:** [ROADMAP.md](ROADMAP.md) (milestones mapped to the role), **Setup:** [docs/setup.md](docs/setup.md)
- **Decisions:** [docs/adr](docs/adr) · **Runbooks:** [docs/runbooks](docs/runbooks) · **Journal:** [docs/journal.md](docs/journal.md)

## Run the sample app
```bash
python -m venv .venv && .venv/Scripts/pip install -r requirements-dev.txt   # Windows; use .venv/bin on Linux/macOS
.venv/Scripts/python -m pytest -q
docker build -t payroll-api:dev .
export API_TOKEN=$(python -c "import secrets; print(secrets.token_urlsafe(32))")
docker run --rm -p 8080:8080 -e API_TOKEN payroll-api:dev
curl -H "Authorization: Bearer $API_TOKEN" localhost:8080/employees/e1
```
