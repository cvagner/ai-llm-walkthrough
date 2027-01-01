"""Étape 15 : tenues sans couleurs. Le jeu les teint avec une palette (jeu/vue/tenues.gd).
corps_tissu, corps_f_tissu : peau et chaussures ; sous le tissu, ombre des plis ; transparence : limite entre peau et tissu.
motif_* et motif_f_* : deux masques, rouge et vert. Aucun : couleur de base ; rouge : seconde ; vert : accent ; les deux : seconde foncée.
Les limites sont des champs de distance : nettes de près, même dans une image de 1024 points.
Usage : python3 15_tenues.py <coupes.json> <dossier de corps_peau et corps_relief, étape 3> <police.ttf> <assets/personnages>"""
import json
import os
import runpy
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as nd
from scipy.spatial import cKDTree

J, T, POL, D = sys.argv[1:5]
S, LARGE = 2048, 12  # côté de travail, et portée du champ de distance, en points de ce côté
MAILLOT, MANCHE, RET_MANCHE, SHORT, RET_SHORT, BRAS, GENOU, CHAUSSETTE, CHAUSSURE, DECOLLETE, ENVERS = range(11)
COUPES = runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), '14_coupes.py'))
V_BAS, V_PENTE, plat = (COUPES[n] for n in ('V_BAS', 'V_PENTE', 'plat'))
BASE, SECONDE, ACCENT, FONCE = range(4)
HAUT = 0.235     # haut de la chaussette (m)
R_BUSTE = 0.155  # le buste est déroulé comme un cylindre de ce rayon
lis = lambda a, b, x: (lambda k: k * k * (3 - 2 * k))(np.clip((x - a) / (b - a), 0, 1))
lin = lambda c: np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
srgb = lambda c: np.where(c <= 0.0031308, c * 12.92, 1.055 * np.clip(c, 0, None) ** (1 / 2.4) - 0.055)
lire = lambda n: np.asarray(Image.open(n).convert('RGB').resize((S, S), Image.LANCZOS)).astype(float) / 255


