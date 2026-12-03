# Troubleshooting

First: `scripts/check.sh` and `docker compose ps`.

| Symptom | Cause / fix |
|---|---|
| `check.sh`: Docker not usable as your user | `sudo usermod -aG docker $USER`, log out and in |
| `check.sh`: NVIDIA Container Toolkit missing / `--gpu-test` fails | install the toolkit, then `sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker` |
| Port 11434 / 3000 / 8080 already in use | another Ollama or Open WebUI is running (e.g. a desktop Ollama: `systemctl stop ollama`), or change `OLLAMA_PORT` etc. in `.env` |
| Ollama doesn't use the GPU | `docker compose logs ollama \| grep "inference compute"` should show `library=CUDA` and your GPU |
| Agent says Ollama isn't answering | `docker compose up -d` |
| First answer takes ~30 s | the main model is loading (it stays loaded 10 min). Normal. |
| Everything slow, models keep reloading | web chat and an agent use different models, and only one fits in memory. Use the same model or take turns. |
| Out of memory / very slow on load | context too large for your GPU+RAM: lower `AGENT_CTX` etc. in `.env` (or pick a smaller profile), then `scripts/create-models.sh` |
| `ollama pull` stuck at the same % | the download connection hung. `scripts/pull-model.sh <tag>` restarts it automatically and resumes. |
| HTTP 400, or the agent ignores the start of a long file | prompt longer than the model's context: raise it (see above), or start a new session |
| Open WebUI keeps restarting | `WEBUI_SECRET_KEY` missing from `.env` (needed to run as a non-root user) |
| Open WebUI: changed web search env vars, nothing happens | they only seed the first start: change it in Admin Panel → Settings → Web Search |
| Web search returns nothing | `curl '127.0.0.1:8080/search?q=test&format=json'`. Google/DuckDuckGo sometimes block (CAPTCHA); the other engines still answer. `docker compose logs searxng`. |
| `./searxng` owned by another user | keep `FORCE_OWNERSHIP=false`; fix once: `docker run --rm -v "$PWD/searxng:/d" alpine chown -R $(id -u):$(id -g) /d` |
| `setup-openwebui.sh` fails | probably a newer Open WebUI. Do it in the UI: Workspace → Models → gemma-fast → Advanced Params → Think: Off; "+ New model" from gemma-fast, name `gemma-think`, Think: On |
| OpenCode: "Unrecognized key …" | your OpenCode version uses a different config format. Install the tested one (`npm i -g opencode-ai@1.17.3`) or adapt `templates/opencode.json` to the current docs |
| OpenCode hangs at startup with no output | seen rarely, not reproducible: Ctrl+C and retry. `--print-logs` shows where it stops. |
| OpenCode/claude-local: no web search tool | `npm install --prefix agents/mcp` (needs Node ≥ 22) |
| claude-local asks you to log in | you ran plain `claude`: use `scripts/claude-local.sh`. In it, `/status` should show `127.0.0.1:11434`. |
| claude-local prints `[claude-code:unrecognized_model]` | harmless: Claude Code doesn't know the local model's name; the context size is set explicitly |
| `ollama ps` shows "3%/97% CPU/GPU" and a tiny SIZE for qwen | misleading display; `nvidia-smi` shows the real VRAM use |

Still stuck? If you have Claude Code (or once the local agent runs), open it in this folder and
describe the problem: `CLAUDE.md` gives it the context to diagnose it.
