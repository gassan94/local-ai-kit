#!/usr/bin/env bash
# Check that this machine has what local-ai needs. Changes nothing.
#   scripts/check.sh            # quick checks
#   scripts/check.sh --gpu-test # also run a tiny container that must see the GPU (pulls ubuntu, ~30 MB)
# Exit code 0 = all required parts present.
set -uo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
fail=0; warn=0
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$*"; fail=1; }
note() { printf '  \033[33m!\033[0m %s\n' "$*"; warn=1; }
hint() { printf '      → %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
verge() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1)" = "$2" ]; }   # $1 >= $2

echo "System"
if [ "$(uname -s)" = Linux ]; then
  ok "Linux: $( . /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-unknown distro}" ), kernel $(uname -r)"
else
  bad "Linux required (this kit targets Linux + NVIDIA)"; fi
ram_gb=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)
if [ "$ram_gb" -ge 30 ]; then ok "RAM: ${ram_gb} GB"
else note "RAM: ${ram_gb} GB. The main model (qwen3.6:35b-a3b) needs ~24 GB of free RAM+VRAM combined"
     hint "see profiles/README.md: with < 32 GB RAM use the fast model for everything"; fi

echo "GPU"
vram_mib=0
if have nvidia-smi && nvidia-smi >/dev/null 2>&1; then
  IFS=, read -r gname vram_mib drv < <(nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader,nounits | head -1)
  ok "NVIDIA GPU: ${gname# } ($(( (${vram_mib// /} + 512) / 1024 )) GB), driver ${drv# }"
else
  bad "NVIDIA driver / nvidia-smi not working"
  hint "install your distro's NVIDIA driver package, reboot, then 'nvidia-smi' must list the GPU"
  hint "AMD/Intel GPUs and macOS are not covered by this kit"
fi

echo "Docker"
if have docker; then
  if docker info >/dev/null 2>&1; then
    ok "Docker $(docker version --format '{{.Server.Version}}' 2>/dev/null) (daemon reachable without sudo)"
  else
    bad "Docker installed but not usable as your user"
    hint "start it: sudo systemctl enable --now docker"
    hint "add yourself to the docker group: sudo usermod -aG docker \$USER, then log out and in"
  fi
  if docker compose version >/dev/null 2>&1; then ok "Docker Compose $(docker compose version --short 2>/dev/null)"
  else bad "Docker Compose plugin missing"; hint "https://docs.docker.com/compose/install/linux/"; fi
  if docker info --format '{{json .Runtimes}}' 2>/dev/null | grep -q nvidia || have nvidia-ctk; then
    ok "NVIDIA Container Toolkit present"
  else
    bad "NVIDIA Container Toolkit missing (containers can't use the GPU)"
    hint "https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html"
    hint "then: sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker"
  fi
  if [ "${1:-}" = "--gpu-test" ]; then
    if docker run --rm --gpus all ubuntu:24.04 nvidia-smi -L >/dev/null 2>&1; then ok "GPU visible inside a container"
    else bad "a test container could not see the GPU (toolkit not configured for Docker?)"; fi
  fi
else
  bad "Docker not installed"; hint "https://docs.docker.com/engine/install/ (or your distro's docker package)"
fi

echo "Disk"
free_gb=$(df -BG --output=avail "$ROOT" | tail -1 | tr -dc 0-9)
if [ "$free_gb" -ge 45 ]; then ok "${free_gb} GB free here (models ~30 GB + room)"
else bad "only ${free_gb} GB free in $ROOT (need ~45 GB: models ~30 GB)"; fi
droot=$(docker info --format '{{.DockerRootDir}}' 2>/dev/null || true)
if [ -n "$droot" ] && [ -d "$droot" ]; then
  dfree=$(df -BG --output=avail "$droot" 2>/dev/null | tail -1 | tr -dc 0-9)
  if [ -n "$dfree" ] && [ "$dfree" -ge 25 ]; then ok "${dfree} GB free for Docker images ($droot, images ~18 GB)"
  elif [ -n "$dfree" ]; then note "${dfree} GB free for Docker images in $droot (images ~18 GB)"; fi
fi

echo "Ports (127.0.0.1)"
for p in 11434 3000 8080; do
  if ss -ltnH "sport = :$p" 2>/dev/null | grep -q .; then
    if docker ps --format '{{.Names}} {{.Ports}}' 2>/dev/null | grep -q "local-ai-.*:$p->"; then ok "$p used by this stack"
    else note "port $p is already in use (another Ollama/Open WebUI?). Stop it, or change the port in .env"; fi
  else ok "$p free"; fi
done

echo "Tools"
for t in curl git python3 openssl; do
  if have "$t"; then ok "$t"; else bad "$t missing (install it with your package manager)"; fi
done
if have node; then
  nv=$(node --version | tr -d v)
  if verge "$nv" 22; then ok "Node $nv (for the web search MCP server)"
  else note "Node $nv is too old for the web search MCP server (needs ≥ 22)"; hint "https://nodejs.org/en/download (nvm works well)"; fi
  have npm || note "npm missing"
else
  note "Node not installed: agents will work, but without web search"; hint "https://nodejs.org/en/download (Node ≥ 22)"
fi

echo "Agents (optional, install the ones you want)"
if have opencode; then
  ov=$(opencode --version 2>/dev/null | tail -1)
  if [ "$ov" = "1.17.3" ]; then ok "OpenCode $ov (tested version)"
  else note "OpenCode $ov: the config was tested with 1.17.3; newer versions may change the config format"
       hint "check: OPENCODE_CONFIG=$ROOT/agents/opencode/opencode.json opencode debug config"
       hint "or install the tested version: npm i -g opencode-ai@1.17.3"; fi
else note "OpenCode not installed"; hint "npm i -g opencode-ai@1.17.3   (docs: https://opencode.ai/docs/)"; fi
if have claude; then ok "Claude Code $(claude --version 2>/dev/null | head -1)"
else note "Claude Code not installed (optional; no Anthropic account needed for local use)"; hint "https://code.claude.com/docs/en/setup"; fi

echo
if [ "$fail" -ne 0 ]; then echo "✗ Something required is missing: fix the ✗ items above, then run this again."; exit 1; fi
[ "$warn" -ne 0 ] && echo "✓ Required parts present (see the ! notes)." || echo "✓ All good."
if [ "$vram_mib" -gt 0 ] 2>/dev/null; then
  v=${vram_mib// /}; if [ "$v" -lt 10000 ]; then prof=vram-8; elif [ "$v" -lt 14000 ]; then prof=vram-12; elif [ "$v" -lt 20000 ]; then prof=vram-16; else prof=vram-24; fi
  echo "Suggested profile for your GPU: $prof (see profiles/README.md)"
fi
exit 0
