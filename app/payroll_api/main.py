"""payroll-api: the sample service every security control in this lab runs against."""
import hashlib
import hmac
import json
import logging
import time
import uuid

from flask import Flask, g, jsonify, request
from werkzeug.middleware.proxy_fix import ProxyFix
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

from .config import Config, load_config

REQUESTS = Counter("http_requests_total", "HTTP requests", ["method", "path", "status"])
LATENCY = Histogram("http_request_duration_seconds", "Request latency", ["path"])

# Metric labels must come from a bounded set. The HTTP method is client-controlled (any token is legal), so unknown
# methods collapse into "OTHER"; otherwise each junk method creates a series that's never freed.
KNOWN_METHODS = {"GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"}

# Toy in-memory data; enough surface for SAST/DAST to have something to look at.
EMPLOYEES = {
    "e1": {"id": "e1", "name": "Ada Lovelace", "team": "platform"},
    "e2": {"id": "e2", "name": "Alan Turing", "team": "payroll"},
}


class JsonFormatter(logging.Formatter):
    """Structured logs: the who/what/when/where Detection & Response needs (M10)."""

    def format(self, record):
        payload = {
            "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(record.created)),
            "level": record.levelname,
            "msg": record.getMessage(),
        }
        payload.update(getattr(record, "ctx", {}))
        return json.dumps(payload)


def create_app(config: Config | None = None) -> Flask:
    config = config or load_config()
    app = Flask(__name__)
    if config.trusted_proxy_hops > 0:
        # Trust exactly N hops of X-Forwarded-For (taken from the right). Anything further left was
        # supplied by the client and could be forged, so it never becomes request.remote_addr.
        app.wsgi_app = ProxyFix(app.wsgi_app, x_for=config.trusted_proxy_hops, x_proto=1)

    handler = logging.StreamHandler()
    handler.setFormatter(JsonFormatter())
    log = logging.getLogger("payroll_api")
    log.handlers = [handler]
    log.setLevel(config.log_level)

    @app.before_request
    def _start():
        g.start = time.perf_counter()
        g.request_id = request.headers.get("X-Request-ID", str(uuid.uuid4()))

    @app.after_request
    def _finish(resp):
        path = request.url_rule.rule if request.url_rule else "unmatched"
        method = request.method if request.method in KNOWN_METHODS else "OTHER"
        REQUESTS.labels(method, path, resp.status_code).inc()
        LATENCY.labels(path).observe(time.perf_counter() - g.start)
        resp.headers["X-Request-ID"] = g.request_id
        resp.headers["X-Content-Type-Options"] = "nosniff"
        log.info("request", extra={"ctx": {
            "request_id": g.request_id,
            "method": request.method,
            "path": request.path,
            "status": resp.status_code,
            "source_ip": request.remote_addr,
            "actor": getattr(g, "actor", "anonymous"),
        }})
        return resp

    def _authorized() -> bool:
        header = request.headers.get("Authorization", "")
        # Require the scheme: a bare token in the header is a client bug, not a credential.
        supplied = header[len("Bearer "):] if header.startswith("Bearer ") else None
        # Constant-time compare of fixed-length hashes: no timing leak of content or length, and no TypeError
        # (hmac.compare_digest rejects non-ASCII str, which turned "Bearer é" into a 500).
        ok = supplied is not None and hmac.compare_digest(
            hashlib.sha256(supplied.encode()).digest(), hashlib.sha256(config.api_token.encode()).digest())
        g.actor = "api-client" if ok else "anonymous"
        return ok

    @app.get("/healthz")
    def healthz():
        return jsonify(status="ok")

    @app.get("/metrics")
    def metrics():
        return generate_latest(), 200, {"Content-Type": CONTENT_TYPE_LATEST}

    @app.get("/employees/<emp_id>")
    def get_employee(emp_id):
        if not _authorized():
            return jsonify(error="unauthorized"), 401
        emp = EMPLOYEES.get(emp_id)
        if emp is None:
            return jsonify(error="not found"), 404
        return jsonify(emp)

    return app
