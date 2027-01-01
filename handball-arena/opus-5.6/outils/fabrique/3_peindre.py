"""Étape 3 : peau, relief et chiffres, peints d'après la position au repos de chaque point du maillage. Les tenues viennent de l'étape 15.
Usage : python3 3_peindre.py <Sports_Male_02.json> <dossier textures m301> <police.ttf> <dossier de sortie>"""
import sys, json, numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as nd
J, T, POL, OUT = sys.argv[1:5]; S = 2048
s = json.load(open(J))['surfaces'][0]
v = np.array(s['v']).reshape(-1, 3); uv = np.array(s['uv']).reshape(-1, 2); t = np.array(s['i']).reshape(-1, 3)
v = np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)  # x à gauche du joueur, y en hauteur, z vers l'avant
# ---------- îlots et zones
par = list(range(len(v)))
def tr(x):
    while par[x] != x: par[x] = par[par[x]]; x = par[x]
    return x
cle = {}
for i in range(len(v)): par[tr(i)] = tr(cle.setdefault(tuple(np.round(np.r_[v[i] * 2000, uv[i] * 4096]).astype(int)), i))
for a in t: par[tr(a[0])] = tr(a[1]); par[tr(a[1])] = tr(a[2])
RAC = np.array([tr(i) for i in range(len(v))]); CRAMPON, BRAS, MAILLOT, CHAUSSURE, CHAUSSETTE, SHORT, MANCHE, GENOU = 9, 1, 2, 3, 4, 5, 6, 7
zone = np.zeros(len(v), int)
for r in np.unique(RAC):
    k = RAC == r; a, b = uv[k].min(0), uv[k].max(0); h = v[k][:, 1]
    zone[k] = (CRAMPON if a[1] > 0.967 and k.sum() == 33 else BRAS if a[1] > 0.6 and k.sum() > 500 else MAILLOT if 0.3 < a[0] < 0.4 and k.sum() > 250 else CHAUSSETTE if 0.32 < a[1] < 0.34 and k.sum() > 100
        else SHORT if a[1] < 0.03 else MANCHE if (0.3 < a[1] < 0.31 and k.sum() == 70) or (0.08 < a[1] < 0.09 and k.sum() == 20) else GENOU if 0.2 < a[1] < 0.22 else CHAUSSURE)
Z = np.zeros((S, S), int); P = np.zeros((S, S, 3))
for tri in t:
    if zone[tri[0]] == CRAMPON: continue
    q = uv[tri] * S - 0.5; x0, y0 = np.floor(q.min(0)).astype(int) - 1; x1, y1 = np.ceil(q.max(0)).astype(int) + 1
    X, Y = np.meshgrid(np.arange(max(0, x0), min(S, x1 + 1)), np.arange(max(0, y0), min(S, y1 + 1)))
    d = (q[1, 1] - q[2, 1]) * (q[0, 0] - q[2, 0]) + (q[2, 0] - q[1, 0]) * (q[0, 1] - q[2, 1])
    if abs(d) < 1e-9: continue
    a = ((q[1, 1] - q[2, 1]) * (X - q[2, 0]) + (q[2, 0] - q[1, 0]) * (Y - q[2, 1])) / d; b = ((q[2, 1] - q[0, 1]) * (X - q[2, 0]) + (q[0, 0] - q[2, 0]) * (Y - q[2, 1])) / d; c = 1 - a - b
    k = (a > -0.02) & (b > -0.02) & (c > -0.02)
    Z[Y[k], X[k]] = zone[tri[0]]; P[Y[k], X[k]] = a[k][:, None] * v[tri[0]] + b[k][:, None] * v[tri[1]] + c[k][:, None] * v[tri[2]]
