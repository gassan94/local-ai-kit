#!/usr/bin/env bash
# (Re)create the custom Ollama models. Renders templates/ with your profile first
# (scripts/configure.sh), then runs ollama create for each modelfiles/*.Modelfile.
#   scripts/create-models.sh                 # all models
#   scripts/create-models.sh qwen-agent      # just one (or several)
# The model name is the file name without .Modelfile. The base model (FROM)
# must already be pulled. ./modelfiles is mounted at /modelfiles in the container.
set -euo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
cd "$ROOT"
scripts/configure.sh

if [ "$#" -gt 0 ]; then
  names=("$@")
else
  names=()
  for f in modelfiles/*.Modelfile; do names+=("$(basename "$f" .Modelfile)"); done
fi

installed="$(docker compose exec -T ollama ollama list | awk 'NR>1 {print $1}')"
for name in "${names[@]}"; do
  file="modelfiles/$name.Modelfile"
  [ -f "$file" ] || { echo "!! $file not found" >&2; exit 1; }
  base="$(awk 'toupper($1)=="FROM" {print $2; exit}' "$file")"
  if ! grep -qxF "$base" <<<"$installed" && ! grep -qxF "$base:latest" <<<"$installed"; then
    echo "!! $name: base model '$base' is not pulled. Run:"
    echo "   docker compose exec ollama ollama pull $base"
    exit 1
  fi
  echo "==> $name  (FROM $base)"
  docker compose exec -T ollama ollama create "$name" -f "/modelfiles/$name.Modelfile"
done
echo
docker compose exec -T ollama ollama list
