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
