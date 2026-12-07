import pytest

from payroll_api.config import Config, load_config
from payroll_api.main import create_app

TOKEN = "test-token"


@pytest.fixture
def client():
    app = create_app(Config(env="test", log_level="WARNING", api_token=TOKEN))
    return app.test_client()


def test_healthz(client):
    assert client.get("/healthz").json == {"status": "ok"}


def test_employee_requires_auth(client):
    assert client.get("/employees/e1").status_code == 401


def test_employee_with_token(client):
    r = client.get("/employees/e1", headers={"Authorization": f"Bearer {TOKEN}"})
    assert r.status_code == 200
    assert r.json["id"] == "e1"
    assert "X-Request-ID" in r.headers


def test_prod_refuses_to_start_without_secret(monkeypatch):
    monkeypatch.setenv("APP_ENV", "prod")
    monkeypatch.delenv("API_TOKEN", raising=False)
    with pytest.raises(RuntimeError):
        load_config()


def test_metrics_exposed(client):
    client.get("/healthz")
    assert b"http_requests_total" in client.get("/metrics").data


# --- #9: X-Forwarded-For handling -------------------------------------------------
def _logged_source_ip(app, caplog, headers):
    import json, logging
    caplog.set_level(logging.INFO, logger="payroll_api")
    app.test_client().get("/healthz", headers=headers, environ_base={"REMOTE_ADDR": "10.0.0.5"})
    line = [r for r in caplog.records if r.getMessage() == "request"][-1]
    return line.ctx["source_ip"]


def test_spoofed_xff_ignored_when_no_proxy_trusted(caplog):
    # Default: no proxy in front, so a client-supplied X-Forwarded-For is a lie we must not log.
    app = create_app(Config(env="test", log_level="INFO", api_token=TOKEN, trusted_proxy_hops=0))
    assert _logged_source_ip(app, caplog, {"X-Forwarded-For": "6.6.6.6"}) == "10.0.0.5"


def test_xff_used_when_behind_one_trusted_proxy(caplog):
    # Behind one load balancer: take the address the LB appended (rightmost), not attacker-supplied ones.
    app = create_app(Config(env="test", log_level="INFO", api_token=TOKEN, trusted_proxy_hops=1))
    ip = _logged_source_ip(app, caplog, {"X-Forwarded-For": "6.6.6.6, 203.0.113.7"})
    assert ip == "203.0.113.7"


def test_trusted_proxy_hops_from_env(monkeypatch):
    monkeypatch.setenv("TRUSTED_PROXY_HOPS", "1")
    assert load_config().trusted_proxy_hops == 1


# --- #20: fixes rolled out through the templates --------------------------------------
def test_bare_token_without_scheme_rejected(client):
    # The Bearer scheme is required; a bare token in the header is a client bug, not a credential.
    assert client.get("/employees/e1", headers={"Authorization": TOKEN}).status_code == 401


def test_non_ascii_token_is_401_not_500(client):
    # hmac.compare_digest raises TypeError on non-ASCII str: that must not become a 500.
    assert client.get("/employees/e1", headers={"Authorization": "Bearer t\u00e9st"}).status_code == 401


def test_metric_labels_bounded_against_junk_methods(client):
    # Any token is a legal HTTP method; each one must not become a new, never-freed metric series.
    for i in range(50):
        client.open("/healthz", method=f"M{i}")
    junk = [l for l in client.get("/metrics").data.decode().splitlines() if 'method="M' in l]
    assert junk == []