class Toile:
    """Position au repos et îlot de chaque point de la texture."""

    def __init__(s, m):
        v = np.array(m['v']).reshape(-1, 3)
        v = np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)
        uv, t, z = np.array(m['uv']).reshape(-1, 2), np.array(m['i']).reshape(-1, 3), np.array(m['zone'])
        Z, P = np.full((S, S), -1), np.zeros((S, S, 3))
        for tri in t[::-1]:  # la peau ajoutée sous le tissu (étape 14) vient en dernier dans le maillage : celle d'origine la recouvre
            q = uv[tri] * S - 0.5
            x0, y0 = np.floor(q.min(0)).astype(int) - 1
            x1, y1 = np.ceil(q.max(0)).astype(int) + 1
            X, Y = np.meshgrid(np.arange(max(0, x0), min(S, x1 + 1)), np.arange(max(0, y0), min(S, y1 + 1)))
            d = (q[1, 1] - q[2, 1]) * (q[0, 0] - q[2, 0]) + (q[2, 0] - q[1, 0]) * (q[0, 1] - q[2, 1])
            if abs(d) < 1e-9:
                continue
            a = ((q[1, 1] - q[2, 1]) * (X - q[2, 0]) + (q[2, 0] - q[1, 0]) * (Y - q[2, 1])) / d
            b = ((q[2, 1] - q[0, 1]) * (X - q[2, 0]) + (q[0, 0] - q[2, 0]) * (Y - q[2, 1])) / d
            c = 1 - a - b
            k = (a > -0.02) & (b > -0.02) & (c > -0.02)
            Z[Y[k], X[k]] = z[tri[0]]
            P[Y[k], X[k]] = a[k][:, None] * v[tri[0]] + b[k][:, None] * v[tri[1]] + c[k][:, None] * v[tri[2]]
        s.plein = Z >= 0
        i = nd.distance_transform_edt(~s.plein, return_distances=False, return_indices=True)  # débord pour les mipmaps
        s.Z, s.P = Z[i[0], i[1]], P[i[0], i[1]]
        s.X, s.H, s.A = s.P[..., 0], s.P[..., 1], s.P[..., 2]
        s.tour = np.arctan2(s.X, s.A - 0.005) * R_BUSTE  # 0 devant, ± 0,243 sur les côtés, ± 0,487 dans le dos
        s.v, s.t, s.z = v, t, z

    def bord(s, zone, ou):
        """Distance de chaque point à une arête libre (col, ourlet)."""
        g = np.unique(np.round(s.v * 20000).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
        k = s.z[s.t[:, 0]] == zone
        e = np.vstack([s.t[k][:, [0, 1]], s.t[k][:, [1, 2]], s.t[k][:, [2, 0]]])
        _, inv, nb = np.unique(np.sort(g[e], 1), axis=0, return_inverse=True, return_counts=True)
        e = s.v[e[nb[inv.ravel()] == 1]]
        e = e[ou(e.mean(1))]
        p = np.concatenate([e[:, 0] + (e[:, 1] - e[:, 0]) * x for x in np.linspace(0, 1, 12)])
        r = np.full((S, S), 9.0)
        m = s.Z == zone
        r[m] = cKDTree(p).query(s.P[m])[0]
        return r


def champ(m):
    """Masque vers distance signée à son bord, 0,5 sur le bord."""
    d = nd.distance_transform_edt(m) - nd.distance_transform_edt(~m)
    return np.clip(0.5 + (d - np.sign(d) * 0.5) / (2 * LARGE), 0, 1)


def reduire(a, cote=1024):
    k = S // cote
    return a.reshape(cote, k, cote, k, -1).mean((1, 3))


# ---------- dessins à plat : x le long du tour (m), y en hauteur (m)
class Dessin:
    E = 2000  # points par mètre

    def __init__(s, x0, x1, y0, y1):
        s.c = (x0, x1, y0, y1)
        s.im = Image.new('L', (int((x1 - x0) * s.E), int((y1 - y0) * s.E)), BASE)
        s.d = ImageDraw.Draw(s.im)

    def poly(s, pts, coul):
        s.d.polygon([((x - s.c[0]) * s.E, (s.c[3] - y) * s.E) for x, y in pts], fill=coul)

    def poser(s, L, t, x, k):
        """Recopie le dessin sur les points k de la texture ; BASE laisse ce qui est dessous."""
        a = np.asarray(s.im)
        i, j = ((s.c[3] - t.H[k]) * s.E).astype(int), ((x[k] - s.c[0]) * s.E).astype(int)
        ok = (i >= 0) & (j >= 0) & (i < a.shape[0]) & (j < a.shape[1])
        r = np.zeros(k.sum(), int)
        r[ok] = a[i[ok], j[ok]]
        L[k] = np.where(r > 0, r, L[k])


def plume(ou, angle, long, large, courbe=0.0, puissance=2):
    """Une barbe de plume : racine large, pointe fine, qui se redresse vers le bout."""
    a = np.radians(angle)
    ax, no = np.array([np.cos(a), np.sin(a)]), np.array([-np.sin(a), np.cos(a)])
    u = np.linspace(0, 1, 40)
    l = large * np.minimum(1, u * 7 + 0.25) * (1 - u) ** 0.75 / 2
    mi = np.array(ou) + ax * (u * long)[:, None] + no * (courbe * long * u ** puissance)[:, None]
    return np.vstack([mi + no * l[:, None], (mi - no * l[:, None] * 1.15)[::-1]])


def autour_du_buste(t, d, dos, L):
    """Pose un dessin sur une moitié du maillot ; il se lit de gauche à droite devant comme derrière."""
    x = np.sign(t.X) * np.minimum(np.abs(t.tour), np.pi * R_BUSTE - np.abs(t.tour))
    d.poser(L, t, -x if dos else x, (t.Z == MAILLOT) & ((t.A < 0.005) == dos))


def herons(t, femme, L):
    """Plumes, sous le numéro. Hommes : chevrons étagés, de plus en plus fins. Femmes : une aile qui s'ouvre de l'ourlet vers le flanc."""
    for dos in (False, True):
        d = Dessin(-0.30, 0.30, 0.90, 1.58)
        if femme:
            for i in range(7):
                u = i / 6
                o, an, lo = (0.10 - 0.055 * u + (0.055 if dos else 0), 0.912 + 0.012 * u), 177 - 41 * u, 0.40 - 0.05 * u
                d.poly(plume((o[0] - 0.004, o[1] - 0.015), an + 1, lo * 0.94, 0.016, -0.05), FONCE)
                d.poly(plume(o, an, lo, 0.034 - 0.008 * u, -0.07), SECONDE)
        else:
            for i in range(5):
                y, e = 0.935 + 0.027 * i, 0.021 * (1 - i / 6.5)
                for c in (-1, 1):
                    d.poly([(0, y), (c * 0.15, y - 0.030), (c * 0.30, y - 0.048), (c * 0.30, y - 0.048 + e * 0.7), (c * 0.15, y - 0.030 + e), (0, y + e)], SECONDE)
        autour_du_buste(t, d, dos, L)
    return L


def atlas(t, femme, L):
    """Deux chaînes de montagnes, l'une devant l'autre ; une crête soulignée. Elles s'écartent du numéro : en creux chez les hommes, en montant vers un flanc chez les femmes."""
    for dos in (False, True):
        d = Dessin(-0.30, 0.30, 0.90, 1.58)
        if femme:
            k = 1.0 if dos else 0.72  # le numéro du dos est plus large
            loin = [(-0.30, 0.995), (-0.225, 1.045), (-0.175, 1.005), (-0.10 * k - 0.01, 1.050), (-0.045, 1.005), (0.02, 1.040), (0.085 * k + 0.02, 1.018), (0.185, 1.185 if not dos else 1.235), (0.222, 1.13), (0.26, 1.215), (0.30, 1.18)]
            pres = [(-0.30, 0.94), (-0.17, 0.965), (-0.12, 0.945), (0.00, 0.990), (0.05, 0.955), (0.165, 1.080), (0.195, 1.04), (0.255, 1.12), (0.30, 1.08)]
        else:
            loin = [(-0.30, 1.085), (-0.215, 1.145), (-0.165, 1.085), (-0.135, 1.100), (0.0, 1.000), (0.135, 1.100), (0.165, 1.085), (0.215, 1.145), (0.30, 1.085)]
            pres = [(-0.30, 1.015), (-0.24, 1.045), (-0.165, 0.985), (-0.085, 1.020), (0.0, 0.945), (0.085, 1.020), (0.165, 0.985), (0.24, 1.045), (0.30, 1.015)]
        sol = [(0.30, 0.90), (-0.30, 0.90)]
        d.poly([(x, y + 0.009) for x, y in loin] + sol, ACCENT)
        d.poly(loin + sol, SECONDE)
        for (x, y), (x2, y2) in zip(loin[1::2], loin[2::2]):  # versant à l'ombre
            if y > y2:
                d.poly([(x, y), (x2, y2), (x + 0.55 * (x2 - x), y2 - 0.030), (x + 0.30 * (x2 - x), y2 - 0.004)], FONCE)
        d.poly(pres + sol, FONCE)
        autour_du_buste(t, d, dos, L)
    return L


def gardien(t, femme, L):
    """Éclats obliques qui partent des flancs."""
    for dos in (False, True):
        d = Dessin(-0.30, 0.30, 0.90, 1.58)
        for i in range(8):
            y, e, p = 0.92 + 0.062 * i, 0.034 * (1 - i / 12), (0.095 if dos else 0.065) + 0.012 * i
            for c in (-1, 1):
                d.poly([(c * 0.30, y + 0.10), (c * 0.30, y + 0.10 + e), (c * p, y + (0.012 if femme else 0.0))], FONCE if i % 3 == 2 else SECONDE)
        autour_du_buste(t, d, dos, L)
    return L


def texte(tx, ht):
    f = ImageFont.truetype(POL, ht)
    b = f.getbbox(tx)
    im = Image.new('L', (b[2] - b[0] + 8, b[3] - b[1] + 8))
    ImageDraw.Draw(im).text((4 - b[0], 4 - b[1]), tx, fill=255, font=f)
    return np.asarray(im) / 255.0


def pose(t, img, cx, cy, larg, face):
    """Inscription posée à plat. face : 1, lue de devant ; -1, lue de derrière."""
    ht = larg * img.shape[0] / img.shape[1]
    u, w = (t.X * face - cx) / larg + 0.5, 0.5 - (t.H - cy) / ht
    m = (t.Z == MAILLOT) & (t.A * face > 0) & (u > 0) & (u < 1) & (w > 0) & (w < 1)
    r = np.zeros((S, S))
    r[m] = nd.map_coordinates(img, [w[m] * (img.shape[0] - 1), u[m] * (img.shape[1] - 1)], order=1)
    return r > 0.5


def ecusson(lettre):
    e = Image.new('L', (200, 240))
    d = ImageDraw.Draw(e)
    d.polygon([(10, 10), (190, 10), (190, 130), (100, 230), (10, 130)], outline=255, width=14)
    d.text((100, 100), lettre, fill=255, font=ImageFont.truetype(POL, 120), anchor='mm')
    return np.asarray(e) / 255.0


def raglan(t):
    """Écart au tracé qui va de l'encolure à l'aisselle : positif du côté de la manche."""
    u = np.clip((1.515 - t.H) / 0.215, -0.2, 1.3)
    r = np.abs(t.X) - (0.062 + 0.100 * u - 0.022 * np.sin(np.pi * np.clip(u, 0, 1)))
    g = np.hypot(*np.gradient(r)) * S  # la texture compte environ un mètre de tissu par côté : écart mesuré sur le tissu, même sous l'aisselle
    return r / np.clip(g, 0.35, 1.5)


def bords(t, femme):
    """Distances à l'encolure, aux bouts des manches et au bas du short ; chez les femmes, comptées depuis le fond de l'ourlet (6 et 8 mm)."""
    return t.bord(MAILLOT, lambda p: (p[:, 1] > 1.40) & (np.abs(p[:, 0]) < 0.11)), t.bord(MANCHE, lambda p: np.abs(p[:, 0]) > (0.21 if femme else 0.24)), t.bord(SHORT, lambda p: p[:, 1] < 0.72)


def motif(t, femme, nom):
    L = np.full((S, S), BASE)
    Z, H = t.Z, t.H
    col, manche, short = bords(t, femme)
    {'herons': herons, 'atlas': atlas, 'gardien': gardien, 'arbitre': lambda *a: L}[nom](t, femme, L)
    r = raglan(t)
    haut = (Z == MAILLOT) & (H > 1.28)
    if femme:  # manche et épaule d'un seul tenant, séparées du buste par un passepoil
        epaule = haut & (r > 0) | np.isin(Z, (MANCHE, RET_MANCHE))
        L[epaule] = SECONDE if nom == 'arbitre' else BASE
        if nom != 'arbitre':
            L[haut & (np.abs(r) < 0.0036)] = ACCENT
        L[(Z == MANCHE) & (manche < 0.027)] = SECONDE if nom != 'gardien' else BASE
        L[(Z == MANCHE) & (manche < 0.013)] = SECONDE if nom == 'arbitre' else ACCENT
    else:
        if nom == 'herons':  # empiècement d'épaules, et sa bande sur la manche
            e = H - 0.16 * np.abs(t.X) - 1.4285
            L[(Z == MAILLOT) & (e > -0.011)] = SECONDE
            L[(Z == MAILLOT) & (e > 0)] = ACCENT
        bande = dict(herons=SECONDE, atlas=FONCE, gardien=BASE, arbitre=SECONDE)[nom]
        L[(Z == MANCHE) & (manche < 0.060)] = bande
        if nom == 'arbitre':
            L[(Z == MAILLOT) & (H - 0.2 * np.abs(t.X) > 1.385)] = SECONDE
        L[(Z == MANCHE) & (manche < (0.013 if nom == 'herons' else 0.009))] = SECONDE if nom == 'arbitre' else ACCENT
    L[(Z == MAILLOT) & (col < (0.010 if femme else 0.013))] = SECONDE if nom == 'arbitre' else ACCENT
    L[np.isin(Z, (RET_MANCHE, RET_SHORT, ENVERS))] = BASE  # dessous d'un ourlet : du tissu uni, dans l'ombre
    if nom != 'arbitre':
        cote = np.abs(t.tour) - np.pi / 2 * R_BUSTE
        L[(Z == MAILLOT) & (H < 1.27) & (np.abs(cote) < (0.007 + 0.030 * lis(1.20, 0.95, H) if femme else 0.0075))] = ACCENT
    # short : bande sur le côté, qui s'élargit vers le bas chez les femmes ; liseré en bas
    s = np.isin(Z, (SHORT, GENOU, CHAUSSETTE)) if femme and nom == 'gardien' else Z == SHORT
    dehors = np.abs(t.X) > 0.10
    if nom != 'arbitre':
        L[s & dehors & (np.abs(t.A + 0.005) < ((0.010 + 0.020 * lis(0.95, 0.67, H) if nom != 'gardien' else 0.010) if femme else 0.0065))] = ACCENT
        if not (femme and nom == 'gardien'):
            L[(Z == SHORT) & (short < (0.015 if femme else 0.010))] = ACCENT
    k = Z == CHAUSSETTE
    if nom != 'gardien':
        L[k & (H > HAUT - 0.075) & (H < HAUT - 0.045)] = ACCENT
    L[(Z == CHAUSSURE) & (H > 0.035) & (H < 0.075) & (np.abs(((t.A * 14 + H * 9) % 1) - 0.5) < 0.17) & (t.A < 0.06) & (t.A > -0.05)] = ACCENT
    if nom in MARQUES:
        marque, equipe = MARQUES[nom]
        devant = pose(t, texte(marque, 160), 0, 1.215, 0.185 if femme else 0.205, 1) | pose(t, texte(equipe, 90), 0, 1.405, 0.13, -1) | pose(t, ecusson(equipe[0]), 0.080, 1.345 if not femme else 1.335, 0.042, 1)
        L[nd.binary_dilation(devant, iterations=11)] = BASE  # le dessin s'écarte de l'inscription
        L[devant] = FONCE if femme and nom == 'herons' else ACCENT  # en accent, l'inscription des joueuses se lisait mal sur le turquoise
    rouge, vert = np.isin(L, (SECONDE, FONCE)), np.isin(L, (ACCENT, FONCE))
    c = np.dstack([champ(rouge), champ(vert)])
    if nom == 'gardien':  # bras et jambes : rouge, où le tissu s'arrête ; vert, ombre des plis ou bande du côté
        membre = np.isin(Z, (BRAS, GENOU, CHAUSSETTE))
        c[membre] = np.dstack([champ(t.tissu_long), c[..., 1] if femme else np.zeros((S, S))])[membre]
    return reduire(c)


MARQUES = {'herons': ('NORDIALE', 'HÉRONS'), 'atlas': ('KORVA', 'ATLAS')}


def poignet(t):
    """Vrai où la manche longue couvre le bras : deux centimètres avant la main."""
    f, h = np.array([0.394, 1.230, -0.019]), np.array([0.566, 1.046, 0.081])
    p = t.P.copy()
    p[..., 0] = np.abs(p[..., 0])
    ax = (h - f) / np.linalg.norm(h - f)
    return ((p - f) @ ax < np.linalg.norm(h - f) - 0.012) | np.isin(t.Z, (GENOU, CHAUSSETTE))


# ---------- plis : hauteur intégrée depuis le relief, puis ombre des creux
def plis(relief, tissu):
    n = relief * 2 - 1
    gx, gy = n[..., 0] / np.maximum(n[..., 2], 0.2), n[..., 1] / np.maximum(n[..., 2], 0.2)
    fx, fy = np.meshgrid(np.fft.fftfreq(S), np.fft.fftfreq(S))
    dn = fx ** 2 + fy ** 2
    dn[0, 0] = 1
    h = np.real(np.fft.ifft2((-1j * fx * np.fft.fft2(-gx) - 1j * fy * np.fft.fft2(gy)) / (2 * np.pi * dn)))
    c = h - nd.gaussian_filter(h, 26)
    return np.clip(1 + 0.075 * c / (np.std(c[tissu]) + 1e-6), 0.72, 1.12)


def peau_douce(c):
    """Peau des joueuses : un poil est un trait fin et sombre, la couleur est lissée et le détail n'est rendu que là où il éclaire ou aux mains."""
    plein = c.sum(2) > 0.12
    i = nd.distance_transform_edt(~plein, return_distances=False, return_indices=True)
    c = c[i[0], i[1]]
    doux = np.stack([nd.gaussian_filter(nd.median_filter(c[..., k], 15), 7) for k in range(3)], 2)
    h = np.arange(S)[:, None, None] / S
    mains = np.clip((h - 0.83) / 0.05, 0, 1)
    return np.where(h > 0.58, doux + (c - doux) * (0.06 + 0.94 * mains), c)


def tissu(t, femme, peau, relief):
    Z, H = t.Z, t.H
    c = peau_douce(peau) if femme else peau.copy()
    if femme:  # cuisses et bras découverts par la coupe : sans l'ombre peinte des anciens ourlets
        ep, co = np.array([0.188, 1.428]), np.array([0.394, 1.230])
        le_long = (np.dstack([np.abs(t.X), H]) - ep) @ (co - ep) / np.linalg.norm(co - ep)
        for zone, k in ((GENOU, H > 0.535), (BRAS, le_long < 0.262)):
            k &= Z == zone
            i = nd.distance_transform_edt(k | (Z != zone), return_distances=False, return_indices=True)
            plein = c[i[0], i[1]]
            c[k] = np.stack([nd.gaussian_filter(plein[..., j], 9) for j in range(3)], 2)[k]
    k = Z == CHAUSSURE  # tige d'origine éclaircie, semelle gomme
    lum = peau.mean(2)
    c[k] = np.clip(lum[k] * 1.05, 0, 1)[:, None] * (0.35 + 0.65 * np.array([0.93, 0.95, 0.97]))
    sem = k & (H < 0.022)
    c[sem] = np.array([0xb9, 0x8a, 0x55]) / 255 * (0.85 + 0.2 * lum[sem])[:, None]
    etoffe = np.isin(Z, (MAILLOT, MANCHE, RET_MANCHE, SHORT, RET_SHORT, ENVERS)) | (Z == CHAUSSETTE) & (H < HAUT)
    o = plis(relief, Z == MAILLOT)
    col, manche, short = bords(t, femme)
    creux = lambda d, l: 1 - np.exp(-(d / l) ** 2)  # fil d'une couture : un sillon étroit
    for d, l, f in ((np.abs(col - (0.010 if femme else 0.013)), 0.0016, 0.22), (np.abs(manche - (0.020 if femme else 0.014)), 0.0014, 0.16), (np.abs(short - (0.025 if femme else 0.017)), 0.0014, 0.14)):
        o = o * (1 - f * (1 - creux(d, l)))
    if femme:
        r = np.abs(raglan(t))
        o = np.where((Z == MAILLOT) & (H > 1.28), o * (1 - 0.20 * (1 - creux(np.abs(r - 0.0045), 0.0016))), o)
        bas = t.bord(MAILLOT, lambda p: p[:, 1] < 1.05)
        o = o * (1 - 0.15 * (1 - creux(np.abs(bas - 0.016), 0.0014)))
    if femme:  # devant du short sans les plis des joueurs
        b = (Z == SHORT) * plat(t.X, H, t.A)
        o = o * (1 - b) + b
    o = np.where(np.isin(Z, (RET_MANCHE, RET_SHORT, ENVERS)), 0.34, o)
    c[etoffe] = srgb(lin(o) / 1.3)[etoffe][:, None]
    d = Z == DECOLLETE
    if d.any():  # haut de la poitrine : la teinte des bras, et l'ombre du tissu au bord
        b = (Z == BRAS) & (H > 1.1)
        ref = np.median(c[b], 0)
        v = H - (V_BAS + V_PENTE * np.sqrt(t.X ** 2 + 0.006 ** 2) - V_PENTE * 0.006)
        c[d] = (ref * (1 - 0.10 * np.exp(-np.clip(v, 0, 1) / 0.007))[..., None])[d]
    a = champ(etoffe)
    return np.dstack([reduire(c), reduire(a)[..., :1]])


def ecrire(a, nom, **q):
    a = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    if a.shape[2] == 2:
        a = np.dstack([a, np.zeros(a.shape[:2], np.uint8)])
    Image.fromarray(a).save(f'{D}/{nom}.webp', method=6, exact=True, **q)


def source(n):
    return next(f'{T}/{n}.{e}' for e in ('png', 'webp') if os.path.exists(f'{T}/{n}.{e}'))


def peindre(corps):
    m, prefixe = json.load(open(J)), 'f_' if corps == 'corps_f' else ''
    t = Toile(m[corps])
    ecrire(tissu(t, bool(prefixe), lire(source('corps_peau')), lire(source('corps_relief'))), corps + '_tissu', quality=92)
    for nom in ('herons', 'atlas', 'arbitre', 'gardien'):
        if nom == 'gardien':
            if prefixe:
                t = Toile(m['corps_f_gardienne'])
            t.tissu_long = poignet(t)
        ecrire(motif(t, bool(prefixe), nom), f'motif_{prefixe}{nom}', lossless=True)


if __name__ == '__main__':
    with ProcessPoolExecutor(2) as ex:
        list(ex.map(peindre, ('corps', 'corps_f')))
    relief = lire(source('corps_relief'))
    t = Toile(json.load(open(J))['corps'])
    f = nd.gaussian_filter(((t.Z == GENOU) & (t.H > 0.525)).astype(float), 8)[..., None]  # l'ancien ourlet du short, en creux dans la peau
    relief = relief * (1 - f) + np.array([0.5, 0.5, 1.0]) * f
    Image.fromarray((np.clip(reduire(relief), 0, 1) * 255 + 0.5).astype(np.uint8)).save(f'{D}/corps_relief.webp', quality=94, method=6, exact=True)
