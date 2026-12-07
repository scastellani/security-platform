package server

import (
	"bytes"
	"encoding/json"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"

	"github.com/{{ cookiecutter.github_org }}/{{ cookiecutter.service_slug }}/internal/config"
)

const token = "test-token"

func newTest(hops int) (*Server, *bytes.Buffer) {
	var logs bytes.Buffer
	cfg := config.Config{Env: "test", APIToken: token, TrustedProxyHops: hops}
	return New(cfg, slog.New(slog.NewJSONHandler(&logs, nil))), &logs
}

func do(s *Server, path string, headers map[string]string) *httptest.ResponseRecorder {
	req := httptest.NewRequest(http.MethodGet, path, nil)
	req.RemoteAddr = "10.0.0.5:4242"
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	w := httptest.NewRecorder()
	s.ServeHTTP(w, req)
	return w
}

func lastLog(t *testing.T, logs *bytes.Buffer) map[string]any {
	t.Helper()
	lines := strings.Split(strings.TrimSpace(logs.String()), "\n")
	var m map[string]any
	if err := json.Unmarshal([]byte(lines[len(lines)-1]), &m); err != nil {
		t.Fatalf("log line is not JSON: %v", err)
	}
	return m
}

func TestHealthz(t *testing.T) {
	s, _ := newTest(0)
	if w := do(s, "/healthz", nil); w.Code != 200 || !strings.Contains(w.Body.String(), `"ok"`) {
		t.Fatalf("got %d %s", w.Code, w.Body)
	}
}

func TestMetricsExposed(t *testing.T) {
	s, _ := newTest(0)
	do(s, "/healthz", nil)
	if body := do(s, "/metrics", nil).Body.String(); !strings.Contains(body, "http_requests_total") {
		t.Fatalf("metrics missing counter:\n%s", body)
	}
}

// --- golden-path security behavior: keep these when you change the app ---------------------
func TestProtectedRouteRequiresAuth(t *testing.T) {
	s, _ := newTest(0)
	cases := map[string]map[string]string{
		"no header":        nil,
		"wrong token":      {"Authorization": "Bearer nope"},
		"same length":      {"Authorization": "Bearer test-tokeX"},
		"token, no scheme": {"Authorization": token},
		"non-ASCII":        {"Authorization": "Bearer tést"},
	}
	for name, h := range cases {
		if w := do(s, "/v1/whoami", h); w.Code != 401 {
			t.Errorf("%s: got %d, want 401", name, w.Code)
		}
	}
}

func TestProtectedRouteWithToken(t *testing.T) {
	s, logs := newTest(0)
	w := do(s, "/v1/whoami", map[string]string{"Authorization": "Bearer " + token})
	if w.Code != 200 {
		t.Fatalf("got %d", w.Code)
	}
	if got := lastLog(t, logs)["actor"]; got != "api-client" {
		t.Fatalf("actor logged as %v", got)
	}
}

func TestSecurityHeaders(t *testing.T) {
	s, _ := newTest(0)
	w := do(s, "/healthz", nil)
	if w.Header().Get("X-Content-Type-Options") != "nosniff" || w.Header().Get("X-Request-ID") == "" {
		t.Fatalf("headers: %v", w.Header())
	}
}

func TestRequestIDFromClientIsValidated(t *testing.T) {
	s, _ := newTest(0)
	if got := do(s, "/healthz", map[string]string{"X-Request-ID": "abc-123"}).Header().Get("X-Request-ID"); got != "abc-123" {
		t.Errorf("valid ID not kept: %q", got)
	}
	bad := strings.Repeat("A", 65)
	if got := do(s, "/healthz", map[string]string{"X-Request-ID": bad}).Header().Get("X-Request-ID"); got == bad {
		t.Error("oversized client request ID was accepted")
	}
}

func TestSpoofedXFFNotLoggedByDefault(t *testing.T) {
	s, logs := newTest(0)
	do(s, "/healthz", map[string]string{"X-Forwarded-For": "6.6.6.6"})
	if got := lastLog(t, logs)["source_ip"]; got != "10.0.0.5" {
		t.Fatalf("source_ip = %v, want the socket address", got)
	}
}

func TestXFFUsedBehindOneTrustedProxy(t *testing.T) {
	s, logs := newTest(1)
	do(s, "/healthz", map[string]string{"X-Forwarded-For": "6.6.6.6, 203.0.113.7"})
	if got := lastLog(t, logs)["source_ip"]; got != "203.0.113.7" {
		t.Fatalf("source_ip = %v, want the address the proxy appended", got)
	}
}

func TestLogsNeverContainTheToken(t *testing.T) {
	s, logs := newTest(0)
	do(s, "/v1/whoami", map[string]string{"Authorization": "Bearer " + token})
	if strings.Contains(logs.String(), token) {
		t.Fatal("token leaked into logs")
	}
}

func TestMetricLabelsBoundedAgainstJunkMethods(t *testing.T) {
	s, _ := newTest(0)
	for i := 0; i < 200; i++ {
		req := httptest.NewRequest("M"+strconv.Itoa(i), "/healthz", nil)
		s.ServeHTTP(httptest.NewRecorder(), req)
	}
	series := strings.Count(do(s, "/metrics", nil).Body.String(), "http_requests_total{")
	if series > 2 { // one OTHER series for the junk, plus the /metrics request itself
		t.Fatalf("%d metric series after 200 junk methods: client-controlled label cardinality", series)
	}
}
