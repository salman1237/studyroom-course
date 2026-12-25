"""Settings from the environment (names: docs/Technical_Requirements.md §4)."""

from datetime import time
from functools import lru_cache
from pathlib import Path
from typing import Literal

from pydantic import field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

_BACKEND_DIR = Path(__file__).resolve().parents[2]
# In the course-service container (/srv) this is `/`, which has no dotenv file. The catalog-sync container (compose,
# F051) runs from the mounted checkout (/repo), so it reads the checkout's .env files; compose overrides the importer's.
_REPO_ROOT = _BACKEND_DIR.parent.parent
LOCAL_DATABASE_URL = "postgresql+asyncpg://course:course@localhost:5433/course"


def _uid_set(listed: str) -> frozenset[str]:
    return frozenset(uid.strip() for uid in listed.split(",") if uid.strip())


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
    # The daily catalogue sync (importer `sync`, FR-10.7): UTC, HH:MM. 21:00 UTC is 03:00 in Dhaka.
    catalog_sync_at: time = time(21, 0)
    # Listed in Technical_Requirements §4; empty for the mobile-only demo. No CORS middleware until a feature needs it.
    cors_origins: str = ""
    log_level: Literal["DEBUG", "INFO", "WARNING", "ERROR"] = "INFO"
    # The admin console's admins (F081): Campus365 user ids, comma-separated. GUIDE_ADMIN_UIDS (F077, Q-32), the
    # guide panel's older list, counts too: an admin is on either. Both empty: nobody can sign in to the console.
    admin_uids: str = ""
    guide_admin_uids: str = ""

    @field_validator("catalog_sync_at")
    @classmethod
    def _whole_minute_in_utc(cls, value: time) -> time:
        if value.tzinfo is not None or value.second or value.microsecond:
            raise ValueError("CATALOG_SYNC_AT is a UTC time of day as HH:MM, e.g. 21:00")
        return value

    @model_validator(mode="after")
    def _deployed_envs_need_real_values(self) -> "Settings":
        if self.app_env in ("staging", "production") and self.database_url == LOCAL_DATABASE_URL:
            raise ValueError(
                f"DATABASE_URL must be set when APP_ENV={self.app_env} (the default is for local dev only)"
            )
        return self

    @property
    def admin_uid_set(self) -> frozenset[str]:
        """Console admins (F081): ADMIN_UIDS only. A guide editor doesn't get the console (least privilege, D-068)."""
        return _uid_set(self.admin_uids)

    @property
    def guide_admin_uid_set(self) -> frozenset[str]:
        """Who may edit the guide and read question reports (F077, Q-39): GUIDE_ADMIN_UIDS, and every console admin."""
        return _uid_set(self.guide_admin_uids) | self.admin_uid_set

    @property
    def cors_origin_list(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
