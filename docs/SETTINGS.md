# Settings and why

## Ollama (`docker-compose.yml`, values in `.env`)

| Setting | Value | Why |
|---|---|---|
| port | `127.0.0.1:11434` | the host-side agents need it; nobody else on the network should reach it |
| `OLLAMA_FLASH_ATTENTION` | `1` | faster attention and less memory; required for a quantized KV cache |
| `OLLAMA_KV_CACHE_TYPE` | `q8_0` | about half the context memory of f16, with negligible quality loss, so bigger contexts fit |
| `OLLAMA_CONTEXT_LENGTH` | `32768` | default for models without their own `num_ctx` (Ollama picks as little as 4K on 12 GB). The presets set their own. |
| `OLLAMA_KEEP_ALIVE` | `10m` | the model stays loaded 10 min after the last request (the main model takes ~30 s to load) |
| `OLLAMA_MAX_LOADED_MODELS` | `1` | big models don't fit twice; web chat and agents take turns instead of fighting over VRAM |
| `OLLAMA_NUM_PARALLEL` | `1` | each parallel slot needs its own context memory; one person, one slot |
| `user: ${LOCAL_UID}:${LOCAL_GID}`, `HOME=/data` | | the files in `data/` belong to you, not root |
| GPU | `deploy.resources.reservations.devices` | needs the NVIDIA Container Toolkit |

### Mixture-of-experts offload (why no llama-server)

`qwen3.6:35b-a3b` is a MoE model: 35B parameters, ~3B active per token, 22 GB on disk.
The best setup for a small GPU keeps attention/shared layers on the GPU and the expert weights
in system RAM (`--n-cpu-moe` in llama.cpp). Ollama has no such option, and it doesn't need one:
since 0.30 it runs models in llama.cpp's server, whose automatic **fit** step does exactly that.
Attention and shared layers go to the GPU first, then as many experts as fit, and the rest
stays in RAM. This only works if the Modelfile does **not** set `num_gpu`, so none of the
templates do. Measured on 12 GB: ~8 GB of the model on the GPU, ~60 tokens/s.

## Open WebUI

| Setting | Why |
|---|---|
| `OLLAMA_BASE_URL=http://ollama:11434` | talks to Ollama over the internal Docker network |
| `ENABLE_WEB_SEARCH`, `WEB_SEARCH_ENGINE=searxng`, `SEARXNG_QUERY_URL=http://searxng:8080/search` | private web search without API keys. These only seed the first start; afterwards **Admin Panel → Settings → Web Search** is the source of truth. |
| `WEBUI_SECRET_KEY` | keeps logins valid across restarts; also needed to run as a non-root user (otherwise it tries to write the key into the image and keeps restarting) |
| `user: ${LOCAL_UID}` | data owned by you. Harmless log noise at start: `Permission denied: …/static/…` |
| model settings (`scripts/setup-openwebui.sh`) | `gemma-fast`: Think off. `gemma-think`: workspace model on gemma-fast with Think on. Web search is allowed for every model and switched on per chat. |

## SearXNG

`searxng/settings.yml`:
- JSON output on (Open WebUI and the MCP server need it)
- bot limiter off (only local clients)
- engines: DuckDuckGo, Google, Bing, Wikipedia, GitHub, Stack Overflow, Reddit
- `FORCE_OWNERSHIP=false` stops the container from changing the owner of `./searxng`

## Model presets (`templates/`, values from `profiles/`)

| | qwen-smart | qwen-agent | gemma-fast |
|---|---|---|---|
| context | `SMART_CTX` | `AGENT_CTX` | `FAST_CTX` |
| temperature | 1.0 | **0.6** | 1.0 |
| top_p / top_k / min_p | 0.95 / 20 / 0 | 0.95 / 20 / 0 | 0.95 / 64 / 0 |
| presence_penalty | 1.5 | **0** | – |
| num_predict | – | `AGENT_MAX_OUTPUT` | – |
| thinking | on | on | off (set per client) |
| source | Qwen: "thinking, general" | Qwen: "thinking, precise coding" | Google defaults |

