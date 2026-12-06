#!/usr/bin/env bash
# Banc LLM sous Docker : pour chaque modèle de models.tsv, chaque moteur de la phase demandée.
#
#   ./run.sh                      phase vulkan (Vulkan et CPU), tous les modèles
#   ./run.sh --phase rocm         phase rocm : peut bloquer le GPU et couper la session graphique
#   ./run.sh gpt-oss-20b          un seul modèle (plusieurs ids possibles)
#   ENGINES="llamacpp-vulkan" ./run.sh   restreindre les moteurs
#   KEEP_GGUF=1 RUNS_ROOT=runs/_essai RUNS=1 COOLDOWN=5 ./run.sh …   essai sans effet de bord
#
# Chaque couple modèle/moteur écrit dans runs/<modèle>/<moteur>/<horodatage>/ :
# meta.json, server.log, bench-*.jsonl, et devtest/ pour le moteur de référence.
# Les images téléchargées par le banc et les conteneurs sont supprimés après usage ;
# les images présentes avant le banc ne sont pas touchées.
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")"

# Empêcher la mise en veille pendant le banc (plusieurs heures, souvent sans activité clavier).
if [ -z "${BANC_INHIBE:-}" ] && command -v systemd-inhibit >/dev/null; then
  BANC_INHIBE=1 exec systemd-inhibit --what=sleep:idle --who=run-model-perf --why="banc LLM en cours" "$0" "$@"
fi

PHASE=vulkan
MODELS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --phase) PHASE="$2"; shift 2 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) MODELS+=("$1"); shift ;;
  esac
done

case "$PHASE" in
  vulkan) DEFAULT_ENGINES="llamacpp-vulkan ollama-vulkan lemonade-vulkan colibri-cpu colibri-vulkan" ;;
  rocm)   DEFAULT_ENGINES="ollama-rocm llamacpp-rocm lemonade-rocm" ;;
  *) echo "phase inconnue : $PHASE" >&2; exit 2 ;;
esac
ENGINES="${ENGINES:-$DEFAULT_ENGINES}"
DEVTEST_ENGINE="${DEVTEST_ENGINE:-llamacpp-vulkan}"   # le niveau dépend du modèle, pas du moteur
COOLDOWN="${COOLDOWN:-60}"
RUNS_ROOT="${RUNS_ROOT:-runs}"   # runs/_essai pour un essai non versionné

# Marge de mémoire GPU laissée au bureau, pour tous les moteurs.
export GPU_MARGIN_MIB="${GPU_MARGIN_MIB:-3072}"
export APP_UID APP_GID RENDER_GID CTX="${CTX:-16384}"
APP_UID="$(id -u)"; APP_GID="$(id -g)"
RENDER_GID="$(getent group render | cut -d: -f3)"

mkdir -p models data runs
LOG="runs/run-$PHASE-$(date +%Y%m%dT%H%M%S).log"
log() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$LOG"; }

IMAGES_BEFORE="$(docker image ls -q --no-trunc | sort -u)"
HELPERS="curlimages/curl:8.17.0 python:3.13-slim busybox:stable"

# ---------------------------------------------------------------- moteurs
# Fixe FILE (compose), URL (API OpenAI vue du réseau du banc) et l'environnement propre au moteur.
engine_conf() {
  unset COLI_VULKAN
  case "$1" in
    llamacpp-vulkan|llamacpp-rocm) FILE="compose.$1.yaml"; URL="http://engine:8080/v1" ;;
    ollama-vulkan|ollama-rocm)     FILE="compose.$1.yaml"; URL="http://engine:11434/v1" ;;
    lemonade-vulkan|lemonade-rocm) FILE="compose.lemonade.yaml"; URL="http://engine:13305/v1" ;;
    colibri-cpu)    FILE="compose.colibri.yaml"; URL="http://engine:8000/v1"; export COLI_VULKAN=0 ;;
    colibri-vulkan) FILE="compose.colibri.yaml"; URL="http://engine:8000/v1"; export COLI_VULKAN=1 ;;
    *) return 1 ;;
  esac
}

dc() { docker compose -f compose.bench.yaml -f "$FILE" "$@"; }

