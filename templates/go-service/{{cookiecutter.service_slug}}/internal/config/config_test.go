package config

import "testing"

func env(m map[string]string) func(string) string { return func(k string) string { return m[k] } }

func TestProdRefusesToStartWithoutSecret(t *testing.T) {
	if _, err := Load(env(map[string]string{"APP_ENV": "prod"})); err == nil {
		t.Fatal("expected an error: prod without API_TOKEN must fail closed")
	}
}

func TestDevGetsPlaceholderToken(t *testing.T) {
	c, err := Load(env(nil))
	if err != nil || c.Env != "dev" || c.APIToken != "dev-only-token" {
		t.Fatalf("got %+v, %v", c, err)
	}
}

func TestMalformedProxyHopsFailsClosed(t *testing.T) {
	for _, v := range []string{"one", "-1"} {
		if _, err := Load(env(map[string]string{"TRUSTED_PROXY_HOPS": v})); err == nil {
			t.Errorf("TRUSTED_PROXY_HOPS=%q: expected an error", v)
		}
	}
}

func TestProxyHopsFromEnv(t *testing.T) {
	c, err := Load(env(map[string]string{"TRUSTED_PROXY_HOPS": "1"}))
	if err != nil || c.TrustedProxyHops != 1 {
		t.Fatalf("got %+v, %v", c, err)
	}
}
