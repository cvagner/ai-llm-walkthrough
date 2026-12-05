"""Test de dev : une dizaine de tâches courtes, notées automatiquement.

Deux phases, pour que le code produit par le modèle ne s'exécute jamais à côté du réseau :
  ask   (conteneur `devtest`, réseau du banc) : interroge le modèle, enregistre ses réponses ;
  grade (conteneur `devtest-sandbox`, sans réseau) : exécute le code contre les tests cachés.

Pour chaque tâche, $OUT_DIR/devtest/<tâche>/ reçoit : prompt.md, response.json, answer.md,
solution.py ou solution.sql, puis grade.json et grade.log.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common  # noqa: E402

TASKS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "devtasks")
MAX_TOKENS = int(os.environ.get("DEVTEST_MAX_TOKENS", "8192"))
SYSTEM = ("You are a senior software engineer. Answer with exactly one fenced code block containing the "
          "complete solution ({lang}). Do not add explanations outside the code block.")
SYSTEM_TOOLS = "You are a coding agent working in a repository. Use the tools when they help."


def tasks():
    for tid in sorted(os.listdir(TASKS_DIR)):
        d = os.path.join(TASKS_DIR, tid)
        meta = json.load(open(os.path.join(d, "task.json"), encoding="utf-8"))
        prompt_file = os.path.join(d, "prompt.md")
        if os.path.exists(prompt_file):
            meta["prompt"] = open(prompt_file, encoding="utf-8").read()
        yield tid, d, meta


def extract_code(text, lang):
    """Dernier bloc ```lang (ou ``` sans langage) de la réponse ; à défaut, la réponse entière."""
    blocks = re.findall(r"```([a-zA-Z0-9_+-]*)[ \t]*\n(.*?)```", text, re.S)
    wanted = [b for tag, b in blocks if tag.lower() in (lang, "py" if lang == "python" else lang)]
    if wanted:
        return wanted[-1]
    if blocks:
        return blocks[-1][1]
    return text


def ask():
    common.wait_ready()
    model = common.model_id()
    samp = common.sampling()
    out_root = os.path.join(common.OUT_DIR, "devtest")
    for tid, _, meta in tasks():
        out = os.path.join(out_root, tid)
        os.makedirs(out, exist_ok=True)
        with open(os.path.join(out, "prompt.md"), "w", encoding="utf-8") as f:
            f.write(meta["prompt"])
        if meta["kind"] == "tool":
            payload = {"model": model, "max_tokens": MAX_TOKENS, "tools": meta["tools"],
                       "messages": [{"role": "system", "content": SYSTEM_TOOLS},
                                    {"role": "user", "content": meta["prompt"]}], **samp}
        else:
            lang = "sql" if meta["kind"] == "sql" else "python"
            payload = {"model": model, "max_tokens": MAX_TOKENS,
                       "messages": [{"role": "system", "content": SYSTEM.format(lang=lang)},
                                    {"role": "user", "content": meta["prompt"]}], **samp}
        t0 = time.perf_counter()
        try:
            r = common.stream_chat(payload)
            err = None
        except Exception as e:  # le moteur peut refuser une requête : on le note, on continue
            r, err = {}, f"{type(e).__name__}: {e}"
        elapsed = time.perf_counter() - t0
        common.write_json(os.path.join(out, "response.json"), {
            "model": model, "sampling": samp, "elapsed_s": elapsed, "error": err,
            "usage": r.get("usage"), "finish_reason": r.get("finish_reason"),
            "tool_calls": r.get("tool_calls"), "content": r.get("content"), "reasoning": r.get("reasoning"),
        })
        with open(os.path.join(out, "answer.md"), "w", encoding="utf-8") as f:
            f.write(r.get("content") or "")
        if meta["kind"] in ("python", "sql") and r.get("content"):
            lang = "sql" if meta["kind"] == "sql" else "python"
            ext = "sql" if lang == "sql" else "py"
            with open(os.path.join(out, f"solution.{ext}"), "w", encoding="utf-8") as f:
                f.write(extract_code(r["content"], lang))
        print(f"{tid}: {elapsed:.1f}s, {(r.get('usage') or {}).get('completion_tokens')} tokens"
              + (f", erreur {err}" if err else ""), flush=True)


def check_arg(value, rule):
    if value is None:
        return False
    if "equals_any" in rule:
        return value in rule["equals_any"]
    if "contains" in rule:
        return rule["contains"] in value
    return False


def grade_tool(meta, resp):
    calls = resp.get("tool_calls") or []
    exp = meta["expect"]
    if exp["call"] is None:
        ok = not calls
        return ok, "aucun appel d'outil" if ok else f"appel inattendu : {calls}"
    if not calls:
        return False, "aucun appel d'outil"
    first = calls[0]
    if first.get("name") != exp["call"]:
        return False, f"outil {first.get('name')!r} au lieu de {exp['call']!r}"
    try:
        args = json.loads(first.get("arguments") or "{}")
    except ValueError:
        return False, f"arguments JSON invalides : {first.get('arguments')!r}"
    bad = [k for k, rule in exp.get("args", {}).items() if not check_arg(args.get(k), rule)]
    return (not bad), (f"arguments incorrects : {bad} dans {args}" if bad else f"appel correct : {args}")


def grade():
    out_root = os.path.join(common.OUT_DIR, "devtest")
    summary = {}
    for tid, d, meta in tasks():
        out = os.path.join(out_root, tid)
        resp_file = os.path.join(out, "response.json")
        if not os.path.exists(resp_file):
            continue
        resp = json.load(open(resp_file, encoding="utf-8"))
        if meta["kind"] == "tool":
            ok, log = grade_tool(meta, resp)
        else:
            ext = "sql" if meta["kind"] == "sql" else "py"
            sol = os.path.join(out, f"solution.{ext}")
            if not os.path.exists(sol):
                ok, log = False, "pas de solution extraite"
            else:
                work = tempfile.mkdtemp(dir="/tmp")
                try:
                    for name in os.listdir(d):
                        if name not in ("task.json", "prompt.md"):
                            shutil.copy(os.path.join(d, name), work)
                    shutil.copy(sol, os.path.join(work, f"solution.{ext}"))
                    try:
                        p = subprocess.run([sys.executable, "hidden_test.py"], cwd=work, capture_output=True,
                                           text=True, timeout=120)
                        ok, log = p.returncode == 0, (p.stdout + p.stderr)[-4000:]
                    except subprocess.TimeoutExpired:
                        ok, log = False, "délai dépassé (120 s)"
                finally:
                    shutil.rmtree(work, ignore_errors=True)
        common.write_json(os.path.join(out, "grade.json"), {"task": tid, "title": meta.get("title"),
                                                            "kind": meta["kind"], "passed": ok,
                                                            "elapsed_s": resp.get("elapsed_s"),
                                                            "completion_tokens": (resp.get("usage") or {}).get("completion_tokens")})
        with open(os.path.join(out, "grade.log"), "w", encoding="utf-8") as f:
            f.write(log + "\n")
        summary[tid] = ok
        print(f"{tid}: {'réussi' if ok else 'échoué'}", flush=True)
    common.write_json(os.path.join(out_root, "summary.json"),
                      {"passed": sum(summary.values()), "total": len(summary), "tasks": summary})
    print(f"total : {sum(summary.values())}/{len(summary)}", flush=True)


if __name__ == "__main__":
    {"ask": ask, "grade": grade}[sys.argv[1]]()
