"""Mesure de vitesse d'un moteur, par son API compatible OpenAI.

Scénarios : relecture de code avec un prompt d'environ 512 puis 8192 tokens, 256 tokens générés,
température 0. Un tour de chauffe (qui charge le modèle), puis RUNS mesures par scénario.
Chaque prompt commence par un identifiant aléatoire pour qu'aucun moteur ne réutilise
le cache du prompt précédent.

Écrit une ligne JSON par mesure dans $OUT_DIR/bench-<horodatage>.jsonl.
"""
import datetime
import json
import os
import sys
import time
import uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common  # noqa: E402

SCENARIOS = [("prompt-512", 512), ("prompt-8k", 8192)]
GEN_TOKENS = int(os.environ.get("GEN_TOKENS", "256"))
RUNS = int(os.environ.get("RUNS", "3"))
CHARS_PER_TOKEN = 4.6  # mesuré sur ce corpus avec le tokenizer de gpt-oss ; le nombre réel vient de `usage`

# Code source réel, stable d'une exécution à l'autre : la bibliothèque standard de l'image python.
SOURCES = ["argparse.py", "textwrap.py", "difflib.py", "configparser.py"]


def corpus():
    base = os.path.dirname(os.__file__)
    return "\n\n".join(open(os.path.join(base, s), encoding="utf-8").read() for s in SOURCES)


CORPUS = corpus()


def messages(target_tokens):
    code = CORPUS[: int(target_tokens * CHARS_PER_TOKEN)]
    return [
        {"role": "system", "content": f"Session {uuid.uuid4()}. You are a senior Python reviewer."},
        {"role": "user", "content": "Review the following code. List every function with a detailed "
                                    "explanation of what it does and how it could be improved. "
                                    "Write at least 600 words.\n\n```python\n" + code + "\n```"},
    ]


def measure(model, scenario, target, run):
    r = common.stream_chat({"model": model, "messages": messages(target), "max_tokens": GEN_TOKENS,
                            "temperature": 0})
    usage = r["usage"] or {}
    pt, ct = usage.get("prompt_tokens"), usage.get("completion_tokens")
    rec = {
        "scenario": scenario, "run": run, "model": model,
        "prompt_tokens": pt, "completion_tokens": ct,
        "ttft_s": r["t_first"], "total_s": r["t_end"],
        "finish_reason": r["finish_reason"], "chunks": r["chunks"],
        "server_timings": r["server_timings"],
    }
    # Lecture du prompt : approchée par le délai avant le premier token.
    if pt and r["t_first"]:
        rec["prompt_tps_client"] = pt / r["t_first"]
    # Génération : tokens après le premier, sur la durée entre premier et dernier token.
    if ct and ct > 1 and r["t_first"] is not None and r["t_last"] and r["t_last"] > r["t_first"]:
        rec["gen_tps_client"] = (ct - 1) / (r["t_last"] - r["t_first"])
    st = r["server_timings"] or {}
    if st.get("prompt_per_second"):
        rec["prompt_tps_server"] = st["prompt_per_second"]
    if st.get("predicted_per_second"):
        rec["gen_tps_server"] = st["predicted_per_second"]
    return rec


def main():
    common.wait_ready()
    model = common.model_id()
    stamp = datetime.datetime.now().strftime("%Y%m%dT%H%M%S")
    path = os.path.join(common.OUT_DIR, f"bench-{stamp}.jsonl")
    os.makedirs(common.OUT_DIR, exist_ok=True)

    t0 = time.perf_counter()
    warm = common.stream_chat({"model": model, "max_tokens": 16, "temperature": 0,
                               "messages": [{"role": "user", "content": "Say hello."}]})
    warm_rec = {"scenario": "warmup", "run": 0, "model": model, "total_s": time.perf_counter() - t0,
                "ttft_s": warm["t_first"]}
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps(warm_rec) + "\n")
    print(json.dumps(warm_rec), flush=True)

    for scenario, target in SCENARIOS:
        for run in range(1, RUNS + 1):
            rec = measure(model, scenario, target, run)
            with open(path, "a", encoding="utf-8") as f:
                f.write(json.dumps(rec) + "\n")
            print(json.dumps({k: rec.get(k) for k in ("scenario", "run", "prompt_tokens", "completion_tokens",
                                                      "ttft_s", "prompt_tps_client", "gen_tps_client",
                                                      "gen_tps_server")}), flush=True)


if __name__ == "__main__":
    main()
