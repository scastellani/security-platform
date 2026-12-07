// Package config reads configuration from the environment, never from the repo (12-factor). See docs/adr/0002.
package config

import (
	"errors"
	"fmt"
	"log/slog"
	"strconv"
)

type Config struct {
	Env      string
	LogLevel slog.Level
	APIToken string
	// How many reverse proxies (load balancers) sit in front of the app. 0 = trust no X-Forwarded-For.
	TrustedProxyHops int
}

// Load builds the config from getenv (os.Getenv in main, a map in tests).
// It fails closed: a missing secret in prod or a malformed value is an error, never a silent default.
func Load(getenv func(string) string) (Config, error) {
	c := Config{Env: getenv("APP_ENV"), APIToken: getenv("API_TOKEN")}
	if c.Env == "" {
		c.Env = "dev"
	}
	if c.Env == "prod" && c.APIToken == "" {
		return Config{}, errors.New("API_TOKEN must be set in prod")
	}
	if c.APIToken == "" {
		c.APIToken = "dev-only-token"
	}
	if lvl := getenv("LOG_LEVEL"); lvl != "" {
		if err := c.LogLevel.UnmarshalText([]byte(lvl)); err != nil {
			return Config{}, fmt.Errorf("LOG_LEVEL: %w", err)
		}
	}
	if hops := getenv("TRUSTED_PROXY_HOPS"); hops != "" {
		n, err := strconv.Atoi(hops)
		if err != nil || n < 0 {
			return Config{}, fmt.Errorf("TRUSTED_PROXY_HOPS must be a non-negative integer, got %q", hops)
		}
		c.TrustedProxyHops = n
	}
	return c, nil
}
