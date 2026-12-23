"""Settings from the environment (names: docs/Technical_Requirements.md §4)."""

from functools import lru_cache
from pathlib import Path
from typing import Literal

from pydantic import model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

_BACKEND_DIR = Path(__file__).resolve().parents[2]
_REPO_ROOT = _BACKEND_DIR.parent.parent  # in the container (/srv) this is `/`, which has no dotenv file
LOCAL_DATABASE_URL = "postgresql+asyncpg://course:course@localhost:5433/course"


class Settings(BaseSettings):
    """course-service configuration. Defaults are the local-dev values from `.env.example`."""

    model_config = SettingsConfigDict(
        env_file=(_REPO_ROOT / ".env", _BACKEND_DIR / ".env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_env: Literal["local", "ci", "staging", "production"] = "local"
    database_url: str = LOCAL_DATABASE_URL
    c365_api_base: str = "https://betapi.campus365.app"
    c365_me_cache_seconds: int = 60
    c365_timeout_seconds: float = 10.0
    publications_base: str = "https://publications.campus365.pro"
    # Listed in Technical_Requirements §4; empty for the mobile-only demo. No CORS middleware until a feature needs it.
    cors_origins: str = ""
    log_level: Literal["DEBUG", "INFO", "WARNING", "ERROR"] = "INFO"

    @model_validator(mode="after")
    def _deployed_envs_need_real_values(self) -> "Settings":
        if self.app_env in ("staging", "production") and self.database_url == LOCAL_DATABASE_URL:
            raise ValueError(
                f"DATABASE_URL must be set when APP_ENV={self.app_env} (the default is for local dev only)"
            )
        return self

    @property
    def cors_origin_list(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
