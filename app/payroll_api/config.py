"""Config comes from the environment, never from the repo (12-factor)."""
import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Config:
    env: str
    log_level: str
    api_token: str  # in M5 this is injected from AWS Secrets Manager
    # How many reverse proxies (load balancers) sit in front of the app. 0 = trust no X-Forwarded-For.
    trusted_proxy_hops: int = 0


def load_config() -> Config:
    env = os.environ.get("APP_ENV", "dev")
    token = os.environ.get("API_TOKEN", "")
    if env == "prod" and not token:
        # Fail closed: refuse to start in prod without a real secret.
        raise RuntimeError("API_TOKEN must be set in prod")
    return Config(
        env=env,
        log_level=os.environ.get("LOG_LEVEL", "INFO"),
        api_token=token or "dev-only-token",
        trusted_proxy_hops=int(os.environ.get("TRUSTED_PROXY_HOPS", "0")),
    )
