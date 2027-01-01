"""Étape 12 : textures des joueuses. Têtes et mèches depuis Rocketbox ; la peau du corps et les tenues viennent de l'étape 15.
Usage : python3 12_textures_joueuses.py <dossier des textures de tête> <assets/personnages>"""
import json, os, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from meches import meches
T, D = sys.argv[1:3]
COUS = json.load(open(f'{T}/cous.json'))  # faces du cou, écrites par l'étape 11
TETES = ['f001', 'f012', 'f153', 'f013', 'f007', 'f152', 'f019', 'f006', 'f014', 'f021']
# taille de chaque image : le relief, doux sur ces visages, se contente d'un seizième de la surface (écart invisible à 1,2 m)
TAILLES = {'head_color': ('tete_%s', 1024, 94), 'head_normal': ('tete_%s_relief', 256, 95), 'opacity_color': ('cheveux_%s', 512, 94)}


def convertir(x):
    m, n = x
    nom, cote, q = TAILLES[n]
    src = next((f'{T}/{m}_{n}.{e}' for e in ('tga', 'png') if os.path.exists(f'{T}/{m}_{n}.{e}')), None)
    if src is None:
        return  # cheveux peints sur le crâne, sans mèches
    im = Image.open(src).convert('RGBA' if 'opacity' in n else 'RGB').resize((cote, cote), Image.LANCZOS)
    (meches(im) if 'opacity' in n else remplir(im, COUS[m]) if n == 'head_color' else im).save(f'{D}/{nom % m}.webp', quality=q, method=5, exact=True)


def remplir(im, faces):
    """Cou et haut du buste : collier, cheveux et vide y laissent place à la peau voisine."""
    c = np.asarray(im).astype(float)
    n = im.width
    masque = Image.new('L', im.size)
    d = ImageDraw.Draw(masque)
    for t in np.array(faces).reshape(-1, 3, 2) * n:
        d.polygon([tuple(p) for p in t], fill=255)
    cou = np.asarray(masque) > 0
    ref = np.median(c[cou], 0)
    ecart = np.abs(c - ref).max(2)
    doux = nd.gaussian_filter(c.sum(2), 12)
    sain = cou & (ecart < 62) & (np.abs(c.sum(2) - doux) < 40)
    sain = nd.binary_erosion(sain, iterations=2)
    i = nd.distance_transform_edt(~sain, return_distances=False, return_indices=True)
    p = c[i[0], i[1]]
    flou = np.stack([nd.gaussian_filter(p[..., k], 8) for k in range(3)], 2)
    zone = nd.binary_dilation(cou, iterations=6) & ~nd.binary_dilation(sain, iterations=2)
    f = np.clip(nd.gaussian_filter(zone.astype(float), 2.5) * 1.6, 0, 1)[..., None]
    return Image.fromarray((c * (1 - f) + flou * f).clip(0, 255).astype(np.uint8))


with ThreadPoolExecutor(4) as ex:
    list(ex.map(convertir, [(m, n) for m in TETES for n in TAILLES]))
