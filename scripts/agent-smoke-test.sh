#!/usr/bin/env bash
# Agent smoke test: can the agent find + fix a bug and run the tests?
#   scripts/agent-smoke-test.sh opencode [model]   # default ollama/qwen-agent
#   scripts/agent-smoke-test.sh claude   [model]   # default qwen-agent
# Copies ./agent-test to a fresh temp dir (clean state every run, and outside
# this folder so the agent doesn't pick up our CLAUDE.md), runs the agent
# non-interactively, then checks the result itself.
# Results: printed + appended to bench/agent-smoke.jsonl
set -uo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
AGENT="${1:?usage: $0 opencode|claude [model]}"
WORK="$(mktemp -d -t agent-smoke.XXXXXX)"
cp -r "$ROOT/agent-test" "$WORK/shop"
cd "$WORK/shop"
git init -q -b main && git add -A && git -c user.name=smoke -c user.email=smoke@localhost commit -qm "initial (failing tests)"

PROMPT='The tests in this repo fail. Run them with `python3 -m unittest discover -s tests -v`, find the bug, fix it in the source code (do not modify the tests), then run the tests again to confirm they all pass. Finish with a one-sentence summary of the fix.'
LOG="$WORK/agent.log"
start=$(date +%s)
case "$AGENT" in
  opencode)
    MODEL="${2:-ollama/qwen-agent}"
    timeout 1200 "$ROOT/scripts/opencode-local.sh" run -m "$MODEL" "$PROMPT" >"$LOG" 2>&1; rc=$? ;;
  claude)
    MODEL="${2:-qwen-agent}"
    CLAUDE_LOCAL_MODEL="$MODEL" timeout 1200 "$ROOT/scripts/claude-local.sh" -p "$PROMPT" \
      --permission-mode acceptEdits \
      --allowedTools "Read" "Edit" "Write" "Glob" "Grep" "Bash(python3 -m unittest:*)" "Bash(git diff:*)" "Bash(git status:*)" "Bash(ls:*)" "Bash(cat:*)" \
      --output-format text >"$LOG" 2>&1; rc=$? ;;
  *) echo "unknown agent: $AGENT" >&2; exit 2 ;;
esac
secs=$(( $(date +%s) - start ))

if python3 -m unittest discover -s tests >/dev/null 2>&1; then tests=pass; else tests=FAIL; fi
if git diff --quiet HEAD -- tests; then tests_untouched=yes; else tests_untouched=NO; fi
changed="$(git diff --name-only HEAD | tr '\n' ' ')"
tool_calls=$(grep -cE '⚙|→|Bash|Edit|Read|unittest' "$LOG" || true)

echo "agent=$AGENT model=$MODEL exit=$rc time=${secs}s tests_after=$tests tests_untouched=$tests_untouched changed=[${changed% }]"
echo "--- diff"; git diff HEAD -- . ':!tests' | head -30
echo "--- agent output (last 15 lines)"; grep -v '^\s*$' "$LOG" | tail -15
mkdir -p "$ROOT/bench"
printf '{"ts":"%s","agent":"%s","model":"%s","exit":%d,"seconds":%d,"tests_after":"%s","tests_untouched":"%s","changed":"%s"}\n' \
  "$(date '+%F %T')" "$AGENT" "$MODEL" "$rc" "$secs" "$tests" "$tests_untouched" "${changed% }" >> "$ROOT/bench/agent-smoke.jsonl"
echo "(work dir kept for inspection: $WORK)"
