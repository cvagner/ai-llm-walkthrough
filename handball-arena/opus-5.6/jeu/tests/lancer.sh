#!/usr/bin/env bash
# Lance les groupes de tests en parallèle et assemble le rapport. Usage : tests/lancer.sh [chemin/rapport.md]
set -u
ici="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; jeu="$(dirname "$ici")"
godot="${GODOT:-$(dirname "$jeu")/outils/godot/godot}"
tmp="$(mktemp -d)"; trap 'rm -rf -- "${tmp:?}"' EXIT
groupes=(dribble surface jets engagement ballon sanctions jeu relance corps rythme duels appels reussite0 reussite1 reussite2)
for g in "${groupes[@]}"; do
  timeout 110 "$godot" --headless --path "$jeu" --script res://tests/regles.gd -- "$g" >"$tmp/$g" 2>&1 </dev/null &
done
lignes=(codes bonne mobile mauvaise ensemble)
for g in "${lignes[@]}"; do
  timeout 110 "$godot" --headless --path "$jeu" --script res://tests/ligne.gd -- "$g" >"$tmp/ligne_$g" 2>&1 </dev/null &
done
timeout 110 "$godot" --headless --path "$jeu" res://tests/ligne_jeu.tscn >"$tmp/ligne_jeu" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/parcours.tscn >"$tmp/interface" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/deux.tscn >"$tmp/deux" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/main_ballon.tscn >"$tmp/affichage" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/gestes.tscn >"$tmp/gestes" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/gardien.tscn >"$tmp/gardien" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/tactile.tscn >"$tmp/tactile" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/salle.tscn >"$tmp/salle" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/image.tscn >"$tmp/image" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/face.tscn >"$tmp/face" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/face.tscn -- personne >"$tmp/personne" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/semelles.tscn -- 5 2 1 110 >"$tmp/semelles1" 2>&1 </dev/null &
timeout 110 "$godot" --headless --path "$jeu" res://tests/semelles.tscn -- 1 1 0 110 >"$tmp/semelles0" 2>&1 </dev/null &
wait
groupes+=(interface tactile deux affichage gestes gardien salle image face personne semelles1 semelles0 ligne_jeu "${lignes[@]/#/ligne_}")
rapport="$tmp/rapport"
{ printf '# Tests des règles\n\n| Test | Règle | Résultat | Détail |\n|---|---|---|---|\n'
  for g in "${groupes[@]}"; do
    grep '^| ' "$tmp/$g" || printf "| Groupe %s | lancement | **ÉCHEC** | aucun résultat : script en erreur ou délai dépassé |\n" "$g"
  done; } >"$rapport"
ok="$(grep -c '| réussi |' "$rapport")"; ko="$(grep -c 'ÉCHEC' "$rapport")"
printf '\n%s réussis, %s en échec.\n' "$ok" "$ko" >>"$rapport"
cat "$rapport"
for g in "${groupes[@]}"; do grep -E 'SCRIPT ERROR|Parse Error' -A2 "$tmp/$g"; done
[ "$#" -gt 0 ] && cp -- "$rapport" "$1"
[ "$ko" -eq 0 ]
