import json
import logging

import pytest

from {{ cookiecutter.package_name }}.config import Config, load_config
from {{ cookiecutter.package_name }}.main import create_app

TOKEN = "test-token"


@pytest.fixture
def client():
    return create_app(Config(env="test", log_level="WARNING", api_token=TOKEN)).test_client()


def test_healthz(client):
    assert client.get("/healthz").json == {"status": "ok"}


def test_metrics_exposed(client):
    client.get("/healthz")
    assert b"http_requests_total" in client.get("/metrics").data


# --- golden-path security behavior: keep these when you change the app ---------------------
def test_protected_route_requires_auth(client):
    assert client.get("/v1/whoami").status_code == 401


def test_protected_route_with_token(client):
    r = client.get("/v1/whoami", headers={"Authorization": f"Bearer {TOKEN}"})
    assert r.status_code == 200
    assert r.json["actor"] == "api-client"


def test_security_headers(client):
    r = client.get("/healthz")
    assert r.headers["X-Content-Type-Options"] == "nosniff"
    assert "X-Request-ID" in r.headers


def test_prod_refuses_to_start_without_secret(monkeypatch):
    monkeypatch.setenv("APP_ENV", "prod")
    monkeypatch.delenv("API_TOKEN", raising=False)
    with pytest.raises(RuntimeError):
        load_config()


def test_spoofed_xff_not_logged_by_default(caplog):
    app = create_app(Config(env="test", log_level="INFO", api_token=TOKEN))
    caplog.set_level(logging.INFO, logger="{{ cookiecutter.package_name }}")
    app.test_client().get("/healthz", headers={"X-Forwarded-For": "6.6.6.6"}, environ_base={"REMOTE_ADDR": "10.0.0.5"})
    line = [r for r in caplog.records if r.getMessage() == "request"][-1]
    assert line.ctx["source_ip"] == "10.0.0.5"


def test_logs_are_json_and_never_contain_the_token(client, capsys):
    app = create_app(Config(env="test", log_level="INFO", api_token=TOKEN))
    app.test_client().get("/v1/whoami", headers={"Authorization": f"Bearer {TOKEN}"})
    err = capsys.readouterr().err.strip().splitlines()
    assert err and all(json.loads(line) for line in err)
    assert TOKEN not in "\n".join(err)


def test_bare_token_without_scheme_rejected(client):
    # The Bearer scheme is required; a bare token in the header is a client bug, not a credential.
    assert client.get("/v1/whoami", headers={"Authorization": TOKEN}).status_code == 401


def test_non_ascii_token_is_401_not_500(client):
    # hmac.compare_digest raises TypeError on non-ASCII str: that must not become a 500.
    assert client.get("/v1/whoami", headers={"Authorization": "Bearer t\u00e9st"}).status_code == 401


def test_metric_labels_bounded_against_junk_methods(client):
    # Any token is a legal HTTP method; each one must not become a new, never-freed metric series.
    for i in range(50):
        client.open("/healthz", method=f"M{i}")
    junk = [l for l in client.get("/metrics").data.decode().splitlines() if 'method="M' in l]
    assert junk == []
