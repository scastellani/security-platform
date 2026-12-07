#!/usr/bin/env bash
# Smoke test for {{ cookiecutter.service_slug }}: start the real image (prod config) and check the hardening actually ships.
# Called by the golden-path pipeline with IMAGE set; runnable locally too:
#   docker build -t {{ cookiecutter.service_slug }}:dev . && IMAGE={{ cookiecutter.service_slug }}:dev bash scripts/smoke-test.sh
set -euo pipefail
: "${IMAGE:?set IMAGE to the image to test}"
export MSYS_NO_PATHCONV=1   # Git Bash on Windows would rewrite in-container paths like /app into C:/...

token=$(openssl rand -hex 16)
name="smoke-$$"
cleanup() {
  echo "--- container logs ---"; docker logs "$name" 2>&1 | tail -20 || true
  docker rm -f "$name" "$name-noconf" >/dev/null 2>&1 || true
}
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
# Distroless has no shell or `id`, so read the UID of the running process from the host side.
test "$(docker top "$name" -eo uid,pid | awk 'NR==2 {print $1}')" = 10001   # docker requires a pid column
# The image's own healthcheck works (no curl in the image, so the binary probes itself).
docker exec "$name" /app -healthcheck
# The server must start cleanly: a 200 doesn't prove there were no errors.
if docker logs "$name" 2>&1 | grep -F '"level":"ERROR"'; then
  echo "FAIL: server logged errors"; exit 1
fi
# Fail closed: prod without a secret must exit 1. A timeout (124) would mean it started serving: also a failure.
set +e
timeout 20 docker run --rm --name "$name-noconf" -e APP_ENV=prod "$IMAGE"
rc=$?
set -e
if [ "$rc" -ne 1 ]; then
  echo "FAIL: prod without API_TOKEN should exit 1, got $rc"; exit 1
fi
echo "smoke test passed"
