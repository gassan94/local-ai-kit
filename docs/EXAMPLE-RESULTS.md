# Example results: RTX 4070 (12 GB) + 32 GB RAM, profile `vram-12`

Measured Dec 2026 with Ollama 0.40.19. Prompt filled with real Python source, thinking off,
256 generated tokens, fresh prompt each run (no cache). Measure your own with `scripts/bench-all.sh`.

| Model | Context / prompt | Prompt read (tok/s) | Generation (tok/s) | VRAM | Placement |
|---|---|---|---|---|---|
| gemma-fast | 8K | 2694 | 94 | 9.6 GB | 100% GPU |
| gemma-fast | 16K | 2596 | 87 | 9.6 GB | 100% GPU |
| gemma-fast | 30K | 2347 | 77 | 9.6 GB | 100% GPU |
| gemma-fast | 60K | 1906 | 67 | 9.6 GB | 100% GPU |
| qwen-smart | 8K | 527 | 63 | 11.1 GB | GPU + experts in RAM |
| qwen-smart | 31K | 515 | 57 | 11.1 GB | GPU + experts in RAM |
| qwen-agent | num_ctx 32K (29K prompt) | 518 | 61 | 11.1 GB | GPU + experts in RAM |
| qwen-agent | num_ctx 64K (52K prompt) | 492 | 57 | 11.2 GB | GPU + experts in RAM |
| qwen-agent | num_ctx 96K (77K prompt) | 467 | 52 | 11.1 GB | GPU + experts in RAM |
| qwen-agent | num_ctx 128K (107K prompt) | 443 | 48 | 11.0 GB | GPU + experts in RAM |

- **Load time**: Qwen ~30 s on first use, Gemma ~5 s.
- **Prompt cache works across turns**: the follow-up turn of a 19K-token conversation started in
  0.3 s (Qwen) and 0.5 s (Gemma), so only new text gets read. Ollama's `prompt_eval_count` always
  reports the full prompt even when it was cached: judge by time.
- **VRAM stays ~11 GB at every context size**: llama.cpp moves more expert weights to RAM as
  the context grows.

## Agent smoke test (`scripts/agent-smoke-test.sh`)

A bulk-discount check uses `>` instead of `>=`, so 2 tests fail. The agent must find and fix the
bug and run the tests.

| Agent | Model | Result | Time |
|---|---|---|---|
| OpenCode 1.17.3 | qwen-agent (64K) | ✅ one-line fix, tests pass, tests untouched | 147 s |
| claude-local (Claude Code 2.1.335) | qwen-agent (64K) | ✅ same fix | 47 s |

Tool calls, file edits, running commands and web search (MCP) all worked in both agents.
OpenCode is slower here because of its larger system prompt and extra turns.
