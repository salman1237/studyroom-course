"""Print course-service's OpenAPI document (`uv run python -m app.export_openapi`).

`bash scripts/verify.sh contract` writes it to `packages/api-contract/openapi.json` and fails when it changed.
The output is deterministic (sorted keys, fixed settings) so the committed file only changes when the API does.
"""

import json
import sys

from app.core.config import Settings
from app.main import create_app


def export_openapi() -> str:
    app = create_app(Settings(_env_file=None, app_env="ci"))
    return json.dumps(app.openapi(), indent=2, sort_keys=True, ensure_ascii=False) + "\n"


def main() -> None:
    sys.stdout.write(export_openapi())


if __name__ == "__main__":
    main()
