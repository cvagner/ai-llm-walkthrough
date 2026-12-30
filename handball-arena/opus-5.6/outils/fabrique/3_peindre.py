"""Étape 3 : peau, relief et tenues, peints d'après la position au repos de chaque point du maillage.
Usage : python3 3_peindre.py <Sports_Male_02.json> <dossier textures m301> <police.ttf> <dossier de sortie>"""
import sys, json, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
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
hexa = lambda h: np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255
lis = lambda a, b, x: (lambda k: k * k * (3 - 2 * k))(np.clip((x - a) / (b - a), 0, 1))
def mel(c, d, k): return c * (1 - k[..., None]) + d * k[..., None]
# ---------- plis : hauteur intégrée depuis la carte de normales, puis ombre des creux
n = nor * 2 - 1; gx, gy = n[..., 0] / np.maximum(n[..., 2], 0.2), n[..., 1] / np.maximum(n[..., 2], 0.2)
fx, fy = np.meshgrid(np.fft.fftfreq(S), np.fft.fftfreq(S)); dn = fx ** 2 + fy ** 2; dn[0, 0] = 1
h = np.real(np.fft.ifft2((-1j * fx * np.fft.fft2(-gx) - 1j * fy * np.fft.fft2(gy)) / (2 * np.pi * dn)))
creux = h - nd.gaussian_filter(h, 26); creux /= np.std(creux[(Z == MAILLOT)]) + 1e-6; pli = np.clip(1 + 0.075 * creux, 0.72, 1.12)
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
# ---------- textes : une image par inscription, posée d'après la position au repos
def texte(tx, ht):
    f = ImageFont.truetype(POL, ht); b = f.getbbox(tx); im = Image.new('L', (b[2] - b[0] + 8, b[3] - b[1] + 8)); ImageDraw.Draw(im).text((4 - b[0], 4 - b[1]), tx, fill=255, font=f); return np.asarray(im) / 255.0
def pose(img, cx, cy, larg, face, zones=(MAILLOT,)):
    """face +1 : lu de face, -1 : lu de dos. Renvoie un masque de la taille de la texture."""
    ht = larg * img.shape[0] / img.shape[1]
    a = X * face; u = (a - cx) / larg + 0.5; w = 0.5 - (H - cy) / ht; m = np.isin(Z, zones) & (AV * face > 0) & (u > 0) & (u < 1) & (w > 0) & (w < 1)
    r = np.zeros((S, S)); r[m] = nd.map_coordinates(img, [w[m] * (img.shape[0] - 1), u[m] * (img.shape[1] - 1)], order=1); return r
