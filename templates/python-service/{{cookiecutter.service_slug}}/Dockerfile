# syntax=docker/dockerfile:1
# Multi-stage: build tools stay in the builder, the runtime image ships only what runs.
# Base pinned by digest: tags are mutable, digests aren't. Dependabot bumps the digest weekly (see dependabot.yml).
FROM python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016 AS builder
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

FROM python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
# Apply Debian security fixes now instead of waiting for upstream to rebuild the base image.
# Tradeoff: builds are less reproducible (packages can change between builds), but patch latency drops
# from "whenever python:3.12-slim is rebuilt" to "the next build". The digest still pins the starting point.
RUN apt-get update  && apt-get upgrade -y --no-install-recommends  && rm -rf /var/lib/apt/lists/*
# Non-root user with a fixed UID so Kubernetes runAsNonRoot can verify it (M6).
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app
COPY --from=builder /install /usr/local
WORKDIR /srv
COPY app/ .
USER 10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/healthz')"
# --no-control-socket: gunicorn >=25.1 opens a runtime management socket by default (reload, resize, shut down).
# The orchestrator manages this process, so we don't ship an extra management interface ({{ cookiecutter.platform_repo }}#73).
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "--no-control-socket", "wsgi:app"]
