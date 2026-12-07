// Package server is {{ cookiecutter.service_slug }}'s HTTP API. Parts marked "golden path" are security defaults:
// change them through an ADR, not in passing.
package server

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"log/slog"
	"net"
	"net/http"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/{{ cookiecutter.github_org }}/{{ cookiecutter.service_slug }}/internal/config"
)

// Golden path: metric labels must come from a bounded set. The HTTP method is client-controlled (any token is
// legal), so unknown methods collapse into "OTHER"; otherwise each junk method creates a series that's never freed.
var knownMethods = map[string]bool{
	http.MethodGet: true, http.MethodHead: true, http.MethodPost: true, http.MethodPut: true,
	http.MethodPatch: true, http.MethodDelete: true, http.MethodOptions: true,
}

func methodLabel(m string) string {
	if knownMethods[m] {
		return m
	}
	return "OTHER"
}

// Golden path: accept a caller's request ID only if it looks like one, so clients can't stuff logs.
var validRequestID = regexp.MustCompile(`^[A-Za-z0-9._-]{1,64}$`)

type Server struct {
	cfg     config.Config
	log     *slog.Logger
	mux     *http.ServeMux
	mu      sync.Mutex
	counter map[string]int // "method|path|status" → count, exposed at /metrics
}

// New wires the routes. Logs go to logger as JSON (docs/adr/0003).
func New(cfg config.Config, logger *slog.Logger) *Server {
	s := &Server{cfg: cfg, log: logger, mux: http.NewServeMux(), counter: map[string]int{}}
	s.mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})
	s.mux.HandleFunc("GET /metrics", s.metrics)
	s.mux.HandleFunc("GET /v1/whoami", s.whoami)
	return s
}

// HTTPServer returns a server with timeouts set. Golden path: no timeouts = one slow client per goroutine (Slowloris).
func (s *Server) HTTPServer(addr string) *http.Server {
	return &http.Server{
		Addr:              addr,
		Handler:           s,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      10 * time.Second,
		IdleTimeout:       60 * time.Second,
		MaxHeaderBytes:    16 << 10,
	}
}

type recorder struct {
	http.ResponseWriter
	status int
}

func (r *recorder) WriteHeader(code int) { r.status = code; r.ResponseWriter.WriteHeader(code) }

type ctxKey struct{}

// The handler records who the caller turned out to be; the middleware logs it after the handler returns.
func contextWithActor(r *http.Request, actor *string) context.Context {
	return context.WithValue(r.Context(), ctxKey{}, actor)
}

func actorFrom(r *http.Request) *string {
	if a, ok := r.Context().Value(ctxKey{}).(*string); ok {
		return a
	}
	return new(string)
}

// ServeHTTP is the middleware: request ID, security headers, metrics and one structured log line per request.
func (s *Server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	rid := r.Header.Get("X-Request-ID")
	if !validRequestID.MatchString(rid) {
		rid = newID()
	}
	w.Header().Set("X-Request-ID", rid)
	w.Header().Set("X-Content-Type-Options", "nosniff")

	actor := "anonymous"
	rec := &recorder{ResponseWriter: w, status: http.StatusOK}
	_, pattern := s.mux.Handler(r)
	s.mux.ServeHTTP(rec, r.WithContext(contextWithActor(r, &actor)))

	path := pattern // the route pattern, not the raw path: keeps metric labels bounded
	if path == "" {
		path = "unmatched"
	}
	s.mu.Lock()
	s.counter[fmt.Sprintf("%s|%s|%d", methodLabel(r.Method), path, rec.status)]++
	s.mu.Unlock()
	s.log.Info("request",
		"request_id", rid, "method", r.Method, "path", r.URL.Path, "status", rec.status,
		"source_ip", s.sourceIP(r), "actor", actor)
}

// sourceIP trusts exactly TrustedProxyHops entries of X-Forwarded-For, taken from the right.
// Golden path: anything further left was written by the client and can be forged.
func (s *Server) sourceIP(r *http.Request) string {
	if hops := s.cfg.TrustedProxyHops; hops > 0 {
		parts := strings.Split(r.Header.Get("X-Forwarded-For"), ",")
		if len(parts) >= hops {
			if ip := strings.TrimSpace(parts[len(parts)-hops]); net.ParseIP(ip) != nil {
				return ip
			}
		}
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

func (s *Server) authorized(r *http.Request) bool {
	supplied, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	if !ok {
		return false // require the scheme: a bare token in the header is a client bug, not a credential
	}
	// Golden path: compare fixed-length hashes in constant time, so neither the content nor the length of the
	// token leaks through timing.
	a, b := sha256.Sum256([]byte(supplied)), sha256.Sum256([]byte(s.cfg.APIToken))
	return subtle.ConstantTimeCompare(a[:], b[:]) == 1
}

func (s *Server) whoami(w http.ResponseWriter, r *http.Request) {
	// Example protected endpoint: copy this pattern for real routes.
	if !s.authorized(r) {
		writeJSON(w, http.StatusUnauthorized, map[string]string{"error": "unauthorized"})
		return
	}
	*actorFrom(r) = "api-client"
	writeJSON(w, http.StatusOK, map[string]string{"actor": "api-client", "service": "{{ cookiecutter.service_slug }}"})
}

func (s *Server) metrics(w http.ResponseWriter, _ *http.Request) {
	s.mu.Lock()
	keys := make([]string, 0, len(s.counter))
	for k := range s.counter {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	var b strings.Builder
	b.WriteString("# HELP http_requests_total HTTP requests\n# TYPE http_requests_total counter\n")
	for _, k := range keys {
		p := strings.SplitN(k, "|", 3)
		fmt.Fprintf(&b, "http_requests_total{method=%q,path=%q,status=%q} %d\n", p[0], p[1], p[2], s.counter[k])
	}
	s.mu.Unlock()
	w.Header().Set("Content-Type", "text/plain; version=0.0.4")
	// Suppressed in code, not by dismissing alerts, so the reason ships with every service (alerts are per repo):
	// text/plain + nosniff is never rendered as HTML, and every label comes from a bounded set (see methodLabel).
	// nosemgrep: go.lang.security.audit.xss.no-direct-write-to-responsewriter.no-direct-write-to-responsewriter
	_, _ = w.Write([]byte(b.String()))
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func newID() string {
	b := make([]byte, 16)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}
