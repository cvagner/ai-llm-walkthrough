"""Étape 3c : planche des chiffres convertie en WebP pour le jeu. Peau et relief servent à l'étape 15.
Usage : python3 3c_convertir.py <dossier peint> <assets/personnages>"""
import sys
from PIL import Image
P, D = sys.argv[1:3]
Image.open(f'{P}/chiffres.png').save(f'{D}/chiffres.webp', quality=94, exact=True)