# Garde-fou : si la GTT dépasse (total - GPU_GUARD_MIB), le bureau n'a plus de mémoire GPU et la
# session graphique plante. On tue alors le moteur et le passage est noté en échec.
GTT_DIR="$(dirname "$(ls /sys/class/drm/card*/device/mem_info_gtt_used | head -1)")"
GPU_GUARD_MIB="${GPU_GUARD_MIB:-1536}"
gtt_used_mib() { echo $(( $(cat "$GTT_DIR/mem_info_gtt_used") / 1048576 )); }
gtt_guard() {
  local limit=$(( $(cat "$GTT_DIR/mem_info_gtt_total") / 1048576 - GPU_GUARD_MIB )) g
  while :; do
    g="$(gtt_used_mib)"
    if [ "$g" -gt "$limit" ]; then
      docker kill run-model-perf-engine-1 >/dev/null 2>&1
      echo "$g" > "$1"
      log "  GARDE-FOU : GTT à $g Mio (limite $limit), moteur tué"
      return
    fi
    sleep 0.5
  done
}

engine_image() { dc config --images engine 2>/dev/null | head -1; }

# Supprime l'image du moteur si elle n'existait pas avant le banc.
drop_image() {
  local img="$1" id
  id="$(docker image inspect -f '{{.Id}}' "$img" 2>/dev/null)" || return 0
  if grep -qx "$id" <<<"$IMAGES_BEFORE"; then
    log "  image $img conservée (présente avant le banc)"
  else
    docker image rm "$img" >/dev/null 2>&1 && log "  image $img supprimée"
  fi
}

# Sortie d'une commande ollama sans ses animations : séquences d'échappement retirées, 5 dernières lignes.
ollama_out() { sed -E 's/\x1B\[[0-9;?]*[A-Za-z]//g; s/[⠀-⣿] ?//g' | tr '\r' '\n' | grep -v '^[[:space:]]*$' | tail -n 5 >>"$LOG"; }

# Préparation propre au moteur, une fois le conteneur sain. Peut changer MODEL_ID et SOURCE.
prepare_engine() {
  case "$1" in
    ollama-*)
      if [ "${#GGUF_FILES[@]}" -eq 1 ] \
         && dc exec -T engine sh -c "printf 'FROM /models/%s\n' '$GGUF_FILE' > /tmp/Modelfile && ollama create '$ID' -f /tmp/Modelfile" 2>&1 | ollama_out \
         && dc exec -T engine ollama run "$ID" "Reply with the word ok." 2>&1 | ollama_out; then
        MODEL_ID="$ID"; SOURCE="gguf importé"
      else
        if [ "${#GGUF_FILES[@]}" -gt 1 ]; then
          log "  GGUF en ${#GGUF_FILES[@]} fichiers, non importé dans Ollama : tag officiel $OLLAMA_TAG"
        else
          log "  import du GGUF refusé par Ollama : repli sur le tag officiel $OLLAMA_TAG"
        fi
        # Le serveur peut être mort pendant l'essai (chargement du GGUF) : on le relance.
        dc up -d --wait engine >>"$LOG" 2>&1 || return 1
        dc exec -T engine ollama rm "$ID" >/dev/null 2>&1
        dc exec -T engine ollama pull "$OLLAMA_TAG" 2>&1 | ollama_out || return 1
        dc exec -T engine ollama run "$OLLAMA_TAG" "Reply with the word ok." 2>&1 | ollama_out || return 1
        MODEL_ID="$OLLAMA_TAG"; SOURCE="tag officiel Ollama $OLLAMA_TAG (quantification différente)"
      fi ;;
    # Lemonade nomme les GGUF de extra_models_dir d'après leur fichier, sans l'extension. Pour un
    # GGUF en plusieurs fichiers, on prend l'id que le serveur annonce pour ce nom.
    lemonade-*)
      local first="${GGUF_FILE%.gguf}" stem listed
      stem="${first%-00001-of-*}"
      # Ordre de préférence : nom exact (avec ou sans préfixe), puis nom contenu dans l'id.
      listed="$(dc exec -T engine curl -fsS http://127.0.0.1:13305/v1/models 2>/dev/null \
        | jq -r --arg f "$first" --arg s "$stem" '[.data[]?.id] as $i
            | ([$i[] | select(. == $f or endswith("." + $f))] + [$i[] | select(. == $s or endswith("." + $s))]
               + [$i[] | select(contains($f))] + [$i[] | select(contains($s))])[0] // empty')"
      MODEL_ID="${listed:-${GGUF_FILE%.gguf}}"; SOURCE="gguf"
      log "  id Lemonade : $MODEL_ID" ;;
    *) MODEL_ID="$ID"; SOURCE="gguf" ;;
  esac
}

