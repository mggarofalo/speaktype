#!/usr/bin/env python3
"""Interleaved benchmark matrix for warmbench.

  matrix.py OUT.jsonl ROUNDS name=ARGS [name=ARGS ...]

Each condition runs once per round, round-robin, a fresh process each time, so
background load from other jobs on the machine lands on every condition alike.
Prefix flags in ARGS: COLD_METAL (delete the bench's Metal caches first),
COLD_FILE (load from a fresh F_NOCACHE copy of the model). Then `summary`.
"""
import json, os, re, shlex, statistics as st, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.environ.get("BIN", os.path.join(HERE, "warmbench"))
BID = os.environ.get("BID", "dev.speaktype.warmbench")
CACHE = subprocess.check_output(["getconf", "DARWIN_USER_CACHE_DIR"], text=True).strip()
LOCK = os.path.expanduser("~/.local/state/speaktype-perf/gpu.lock")  # shared with the other perf jobs
SCRATCH = os.environ.get("SCRATCH", os.path.expanduser("~/.local/state/handoffs/perf-warmup"))


def run_one(name, argstr):
    args = shlex.split(os.path.expandvars(argstr))
    cold_metal = "COLD_METAL" in args
    cold_file = "COLD_FILE" in args
    args = [a for a in args if a not in ("COLD_METAL", "COLD_FILE")]
    env = dict(os.environ)
    while args and "=" in args[0] and not args[0].startswith("--"):
        k, v = args.pop(0).split("=", 1)
        env[k] = v
    if cold_metal:
        subprocess.run(["rm", "-rf", os.path.join(CACHE, BID)])
    tmp = None
    if cold_file:
        i = args.index("--model")
        tmp = os.path.join(SCRATCH, f"cold-{os.getpid()}.bin")
        if os.path.exists(tmp):
            os.unlink(tmp)
        subprocess.check_call([BIN, "--coldcopy", args[i + 1], tmp])
        args[i + 1] = tmp
    p = subprocess.run([BIN] + args + ["--lock", LOCK], capture_output=True, text=True, env=env)
    if tmp:
        os.unlink(tmp)
    if p.returncode != 0:
        return {"name": name, "error": p.stderr[-400:]}
    j = json.loads(p.stdout.strip().splitlines()[-1])
    j["name"] = name
    m = re.search(r"ggml_metal_library_init: loaded in ([0-9.]+)", p.stderr)
    j["lib_ms"] = float(m.group(1)) * 1000 if m else None
    j["coreml"] = "Core ML model loaded" in p.stderr
    return j


def summary(path):
    rows = {}
    for line in open(path):
        j = json.loads(line)
        if "error" in j:
            print("ERROR", j["name"], j["error"][-200:]); continue
        rows.setdefault(j["name"], []).append(j)
    f = lambda xs: f"{st.median(xs):7.0f} {min(xs):7.0f}"
    print(f"{'condition':28} {'n':>2} | {'init med':>8} {'min':>6} | {'lib med':>7} | {'warm med':>8} {'min':>6} | "
          f"{'run1 med':>8} {'min':>6} | {'run2+ med':>9} {'min':>6} | {'1st-2nd':>7} | rss")
    for name, js in rows.items():
        init = [j["init_ms"] for j in js]
        lib = [j["lib_ms"] or 0 for j in js]
        warm = [j["warm_ms"] for j in js]
        r1 = [j["run_ms"][0] for j in js]
        rest = [x for j in js for x in j["run_ms"][1:]] or [0]
        d = [j["run_ms"][0] - min(j["run_ms"][1:]) for j in js if len(j["run_ms"]) > 1] or [0]
        texts = {j["text"] for j in js}
        print(f"{name:28} {len(js):>2} | {f(init)} | {st.median(lib):7.0f} | {f(warm)} | {f(r1)} | {f(rest)} | "
              f"{st.median(d):7.0f} | {st.median([j['rss_mb'] for j in js]):5.0f}  {len(texts)} text(s)")
    return rows


if __name__ == "__main__":
    if sys.argv[1] == "summary":
        rows = summary(sys.argv[2])
        if len(sys.argv) > 3:
            for n, js in rows.items():
                print(n, "=>", sorted({j["text"] for j in js}))
        sys.exit(0)
    out, rounds = sys.argv[1], int(sys.argv[2])
    conds = [a.split("=", 1) for a in sys.argv[3:]]
    with open(out, "a") as fh:
        for r in range(rounds):
            for name, argstr in conds:
                j = run_one(name, argstr)
                fh.write(json.dumps(j) + "\n"); fh.flush()
                print(r, name, {k: (round(v) if isinstance(v, float) else v) for k, v in j.items()
                                if k in ("init_ms", "lib_ms", "warm_ms", "error")},
                      [round(x) for x in j.get("run_ms", [])], flush=True)
    summary(out)
