# Hardware profiles

A profile picks the models and context sizes for a GPU size. `scripts/setup.sh`
detects your VRAM and suggests one; you can change `PROFILE=` in `.env` and run
`scripts/create-models.sh` again at any time.

| Profile | GPU VRAM | System RAM | Main model | Fast model | Agent context | Status |
|---|---|---|---|---|---|---|
| `vram-8`  | 8 GB  | 32 GB+ | qwen3.6:35b-a3b | gemma4:e4b-it-q4_K_M | 32K | untested estimate |
| `vram-12` | 12 GB | 32 GB+ | qwen3.6:35b-a3b | gemma4:12b | 64K | **tested** (RTX 4070, 32 GB RAM) |
| `vram-16` | 16 GB | 32 GB+ | qwen3.6:35b-a3b | gemma4:12b | 128K | untested estimate |
| `vram-24` | 24 GB | 32 GB+ | qwen3.6:35b-a3b | gemma4:12b | 128K | untested estimate |

Why the same main model everywhere: Qwen3.6-35B-A3B is a mixture-of-experts model
(35B total, ~3B active per token). Ollama keeps the attention layers and as many
experts as fit on the GPU and the rest in system RAM, so it runs well even on
smaller GPUs, but it needs **about 24 GB of free RAM + VRAM combined** (the file is
22 GB). With less than 32 GB of system RAM, use a profile's fast model for everything
(set `QWEN_MODEL` to the same value as `FAST_MODEL`) or pick a smaller model.

Untested profiles are reasoned from the 12 GB measurements: run
`scripts/bench.py qwen-agent --ctx 32k 64k` after setup and adjust `AGENT_CTX` if
speed or memory isn't right. Please report results back to whoever shared this kit.
