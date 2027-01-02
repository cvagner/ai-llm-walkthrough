#!/usr/bin/env bash
# Lance les groupes de tests en parallèle et assemble le rapport. Usage : tests/lancer.sh [chemin/rapport.md]
# TESTS_SEULS="passif_match appels" : seulement ces groupes ; TESTS_MAX : combien à la fois ; TESTS_DELAI : secondes par groupe
set -u
ici="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; jeu="$(dirname "$ici")"
godot="${GODOT:-$(dirname "$jeu")/outils/godot/godot}"
tmp="$(mktemp -d)"; trap 'rm -rf -- "${tmp:?}"' EXIT
# Godot lit les manettes même sans fenêtre : celle d'une personne qui joue à côté fausserait les tests. Seule une manette qui n'existe pas est acceptée
export SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT=0x0001/0x0001
# un test par fichier de sortie, quelques-uns à la fois : tous ensemble, ils se ralentissent jusqu'à dépasser leur délai
max="${TESTS_MAX:-$(( $(nproc) * 3 / 4 ))}"; groupes=()
lancer() { # lancer <nom> <arguments de Godot…>
  local nom="$1"; shift; [[ -z "${TESTS_SEULS:-}" || " $TESTS_SEULS " == *" $nom "* ]] || return 0
  groupes+=("$nom")
  while (( $(jobs -rp | wc -l) >= max )); do wait -n; done
  { timeout "${TESTS_DELAI:-240}" "$godot" --headless --path "$jeu" "$@" >"$tmp/$nom" 2>&1 </dev/null; local r=$?
    # coupé ou planté en route : ses premiers résultats ne doivent pas cacher ceux qui manquent
    (( r < 124 )) || printf '\n| Groupe %s | lancement | **ÉCHEC** | arrêté avant la fin (code %s) |\n' "$nom" "$r" >>"$tmp/$nom"; } &
}
for g in sanctions montrer avantage reussite0 reussite1 reussite2 appels duels; do lancer "$g" --script res://tests/regles.gd -- "$g"; done # les plus longs d'abord
for g in match personne passe banc; do lancer "encl_$g" --script res://tests/enclenchements.gd -- "$g"; done
for g in postes cycle personne; do lancer "inf_$g" --script res://tests/inferiorite.gd -- "$g"; done
for g in match pivot personne; do lancer "un_cinq_$g" --script res://tests/un_cinq.gd -- "$g"; done
lancer personne res://tests/face.tscn -- personne
for g in sol pied; do lancer "jets_$g" res://tests/jets.tscn -- "$g"; done
lancer contre_personne res://tests/contre.tscn -- personne
lancer contre_ailier res://tests/contre.tscn -- ailier
for g in 52 64 76 88; do lancer "contre_$g" res://tests/contre.tscn -- serie "$g"; done
lancer chocs_corps res://tests/chocs.tscn -- corps
for g in hommes femmes; do lancer "contact_$g" res://tests/contact.tscn -- "$g"; done
lancer gardien_repos res://tests/gardien.tscn -- repos
for g in 400 500; do lancer "feintes_$g" res://tests/feintes.tscn -- match "$g"; done
for g in geste personne reussite; do lancer "feintes_$g" res://tests/feintes.tscn -- "$g"; done
lancer semelles1 res://tests/semelles.tscn -- 5 2 1 110
lancer semelles0 res://tests/semelles.tscn -- 1 1 0 110
for g in dribble surface jets engagement ballon jeu relance corps rythme arbitres; do lancer "$g" --script res://tests/regles.gd -- "$g"; done
for g in tenues parcours deux main_ballon gestes mouvements gardien tactile salle image face visage travelling chocs contre traces; do lancer "$g" "res://tests/$g.tscn"; done
for g in regle image match; do lancer "passif_$g" res://tests/passif.tscn -- "$g"; done
lancer ligne_jeu res://tests/ligne_jeu.tscn
for g in plan hommes femmes bras_h bras_f jeu abreger ligne; do lancer "entree_$g" res://tests/entree.tscn -- "$g"; done
for g in film match arrets ligne; do lancer "partage_$g" res://tests/partage.tscn -- "$g"; done
for g in hommes femmes auto cadences retournement vues; do lancer "suivi_$g" res://tests/suivi.tscn -- "$g"; done
for g in reglage textes tirs match; do lancer "feminin_$g" res://tests/feminin.tscn -- "$g"; done
for g in codes bonne mobile mauvaise ensemble; do lancer "ligne_$g" --script res://tests/ligne.gd -- "$g"; done
wait
if [[ -z "${TESTS_SEULS:-}" ]]; then
# part de buts en contre-attaque : une centaine de ballons, sur les cinq séries de tests/contre.gd
cat "$tmp/contre" "$tmp"/contre_[0-9]* | LC_ALL=C awk '/^#contre/ { s++; n += $2; b += $3 }
  END { t = n ? 100 * b / n : 0; printf "| Contre-attaque : l'"'"'ailier finit seul ou presque | demande | %s | %d buts pour %d ballons lancés (%.0f %%), en %d séries |\n", (s == 5 && t >= 55 && t <= 95) ? "réussi" : "**ÉCHEC**", b, n, t, s }' >"$tmp/contre_buts"
groupes+=(contre_buts)
fi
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
