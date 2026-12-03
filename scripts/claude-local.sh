#!/usr/bin/env bash
# Claude Code against the LOCAL Ollama (Anthropic Messages API, Ollama ≥ 0.14).
# Your normal `claude` is untouched: this uses a separate Claude home
# (CLAUDE_CONFIG_DIR=agents/claude) and only sets environment variables for
# this one process.
#   scripts/claude-local.sh                          # interactive, in the current dir
#   scripts/claude-local.sh -p "explain this repo"   # one-shot
#   CLAUDE_LOCAL_MODEL=gemma-fast scripts/claude-local.sh   # another main model
# Web search: Claude's built-in WebSearch/WebFetch run on Anthropic's servers
# and don't work here, so they're denied (agents/claude/settings.json). The
# SearXNG MCP server gives searxng_web_search + web_url_read instead.
set -euo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
envval() { { grep -E "^$1=" "$ROOT/.env" 2>/dev/null || true; } | tail -1 | cut -d= -f2- | cut -d'#' -f1 | tr -d ' "'"'"; }
OLLAMA_PORT="$(envval OLLAMA_PORT)"; OLLAMA_PORT="${OLLAMA_PORT:-11434}"
SEARXNG_PORT="$(envval SEARXNG_PORT)"; SEARXNG_PORT="${SEARXNG_PORT:-8080}"
OLLAMA="http://127.0.0.1:$OLLAMA_PORT"
MAIN="${CLAUDE_LOCAL_MODEL:-qwen-agent}"
FAST="${CLAUDE_LOCAL_FAST_MODEL:-gemma-fast}"
MCP_BIN="$ROOT/agents/mcp/node_modules/.bin/mcp-searxng"

command -v claude >/dev/null || { echo "claude not found on PATH" >&2; exit 1; }
curl -sf -m 3 "$OLLAMA/api/version" >/dev/null \
  || { echo "Ollama isn't answering on $OLLAMA. Start it: (cd $ROOT && docker compose up -d)" >&2; exit 1; }

# Context window: read num_ctx from the model so Claude Code compacts before Ollama truncates.
read -r ctx maxout < <(curl -sf -m 5 "$OLLAMA/api/show" -d "{\"model\":\"$MAIN\"}" | python3 -I -c '
import sys, json, re
p = json.load(sys.stdin).get("parameters", "")
c = re.search(r"^num_ctx\s+(\d+)", p, re.M); n = re.search(r"^num_predict\s+(\d+)", p, re.M)
print(c.group(1) if c else "", n.group(1) if n else "16384")' 2>/dev/null) || true
[ -n "${ctx:-}" ] || { echo "Model '$MAIN' not found in Ollama (or it has no num_ctx). Run scripts/create-models.sh" >&2; exit 1; }

# Separate Claude home: sessions, settings and permissions stay in agents/claude.
# No Anthropic account needed: every request goes to the local Ollama.
export CLAUDE_CONFIG_DIR="$ROOT/agents/claude"
[ -f "$CLAUDE_CONFIG_DIR/.claude.json" ] || echo '{"hasCompletedOnboarding": true}' > "$CLAUDE_CONFIG_DIR/.claude.json"
[ -x "$MCP_BIN" ] || echo "note: web search MCP not installed (npm install --prefix $ROOT/agents/mcp)" >&2

# Point at Ollama. AUTH_TOKEN is a placeholder (Ollama ignores it); API_KEY must be empty.
export ANTHROPIC_BASE_URL="$OLLAMA"
export ANTHROPIC_AUTH_TOKEN="ollama"
export ANTHROPIC_API_KEY=""
unset CLAUDE_CODE_OAUTH_TOKEN CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX CLAUDE_CODE_USE_FOUNDRY ANTHROPIC_CUSTOM_HEADERS

# Model tiers: opus/sonnet → main model, haiku (background tasks) → fast model.
export ANTHROPIC_MODEL="$MAIN"
export ANTHROPIC_DEFAULT_OPUS_MODEL="$MAIN"
export ANTHROPIC_DEFAULT_SONNET_MODEL="$MAIN"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="$FAST"
export CLAUDE_CODE_SUBAGENT_MODEL="$MAIN"

# Local-model limits and timeouts.
export CLAUDE_CODE_MAX_CONTEXT_TOKENS="$ctx"
export CLAUDE_CODE_MAX_OUTPUT_TOKENS="${CLAUDE_LOCAL_MAX_OUTPUT:-${maxout:-16384}}"   # = the model's num_predict
export API_TIMEOUT_MS=1800000        # long prompts take a while to process locally
export API_FORCE_IDLE_TIMEOUT=0      # don't abort while the model is quietly reading a big prompt

# SearXNG web search through MCP. --strict-mcp-config ignores any other MCP
# servers (e.g. a project's .mcp.json). The flag right after --mcp-config ends
# its value list, so it can't swallow your own arguments.
MCP_JSON="$(printf '{"mcpServers":{"searxng":{"command":"%s","env":{"SEARXNG_URL":"http://127.0.0.1:%s"}}}}' "$MCP_BIN" "$SEARXNG_PORT")"

exec claude --mcp-config "$MCP_JSON" --strict-mcp-config "$@"