bruit = nd.gaussian_filter(rng.normal(size=(S, S)), 60) * 60; an = np.arctan2(AV, X)
bras_l = np.hypot(np.abs(X) - 0.17, H - 1.46)  # distance à l'épaule le long de la manche
def tenue(nom, base, second, accent, short, chaussette, motif, marque, long=False):
    base, second, accent, short, chaussette = map(hexa, (base, second, accent, short, chaussette)); c = np.zeros((S, S, 3)); alpha = np.isin(Z, (MAILLOT, SHORT, MANCHE, CHAUSSURE)) | (tibia & (H < HAUT))
    if long: alpha = alpha | tibia | (Z == GENOU) | ((Z == BRAS) & (bras_l < 0.47))
    c[:] = base
    if motif == 'plumes':
        q = (H - 0.98) / 0.42; ch = np.abs(((np.abs(X) * 3.2 + H * 7.0) % 0.5) / 0.5 - 0.5) * 2; k = lis(0.62, 0.0, q) * lis(0.42, 0.5, ch) * (Z == MAILLOT); c = mel(c, second, k)
        c = mel(c, accent, (lis(1.425, 1.432, H - 0.16 * np.abs(X)) * (Z == MAILLOT))); c = mel(c, second, (Z == MANCHE) * lis(0.150, 0.153, bras_l))
        c = mel(c, accent, (Z == MANCHE) * lis(0.185, 0.188, bras_l)); c = mel(c, second, (Z == MANCHE) * lis(0.075, 0.072, bras_l)); c = mel(c, accent, (Z == MANCHE) * lis(0.062, 0.059, bras_l))
    elif motif == 'monts':
        crete = lambda f, a, o: o + a * np.abs(((X * f + 10.3) % 1) * 2 - 1); c = mel(c, second, (Z == MAILLOT) * lis(0, 0.004, crete(5.2, 0.10, 1.08) - H)); c = mel(c, second * 0.45, (Z == MAILLOT) * lis(0, 0.004, crete(3.4, 0.08, 1.0) - H))
        c = mel(c, second * 0.45, ((Z == MANCHE) * lis(0.165, 0.168, bras_l))); c = mel(c, accent, ((Z == MANCHE) * lis(0.156, 0.159, bras_l) * lis(0.168, 0.165, bras_l)))
    elif motif == 'gardien':
        k = 0.5 + 0.5 * np.sin((X * 1.0 + H * 1.6) * 46 + bruit * 1.4); c = mel(c, second, np.isin(Z, (MAILLOT, MANCHE)) * lis(0.55, 0.62, k) * lis(1.40, 1.05, H))
    else: c = mel(c, second, (Z == MAILLOT) * lis(1.385, 1.39, H - 0.2 * np.abs(X))); c = mel(c, second, (Z == MANCHE) * lis(0.15, 0.153, bras_l))
    col = (Z == MAILLOT) & (np.hypot(X, AV - 0.0) < 0.105) & (H > 1.475); c[col] = accent
    c = mel(c, accent, (Z == MAILLOT) * lis(0.185, 0.19, np.abs(X)) * (H < 1.24) * 0.9)
    c[(Z == SHORT)] = short; c = mel(c, accent, (Z == SHORT) * lis(0.010, 0.006, np.abs(AV + 0.02)) * (np.abs(X) > 0.10)); c = mel(c, accent, (Z == SHORT) * lis(0.592, 0.588, H))
    if long: c[(Z == GENOU) | tibia] = short * 0.92; c[(Z == BRAS)] = base * 0.94
    k = tibia & (H < HAUT) if not long else tibia & (H < 0.10); c[k] = chaussette; c = mel(c, accent, (k & (H > HAUT - 0.075) & (H < HAUT - 0.045)).astype(float) * (not long))
    c = c * np.where(np.isin(Z, (CHAUSSURE,)), 1, pli)[..., None]
    # chaussures de salle : tige d'origine teintée, semelle gomme
    lum = coul.mean(2); k = Z == CHAUSSURE; c[k] = (np.clip(lum[k] * 1.05, 0, 1)[:, None] * (0.35 + 0.65 * np.array([0.93, 0.95, 0.97]))); sem = k & (H < 0.022); c[sem] = hexa('#b98a55') * (0.85 + 0.2 * lum[sem])[:, None]
    ac = k & (H > 0.035) & (H < 0.075) & (np.abs(((AV * 14 + H * 9) % 1) - 0.5) < 0.17) & (AV < 0.06) & (AV > -0.05); c[ac] = accent * 0.95
    fil = np.isin(Z, (MAILLOT, SHORT, MANCHE)); tr = 0.985 + 0.015 * np.sin(np.arange(S)[None, :] * np.pi) * np.sin(np.arange(S)[:, None] * np.pi); c = np.where(fil[..., None], c * tr[..., None], c)
    enc = accent if np.abs(accent - base).sum() > 0.7 else second
    if marque:
        c = mel(c, enc, pose(texte(marque[0], 160), 0, 1.215, 0.205, 1)); c = mel(c, enc, pose(texte(marque[1], 90), 0, 1.405, 0.13, -1)); ec = Image.new('L', (200, 240)); d = ImageDraw.Draw(ec); d.polygon([(10, 10), (190, 10), (190, 130), (100, 230), (10, 130)], outline=255, width=16); d.text((100, 95), marque[1][0], fill=255, font=ImageFont.truetype(POL, 130), anchor='mm')
        c = mel(c, enc, pose(np.asarray(ec) / 255.0, 0.085, 1.345, 0.042, 1))
    im = Image.fromarray((np.dstack([np.clip(c, 0, 1), nd.gaussian_filter(alpha.astype(float), 0.7)]) * 255).astype(np.uint8), 'RGBA'); im.save(f'{OUT}/tenue_{nom}.png')
tenue('herons', '#f3f6f8', '#00b2a9', '#0a2a6e', '#0a2a6e', '#f3f6f8', 'plumes', ('NORDIALE', 'HÉRONS'))
tenue('atlas', '#c8202f', '#7a0f1c', '#f4c542', '#1a1a20', '#c8202f', 'monts', ('KORVA', 'ATLAS'))
tenue('gardien_herons', '#f59a1b', '#d9700a', '#20242c', '#20242c', '#20242c', 'gardien', ('NORDIALE', 'HÉRONS'), True)
tenue('gardien_atlas', '#3fae49', '#1f7a34', '#15181d', '#15181d', '#15181d', 'gardien', ('KORVA', 'ATLAS'), True)
tenue('arbitre', '#f2e13c', '#17191e', '#17191e', '#17191e', '#17191e', 'uni', None)
# ---------- chiffres : planche 5 x 2 et repère du numéro dans la texture
at = Image.new('L', (1280, 1024)); f = ImageFont.truetype(POL, 560); d = ImageDraw.Draw(at)
for i in range(10): d.text((i % 5 * 256 + 128, i // 5 * 512 + 256), str(i), fill=255, font=f, anchor='mm')
at.save(OUT + '/chiffres.png'); rep = {}
for nom, m in (('dos', (Z == MAILLOT) & (AV < 0) & (np.abs(X) < 0.10) & (H > 1.10) & (H < 1.36)), ('torse', (Z == MAILLOT) & (AV > 0) & (np.abs(X) < 0.09) & (H > 1.05) & (H < 1.36)), ('cuisse', (Z == SHORT) & (AV > 0.03) & (X < -0.05) & (X > -0.13) & (H > 0.62) & (H < 0.74))):
    y, x = np.nonzero(m); M = np.stack([X[m], H[m], np.ones(m.sum())], 1); a = np.linalg.lstsq(np.stack([(x + .5) / S, (y + .5) / S, np.ones(len(x))], 1), M[:, :2], rcond=None)[0]; e = np.abs(np.stack([(x + .5) / S, (y + .5) / S, np.ones(len(x))], 1) @ a - M[:, :2]).max(); rep[nom] = a.T.round(4).tolist(); print(nom, rep[nom], 'écart max %.1f mm' % (e * 1000))
json.dump(rep, open(OUT + '/numeros.json', 'w'))
