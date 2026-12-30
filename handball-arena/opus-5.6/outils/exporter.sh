#!/usr/bin/env bash
# Produit les deux versions du jeu dans livraison/. Usage : outils/exporter.sh [linux|web]
set -eu
racine="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot="${GODOT:-$racine/outils/godot/godot}"
exporter() { # l'un après l'autre : les deux exports partagent le cache de Godot
  mkdir -p "$racine/livraison/$2"
  neuf="$(mktemp -d "$racine/livraison/.neuf-XXXXXX")"
  timeout 100 "$godot" --headless --path "$racine/jeu" --export-release "$1" "$neuf/$3" </dev/null 2>&1 | grep -E 'ERROR' || true
  [ -s "$neuf/$3" ] || { echo "export $1 : rien n'a été produit, l'ancienne version est gardée" >&2; rmdir -- "$neuf" || true; return 1; }
  mv -f -- "$neuf"/* "$racine/livraison/$2/" # fichiers remplacés d'un bloc : une partie en cours garde les siens
  rmdir -- "$neuf"
  cp -- "$racine/jeu/assets/sons/LICENCES.md" "$racine/livraison/$2/LICENCES-sons.md" # les sons du public imposent de citer leur auteur
  ls -l "$racine/livraison/$2/$3"
}
[ "${1:-linux}" = linux ] && exporter Linux linux handball-arena.x86_64
[ "${1:-web}" = web ] && exporter Web web index.html
exit 0
