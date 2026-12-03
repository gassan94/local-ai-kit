#!/usr/bin/env python3
"""Benchmark Ollama models at different context fills.

Measures, per (model, context size):
  - prompt processing speed (tok/s): how fast a long prompt is read in.
    This is what agents feel most, because they send big prompts every turn.
  - generation speed (tok/s)
  - load time, VRAM used, Ollama's CPU/GPU split

The prompt is filled with real Python source (stdlib files), close to what a
coding agent sends. Each run starts with a random tag, so no prompt cache is reused.

Usage:
  scripts/bench.py gemma-fast --fills 8k 16k 32k
  scripts/bench.py qwen-agent --ctx 32k 48k 64k     # set num_ctx per run, fill ~85%
  scripts/bench.py qwen-smart --fills 8k 16k 30k --think
Results are appended to bench/results.jsonl and printed as a Markdown table.
"""
import argparse, glob, json, os, random, subprocess, sys, time, urllib.error, urllib.request

OLLAMA = os.environ.get("OLLAMA_URL", "http://127.0.0.1:11434")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "bench", "results.jsonl")


def k(s):  # "16k" -> 16384
    s = s.lower()
    return int(float(s[:-1]) * 1024) if s.endswith("k") else int(s)


def post(path, body, timeout=1800):
    req = urllib.request.Request(OLLAMA + path, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def corpus():
    files = sorted(glob.glob("/usr/lib/python3*/[a-z]*.py"))
    text = ""
    for f in files:
        try:
            text += f"\n# ===== {os.path.basename(f)} =====\n" + open(f, encoding="utf-8").read()
        except Exception:
            pass
        if len(text) > 2_000_000:
            break
    return text


def gpu_mem():
    try:
        out = subprocess.run(["nvidia-smi", "--query-gpu=memory.used,memory.total",
                              "--format=csv,noheader,nounits"], capture_output=True, text=True).stdout
        used, total = [int(x) for x in out.strip().split(",")]
        return f"{used/1024:.1f}/{total/1024:.1f} GB"
    except Exception:
        return "?"


def ollama_ps(model):
    try:
        out = subprocess.run(["docker", "compose", "exec", "-T", "ollama", "ollama", "ps"],
                             cwd=ROOT, capture_output=True, text=True).stdout
        for line in out.splitlines():
            if line.startswith(model):
                parts = line.split()
                # PROCESSOR column is either "100% GPU" or "3%/97% CPU/GPU"
                i = next(j for j, p in enumerate(parts) if "%" in p)
                return " ".join(parts[i:i + 2])
    except Exception:
        pass
    return "?"


def run(model, n_tokens, num_ctx, think, text, chars_per_tok, gen_tokens):
    tag = f"[run {random.randrange(10**9)}]\n"
    n_chars = int(n_tokens * chars_per_tok)
    start = random.randrange(0, max(1, len(text) - n_chars))
    prompt = (tag + "Here is some Python source code:\n```python\n" + text[start:start + n_chars] +
              "\n```\nIn 3 short bullet points, what kinds of functionality does this code contain?")
    opts = {"num_predict": gen_tokens, "temperature": 0}
    if num_ctx:
        opts["num_ctx"] = num_ctx
    t0 = time.time()
    try:
        d = post("/api/chat", {"model": model, "stream": False, "think": think,
                               "messages": [{"role": "user", "content": prompt}], "options": opts})
    except urllib.error.HTTPError as e:
        body = e.read().decode(errors="replace")[:200]
        return {"model": model, "num_ctx": num_ctx, "think": think, "target_tokens": n_tokens,
                "error": f"HTTP {e.code}: {body}", "ts": time.strftime("%Y-%m-%d %H:%M:%S")}, None
    wall = time.time() - t0
    pe, pd = d.get("prompt_eval_count", 0), d.get("prompt_eval_duration", 1)
    ec, ed = d.get("eval_count", 0), d.get("eval_duration", 1)
    return {
        "model": model, "num_ctx": num_ctx, "think": think,
        "prompt_tokens": pe, "prompt_tps": round(pe / pd * 1e9, 1),
        "gen_tokens": ec, "gen_tps": round(ec / ed * 1e9, 1),
        "load_s": round(d.get("load_duration", 0) / 1e9, 1), "wall_s": round(wall, 1),
        "vram": gpu_mem(), "split": ollama_ps(model),
        "truncated": pe < n_tokens * 0.8,
        "ts": time.strftime("%Y-%m-%d %H:%M:%S"),
    }, (n_chars / pe if pe > 1000 else None)   # measured chars/token, to re-calibrate


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("model")
    ap.add_argument("--fills", nargs="*", default=[], help="prompt sizes with the model's own num_ctx, e.g. 8k 16k")
    ap.add_argument("--ctx", nargs="*", default=[], help="num_ctx values to test; prompt fills ~90%% of each")
    ap.add_argument("--think", action="store_true", help="leave thinking on (default: off, for comparable gen counts)")
    ap.add_argument("--gen", type=int, default=256, help="tokens to generate (default 256)")
    a = ap.parse_args()

    text = corpus()
    # Calibrate chars/token for this model's tokenizer on a few spread-out samples.
    ratios = []
    for off in (0, len(text) // 3, 2 * len(text) // 3):
        sample = text[off:off + 40000]
        cal = post("/api/chat", {"model": a.model, "stream": False, "think": False,
                                 "messages": [{"role": "user", "content": sample}],
                                 "options": {"num_predict": 1}})
        ratios.append(len(sample) / max(1, cal.get("prompt_eval_count", 12000)))
    cpt = min(ratios)   # pessimistic: more tokens per char, so we don't overshoot num_ctx
    print(f"{a.model}: {cpt:.2f} chars/token (samples {[round(r, 2) for r in ratios]})", file=sys.stderr)

    plan = [(k(f), None) for f in a.fills] + [(int(k(c) * 0.85) - a.gen, k(c)) for c in a.ctx]
    rows = []
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    for n_tok, ctx in plan:
        print(f"  running: {n_tok} prompt tokens, num_ctx={ctx or 'model default'} ...", file=sys.stderr, flush=True)
        r, measured = run(a.model, n_tok, ctx, a.think, text, cpt, a.gen)
        if measured:
            cpt = min(cpt, measured)   # tighten the estimate with real token counts
        rows.append(r)
        with open(OUT, "a") as f:
            f.write(json.dumps(r) + "\n")

    print(f"\n| model | num_ctx | prompt tok | prompt tok/s | gen tok/s | load s | wall s | VRAM | split |")
    print("|---|---|---|---|---|---|---|---|---|")
    for r in rows:
        if "error" in r:
            print(f"| {r['model']} | {r['num_ctx'] or 'default'} | ~{r['target_tokens']} | ✗ {r['error'][:60]} | | | | | |")
            continue
        warn = " ⚠ truncated" if r["truncated"] else ""
        print(f"| {r['model']} | {r['num_ctx'] or 'default'} | {r['prompt_tokens']}{warn} | {r['prompt_tps']} | "
              f"{r['gen_tps']} | {r['load_s']} | {r['wall_s']} | {r['vram']} | {r['split']} |")


if __name__ == "__main__":
    main()
