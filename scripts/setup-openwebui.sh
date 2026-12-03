#!/usr/bin/env bash
# (Re)apply the Open WebUI per-model settings. Safe to run again (idempotent).
#   - gemma-fast:latest  thinking OFF + description
#   - gemma-think        workspace model on top of gemma-fast, thinking ON
#   - qwen-smart/qwen-agent descriptions
# Needs: the stack running, and an admin account (create it at http://localhost:3000).
# Uses Open WebUI's own model layer inside the container (same as Workspace → Models).
# Tested with Open WebUI 0.13.5. If a newer version changes its internals and this fails,
# do it by hand: Workspace → Models → gemma-fast → Advanced Params → Think: Off;
# then "+ New model" → base gemma-fast, name gemma-think, Think: On.
set -euo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"; cd "$ROOT"
docker compose exec -T -w /app/backend open-webui python3 - <<'PY' 2>&1 | grep -vE "^(INFO|DEBUG|WARNING)|^\s*$"
import asyncio, sqlite3
from open_webui.models.models import Models, ModelForm, ModelMeta, ModelParams

row = sqlite3.connect('/app/backend/data/webui.db').execute(
    "select id from user where role='admin' limit 1").fetchone()
if not row:
    raise SystemExit("No admin account yet: create one at http://localhost:3000, then rerun.")
admin = row[0]

ENTRIES = [
    # id, base_model_id, name, description, params
    ("gemma-fast:latest", None, "gemma-fast",
     "Fast everyday chat, long context. Thinking off by default (turn it on per chat: Chat Controls → Think).",
     {"think": False}),
    ("gemma-think", "gemma-fast:latest", "gemma-think",
     "The fast model with thinking ON: reasons before answering. Slower than gemma-fast, better for tricky questions.",
     {"think": True}),
    ("qwen-smart:latest", None, "qwen-smart",
     "The smartest chat model here (Qwen3.6-35B-A3B), thinks before answering. Slower than gemma-fast.", {}),
    ("qwen-agent:latest", None, "qwen-agent",
     "Qwen3.6-35B-A3B tuned for coding agents (long context, low temperature). Meant for OpenCode / claude-local.", {}),
]

async def main():
    for mid, base, name, desc, params in ENTRIES:
        form = ModelForm(id=mid, base_model_id=base, name=name, meta=ModelMeta(description=desc),
                         params=ModelParams(**params), is_active=True)
        if await Models.get_model_by_id(mid):
            await Models.update_model_by_id(mid, form)
            print("updated:", mid, params)
        else:
            await Models.insert_new_model(form, admin)
            print("created:", mid, params)

asyncio.run(main())
PY
