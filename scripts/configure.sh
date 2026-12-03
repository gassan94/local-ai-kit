#!/usr/bin/env bash
# Render templates/ with your profile + .env:
#   templates/*.Modelfile   → modelfiles/*.Modelfile
#   templates/opencode.json → agents/opencode/opencode.json
# Values: profiles/$PROFILE.env first, then any of the same keys set in .env override them.
# Run it after changing PROFILE or a context size; scripts/create-models.sh runs it for you.
set -euo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"; cd "$ROOT"
[ -f .env ] || { echo "No .env yet: run scripts/setup.sh (or cp .env.example .env)" >&2; exit 1; }
python3 -I - "$ROOT" <<'PY'
import os, re, sys, json
root = sys.argv[1]
def load(path):
    vals = {}
    for line in open(path):
        line = line.split("#", 1)[0].strip() if not line.strip().startswith("#") else ""
        if "=" in line:
            k, v = line.split("=", 1); vals[k.strip()] = v.strip().strip('"').strip("'")
    return vals
env = load(os.path.join(root, ".env"))
profile = env.get("PROFILE", "vram-12")
ppath = os.path.join(root, "profiles", profile + ".env")
if not os.path.exists(ppath):
    sys.exit(f"Unknown PROFILE={profile} (see profiles/)")
vals = {"OLLAMA_PORT": "11434", "SEARXNG_PORT": "8080"}
vals.update(load(ppath)); vals.update({k: v for k, v in env.items() if v != ""})
need = ["QWEN_MODEL", "FAST_MODEL", "SMART_CTX", "AGENT_CTX", "FAST_CTX", "AGENT_MAX_OUTPUT"]
missing = [k for k in need if not vals.get(k)]
if missing: sys.exit(f"Missing in profile/.env: {missing}")
def render(src, dst):
    text = open(src).read()
    out = re.sub(r"\$\{([A-Z_]+)\}", lambda m: vals[m.group(1)] if m.group(1) in vals else m.group(0), text)
    left = re.findall(r"\$\{([A-Z_]+)\}", out)
    if left: sys.exit(f"{src}: unknown placeholders {left}")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    open(dst, "w").write(out)
    return out
for name in sorted(os.listdir(os.path.join(root, "templates"))):
    src = os.path.join(root, "templates", name)
    if name.endswith(".Modelfile"):
        render(src, os.path.join(root, "modelfiles", name))
json.loads(render(os.path.join(root, "templates", "opencode.json"),
                  os.path.join(root, "agents", "opencode", "opencode.json")))
print(f"profile {profile}: main={vals['QWEN_MODEL']} fast={vals['FAST_MODEL']} "
      f"ctx smart/agent/fast={vals['SMART_CTX']}/{vals['AGENT_CTX']}/{vals['FAST_CTX']}")
PY
