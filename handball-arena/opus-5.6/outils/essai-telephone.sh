#!/usr/bin/env bash
# Ouvre la version navigateur aux appareils du même réseau local, le temps d'un essai. Usage : outils/essai-telephone.sh [port] ; Ctrl+C pour arrêter.
set -eu
web="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/livraison/web"
[ -s "$web/mobile.pck" ] || { echo "version navigateur absente : lancer d'abord outils/exporter.sh web" >&2; exit 1; }
adresse="$(ip -4 route get 192.0.2.1 | sed -n 's/.* src \([0-9.]*\).*/\1/p')" # l'adresse de cet ordinateur sur le réseau local, et elle seule
[ -n "$adresse" ] || { echo "aucun réseau local" >&2; exit 1; }
echo "Sur le téléphone, relié au même Wi-Fi : http://$adresse:${1:-8080}"
exec python3 -I - "$adresse" "${1:-8080}" "$web" <<'PY'
import functools, http.server, sys
class Pages(http.server.SimpleHTTPRequestHandler):
    def end_headers(self): # le téléphone redemande si le fichier a changé, sans tout recharger
        self.send_header('Cache-Control', 'no-cache'); super().end_headers()
try: http.server.ThreadingHTTPServer((sys.argv[1], int(sys.argv[2])), functools.partial(Pages, directory=sys.argv[3])).serve_forever()
except KeyboardInterrupt: pass
PY