Why `qwen-agent` differs:
- **Lower temperature**, for precise code.
- **No presence penalty.** It discourages repeating tokens, which is exactly what code and tool calls need: identifiers, paths, JSON keys.
- **Large context.** Agents send the system prompt, tool definitions and files on every turn.
- **Output cap.** It stops a runaway answer from filling the context.

**Thinking on/off can't be set in a Modelfile** (Ollama: `unknown parameter 'think'`). Each client sets it:
- Open WebUI: the model setting **Think**
- OpenCode: `options.reasoningEffort` (`"none"` = off; sent as `reasoning_effort` to `/v1`)

## OpenCode (`templates/opencode.json` → `agents/opencode/opencode.json`)

- Provider `ollama` through `@ai-sdk/openai-compatible`, at `http://127.0.0.1:<port>/v1`.
- Models:
  - default `qwen-agent`
  - small model `gemma-fast`, used for titles and other small tasks
  - also `gemma-think` and `qwen-smart`
- `limit.context` is rendered from the same profile value as the Modelfile's `num_ctx`, so
  OpenCode compacts the conversation before Ollama would cut it off.
- An `id` alias (`gemma-think` → `gemma-fast`) inherits the target's options, so each alias
  sets its own `reasoningEffort`.
- Web search:
  - **used:** the `searxng` MCP server (`searxng_web_search`, `web_url_read`); the built-in `webfetch` also works
  - **not used:** the built-in `websearch`, because it sends queries to Exa, an outside service
- What `scripts/opencode-local.sh` sets:
  - `OPENCODE_CONFIG`, and `XDG_DATA_HOME` / `XDG_STATE_HOME` / `XDG_CACHE_HOME` → `agents/opencode/state/`
  - auto-update and the models.dev catalogue fetch turned off
  - `OPENCODE_ENABLE_EXA` unset
- Config format: tested with OpenCode **1.17.3**, which uses the classic schema
  (`provider`, `mcp.<name>`). The website may already show a newer one (`providers`,
  `mcp.servers`) that 1.17.3 rejects. Validate with `opencode debug config`.

## claude-local (`scripts/claude-local.sh`)

Runs `claude` with only these environment variables set, for that one process:

| Variable | Value | Why |
|---|---|---|
| `CLAUDE_CONFIG_DIR` | `agents/claude` | separate Claude home: an existing `~/.claude` is never touched, and no login is needed |
| `ANTHROPIC_BASE_URL` | `http://127.0.0.1:11434` | Ollama ≥ 0.14 speaks the Anthropic Messages API |
| `ANTHROPIC_AUTH_TOKEN` / `ANTHROPIC_API_KEY` | `ollama` / empty | placeholder token; no real key is used |
| `ANTHROPIC_MODEL`, `…_OPUS_MODEL`, `…_SONNET_MODEL`, `CLAUDE_CODE_SUBAGENT_MODEL` | `qwen-agent` | main work |
| `ANTHROPIC_DEFAULT_HAIKU_MODEL` | `gemma-fast` | background tasks |
| `CLAUDE_CODE_MAX_CONTEXT_TOKENS` | the model's `num_ctx` (read from Ollama at launch) | Claude Code would otherwise assume 200K and overflow |
| `CLAUDE_CODE_MAX_OUTPUT_TOKENS` | the model's `num_predict` | matches the preset |
| `API_TIMEOUT_MS`, `API_FORCE_IDLE_TIMEOUT=0` | 30 min / off | reading a long prompt locally can take a while |

`agents/claude/settings.json` denies the built-in **WebSearch/WebFetch**: they run on
Anthropic's servers and don't work with local models. It also turns off telemetry and
nonessential traffic. Web search comes from the SearXNG MCP server instead
(`--mcp-config … --strict-mcp-config`, which also ignores any `.mcp.json` in your project).
