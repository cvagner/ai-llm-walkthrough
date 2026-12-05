"""Synthèse de runs/ vers results/RESULTS.md (et results/results.json).

Pour chaque couple modèle/moteur, on retient le passage le plus récent. Les dossiers dont le nom
commence par « _ » (essais) sont ignorés. Médianes sur les mesures d'un même scénario.
"""
import glob
import json
import os
import statistics
import sys

RUNS = os.environ.get("RUNS_DIR", "/runs")
OUT = os.environ.get("RESULTS_DIR", "/results")

ENGINE_ORDER = ["llamacpp-vulkan", "ollama-vulkan", "lemonade-vulkan", "colibri-vulkan", "colibri-cpu",
                "llamacpp-rocm", "ollama-rocm", "lemonade-rocm"]
MODEL_ORDER = ["gpt-oss-20b", "gemma-4-26b-a4b", "qwen3-coder-30b-a3b", "qwen3.6-35b-a3b", "qwen4-35b-a3b"]


def med(values):
    values = [v for v in values if isinstance(v, (int, float))]
    return statistics.median(values) if values else None


def latest_runs():
    found = {}
    for meta_path in glob.glob(os.path.join(RUNS, "*", "*", "*", "meta.json")):
        stamp_dir = os.path.dirname(meta_path)
        engine_dir = os.path.dirname(stamp_dir)
        model_dir = os.path.dirname(engine_dir)
        if os.path.basename(model_dir).startswith("_"):
            continue
        key = (os.path.basename(model_dir), os.path.basename(engine_dir))
        if key not in found or os.path.basename(stamp_dir) > os.path.basename(found[key]):
            found[key] = stamp_dir
    return found


def load(stamp_dir):
    meta = json.load(open(os.path.join(stamp_dir, "meta.json"), encoding="utf-8"))
    recs = []
    for f in sorted(glob.glob(os.path.join(stamp_dir, "bench-*.jsonl"))):
        recs += [json.loads(line) for line in open(f, encoding="utf-8") if line.strip()]
    by = {}
    for r in recs:
        by.setdefault(r["scenario"], []).append(r)
    res = {"meta": meta, "dir": stamp_dir}
    for sc in ("prompt-512", "prompt-8k"):
        rs = by.get(sc, [])
        res[sc] = {
            "n": len(rs),
            "prompt_tokens": med([r.get("prompt_tokens") for r in rs]),
            "gen_tps": med([r.get("gen_tps_client") for r in rs]),
            "gen_tps_min": min([r["gen_tps_client"] for r in rs if r.get("gen_tps_client")], default=None),
            "gen_tps_max": max([r["gen_tps_client"] for r in rs if r.get("gen_tps_client")], default=None),
            "gen_tps_server": med([r.get("gen_tps_server") for r in rs]),
            "prompt_tps": med([r.get("prompt_tps_client") for r in rs]),
            "ttft_s": med([r.get("ttft_s") for r in rs]),
        }
    warm = by.get("warmup", [])
    res["load_s"] = warm[0]["total_s"] if warm else None
    dt = os.path.join(stamp_dir, "devtest", "summary.json")
    if os.path.exists(dt):
        res["devtest"] = json.load(open(dt, encoding="utf-8"))
        res["devtest_tasks"] = {}
        for g in sorted(glob.glob(os.path.join(stamp_dir, "devtest", "*", "grade.json"))):
            gr = json.load(open(g, encoding="utf-8"))
            res["devtest_tasks"][gr["task"]] = gr
    return res


def fmt(v, digits=1):
    return "—" if v is None else f"{v:.{digits}f}"


def ordered(keys, order):
    return sorted(keys, key=lambda k: (order.index(k) if k in order else len(order), k))


