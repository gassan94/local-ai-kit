# local-ai-kit

Run your own AI on a Linux PC with an NVIDIA GPU: **one Ollama backend** (Docker) serving

1. **Web chat**: Open WebUI at `http://localhost:3000`, with private web search (SearXNG)
2. **Terminal coding agents**: **OpenCode** and **Claude Code on local models** (`claude-local`)

No accounts or API keys. Everything stays on your machine; all ports bind to `127.0.0.1`.

👉 **New here? Read [GUIDE.md](GUIDE.md)**: step by step, about an hour, mostly downloading.

```
 browser ──► Open WebUI :3000 ──┐
                                ├──► Ollama :11434 (GPU + RAM) ──► qwen-smart / qwen-agent / gemma-fast
 scripts/opencode-local.sh ─────┤
 scripts/claude-local.sh ───────┘
        └── mcp-searxng ──► SearXNG :8080 ◄── Open WebUI web search
```

## Quick start

```bash
git clone <this-repo-url> ~/local-ai && cd ~/local-ai
scripts/check.sh --gpu-test     # what's missing? (changes nothing)
scripts/setup.sh                # .env, start stack, download (~30 GB), create models
# open http://localhost:3000, create your account, then:
scripts/setup-openwebui.sh
scripts/opencode-local.sh       # or scripts/claude-local.sh, from any project folder
```

## Requirements

- **Linux** with an **NVIDIA GPU** (8 GB+ VRAM) and **32 GB RAM** recommended
- NVIDIA driver, Docker + Compose plugin, NVIDIA Container Toolkit
- ~50 GB free disk
- For the agents: Node ≥ 22 (web search), OpenCode 1.17.3 (tested version), Claude Code (optional)

## Models and profiles

| Preset | Base | Use |
|---|---|---|
| `qwen-smart` | `qwen3.6:35b-a3b` (MoE: 35B total, ~3B active) | web chat, thinks before answering |
| `qwen-agent` | `qwen3.6:35b-a3b` | coding agents: low temperature, large context |
| `gemma-fast` | `gemma4:12b` (or `gemma4:e4b` on 8 GB) | fast chat, thinking off |
| `gemma-think` | gemma-fast with thinking on | Open WebUI + OpenCode entry |

Context sizes and the fast model depend on your GPU: see **[profiles/README.md](profiles/README.md)**.
Change `PROFILE=` (or e.g. `AGENT_CTX=`) in `.env`, then run `scripts/create-models.sh`.

## Layout

```
docker-compose.yml     the stack (ollama, open-webui, searxng)
.env.example           settings template (setup.sh creates .env with secrets)
profiles/              models + context sizes per GPU size
templates/             Modelfiles + OpenCode config with ${PLACEHOLDERS}
searxng/settings.yml   search engines
scripts/
  check.sh             prerequisite check
  setup.sh             one-command setup
  configure.sh         render templates/ → modelfiles/ + agents/opencode/opencode.json
  create-models.sh     (re)create the presets in Ollama
  pull-model.sh        download a model, auto-restarting stalled downloads
  setup-openwebui.sh   Open WebUI model settings (gemma think off, gemma-think)
  opencode-local.sh    OpenCode against local Ollama (config + state kept in this folder)
  claude-local.sh      Claude Code against local Ollama (separate Claude home in this folder)
  bench.py, bench-all.sh   speed benchmarks
  agent-smoke-test.sh  agent fixes a bug in agent-test/, result is checked
agents/                agent settings and state (mcp/, claude/, opencode/)
agent-test/            tiny project with a bug, for the smoke test
data/                  created at setup: models, chats (yours, not in git)
docs/                  SETTINGS.md (every setting and why), TROUBLESHOOTING.md, EXAMPLE-RESULTS.md
CLAUDE.md              context for Claude Code / AI agents working on this repo
```

## Operations

```bash
docker compose up -d                 # start (also on boot: restart: unless-stopped)
docker compose down                  # stop; data stays in ./data
docker compose ps                    # status
docker compose logs -f ollama        # logs
docker compose exec ollama ollama ps # loaded model
```

**Update**
```bash
docker compose pull && docker compose up -d && docker image prune   # apps
scripts/pull-model.sh qwen3.6:35b-a3b && scripts/create-models.sh   # newer model build
```
Pin versions in `.env` (`OLLAMA_IMAGE_TAG=…`) to freeze. After updating OpenCode, check its config still
loads: `OPENCODE_CONFIG=agents/opencode/opencode.json opencode debug config`.

**Back up** (everything is in this folder):
```bash
docker compose down
tar --exclude=./data/ollama/models -czf ~/local-ai-backup-$(date +%F).tgz .
docker compose up -d
```
Models are excluded (re-downloadable); remove the `--exclude` to include them.

**Switch models in the agents**
- **OpenCode**: `/models`, or `scripts/opencode-local.sh -m ollama/gemma-fast`.
- **claude-local**: `CLAUDE_LOCAL_MODEL=gemma-fast scripts/claude-local.sh`.

**Add a model**
1. `scripts/pull-model.sh <tag>`. Look up exact tags on <https://ollama.com/library>.
2. Optional: add a template in `templates/` (never set `num_gpu`), then run `scripts/create-models.sh`.
3. Open WebUI shows it automatically. For OpenCode, add it to `templates/opencode.json` and run
   `scripts/configure.sh`.
4. Check it: `scripts/bench.py <name> --fills 8k 16k` and `scripts/agent-smoke-test.sh opencode ollama/<name>`.

## More

- **[GUIDE.md](GUIDE.md)**: walkthrough for first-time setup
- **[docs/SETTINGS.md](docs/SETTINGS.md)**: every setting and why
- **[docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)**
- **[docs/EXAMPLE-RESULTS.md](docs/EXAMPLE-RESULTS.md)**: benchmarks and agent test on an RTX 4070

Tested combination (Dec 2026): Ollama 0.40.19, Open WebUI 0.13.5, SearXNG 2026.12.1, OpenCode 1.17.3,
Claude Code 2.1.335, mcp-searxng 2.12.0.