engine_version() {
  case "$1" in
    llamacpp-*) dc exec -T engine /app/llama-server --version 2>&1 | grep -m1 version ;;
    ollama-*)   dc exec -T engine ollama --version 2>&1 | tail -1 ;;
    lemonade-*) dc exec -T engine ./lemond --version 2>&1 | tail -1 ;;
    colibri-*)  dc exec -T engine python3 /opt/colibri/coli --version 2>&1 | tail -1 ;;
  esac
}

write_meta() {
  local out="$1" engine="$2" status="$3" img digest
  img="$(engine_image)"
  digest="$(docker image inspect -f '{{join .RepoDigests ","}}' "$img" 2>/dev/null)"
  jq -n --arg model "$ID" --arg engine "$engine" --arg status "$status" --arg image "$img" \
        --arg digest "$digest" --arg version "${VERSION:-}" --arg repo "$HF_REPO" --arg file "$GGUF_FILE" \
        --arg paths "$GGUF_PATHS" \
        --arg sha "$GGUF_SHA256" --arg source "${SOURCE:-}" --arg model_id "${MODEL_ID:-}" --arg ctx "$CTX" \
        --arg date "$(date -Iseconds)" --arg kernel "$(uname -r)" \
        --arg power "$(cat /sys/firmware/acpi/platform_profile 2>/dev/null || echo inconnu)" \
        --arg ac "$(cat /sys/class/power_supply/A*/online 2>/dev/null | head -1)" \
        --arg gtt_mib "${GTT_MIB:-}" --arg mem_avail_mib "${MEM_AVAIL_MIB:-}" --arg margin "$GPU_MARGIN_MIB" \
        --arg state "${ENGINE_STATE:-}" \
        --arg gtt_total "$(( $(cat "$GTT_DIR/mem_info_gtt_total") / 1048576 ))" \
        '{model:$model, engine:$engine, status:$status, image:$image, image_digest:$digest,
          engine_version:$version,
          gguf:{repo:$repo, file:$file, paths:($paths|split(",")), sha256:($sha|split(","))},
          model_source:$source,
          served_model_id:$model_id, ctx:($ctx|tonumber), date:$date, kernel:$kernel,
          platform_profile:$power, on_ac:$ac, gtt_used_mib_after_load:$gtt_mib,
          mem_available_mib_before:$mem_avail_mib, gpu_margin_mib:($margin|tonumber), gtt_total_mib:($gtt_total|tonumber),
          engine_state_at_end:$state}' > "$out/meta.json"
}

run_engine() {
  local engine="$1" stamp out
  engine_conf "$engine" || { log "moteur inconnu : $engine"; return; }
  stamp="$(date +%Y%m%dT%H%M%S)"
  out="$RUNS_ROOT/$ID/$engine/$stamp"; mkdir -p "$out"
  log "== $ID / $engine"
  MEM_AVAIL_MIB="$(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo)"
  GTT_MIB=""; VERSION=""; SOURCE=""; MODEL_ID="$ID"; ENGINE_STATE=""

  if [ "${engine%%-*}" = lemonade ]; then
    rm -rf -- data/lemonade; mkdir -p data/lemonade/cache data/lemonade/config
    jq -n --arg b "${engine#lemonade-}" --argjson ctx "$CTX" --arg margin "$GPU_MARGIN_MIB" \
      '{config_version:2, host:"0.0.0.0", port:13305, broadcast:false, extra_models_dir:"/models",
        ctx_size:$ctx, auto_check_model_updates:false,
        llamacpp:{backend:$b, args:("--fit-target " + $margin + " --no-host")}}' > data/lemonade/config/config.json
  fi
  [ "${engine%%-*}" = colibri ] && { rm -rf -- data/colibri; mkdir -p data/colibri; }
  [ "${engine%%-*}" = ollama ] && mkdir -p "data/$engine"

  local status=ok guard_flag="data/.garde-fou" guard_pid
  rm -f -- "$guard_flag"
  gtt_guard "$guard_flag" &
  guard_pid=$!
  if ! GGUF_FILE="$GGUF_FILE" MODEL_ID="$ID" dc up -d --wait --quiet-pull engine >>"$LOG" 2>&1; then
    status="échec au démarrage"
  elif ! prepare_engine "$engine"; then
    status="échec de préparation"
  else
    VERSION="$(engine_version "$engine")"
    if ! ENGINE_URL="$URL" MODEL_ID="$MODEL_ID" OUT_DIR="/$out" RUNS="${RUNS:-3}" \
         dc run --rm --quiet-pull bench >>"$LOG" 2>&1; then
      status="échec de la mesure"
    fi
    GTT_MIB="$(gtt_used_mib)"
    if [ "$status" = ok ] && [ "$engine" = "$DEVTEST_ENGINE" ]; then
      log "  test de dev"
      ENGINE_URL="$URL" MODEL_ID="$MODEL_ID" OUT_DIR="/$out" SAMPLING="$SAMPLING" \
        dc run --rm devtest >>"$LOG" 2>&1 || status="échec du test de dev"
      OUT_DIR="/$out" dc run --rm devtest-sandbox >>"$LOG" 2>&1
    fi
  fi
  kill "$guard_pid" 2>/dev/null; wait "$guard_pid" 2>/dev/null
  [ -f "$guard_flag" ] && status="arrêté par le garde-fou (GTT $(cat "$guard_flag") Mio)"
  # État du moteur avant sa suppression : distingue un arrêt propre, un plantage et un OOM.
  ENGINE_STATE="$(docker inspect -f '{{.State.Status}} exit={{.State.ExitCode}} oom={{.State.OOMKilled}}' \
                   run-model-perf-engine-1 2>/dev/null)"
  dc logs --no-color engine > "$out/server.log" 2>&1
  write_meta "$out" "$engine" "$status"
  log "  statut : $status"
  dc down -v --remove-orphans >>"$LOG" 2>&1
  drop_image "$(engine_image)"
  rm -rf -- "data/$engine" data/lemonade data/colibri
  sleep "$COOLDOWN"
}

