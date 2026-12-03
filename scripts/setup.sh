#!/usr/bin/env bash
# One-command setup. Safe to run again: it skips what's already done.
#   scripts/setup.sh          # interactive (asks before the big download)
#   scripts/setup.sh --yes    # no questions (uses the suggested profile)
# Steps: check → .env (secrets, your UID, profile) → start the stack → render
# configs → download models → create custom models → install the search MCP server.
set -euo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"; cd "$ROOT"
YES=0; [ "${1:-}" = "--yes" ] && YES=1
step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
ask()  { [ "$YES" = 1 ] && return 0; read -r -p "$1 [Y/n] " a; [[ -z "$a" || "$a" =~ ^[Yy] ]]; }
envval() { { grep -E "^$1=" .env 2>/dev/null || true; } | tail -1 | cut -d= -f2- | cut -d'#' -f1 | tr -d ' "'"'"; }

step "1/7 Checking prerequisites"
scripts/check.sh || { echo; echo "Fix the ✗ items, then run scripts/setup.sh again."; exit 1; }

step "2/7 Configuration (.env)"
if [ -f .env ]; then
  echo ".env exists, keeping it (profile: $(envval PROFILE))"
else
  vram=$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits | head -1 | tr -dc 0-9)
  if [ "$vram" -lt 10000 ]; then prof=vram-8; elif [ "$vram" -lt 14000 ]; then prof=vram-12; elif [ "$vram" -lt 20000 ]; then prof=vram-16; else prof=vram-24; fi
  echo "Detected $(( (vram + 512) / 1024 )) GB VRAM → profile $prof"
  if [ "$YES" = 0 ]; then
    read -r -p "Profile to use (vram-8 / vram-12 / vram-16 / vram-24) [$prof]: " p; prof="${p:-$prof}"
  fi
  [ -f "profiles/$prof.env" ] || { echo "Unknown profile $prof" >&2; exit 1; }
  sed -e "s/^PROFILE=.*/PROFILE=$prof/" \
      -e "s/^LOCAL_UID=.*/LOCAL_UID=$(id -u)/" -e "s/^LOCAL_GID=.*/LOCAL_GID=$(id -g)/" \
      -e "s/^SEARXNG_SECRET=.*/SEARXNG_SECRET=$(openssl rand -hex 32)/" \
      -e "s/^WEBUI_SECRET_KEY=.*/WEBUI_SECRET_KEY=$(openssl rand -hex 32)/" .env.example > .env
  chmod 600 .env
  echo "Created .env (profile $prof, UID $(id -u), new secrets)"
fi

step "3/7 Starting Ollama + Open WebUI + SearXNG"
mkdir -p data/ollama data/open-webui
docker compose up -d
printf 'waiting for the services to become healthy'
for _ in $(seq 1 60); do
  o=$(docker inspect -f '{{.State.Health.Status}}' local-ai-ollama 2>/dev/null || true)
  w=$(docker inspect -f '{{.State.Health.Status}}' local-ai-open-webui 2>/dev/null || true)
  [ "$o" = healthy ] && [ "$w" = healthy ] && break
  printf '.'; sleep 5
done; echo
docker compose ps --format 'table {{.Name}}\t{{.Status}}'
docker compose logs ollama 2>&1 | grep -q 'library=CUDA' \
  && echo "Ollama sees the GPU (CUDA)." \
  || echo "WARNING: Ollama's log doesn't show a CUDA GPU; check 'docker compose logs ollama'."

step "4/7 Rendering model files and the OpenCode config from your profile"
scripts/configure.sh

step "5/7 Downloading models"
qwen=$(awk -F'FROM ' '/^FROM/ {print $2}' modelfiles/qwen-agent.Modelfile)
fast=$(awk -F'FROM ' '/^FROM/ {print $2}' modelfiles/gemma-fast.Modelfile)
have_model() { docker compose exec -T ollama ollama list | awk 'NR>1 {print $1}' | grep -qxF "$1"; }
todo=()
for m in $qwen $fast; do have_model "$m" && echo "already present: $m" || todo+=("$m"); done
if [ "${#todo[@]}" -gt 0 ]; then
  echo "To download: ${todo[*]}  (qwen3.6:35b-a3b ≈ 22 GB, gemma4:12b ≈ 8 GB; this can take a while)"
  if ask "Download now?"; then
    for m in "${todo[@]}"; do scripts/pull-model.sh "$m"; done
  else
    echo "Skipped. Later: scripts/pull-model.sh <model>, then scripts/create-models.sh"; exit 0
  fi
fi

step "6/7 Creating qwen-smart, qwen-agent, gemma-fast"
scripts/create-models.sh

step "7/7 Web search for the agents (MCP server)"
if command -v npm >/dev/null && [ "$(node --version | tr -dc 0-9. | cut -d. -f1)" -ge 22 ]; then
  [ -x agents/mcp/node_modules/.bin/mcp-searxng ] && echo "already installed" \
    || npm install --prefix agents/mcp --no-fund --no-audit
else
  echo "Node ≥ 22 not found: skipped (agents work, but without web search)."
fi

cat <<EOF

✓ Done.

Next:
  1. Open http://localhost:$(envval OPEN_WEBUI_PORT) and create your account (the first one becomes admin).
  2. Then run: scripts/setup-openwebui.sh   (gemma-fast thinking off, adds gemma-think)
  3. Coding agents, from any project folder:
       $ROOT/scripts/opencode-local.sh
       $ROOT/scripts/claude-local.sh
  4. Optional checks: scripts/agent-smoke-test.sh opencode   and   scripts/bench.py qwen-agent --fills 8k 16k
See GUIDE.md for the walkthrough.
EOF
