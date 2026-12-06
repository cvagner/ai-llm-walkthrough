"""Compare deux séries de passages d'un même moteur, modèle par modèle : médianes de vitesse et GTT occupée.

Sert aux mesures rangées à part, par exemple la GTT par défaut (runs/) contre la GTT de 20 Gio (runs/gtt-20gio/).
Pour chaque série et chaque modèle, prend le dernier passage qui a un meta.json. Bibliothèque standard seulement.

  python3 -I bench/compare.py runs runs/gtt-20gio gemma-4-26b-a4b qwen3-coder-30b-a3b qwen3.6-35b-a3b
  python3 -I bench/compare.py --engine lemonade-vulkan runs runs/autre-serie gpt-oss-20b
"""
import argparse
import glob
import json
import os
import statistics

SCENARIOS = ("prompt-512", "prompt-8k")


def last_run(root, model, engine):
    stamps = sorted(glob.glob(os.path.join(root, model, engine, "2*")))
    stamps = [s for s in stamps if os.path.exists(os.path.join(s, "meta.json"))]
    return stamps[-1] if stamps else None


def medians(stamp):
    rows = []
    for path in glob.glob(os.path.join(stamp, "bench-*.jsonl")):
        with open(path, encoding="utf-8") as f:
            rows += [json.loads(line) for line in f if line.strip()]
    out = {}
    for sc in SCENARIOS:
        r = [x for x in rows if x.get("scenario") == sc]
        if r:
            out[sc] = tuple(statistics.median(x[k] for x in r)
                            for k in ("gen_tps_client", "prompt_tps_client", "ttft_s"))
    with open(os.path.join(stamp, "meta.json"), encoding="utf-8") as f:
        return out, json.load(f)


def pct(a, b):
    return f"{(b / a - 1) * 100:+.0f} %"


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--engine", default="llamacpp-vulkan")
    p.add_argument("reference", help="série de référence, ex. runs")
    p.add_argument("compared", help="série comparée, ex. runs/gtt-20gio")
    p.add_argument("models", nargs="+")
    a = p.parse_args()
    for model in a.models:
        ref, cmp_ = last_run(a.reference, model, a.engine), last_run(a.compared, model, a.engine)
        if not (ref and cmp_):
            print(f"{model} : aucun passage dans {a.reference if not ref else a.compared}")
            continue
        (m1, meta1), (m2, meta2) = medians(ref), medians(cmp_)
        same = meta1.get("image_digest") == meta2.get("image_digest")
        print(f"== {model}  {ref} -> {cmp_}")
        # gtt_total_mib n'est enregistré que depuis l'ajout de ce champ : absent, c'était la GTT par défaut.
        print(f"   GTT totale {meta1.get('gtt_total_mib') or '?'} -> {meta2.get('gtt_total_mib') or '?'} Mio ; "
              f"GTT occupée {meta1.get('gtt_used_mib_after_load')} -> {meta2.get('gtt_used_mib_after_load')} Mio ; "
              f"même image : {'oui' if same else 'NON'} ; statut {meta2.get('status')}")
        for sc in SCENARIOS:
            if sc in m1 and sc in m2:
                (g1, p1, t1), (g2, p2, t2) = m1[sc], m2[sc]
                print(f"   {sc} : génération {g1:.1f} -> {g2:.1f} ({pct(g1, g2)}) | "
                      f"lecture du prompt {p1:.0f} -> {p2:.0f} ({pct(p1, p2)}) | "
                      f"avant le 1er token {t1:.1f} -> {t2:.1f} s")


if __name__ == "__main__":
    main()