# ---------------------------------------------------------------- boucle
if [ -n "$(command -v ollama)" ] && [ -n "$(ollama ps 2>/dev/null | tail -n +2)" ]; then
  log "ATTENTION : l'Ollama de l'hôte a un modèle chargé (ollama ps) : il occupe la mémoire du GPU"
fi
log "phase $PHASE, moteurs : $ENGINES"

while IFS=$'\t' read -r ID HF_REPO GGUF_PATHS GGUF_SHA256 MODEL_ENGINES SAMPLING _SRC OLLAMA_TAG; do
  [ -z "$ID" ] || [ "${ID:0:1}" = "#" ] && continue
  if [ ${#MODELS[@]} -gt 0 ] && ! printf '%s\n' "${MODELS[@]}" | grep -qx "$ID"; then continue; fi
  # GGUF coupé en plusieurs fichiers : chemins et empreintes séparés par des virgules. Les moteurs
  # reçoivent le premier fichier et trouvent les suivants à côté de lui.
  IFS=, read -r -a GGUF_FILES <<<"$GGUF_PATHS"
  GGUF_FILES=("${GGUF_FILES[@]##*/}")
  GGUF_FILE="${GGUF_FILES[0]}"
  export ID HF_REPO GGUF_PATHS GGUF_FILE GGUF_SHA256 SAMPLING OLLAMA_TAG
  log "#### modèle $ID ($GGUF_FILE)"
  FILE=compose.bench.yaml
  if ! HF_REPO="$HF_REPO" GGUF_PATHS="$GGUF_PATHS" GGUF_SHA256="$GGUF_SHA256" \
       docker compose -f compose.bench.yaml run --rm --quiet-pull download >>"$LOG" 2>&1 </dev/null; then
    log "  téléchargement ou empreinte en échec : modèle ignoré"; continue
  fi
  for engine in $ENGINES; do
    if [ "$MODEL_ENGINES" != all ] && ! tr ',' '\n' <<<"$MODEL_ENGINES" | grep -qx "$engine"; then
      log "  $engine : ne prend pas en charge $ID"; continue
    fi
    run_engine "$engine" </dev/null
  done
  if [ -z "${KEEP_GGUF:-}" ]; then for f in "${GGUF_FILES[@]}"; do rm -f -- "models/$f"; done; fi
  log "  GGUF traité ; disque : $(df -h --output=avail . | tail -1 | tr -d ' ') libres"
done < models.tsv

docker compose -f compose.bench.yaml run --rm summary >>"$LOG" 2>&1 </dev/null && log "synthèse : results/RESULTS.md"
for img in $HELPERS; do drop_image "$img"; done
log "fin de la phase $PHASE"
