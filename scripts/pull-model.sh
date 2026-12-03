#!/usr/bin/env bash
# Pull an Ollama model and restart the pull automatically if it stalls.
#   scripts/pull-model.sh qwen3.6:35b-a3b [stall_seconds=120]
# Why: a pull can hang forever when the download connection goes quiet without
# closing. Restarting resumes from the parts already downloaded.
set -uo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
cd "$ROOT"
MODEL="${1:?usage: $0 <model:tag> [stall_seconds]}"
STALL="${2:-120}"
BLOBS="$ROOT/data/ollama/models/blobs"

progress() {  # bytes completed, summed over Ollama's *-partial-N progress records
  python3 -I - "$BLOBS" <<'PY'
import glob, json, os, sys
done = 0
for f in glob.glob(os.path.join(sys.argv[1], "*-partial-*")):
    try: done += json.load(open(f)).get("Completed", 0)
    except Exception: pass
print(done)
PY
}

for attempt in 1 2 3 4 5 6 7 8 9 10; do
  echo "==> pull $MODEL (attempt $attempt)"
  docker compose exec -T ollama ollama pull "$MODEL" >/dev/null 2>&1 &
  pid=$!
  last="$(progress)"; quiet=0
  while kill -0 "$pid" 2>/dev/null; do
    sleep 15
    now="$(progress)"
    if [ "$now" != "$last" ]; then
      quiet=0; printf '    %.2f GB downloaded\n' "$(python3 -I -c "print($now/1e9)")"
    else
      quiet=$((quiet + 15))
    fi
    last="$now"
    if [ "$quiet" -ge "$STALL" ]; then
      echo "    no progress for ${STALL}s: restarting the pull (it resumes)"
      docker compose exec -T ollama sh -c "pkill -f 'ollama pull $MODEL'" || true
      wait "$pid" 2>/dev/null
      continue 2
    fi
  done
  if wait "$pid"; then
    echo "==> done: $MODEL"
    docker compose exec -T ollama ollama list | grep -F "${MODEL%%:*}" || true
    exit 0
  fi
  echo "    pull exited with an error; retrying in 10s"; sleep 10
done
echo "!! giving up on $MODEL after 10 attempts" >&2
exit 1
