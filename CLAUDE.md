# CLAUDE.md: local-ai-kit

A kit for running local AI on a Linux PC with an NVIDIA GPU: one **Ollama** backend in Docker
Compose serving **Open WebUI** (web chat with SearXNG web search) and two host-side
**terminal coding agents**: OpenCode and Claude Code pointed at the local Ollama (`claude-local`).
Users follow `GUIDE.md`; `README.md` is the reference, `docs/SETTINGS.md` explains every setting.

You are probably helping someone set this up on *their* machine, or adapting it (other distro,
GPU size, ports, models). Diagnose with `scripts/check.sh`, `docker compose ps` and
`docker compose logs <service>` before changing things.

## Rules
- **Ask before** running `sudo`, installing system packages, or downloading anything big
  (models are 8–22 GB each). Say what and how big.
- Ollama, Open WebUI and SearXNG run **only in Docker Compose**. The agents run on the host.
- Keep ports bound to **127.0.0.1** unless the user explicitly wants network access
  (then warn: there is no authentication on Ollama).
- **Never change the user's normal Claude Code setup** (`~/.claude/`, `~/.claude.json`, shell
  env). `claude-local` uses its own home (`CLAUDE_CONFIG_DIR=agents/claude`) and environment
  variables only for that process. Plain `claude` must keep working as before.
- Keep everything inside this folder (config, data, agent state). OpenCode also reads
  `~/.config/opencode/` (global config); don't write there.
- Look up current docs and exact model tags (ollama.com/library); don't guess tags, env var
  names or config keys. Versions here were tested together (see README).
- If something fails, explain why in plain language before retrying.
- Never commit `.env` (secrets) or `data/`.

## How it fits together
- `docker-compose.yml`: services `ollama` (GPU, `./data/ollama`), `open-webui`
  (`./data/open-webui`), `searxng` (`./searxng`). All run as `LOCAL_UID:LOCAL_GID` from `.env`.
- Profiles: `profiles/<name>.env` (models + context sizes per VRAM size) → `scripts/configure.sh`
  renders `templates/*.Modelfile` → `modelfiles/` and `templates/opencode.json` →
  `agents/opencode/opencode.json` (both generated, gitignored). `.env` can override any profile key.
  `scripts/create-models.sh` = configure + `ollama create` for each preset.
- Presets: `qwen-smart` (chat), `qwen-agent` (agents: temp 0.6, no presence penalty, big context,
  `num_predict` cap), `gemma-fast` (fast; thinking off per client). Open WebUI extras
  (`gemma-fast` Think off, `gemma-think`) come from `scripts/setup-openwebui.sh`, which uses
  Open WebUI's internal Python model layer (tested on 0.13.5; the UI steps are the fallback).
- Agents:
  - `scripts/opencode-local.sh` sets `OPENCODE_CONFIG` + XDG data/state/cache dirs → `agents/opencode/state/`
  - `scripts/claude-local.sh` sets the `ANTHROPIC_*` vars to Ollama, model tiers, and
    `CLAUDE_CODE_MAX_CONTEXT_TOKENS` / `CLAUDE_CODE_MAX_OUTPUT_TOKENS` read from the model's
    `num_ctx` / `num_predict`, plus the inline MCP config
  - web search for both: the `mcp-searxng` MCP server installed in `agents/mcp/`

## Gotchas (learned the hard way)
- **Never set `num_gpu`** in a Modelfile. Ollama (≥ 0.30, llama.cpp server inside) then does
  MoE-aware placement automatically: attention on the GPU, experts spill to RAM. There is no
  `--n-cpu-moe` option in Ollama, and none is needed.
- **Thinking can't be set in a Modelfile** (`unknown parameter 'think'`); Ollama defaults to
  think=true. Set it per client: Open WebUI `params.think`, OpenCode `options.reasoningEffort`
  (`"none"` = off). An OpenCode `id` alias inherits the target's options, so set them on each alias.
- **OpenCode config schema is version-specific.** 1.17.3 uses the classic schema (`provider`,
  `mcp.<name>`) and rejects the newer one the website may show (`providers`, `mcp.servers`).
  Validate: `OPENCODE_CONFIG=agents/opencode/opencode.json opencode debug config`.
- **Claude Code's built-in WebSearch/WebFetch run on Anthropic's servers** and fail against
  Ollama. They're denied in `agents/claude/settings.json`; SearXNG MCP replaces them.
- **`ollama pull` can stall forever.** Use `scripts/pull-model.sh` (watches the `*-partial-N`
  progress records, restarts after 120 s without progress; resumes).
- **Open WebUI as non-root needs `WEBUI_SECRET_KEY`**, or it loops on "Permission denied".
  `Permission denied …/static/…` lines at startup are harmless.
- **SearXNG changes the owner of its config folder** unless `FORCE_OWNERSHIP=false`.
- Open WebUI web-search env vars only seed the first start; afterwards the Admin Panel is the source.
- `ollama ps` misreports MoE models ("3%/97% CPU/GPU", a tiny SIZE); use `nvidia-smi`.
  `prompt_eval_count` includes cached tokens, so judge cache reuse by time.
- Agents walk up the directory tree for `CLAUDE.md`/`AGENTS.md`; `agent-smoke-test.sh` copies the
  test project to a temp dir so this file doesn't leak into the test.

## Verify changes
- `scripts/check.sh`, `docker compose config --quiet`, `bash -n scripts/*.sh`
- `scripts/configure.sh` + `opencode debug config` after touching templates or profiles
- `scripts/agent-smoke-test.sh opencode|claude` for an end-to-end agent check
- `scripts/bench.py <model> --fills 8k 16k` (or `--ctx …`) for speed and fit