def main():
    data = {k: load(v) for k, v in latest_runs().items()}
    models = ordered({m for m, _ in data}, MODEL_ORDER)
    engines = ordered({e for _, e in data}, ENGINE_ORDER)
    os.makedirs(OUT, exist_ok=True)
    L = ["# Résultats", "", "Généré par `bench/summary.py` à partir de `runs/` (passage le plus récent de chaque couple).",
         "Valeurs : médiane des mesures. « — » : non mesuré ou en échec (voir l'état).", ""]

    def table(title, fn, note=""):
        L.append(f"## {title}")
        L.append("")
        if note:
            L.append(note)
            L.append("")
        L.append("| Modèle | " + " | ".join(engines) + " |")
        L.append("|---|" + "---|" * len(engines))
        for m in models:
            cells = []
            for e in engines:
                d = data.get((m, e))
                cells.append("" if d is None else fn(d))
            L.append(f"| {m} | " + " | ".join(cells) + " |")
        L.append("")

    def ok(d):
        return d["meta"].get("status") == "ok"

    table("Génération (tokens/s), prompt d'environ 500 tokens",
          lambda d: fmt(d["prompt-512"]["gen_tps"]) if ok(d) else "échec")
    table("Génération (tokens/s), prompt d'environ 8k tokens",
          lambda d: fmt(d["prompt-8k"]["gen_tps"]) if ok(d) else "échec")
    table("Lecture du prompt (tokens/s), prompt d'environ 8k tokens",
          lambda d: fmt(d["prompt-8k"]["prompt_tps"], 0) if ok(d) else "échec",
          "Approchée par nombre de tokens du prompt / délai avant le premier token.")
    table("Délai avant le premier token (s), prompt d'environ 8k tokens",
          lambda d: fmt(d["prompt-8k"]["ttft_s"]) if ok(d) else "échec")
    table("Chargement du modèle et première réponse (s)",
          lambda d: fmt(d.get("load_s"), 0) if ok(d) else "échec")

    L.append("## Test de dev")
    L.append("")
    tasks = sorted({t for d in data.values() for t in d.get("devtest_tasks", {})})
    rows = [(m, e, d) for (m, e), d in data.items() if d.get("devtest")]
    if rows:
        L.append("| Modèle (moteur) | Réussies | Temps total (min) | " + " | ".join(t.split("-", 1)[0] for t in tasks) + " |")
        L.append("|---|---|---|" + "---|" * len(tasks))
        for m, e, d in sorted(rows, key=lambda r: ordered([r[0]], MODEL_ORDER)):
            tt = d["devtest_tasks"]
            total = sum((tt[t].get("elapsed_s") or 0) for t in tt) / 60
            marks = ["✅" if tt.get(t, {}).get("passed") else "❌" for t in tasks]
            L.append(f"| {m} ({e}) | {d['devtest']['passed']}/{d['devtest']['total']} | {total:.0f} | " + " | ".join(marks) + " |")
        L.append("")
        L.append("Tâches : " + " ; ".join(f"{t.split('-', 1)[0]} {next((d['devtest_tasks'][t]['title'] for d in data.values() if t in d.get('devtest_tasks', {})), t)}" for t in tasks) + ".")
        L.append("")

    L.append("## État des passages")
    L.append("")
    L.append("| Modèle | Moteur | État | Version | Source du modèle | Mémoire GPU après chargement (Mio) | Dossier |")
    L.append("|---|---|---|---|---|---|---|")
    for (m, e), d in sorted(data.items(), key=lambda kv: (ordered([kv[0][0]], MODEL_ORDER), ENGINE_ORDER.index(kv[0][1]) if kv[0][1] in ENGINE_ORDER else 99)):
        me = d["meta"]
        rel = os.path.relpath(d["dir"], os.path.dirname(RUNS))
        L.append(f"| {m} | {e} | {me.get('status')} | {me.get('engine_version') or '—'} | {me.get('model_source') or '—'} "
                 f"| {me.get('gtt_used_mib_after_load') or '—'} | `{rel}` |")
    L.append("")

    with open(os.path.join(OUT, "RESULTS.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(L))
    with open(os.path.join(OUT, "results.json"), "w", encoding="utf-8") as f:
        json.dump({f"{m}/{e}": {k: v for k, v in d.items() if k != "devtest_tasks"} for (m, e), d in data.items()},
                  f, ensure_ascii=False, indent=2)
    print("\n".join(L))


if __name__ == "__main__":
    sys.exit(main())
