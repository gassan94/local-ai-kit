# Guide: your own local AI in about an hour

This kit sets up, on your own Linux PC with an NVIDIA GPU:

- **A ChatGPT-style web chat** in your browser (Open WebUI) with **private web search**
- **Two coding agents in the terminal** (OpenCode, and Claude Code running on your local models)
  that read and edit files and run commands in your projects

Everything runs on your machine. No accounts, no API keys, no subscriptions, and nothing
leaves your PC except web searches (sent anonymously through your own SearXNG instance).

**Time**: ~15 min of your attention + 20–60 min of downloading (~30 GB of models, ~18 GB of Docker images).

---

## 1. Do you have the right machine?

| | Minimum | Tested on |
|---|---|---|
| OS | Linux (any distro) | Arch Linux |
| GPU | NVIDIA, 8 GB VRAM | RTX 4070, 12 GB |
| RAM | 32 GB | 32 GB |
| Disk | ~50 GB free | |

Not covered: AMD/Intel GPUs, macOS, Windows (WSL2 may work but is untested).
With less than 32 GB of RAM it still works, but with a smaller main model: see `profiles/README.md`.

## 2. Install the basics (once)

You need these system parts. Install them with your distro's normal method:

1. **NVIDIA driver**: afterwards, `nvidia-smi` must list your GPU.
2. **Docker Engine + the Compose plugin**: <https://docs.docker.com/engine/install/>.
   Let your user run it without sudo:
   `sudo usermod -aG docker $USER`, then log out and back in.
3. **NVIDIA Container Toolkit** (lets Docker use the GPU):
   <https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html>,
   then `sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker`.
4. **git, curl, python3, openssl**: usually already there.
5. For the agents (optional):
   - **Node.js ≥ 22** (<https://nodejs.org/en/download>, nvm works well): needed for the agents' web search
   - **OpenCode**: `npm i -g opencode-ai@1.17.3` (the version this kit was tested with)
   - **Claude Code**: <https://code.claude.com/docs/en/setup>. No Anthropic account is needed for local use.

## 3. Get the kit and check your machine

```bash
git clone <this-repo-url> ~/local-ai
cd ~/local-ai
scripts/check.sh --gpu-test
```

`check.sh` changes nothing. It lists what's present (✓), missing (✗, with a link to fix it) or
worth knowing (!), and suggests a **profile** for your GPU. Fix every ✗ and run it again.

## 4. Run the setup

```bash
scripts/setup.sh
```

It will:
1. create `.env` with your settings and fresh secrets, and ask which **profile** to use
   (the suggestion fits your GPU; just press Enter)
2. start Ollama, Open WebUI and SearXNG in Docker (bound to `127.0.0.1` only, so no one else
   on your network can reach them)
3. ask before downloading the models (~30 GB), then download them. A stalled download restarts
   by itself.
4. create three model presets: `qwen-smart`, `qwen-agent`, `gemma-fast`
5. install the web search add-on for the agents

You can stop it at any point and run it again; it skips what's already done.

## 5. Finish the web chat

1. Open **<http://localhost:3000>** and create an account. The first account becomes the admin;
   it only exists on your machine.
2. Back in the terminal:
   ```bash
   scripts/setup-openwebui.sh
   ```
   This turns thinking off for `gemma-fast` (so it answers instantly) and adds `gemma-think`.

**Using the chat**
- Pick a model at the top:
  - **qwen-smart**: smartest, thinks before answering
  - **gemma-fast**: quick answers
  - **gemma-think**: quick model that reasons first
- **Web search**: click the globe / web search toggle under the message box before sending.
  It's off by default, so normal questions stay fast.
- The first message after a while takes up to ~30 s while the model loads.

## 6. Use the coding agents

From any project folder (commit your work first, so agent changes are easy to undo):

```bash
~/local-ai/scripts/opencode-local.sh     # OpenCode
~/local-ai/scripts/claude-local.sh       # Claude Code on your local models
```

Shortcuts for your shell (`~/.bashrc` or `~/.zshrc`):
```bash
alias lopencode=~/local-ai/scripts/opencode-local.sh
alias lclaude=~/local-ai/scripts/claude-local.sh
```

**OpenCode**
- Type a task, for example: *"run the tests and fix what fails"*.
- `/models` switches the model. **Tab** switches between the *build* agent (edits files) and
  the *plan* agent (read-only).

**claude-local**
- Works like normal Claude Code and asks before editing or running anything.
- `/status` should show `http://127.0.0.1:11434`.
- If you also use Claude Code with an Anthropic account, plain `claude` is not affected.
  The wrapper uses its own settings folder inside the kit.

**Web search in the agents**: just ask, e.g. *"search the web for the latest Python release"*.

**Try it safely first**:
```bash
scripts/agent-smoke-test.sh opencode    # or: claude
```
It gives the agent a tiny project with a bug, then checks the tests pass afterwards.

## 7. What to expect

- **Speed** (12 GB GPU):
  - qwen ~60 tokens/s
  - gemma ~70–95 tokens/s
  - long prompts read at ~500 tokens/s (qwen) and ~2000+ (gemma)

  See `docs/EXAMPLE-RESULTS.md`, and measure yours with `scripts/bench-all.sh`.
- **Quality**: very good for everyday chat, explanations, writing and small-to-medium coding
  tasks. Clearly weaker than the best cloud models on large refactors and hard debugging.
  Review the agent's changes.
- **Privacy**: chats, files and code stay on your PC.

## 8. Everyday commands

```bash
cd ~/local-ai
docker compose up -d       # start (it also starts automatically on boot)
docker compose down        # stop
docker compose ps          # status
docker compose pull && docker compose up -d   # update the apps
```
More: `README.md` (operations, backup, adding models) and `docs/TROUBLESHOOTING.md`.

## Stuck?

- Run `scripts/check.sh` again, and look at `docs/TROUBLESHOOTING.md`.
- **If you have Claude Code** (or once the local agent works), open it in `~/local-ai` and
  describe the problem. The repo's `CLAUDE.md` explains the setup to it, so it can diagnose
  and adapt things for your machine (another distro, different GPU, port clashes, …).
