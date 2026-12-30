"""Étape 3c : images peintes (PNG) converties en WebP pour le jeu.
Usage : python3 3c_convertir.py <dossier peint> <assets/personnages>"""
import sys
from PIL import Image
P, D = sys.argv[1:3]
for n, t in dict(corps_peau=2048, corps_relief=2048, tenue_herons=2048, tenue_atlas=2048, tenue_gardien_herons=1024, tenue_gardien_atlas=1024, tenue_arbitre=1024, chiffres=0).items():
    i = Image.open(f'{P}/{n}.png')
    if t and i.width != t: i = i.resize((t, t), Image.LANCZOS)
    i.save(f'{D}/{n}.webp', quality=94, exact=True)
