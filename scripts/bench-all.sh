#!/usr/bin/env bash
# Speed benchmark for your machine. Results: bench/results.jsonl + bench/latest.md
# Takes ~15-40 min depending on hardware. Don't use the models meanwhile.
set -uo pipefail   # no -e: one failing run must not stop the rest
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"; cd "$ROOT"
ctx=$(awk '/^PARAMETER num_ctx/ {print $3}' modelfiles/qwen-agent.Modelfile)
mkdir -p bench
{
  echo "# Benchmark $(date '+%F %T')  ($(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader | head -1))"
  echo; echo "## gemma-fast (chat, thinking off)"
  python3 -I scripts/bench.py gemma-fast --fills 8k 16k 30k
  echo; echo "## qwen-smart (chat)"
  python3 -I scripts/bench.py qwen-smart --fills 8k 14k
  echo; echo "## qwen-agent (num_ctx 32K and your profile's $ctx, prompt fills ~85%)"
  if [ "$ctx" -gt 32768 ]; then python3 -I scripts/bench.py qwen-agent --ctx 32768 "$ctx"
  else python3 -I scripts/bench.py qwen-agent --ctx "$ctx"; fi
} | tee bench/latest.md
