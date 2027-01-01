#!/usr/bin/env bash
# Étape 6 : règle l'import des textures (compression graphique, mipmaps, cartes de relief), puis réimporte.
# Usage : 6_importer.sh <dossier opus-5.6, chemin absolu>
set -eu
racine="${1:?chemin absolu du dossier opus-5.6}"
godot="${GODOT:-$racine/outils/godot/godot}"
importer() { timeout 100 "$godot" --headless --path "$racine/jeu" --import 2>&1 | grep -E 'ERROR|SCRIPT' || true; }
importer >/dev/null
for f in "$racine"/jeu/assets/*/*.webp.import; do
  sed -i 's|^compress/mode=.*|compress/mode=2|; s|^mipmaps/generate=.*|mipmaps/generate=true|; s|^detect_3d/compress_to=.*|detect_3d/compress_to=0|' "$f"
  case "$f" in *relief*|*motif_*) sed -i 's|^compress/normal_map=.*|compress/normal_map=1|' "$f";; esac
done
importer
