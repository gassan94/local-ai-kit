#!/usr/bin/env bash
# OpenCode against the local Ollama, with all config and state kept in this folder.
#   scripts/opencode-local.sh                         # TUI in the current directory
#   scripts/opencode-local.sh ~/code/myproject        # TUI in a project
#   scripts/opencode-local.sh run "explain this repo" # one-shot
#   scripts/opencode-local.sh -m ollama/gemma-fast    # another model
# Config: agents/opencode/opencode.json (default qwen-agent, small gemma-fast,
# SearXNG web search through MCP). Sessions/logs/cache: agents/opencode/state/.
# The global ~/.config/opencode is still read by OpenCode (keep it empty).
set -euo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
envval() { { grep -E "^$1=" "$ROOT/.env" 2>/dev/null || true; } | tail -1 | cut -d= -f2- | cut -d'#' -f1 | tr -d ' "'"'"; }
OLLAMA_PORT="$(envval OLLAMA_PORT)"; OLLAMA_PORT="${OLLAMA_PORT:-11434}"
SEARXNG_PORT="$(envval SEARXNG_PORT)"; SEARXNG_PORT="${SEARXNG_PORT:-8080}"

command -v opencode >/dev/null || { echo "opencode not found on PATH (installed via npm under nvm?)" >&2; exit 1; }
command -v node     >/dev/null || { echo "node not found on PATH (needed for the SearXNG MCP server)" >&2; exit 1; }
[ -f "$ROOT/agents/opencode/opencode.json" ] || { echo "No OpenCode config yet: run $ROOT/scripts/setup.sh (or scripts/configure.sh)" >&2; exit 1; }
[ -x "$ROOT/agents/mcp/node_modules/.bin/mcp-searxng" ] || echo "note: web search MCP not installed (npm install --prefix $ROOT/agents/mcp)" >&2
curl -sf -m 3 "http://127.0.0.1:$OLLAMA_PORT/api/version" >/dev/null \
  || { echo "Ollama isn't answering on 127.0.0.1:$OLLAMA_PORT. Start it: (cd $ROOT && docker compose up -d)" >&2; exit 1; }

export LOCAL_AI_ROOT="$ROOT"                      # used by {env:LOCAL_AI_ROOT} in opencode.json
export OPENCODE_CONFIG="$ROOT/agents/opencode/opencode.json"
export XDG_DATA_HOME="$ROOT/agents/opencode/state/data"   # sessions, logs, auth
export XDG_STATE_HOME="$ROOT/agents/opencode/state/state"
export XDG_CACHE_HOME="$ROOT/agents/opencode/state/cache"
export OPENCODE_DISABLE_AUTOUPDATE=1
export OPENCODE_DISABLE_MODELS_FETCH=1             # models are defined locally; skip the models.dev catalogue fetch
unset OPENCODE_ENABLE_EXA                         # built-in websearch = hosted Exa; we use local SearXNG

exec opencode "$@"
