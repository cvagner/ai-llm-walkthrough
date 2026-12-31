#!/usr/bin/env bash
# Produit les deux versions du jeu dans livraison/. Usage : outils/exporter.sh [linux|web]
set -eu
racine="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot="${GODOT:-$racine/outils/godot/godot}"
exporter() { # l'un après l'autre : les deux exports partagent le cache de Godot
  mkdir -p "$racine/livraison/$2"
  neuf="$(mktemp -d "$racine/livraison/.neuf-XXXXXX")"
  timeout 100 "$godot" --headless --path "$racine/jeu" --export-release "$1" "$neuf/$3" </dev/null 2>&1 | grep -E 'ERROR' || true
  if [ "$1" = Web ]; then mobile "$neuf"; attente "$neuf"; fi
  [ -s "$neuf/$3" ] || { echo "export $1 : rien n'a été produit, l'ancienne version est gardée" >&2; rmdir -- "$neuf" || true; return 1; }
  [ ! -d "$neuf/chargement" ] || rm -rf -- "${racine:?}/livraison/$2/chargement" # un dossier ne se remplace pas par mv
  mv -f -- "$neuf"/* "$racine/livraison/$2/" # fichiers remplacés d'un bloc : une partie en cours garde les siens
  rmdir -- "$neuf"
  cp -- "$racine/jeu/assets/sons/LICENCES.md" "$racine/livraison/$2/LICENCES-sons.md" # les sons du public imposent de citer leur auteur
  ls -l "$racine/livraison/$2/$3"
}
# Téléphones et tablettes : mêmes fichiers, mais des textures à leur format, dans un paquet que la page choisit seule. Un ordinateur ne le télécharge pas.
mobile() {
  timeout 100 "$godot" --headless --path "$racine/jeu" --export-pack "Web mobile" "$1/mobile.pck" </dev/null 2>&1 | grep -E 'ERROR' || true
  [ -s "$1/mobile.pck" ] || { echo "paquet pour mobile : rien n'a été produit" >&2; return 1; }
  octets="$(stat -c %s "$1/mobile.pck")"
  sed -i "s#^const GODOT_CONFIG = .*;\$#&\nif (/Android|iPhone|iPad|iPod/.test(navigator.userAgent) || /Mac/.test(navigator.platform) \&\& navigator.maxTouchPoints > 1) { GODOT_CONFIG.mainPack = 'mobile.pck'; GODOT_CONFIG.fileSizes['mobile.pck'] = $octets; }#" "$1/index.html"
  grep -q "mainPack = 'mobile.pck'" "$1/index.html" || { echo "page web : le choix du paquet mobile n'a pas pu être ajouté" >&2; return 1; }
}
# Images et police de l'écran de chargement : à côté du jeu, pour s'afficher avant lui.
attente() {
  mkdir -- "$1/chargement"
  cp -- "$racine"/jeu/export/*.webp "$racine/jeu/assets/polices/BarlowCondensed-SemiBold.ttf" "$racine/jeu/assets/polices/OFL.txt" "$1/chargement/"
}
[ "${1:-linux}" = linux ] && exporter Linux linux handball-arena.x86_64
[ "${1:-web}" = web ] && exporter Web web index.html
exit 0
