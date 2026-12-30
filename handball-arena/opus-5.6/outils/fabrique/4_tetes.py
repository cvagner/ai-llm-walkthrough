"""Étape 4 : raccorde le cou de chaque tête au col du corps de référence, calcule la teinte de peau, convertit les textures.
Usage : python3 4_tetes.py <atelier> <dossier textures têtes> <sortie>"""
import sys, json, os, collections, numpy as np
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
from scipy import ndimage as nd
A, T, OUT = sys.argv[1:4]
TETES = [('m301', 'Sports_Male_02'), ('m026', 'Sports_Male_04'), ('m300', 'Sports_Male_03'), ('m003', 'Male_Adult_02'), ('m013', 'Male_Adult_07'), ('m014', 'Male_Adult_08'), ('m017', 'Male_Adult_09'), ('m019', 'Male_Adult_16'), ('m011', 'Male_Adult_06'), ('m009', 'Male_Adult_05')]
def bord(s):
    v = np.array(s['v']).reshape(-1, 3); ids = {}; m = [ids.setdefault(tuple(x), len(ids)) for x in np.round(v * 2000).astype(int)]; rep = {}
    for i, j in enumerate(m): rep.setdefault(j, i)
    c = collections.Counter(tuple(sorted((m[a[i]], m[a[(i + 1) % 3]]))) for a in np.array(s['i']).reshape(-1, 3) for i in range(3))
    return np.array([rep[i] for i in {i for e, n in c.items() if n == 1 for i in e}]), v
lin = lambda c: np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
ref = json.load(open(f'{A}/Sports_Male_02.json')); b, v = bord([s for s in ref['surfaces'] if 'body' in s['n']][0]); B = v[b]; B = B[B[:, 2] > 1.4]
an = lambda p: np.arctan2(p[:, 0], p[:, 1]); o = np.argsort(an(B)); B = B[o]; tb = an(B)
def boucle(t, P, x): return np.stack([np.interp(x, np.r_[t - 2 * np.pi, t, t + 2 * np.pi], np.tile(P[:, k], 3)) for k in range(3)], 1)
def meches(im):
    """éclaircit les pans presque noirs des mèches, qui dessinaient des fentes, et prolonge leur couleur dans les zones transparentes"""
    a = np.asarray(im).astype(float) / 255; o = a[..., 3] > 0.5; l = a[..., :3] @ [0.3, 0.59, 0.11]; med = np.median(l[o]); teinte = np.median(a[o][:, :3], 0)
    bas = nd.gaussian_filter(l * o, 9) / np.maximum(nd.gaussian_filter(o.astype(float), 9), 1e-3); a[..., :3] *= np.clip(0.92 * med / np.maximum(bas, 1e-3), 1, 3.5)[..., None]
    l = a[..., :3] @ [0.3, 0.59, 0.11]; k = np.clip((0.62 * med - l) / (0.45 * med), 0, 1)[..., None] * 0.85; grain = 0.75 + 0.5 * nd.gaussian_filter(np.random.default_rng(3).random(l.shape), (5, 0.7)) ; a[..., :3] = a[..., :3] * (1 - k) + teinte * grain[..., None] * k
    i = nd.distance_transform_edt(~o, return_distances=False, return_indices=True); a[..., :3] = np.where(o[..., None], a[..., :3], a[..., :3][i[0], i[1]]); return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), 'RGBA')
def convertir(x):
    src, vers, mode, cote, q = x; im = Image.open(src).convert(mode); im = meches(im.resize((cote, cote), Image.LANCZOS)) if mode == 'RGBA' else im; (im if im.width == cote else im.resize((cote, cote), Image.LANCZOS)).save(vers, quality=q, method=5, exact=True)
sortie = {}; base = None; taches = []
for m, f in TETES:
    d = json.load(open(f'{A}/{f}.json')); r = {}
    h = [s for s in d['surfaces'] if 'head' in s['n']][0]; b, v = bord(h); b = b[v[b][:, 2] < 1.60]; E = v[b]; q = np.argsort(an(E)); E = E[q]; te = an(E)
    dep = lambda P: (lambda x: (boucle(tb, B, x) - boucle(te, E, x)) * (lambda k: 1 - k * k * (3 - 2 * k))(np.clip(np.linalg.norm(P - boucle(te, E, x), axis=1) / 0.055, 0, 1))[:, None])(an(P))
    r['tete'] = (v + dep(v)).round(5).ravel().tolist()
    reste = np.abs(np.linalg.norm((v + dep(v))[b][:, None] - B[None], axis=2).min(1)).max()
    im = np.asarray(Image.open(f'{T}/{m}_head_color.tga').convert('RGB')).astype(float) / 255; uv = np.array(h['uv']).reshape(-1, 2); k = (v[:, 2] < 1.60) & (v[:, 2] > 1.52) & (v[:, 1] < 0.02) & (np.abs(v[:, 0]) < 0.08)
    c = np.median(lin(im[(uv[k][:, 1] * im.shape[0]).astype(int) % im.shape[0], (uv[k][:, 0] * im.shape[1]).astype(int) % im.shape[1]]), 0)
    if base is None: base = c
    r['teinte'] = (c / base).round(3).tolist(); op = [s for s in d['surfaces'] if 'opacity' in s['n']]; r['cheveux'] = bool(op) and os.path.exists(f'{T}/{m}_opacity_color.tga')
    r['fichier'] = f; sortie[m] = r
    taches += [(f'{T}/{m}_head_color.tga', f'{OUT}/tete_{m}.webp', 'RGB', 1024, 94), (f'{T}/{m}_head_normal.tga', f'{OUT}/tete_{m}_relief.webp', 'RGB', 1024, 95)] + ([(f'{T}/{m}_opacity_color.tga', f'{OUT}/cheveux_{m}.webp', 'RGBA', 512, 94)] if r['cheveux'] else [])
    print(m, f, 'raccord restant %.1f mm' % (reste * 1000), 'teinte', r['teinte'], 'mèches', r['cheveux'])
json.dump(sortie, open(f'{A}/tetes.json', 'w'))
with ThreadPoolExecutor(6) as ex: list(ex.map(convertir, taches))
