// {{ cookiecutter.service_name }}: {{ cookiecutter.description }}
package main

import (
	"context"
	"errors"
	"flag"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/{{ cookiecutter.github_org }}/{{ cookiecutter.service_slug }}/internal/config"
	"github.com/{{ cookiecutter.github_org }}/{{ cookiecutter.service_slug }}/internal/server"
)

const addr = ":8080"

func main() {
	healthcheck := flag.Bool("healthcheck", false, "GET /healthz on localhost and exit 0 if healthy (the image has no curl)")
	flag.Parse()
	if *healthcheck {
		os.Exit(probe())
	}

	cfg, err := config.Load(os.Getenv)
	log := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{Level: cfg.LogLevel}))
	if err != nil {
		log.Error("refusing to start", "error", err.Error()) // fail closed (docs/adr/0002)
		os.Exit(1)
	}

	srv := server.New(cfg, log).HTTPServer(addr)
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()
	go func() {
		<-ctx.Done() // Kubernetes sends SIGTERM: finish in-flight requests, then exit
		shutdown, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		_ = srv.Shutdown(shutdown)
	}()

	log.Info("listening", "addr", addr, "env", cfg.Env)
	if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Error("server failed", "error", err.Error())
		os.Exit(1)
	}
}

func probe() int {
	client := http.Client{Timeout: 2 * time.Second}
	resp, err := client.Get("http://127.0.0.1" + addr + "/healthz")
	if err != nil {
		return 1
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return 1
	}
	return 0
}
