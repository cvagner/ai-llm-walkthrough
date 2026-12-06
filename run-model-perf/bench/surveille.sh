#!/usr/bin/env bash
# Suit un banc en cours depuis un autre terminal : journaux runs/run-<phase>-<horodatage>.log
# lancés à partir de DEPUIS, mémoire et noyau.
#
#   bench/surveille.sh <DEPUIS, ex. 20261206T091038> [nombre de « fin de la phase » attendues, 1 par défaut]
#
# Affiche : lignes d'état des journaux, alerte si la RAM disponible passe sous 2 Gio,
# messages du noyau sur un blocage ou une réinitialisation du GPU et sur le manque de mémoire.
# Relève toutes les 2 s la RAM disponible, la GTT occupée et la mémoire du conteneur moteur
# dans runs/_surveille-<DEPUIS>.csv (non versionné), puis donne le minimum et le maximum à la fin.
set -u
cd "$(dirname "$(readlink -f "$0")")/.."
DEPUIS="${1:?horodatage de départ, ex. $(date +%Y%m%dT%H%M%S)}"
FINS_ATTENDUES="${2:-1}"
CSV="runs/_surveille-$DEPUIS.csv"
GTT="$(ls /sys/class/drm/card*/device/mem_info_gtt_used | head -1)"
declare -A vu
alerte=0 fins=0 tour=0

bilan() {
  awk -F, 'NR > 1 { if (min == "" || $2 < min) min = $2; if ($3 > max) max = $3 }
    END { if (NR > 1) printf "bilan : RAM disponible minimale %s Mio, GTT occupée maximale %s Mio (%s)\n", min, max, FILENAME }' "$CSV"
}
trap 'bilan; exit 0' INT TERM

[ -f "$CSV" ] || echo "heure,ram_dispo_mio,gtt_mio,moteur_mio" > "$CSV"
while :; do
  for f in runs/run-*-*.log; do
    [ -e "$f" ] || continue
    n="${f##*-}"; n="${n%.log}"
    [[ "$n" < "$DEPUIS" ]] && continue
    total="$(wc -l < "$f")"; deja="${vu[$f]:-0}"
    if [ "$total" -gt "$deja" ]; then
      nouv="$(tail -n +"$((deja + 1))" "$f" | head -n "$((total - deja))")"
      grep -E '####|== |statut|GARDE|id Lemonade|modèle ignoré|tag officiel|fin de la phase|Traceback|Error' <<<"$nouv" | cut -c1-200
      fins=$((fins + $(grep -c 'fin de la phase' <<<"$nouv")))
      vu[$f]="$total"
    fi
  done
  ram="$(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo)"
  gtt="$(( $(cat "$GTT") / 1048576 ))"
  mot="$(docker stats --no-stream --format '{{.MemUsage}}' run-model-perf-engine-1 2>/dev/null | cut -d/ -f1 | tr -d ' ')"
  echo "$(date +%H:%M:%S),$ram,$gtt,${mot:-}" >> "$CSV"
  if [ "$ram" -lt 2048 ] && [ "$alerte" -eq 0 ]; then
    echo "ALERTE RAM : $ram Mio disponibles, GTT $gtt Mio, moteur ${mot:-?}"; alerte=1
  elif [ "$ram" -ge 4096 ]; then alerte=0; fi
  # Noyau, toutes les ~10 s : blocage ou réinitialisation du GPU, manque de mémoire.
  tour=$((tour + 1))
  if [ $((tour % 5)) -eq 0 ]; then
    journalctl -k --since "-12s" --no-pager -q 2>/dev/null \
      | grep -E -i "MES failed|GPU reset|ring .* timeout|amdgpu.*(fault|hang)|Not enough memory for command|Out of memory|oom-kill" \
      | sed "s/^/NOYAU : /" | cut -c1-220 | sort -u
  fi
  [ "$fins" -ge "$FINS_ATTENDUES" ] && { echo "passages terminés"; bilan; exit 0; }
  sleep 2
done
