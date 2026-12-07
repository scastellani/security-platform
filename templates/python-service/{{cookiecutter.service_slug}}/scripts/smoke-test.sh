#!/usr/bin/env bash
# Smoke test for {{ cookiecutter.service_slug }}: start the real image (gunicorn, prod config) and check the hardening actually ships.
# Unit tests use Flask's test client, so they never start gunicorn. This catches broken runtime upgrades
# (e.g. a gunicorn major bump). Called by the golden-path pipeline with IMAGE set; runnable locally too:
#   docker build -t {{ cookiecutter.service_slug }}:dev . && IMAGE={{ cookiecutter.service_slug }}:dev bash scripts/smoke-test.sh
set -euo pipefail
: "${IMAGE:?set IMAGE to the image to test}"

token=$(openssl rand -hex 16)
name="smoke-$$"
cleanup() { echo "--- container logs ---"; docker logs "$name" 2>&1 | tail -20 || true; docker rm -f "$name" >/dev/null 2>&1 || true; }
trap cleanup EXIT

docker run -d --name "$name" -p 8080:8080 -e APP_ENV=prod -e API_TOKEN="$token" "$IMAGE" >/dev/null
for _ in $(seq 1 30); do curl -sf localhost:8080/healthz >/dev/null && break; sleep 1; done

set -x
curl -sf localhost:8080/healthz
test "$(curl -s -o /dev/null -w '%{http_code}' localhost:8080/v1/whoami)" = 401
# Tracing off for this request, and the header goes via stdin (-H @-) rather than argv,
# so the token appears in neither the set -x trace nor the process list.
{ set +x; } 2>/dev/null
code=$(printf 'Authorization: Bearer %s' "$token" | curl -s -o /dev/null -w '%{http_code}' -H @- localhost:8080/v1/whoami)
set -x
test "$code" = 200
test "$(docker exec "$name" id -u)" = 10001
# The server must start cleanly: a 200 doesn't prove there were no errors (e.g. gunicorn 27 control socket
# failed with Permission denied while serving fine, {{ cookiecutter.platform_repo }}#73).
if docker logs "$name" 2>&1 | grep -F "[ERROR]"; then
  echo "FAIL: server logged errors"; exit 1
fi
# fail closed: prod without a secret must refuse to start. Explicit if, because `set -e` ignores a `! cmd` line.
if docker run --rm -e APP_ENV=prod "$IMAGE" python -c "from {{ cookiecutter.package_name }}.config import load_config; load_config()"; then
  echo "FAIL: prod config loaded without API_TOKEN"; exit 1
fi
echo "smoke test passed"
