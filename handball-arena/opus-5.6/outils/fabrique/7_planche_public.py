"""Étape 7 : planche des spectateurs (corps, tête et mèches de quinze personnes) et liste des personnes pour l'étape 8.
Usage : python3 7_planche_public.py <dossier des .tga> <atelier> <assets/salle>"""
import json, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd
T, A, S = sys.argv[1:4]
GENS = [('Female_Adult_01', 'f001'), ('Female_Adult_05', 'f005'), ('Female_Adult_08', 'f008'), ('Female_Adult_14', 'f017'), ('Female_Adult_15', 'f018'), ('Female_Adult_17', 'f006'),
        ('Male_Adult_04', 'm006'), ('Male_Adult_06', 'm011'), ('Male_Adult_08', 'm014'), ('Male_Adult_10', 'm024'), ('Male_Adult_16', 'm019'), ('Male_Adult_17', 'm022'),
        ('Business_Male_02', 'm008'), ('Business_Male_06', 'm025'), ('Business_Female_04', 'f020')]
L, H = 3072, 2048  # quatre colonnes de 768, quatre rangées de 512 : corps 512, tête et mèches 256
P = np.zeros((H, L, 4)); infos = []
def etendre(c, o):
    """prolonge la couleur des mèches dans les zones transparentes : pas de liseré sombre une fois réduit"""
    i = nd.distance_transform_edt(~o, return_distances=False, return_indices=True); return c[i[0], i[1]]
for k, (f, m) in enumerate(GENS):
    x, y = k % 4 * 768, k // 4 * 512; ops = True
    lire = lambda n, t: np.asarray(Image.open(f'{T}/{m}_{n}_color.tga').convert('RGBA').resize((t, t), Image.LANCZOS)) / 255.0
    for n, t, dx, dy in (('body', 512, 0, 0), ('head', 256, 512, 0), ('opacity', 256, 512, 256)):
        try: a = lire(n, t).copy()
        except FileNotFoundError: ops = False; continue
        if n == 'opacity': a[..., :3] = np.maximum(etendre(a[..., :3], a[..., 3] > 0.6), 0.0)
        else: a[..., 3] = 1.0
        P[y + dy:y + dy + t, x + dx:x + dx + t] = a
    infos.append(dict(fichier=f, m=m, corps=[x / L, y / H, 512 / L, 512 / H], tete=[(x + 512) / L, y / H, 256 / L, 256 / H], meches=[(x + 512) / L, (y + 256) / H, 256 / L, 256 / H], opacite=ops))
Image.fromarray((np.clip(P, 0, 1) * 255).astype(np.uint8), 'RGBA').save(f'{S}/public.webp', quality=92, exact=True)
json.dump(infos, open(f'{A}/public.json', 'w'), indent=1); print(len(infos), 'personnes')
