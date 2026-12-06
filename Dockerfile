# syntax=docker/dockerfile:1
# Multi-stage: build tools stay in the builder, the runtime image ships only what runs.
# M0 task: pin the base by digest (python:3.12-slim@sha256:...) and let Dependabot bump it.
FROM python:3.15-slim AS builder
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

FROM python:3.15-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
# Non-root user with a fixed UID so Kubernetes runAsNonRoot can verify it (M6).
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app
COPY --from=builder /install /usr/local
WORKDIR /srv
COPY app/ .
USER 10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/healthz')"
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "wsgi:app"]