ind = nd.distance_transform_edt(Z == 0, return_distances=False, return_indices=True); Z = Z[ind[0], ind[1]]; P = P[ind[0], ind[1]]  # débord pour les mipmaps
X, H, AV = P[..., 0], P[..., 1], P[..., 2]; U = np.arange(S)[None, :] / S
np.save(OUT + '/zones.npy', Z.astype(np.uint8))
lire = lambda n: np.asarray(Image.open(f'{T}/{n}').convert('RGB').resize((S, S), Image.LANCZOS)).astype(float) / 255
coul, nor = lire('m301_body_color.tga'), lire('m301_body_normal.tga')
lin = lambda c: np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
srgb = lambda c: np.where(c <= 0.0031308, c * 12.92, 1.055 * np.clip(c, 0, None) ** (1 / 2.4) - 0.055)
lis = lambda a, b, x: (lambda k: k * k * (3 - 2 * k))(np.clip((x - a) / (b - a), 0, 1))
def mel(c, d, k): return c * (1 - k[..., None]) + d * k[..., None]
# ---------- peau : le bas de la jambe, caché par la chaussette d'origine, est reconstitué
rng = np.random.default_rng(4); grain = nd.gaussian_filter(rng.normal(size=(S, S)), 1.2) * 1.2 + nd.gaussian_filter(rng.normal(size=(S, S)), 9) * 9
peau = coul.copy(); tibia = Z == CHAUSSETTE; g = Z == GENOU
ref = np.median(coul[g & (H < 0.48)], 0); hau = np.median(coul[g & (H > 0.56) & (H < 0.6)], 0)
ombre = 1 - 0.10 * lis(0.02, 0.09, -AV) + 0.03 * lis(0.0, 0.06, AV)
peau[tibia] = (ref[None] * (1 + 0.035 * grain[tibia])[:, None] * ombre[tibia][:, None]); k = g & (H > 0.585); peau[k] = hau
bas = g * (1 - lis(0.45, 0.54, H))  # raccord avec le genou : même teinte de part et d'autre de la couture
peau = mel(peau, ref[None, None] * (1 + 0.035 * grain)[..., None] * ombre[..., None], bas)
HAUT = 0.235  # haut de la chaussette (m)
nor2 = nor.copy(); plat = np.array([0.5, 0.5, 1.0]); k = tibia & (H > HAUT - 0.005); nor2[k] = plat + (nor[k] - plat) * 0.12
nor2 = mel(nor2, plat + (nor - plat) * 0.12, bas)
cotes = tibia & (H < HAUT) & (H > HAUT - 0.035); nor2[cotes, 0] += 0.10 * np.sign(np.sin(U.repeat(S, 0)[cotes] * 2 * np.pi * 300))
Image.fromarray((np.clip(nor2, 0, 1) * 255).astype(np.uint8)).save(OUT + '/corps_relief.png')
Image.fromarray((np.clip(peau, 0, 1) * 255).astype(np.uint8)).save(OUT + '/corps_peau.png')
b = (Z == BRAS) & (H > 1.1) | (Z == GENOU); json.dump(dict(peau=lin(peau[b]).mean(0).tolist()), open(OUT + '/peau.json', 'w'))
# ---------- chiffres : planche 5 x 2 et repère du numéro dans la texture
at = Image.new('L', (1280, 1024)); f = ImageFont.truetype(POL, 560); d = ImageDraw.Draw(at)
for i in range(10): d.text((i % 5 * 256 + 128, i // 5 * 512 + 256), str(i), fill=255, font=f, anchor='mm')
at.save(OUT + '/chiffres.png'); rep = {}
for nom, m in (('dos', (Z == MAILLOT) & (AV < 0) & (np.abs(X) < 0.10) & (H > 1.10) & (H < 1.36)), ('torse', (Z == MAILLOT) & (AV > 0) & (np.abs(X) < 0.09) & (H > 1.05) & (H < 1.36)), ('cuisse', (Z == SHORT) & (AV > 0.03) & (X < -0.05) & (X > -0.13) & (H > 0.62) & (H < 0.74))):
    y, x = np.nonzero(m); M = np.stack([X[m], H[m], np.ones(m.sum())], 1); a = np.linalg.lstsq(np.stack([(x + .5) / S, (y + .5) / S, np.ones(len(x))], 1), M[:, :2], rcond=None)[0]; e = np.abs(np.stack([(x + .5) / S, (y + .5) / S, np.ones(len(x))], 1) @ a - M[:, :2]).max(); rep[nom] = a.T.round(4).tolist(); print(nom, rep[nom], 'écart max %.1f mm' % (e * 1000))
json.dump(rep, open(OUT + '/numeros.json', 'w'))
