"""Outils partagés par bench.py et devtest.py : client HTTP compatible OpenAI, bibliothèque standard seulement."""
import json
import os
import time
import urllib.error
import urllib.request

ENGINE_URL = os.environ.get("ENGINE_URL", "http://engine:8080/v1").rstrip("/")
OUT_DIR = os.environ.get("OUT_DIR", "")
TIMEOUT = float(os.environ.get("HTTP_TIMEOUT", "3600"))
# Clé envoyée à tous les moteurs ; seuls ceux qui en exigent une (Colibri) la vérifient.
HEADERS = {"Content-Type": "application/json", "Authorization": "Bearer " + os.environ.get("API_KEY", "banc-local")}


def http_json(method, path, payload=None, timeout=TIMEOUT):
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(ENGINE_URL + path, data=data, method=method,
                                 headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode() or "null")


def model_id():
    """MODEL_ID s'il est fourni, sinon le premier modèle annoncé par /models."""
    if os.environ.get("MODEL_ID"):
        return os.environ["MODEL_ID"]
    return http_json("GET", "/models")["data"][0]["id"]


def wait_ready(timeout=1800):
    deadline = time.time() + timeout
    while True:
        try:
            http_json("GET", "/models", timeout=10)
            return
        except urllib.error.HTTPError as e:
            if e.code in (401, 403):  # refus d'accès : attendre ne changera rien
                raise
            if time.time() > deadline:
                raise
            time.sleep(5)
        except (urllib.error.URLError, OSError, ValueError):
            if time.time() > deadline:
                raise
            time.sleep(5)


def sampling():
    """SAMPLING='temperature,top_p,top_k' (top_k=0 : non transmis)."""
    raw = os.environ.get("SAMPLING", "")
    if not raw:
        return {}
    t, p, k = (raw.split(",") + ["", "", ""])[:3]
    out = {"temperature": float(t), "top_p": float(p)}
    if k and int(k) > 0:
        out["top_k"] = int(k)
    return out


def stream_chat(payload):
    """Envoie une requête en streaming et mesure côté client.

    Retourne le texte, le raisonnement, les appels d'outils, l'usage, les timings du serveur
    s'il en donne (llama.cpp) et les instants : envoi, premier token, dernier token.
    """
    payload = dict(payload, stream=True, stream_options={"include_usage": True})
    req = urllib.request.Request(ENGINE_URL + "/chat/completions", data=json.dumps(payload).encode(),
                                 method="POST", headers=HEADERS)
    out = {"content": "", "reasoning": "", "tool_calls": {}, "usage": None, "server_timings": None,
           "finish_reason": None, "chunks": 0}
    t0 = time.perf_counter()
    t_first = t_last = None
    with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
        for raw in resp:
            line = raw.decode("utf-8", "replace").strip()
            if not line.startswith("data:"):
                continue
            data = line[5:].strip()
            if data == "[DONE]":
                break
            try:
                ev = json.loads(data)
            except ValueError:
                continue
            if ev.get("usage"):
                out["usage"] = ev["usage"]
            if ev.get("timings"):
                out["server_timings"] = ev["timings"]
            for ch in ev.get("choices") or []:
                delta = ch.get("delta") or {}
                piece = (delta.get("content") or "") + (delta.get("reasoning_content") or "") \
                    + (delta.get("reasoning") or "")
                if piece or delta.get("tool_calls"):
                    now = time.perf_counter()
                    t_first = t_first or now
                    t_last = now
                    out["chunks"] += 1
                out["content"] += delta.get("content") or ""
                out["reasoning"] += (delta.get("reasoning_content") or "") + (delta.get("reasoning") or "")
                for tc in delta.get("tool_calls") or []:
                    slot = out["tool_calls"].setdefault(tc.get("index", 0), {"name": "", "arguments": ""})
                    fn = tc.get("function") or {}
                    slot["name"] += fn.get("name") or ""
                    slot["arguments"] += fn.get("arguments") or ""
                if ch.get("finish_reason"):
                    out["finish_reason"] = ch["finish_reason"]
    t_end = time.perf_counter()
    out["tool_calls"] = [out["tool_calls"][k] for k in sorted(out["tool_calls"])]
    out["t_send"], out["t_first"], out["t_last"], out["t_end"] = 0.0, \
        (t_first - t0) if t_first else None, (t_last - t0) if t_last else None, t_end - t0
    return out


def write_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
        f.write("\n")
