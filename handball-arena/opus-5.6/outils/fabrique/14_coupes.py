"""Étape 14 : coupes des tenues. Part des corps des étapes 5 et 11, lus par 14_maillages.gd, et n'en change que le tissu.
Femmes : col en V découpé dans le maillot, manches courtes et ajustées, taille cintrée, short à mi-cuisse. Gardienne : manches longues et pantalon. Hommes : manches un peu plus longues.
La peau que découvrent les ourlets raccourcis prolonge les bras et les cuisses : elle n'existait pas sous le tissu.
Usage : python3 14_coupes.py <corps.json> <coupes.json>"""
import json
import sys

import numpy as np
from scipy.interpolate import LinearNDInterpolator, RBFInterpolator
from scipy.spatial import cKDTree

MAILLOT, MANCHE, RET_MANCHE, SHORT, RET_SHORT, BRAS, GENOU, CHAUSSETTE, CHAUSSURE, DECOLLETE, ENVERS = range(11)
# couleur de chaque sommet : maillot, short, chaussettes, peau possible (la texture dit alors où s'arrête le tissu)
ZONES = {MAILLOT: (1, 0, 0, 0), MANCHE: (1, 0, 0, 0), RET_MANCHE: (1, 0, 0, 0), SHORT: (0, 1, 0, 0), RET_SHORT: (0, 1, 0, 0), BRAS: (1, 0, 0, 1), GENOU: (0, 1, 0, 1), CHAUSSETTE: (0, 0, 1, 1),
         CHAUSSURE: (0, 0, 0, 0), DECOLLETE: (0, 0, 0, 1), ENVERS: (1, 0, 0, 0)}
V_BAS, V_PENTE = 1.432, 1.28       # pointe du V (m) et pente de ses bords
OURLET_F, OURLET_H = 0.116, 0.230  # bout de la manche, depuis l'épaule (le bras mesure 0,286 m)
JAMBE = (0.05, 0.10, 0.17, 0.30, 0.42, 0.50, 0.60, 0.68), (1.0, 0.94, 0.90, 0.88, 0.89, 0.89, 0.89, 0.90)  # part gardée du tour de jambe, par hauteur
BRAS_F = ((0.0, 0.5, 1.0), (0.87, 0.89, 0.94)), ((0.0, 0.5, 0.95), (0.94, 0.95, 1.0))  # et du tour de bras, de l'épaule au coude puis au poignet
BUSTE = 0.018  # volume de plus (m) chez la plus forte ; à reporter dans jeu/vue/buste.gdshaderinc
DELTOIDE = 0.30  # part retirée au-dessus de l'articulation
POITRINE, POITRINE_H = 0.027, 1.272  # avancée (m) et hauteur de la poitrine
VENTRE = (0.70, 0.76, 0.78, 0.80, 0.84, 0.88, 0.92, 0.97), (0.036, 0.048, 0.074, 0.096, 0.117, 0.126, 0.131, 0.134)  # avancée (m) du short au milieu, par hauteur
CUISSE = (0.76, 0.80, 0.84, 0.88, 0.92, 0.97), (0.140, 0.143, 0.140, 0.136, 0.131, 0.126)  # et devant les cuisses
SHORT_F = 0.668                    # bas du short des joueuses ; le genou est à 0,50 m, l'entrejambe à 0,76 m
lis = lambda a, b, x: (lambda k: k * k * (3 - 2 * k))(np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))


class Corps:
    """Maillage dans le repère y en haut, z vers l'avant ; les sommets sont groupés par îlot (zone) et par position (soude)."""

    def __init__(s, m):
        v = np.array(m['v'], float).reshape(-1, 3)
        n = np.array(m['n'], float).reshape(-1, 3)
        t = np.array(m['ta'], float).reshape(-1, 4)
        s.v = np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)
        s.n = np.stack([n[:, 0], n[:, 2], -n[:, 1]], 1)
        s.ta = np.stack([t[:, 0], t[:, 2], -t[:, 1], t[:, 3]], 1)
        s.uv = np.array(m['uv'], float).reshape(-1, 2)
        s.t = np.array(m['i'], int).reshape(-1, 3)
        s.noms, s.poses = m['noms'], m['poses']
        q = len(m['os']) // len(s.v)
        s.w = np.zeros((len(s.v), len(s.noms)))
        np.add.at(s.w, (np.repeat(np.arange(len(s.v)), q), np.array(m['os'], int)), np.array(m['po'], float))
        s.os = {}
        for nom, b in zip(m['noms'], m['poses']):
            b = np.array(b)
            p = -np.linalg.inv(np.stack([b[0:3], b[3:6], b[6:9]], 1)) @ b[9:]
            s.os[nom.replace('Bip01 ', '')] = np.array([p[0], p[2], -p[1]])
        s.z = s._zones()
        s.plat = False
        s.uv2 = None
        s.retirer(np.ones(len(s.t), bool))

    def _zones(s):
        par = list(range(len(s.v)))

        def tr(x):
            while par[x] != x:
                par[x] = par[par[x]]
                x = par[x]
            return x
        cle = {}
        for i in range(len(s.v)):
            par[tr(i)] = tr(cle.setdefault(tuple(np.round(np.r_[s.v[i] * 2000, s.uv[i] * 4096]).astype(int)), i))
        for a in s.t:
            par[tr(a[0])] = tr(a[1])
            par[tr(a[1])] = tr(a[2])
        r = np.array([tr(i) for i in range(len(s.v))])
        z = np.full(len(s.v), CHAUSSURE)
        for i in np.unique(r):
            k = r == i
            a, b, n = s.uv[k].min(0), s.uv[k].max(0), k.sum()
            if n > 500 and a[1] > 0.6: z[k] = BRAS
            elif 0.3 < a[0] < 0.4 and n > 250: z[k] = MAILLOT
            elif n > 400 and a[1] < 0.03: z[k] = SHORT
            elif n > 200 and 0.2 < a[1] < 0.22: z[k] = GENOU
            elif n > 100 and 0.32 < a[1] < 0.34: z[k] = CHAUSSETTE
            elif n > 100 and b[0] - a[0] < 0.02: z[k] = RET_SHORT
            elif 0.29 < a[1] < 0.32: z[k] = MANCHE
            elif n < 40 and 0.07 < a[1] < 0.09: z[k] = RET_MANCHE
        return z

    def retirer(s, garde):
        """Ne garde que ces triangles, puis les sommets qui servent."""
        s.t = s.t[garde]
        u, inv = np.unique(s.t, return_inverse=True)
        s.t = inv.reshape(-1, 3)
        for c in ('v', 'n', 'ta', 'uv', 'w', 'z'):
            setattr(s, c, getattr(s, c)[u])

    def ajouter(s, v, n, ta, uv, w, z):
        i = len(s.v)
        s.v, s.n, s.ta, s.uv, s.w = np.vstack([s.v, v]), np.vstack([s.n, n]), np.vstack([s.ta, ta]), np.vstack([s.uv, uv]), np.vstack([s.w, w])
        s.z = np.r_[s.z, z]
        return np.arange(i, len(s.v))

    def soude(s, v=None):
        return np.unique(np.round((s.v if v is None else v) * 20000).astype(np.int64), axis=0, return_inverse=True)[1].ravel()

    def bord(s, zones, ou):
        """Arêtes libres d'un îlot, dans le sens de leur triangle."""
        g = s.soude()
        k = np.isin(s.z[s.t[:, 0]], zones)
        e = np.vstack([s.t[k][:, [0, 1]], s.t[k][:, [1, 2]], s.t[k][:, [2, 0]]])
        c = np.sort(g[e], 1)
        _, inv, nb = np.unique(c, axis=0, return_inverse=True, return_counts=True)
        e = e[nb[inv.ravel()] == 1]
        return e[ou(s.v[e[:, 0]]) & ou(s.v[e[:, 1]])]

    def geometriques(s, v, g=None):
        g = s.soude() if g is None else g
        f = np.cross(v[s.t[:, 2]] - v[s.t[:, 0]], v[s.t[:, 1]] - v[s.t[:, 0]])
        n = np.zeros((g.max() + 1, 3))
        for k in range(3):
            np.add.at(n, g[s.t[:, k]], f)
        n = n[g]
        return n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-12)

    def adoucir(s, n, tours=2):
        """Normales moyennées avec celles des voisins."""
        g = s.soude()
        e = np.unique(np.sort(g[s.t][:, [[0, 1], [1, 2], [2, 0]]].reshape(-1, 2), 1), axis=0)
        m = np.zeros((g.max() + 1, 3))
        m[g] = n
        for _ in range(tours):
            p = 2 * m
            np.add.at(p, e[:, 0], m[e[:, 1]])
            np.add.at(p, e[:, 1], m[e[:, 0]])
            m = p / (np.linalg.norm(p, axis=1, keepdims=True) + 1e-12)
        return m[g]

    def deplacer(s, v2):
        """Nouvelles places : les sommets soudés le restent, normales et tangentes tournent avec la surface."""
        g = s.soude()
        m = np.zeros((g.max() + 1, 3))
        np.add.at(m, g, v2)
        v2 = (m / np.bincount(g)[:, None])[g]
        a, b = s.geometriques(s.v, g), s.geometriques(v2, g)
        ax = np.cross(a, b)
        c = (a * b).sum(1, keepdims=True)
        tourner = lambda x: x * c + np.cross(ax, x) + ax * (ax * x).sum(1, keepdims=True) / (1 + np.maximum(c, -0.9))
        bouge = np.linalg.norm(v2 - s.v, axis=1) > 1e-6
        for x in np.unique(s.t[bouge[s.t].any(1)]):
            bouge[x] = True
        s.n[bouge] = tourner(s.n)[bouge]
        s.n /= np.linalg.norm(s.n, axis=1, keepdims=True) + 1e-12
        s.ta[bouge, :3] = tourner(s.ta[:, :3])[bouge]
        s.v = v2

    def couper(s, f, k, voisins=False):
        """Partage les triangles de k le long de f = 0 ; renvoie les sommets créés sur la coupe. voisins : les triangles qui touchent une arête coupée suivent, la surface reste fermée."""
        sol, neufs, cree = [], {}, []
        g = s.soude()
        arete = lambda i, j: (min(g[i], g[j]), max(g[i], g[j]))
        vues = {arete(t[a], t[b]) for t in s.t[k] for a, b in ((0, 1), (1, 2), (2, 0)) if (f[t[a]] > 0) != (f[t[b]] > 0)} if voisins else set()

        def point(i, j):
            c = (min(i, j), max(i, j))
            if c not in neufs:
                i, j = c
                x = f[i] / (f[i] - f[j])
                mel = lambda a: (a[i] * (1 - x) + a[j] * x)[None]
                n, ta = mel(s.n), mel(s.ta)
                neufs[c] = s.ajouter(mel(s.v), n / np.linalg.norm(n), np.hstack([ta[:, :3], s.ta[i:i + 1, 3:]]), mel(s.uv), mel(s.w), [s.z[i]])[0]
                cree.append(neufs[c])
            return neufs[c]
        for q, t in enumerate(s.t):
            p = f[t] > 0
            if p.all() or not p.any() or not (k[q] or voisins):
                sol.append(t)
                continue
            if voisins:
                e = [i for i in range(3) if arete(t[i], t[(i + 1) % 3]) in vues]
                if len(e) < 2:
                    if e:
                        a, b, c = t[e[0]], t[(e[0] + 1) % 3], t[(e[0] + 2) % 3]
                        m = point(a, b)
                        sol += [[a, m, c], [m, b, c]]
                    else:
                        sol.append(t)
                    continue
            seul = p if p.sum() == 1 else ~p
            r = int(np.argmax(seul))
            a, b, c = t[r], t[(r + 1) % 3], t[(r + 2) % 3]
            ab, ac = point(a, b), point(a, c)
            sol += [[a, ab, ac], [ab, b, c], [ab, c, ac]]
        s.t = np.array(sol)
        return np.array(cree, int)

    def json(s):
        v, n, t = s.v, s.n, s.ta
        # un point partagé suit les mêmes os des deux côtés d'une couture, sinon elle s'ouvre quand les jambes s'écartent
        g = s.soude()
        w = np.zeros((g.max() + 1, s.w.shape[1]))
        np.add.at(w, g, s.w)
        s.w = (w / np.bincount(g)[:, None])[g]
        q = np.argsort(-s.w, 1)[:, :4]
        po = np.take_along_axis(s.w, q, 1)
        po /= po.sum(1, keepdims=True)
        tour = lambda a: np.stack([a[:, 0], -a[:, 2], a[:, 1]], 1)
        r = lambda a, d: np.round(a, d).ravel().tolist()
        co = np.array([ZONES[z] for z in s.z], float)
        if s.plat:  # transparence jusqu'à un demi : part d'aplat du relief (vue/tenue.gdshaderinc)
            k = s.z == SHORT
            co[k, 3] = 0.5 * plat(v[k, 0], v[k, 1], v[k, 2])
        return dict(v=r(tour(v), 6), n=r(tour(n), 5), ta=r(np.hstack([tour(t[:, :3]), t[:, 3:]]), 5), uv=r(s.uv, 6), i=s.t.ravel().tolist(), os=q.ravel().tolist(), po=r(po, 5), noms=s.noms, poses=s.poses,
                    zone=s.z.tolist(), couleur=r(co, 3), **({} if s.uv2 is None else dict(uv2=s.uv2.ravel().tolist())))


class Membre:
    """Repère d'un membre : s le long de l'axe (m), an l'angle autour (0 vers le haut ou vers l'avant)."""

    def __init__(m, a, b, haut):
        m.a = a
        m.ax = (b - a) / np.linalg.norm(b - a)
        m.e1 = haut - m.ax * (haut @ m.ax)
        m.e1 /= np.linalg.norm(m.e1)
        m.e2 = np.cross(m.ax, m.e1)

    def vers(m, p):
        d = p - m.a
        return d @ m.ax, np.stack([d @ m.e1, d @ m.e2], -1)

    def de(m, s, q):
        return m.a + np.asarray(s)[:, None] * m.ax + q[:, :1] * m.e1 + q[:, 1:] * m.e2


def courbe(an, val, ordre=2):
    """Fonction lisse de l'angle, ajustée sur des points : moyenne et premières harmoniques."""
    base = lambda a: np.stack([np.ones_like(a)] + [f(k * a) for k in range(1, ordre + 1) for f in (np.cos, np.sin)], -1)
    c = np.linalg.lstsq(base(an), val, rcond=None)[0]
    return lambda a: base(np.asarray(a, float)) @ c


def autour(an, val):
    """Fonction de l'angle qui passe par ces points."""
    o = np.argsort(an)
    return lambda a: np.interp(a, an[o], val[o], period=2 * np.pi)


def reprendre_poids(c, ici, m, source, w0):
    """Poids d'un sommet déplacé : ceux qu'avait le tissu à sa nouvelle place, sinon l'épaule tournerait avec la manche."""
    sa, qa = m.vers(source)
    cle = lambda s, q: np.column_stack([s, 0.05 * q / (np.linalg.norm(q, axis=1, keepdims=True) + 1e-9)])
    d, i = cKDTree(cle(sa, qa)).query(cle(*m.vers(c.v[ici])), 4)
    k = 1 / (d + 0.002) ** 2
    c.w[ici] = (w0[i] * k[..., None]).sum(1) / k.sum(1)[:, None]


def dessous(c, m, ici, milieu, jeu):
    """Rayon que la peau ne dépasse pas : celui du tissu, moins un jeu."""
    s, q = m.vers(c.v[ici])
    d = q - milieu(s)
    a, r = np.arctan2(d[:, 1], d[:, 0]), np.linalg.norm(d, axis=1)
    t = np.concatenate([a - 2 * np.pi, a, a + 2 * np.pi])
    f = LinearNDInterpolator(np.column_stack([np.tile(s, 3), t * 0.06]), np.tile(r, 3))
    return lambda s, a: np.nan_to_num(f(np.column_stack([s, a * 0.06])), nan=1.0) - jeu


def prolonger(c, m, zone, cotes, ou, sec, milieu, gonfle, duv_de, source, w0, plafond, retrait):
    """Anneaux de peau ajoutés au bout d'un membre, sous le tissu. La texture y est reprise en miroir. retrait : la peau s'amincit d'autant vers le haut, pour ne pas percer le tissu quand le membre plie."""
    e = c.bord([zone], ou)
    i = np.unique(e)
    # l'ancien bord s'évasait vers le tissu et s'éclairait comme un retour : il reprend le profil et la pente du membre, sinon un pli sombre reste sous l'ourlet
    s, q = m.vers(c.v)
    fin = s[i].max()
    k = (c.z == zone) & (c.v[:, 0] * m.a[0] > 0) & (s < fin + 0.10)
    a, r = np.arctan2(*(q - milieu(s)).T[::-1]), np.linalg.norm(q - milieu(s), axis=1)
    b = lis(fin + 0.10, fin + 0.06, s)
    v2 = c.v.copy()
    v2[k] = m.de(s[k], (milieu(s) + (r * (1 - b) + np.minimum(r, sec(a) * gonfle(s)) * b)[:, None] * np.stack([np.cos(a), np.sin(a)], 1))[k])
    c.deplacer(v2)
    s0, q0 = m.vers(c.v[i])
    an = np.arctan2(*(q0 - milieu(s0)).T[::-1])
    ecart = np.linalg.norm(q0 - milieu(s0), axis=1) - sec(an) * gonfle(s0)
    sz, qz = m.vers(c.v)
    k = (c.z == zone) & (c.v[:, 0] * m.a[0] > 0) & (sz < s0.max() + duv_de) & (sz > s0.min())
    lo = np.column_stack([np.ones(k.sum()), sz[k], np.cos(np.arctan2(qz[k, 1], qz[k, 0])), np.sin(np.arctan2(qz[k, 1], qz[k, 0]))])
    duv = np.linalg.lstsq(lo, c.uv[k], rcond=None)[0][1]
    prec = {a: a for a in i}
    for r, s in enumerate(cotes):
        f = r / (len(cotes) - 1)  # 0 au ras de l'ourlet, 1 tout en haut
        sr = np.minimum(np.full(len(i), s), s0 - 0.004 * (r + 1))
        rr = np.minimum(sec(an) * gonfle(sr) + ecart * np.exp(-(s0 - sr) / 0.015), np.minimum.reduce([plafond(sr + e, an + b) for e in (-0.012 * f, 0, 0.012 * f) for b in (-0.2 * f, 0, 0.2 * f)])) - retrait * f ** 0.7
        p = m.de(sr, milieu(sr) + rr[:, None] * np.stack([np.cos(an), np.sin(an)], 1))
        u = c.uv[i] + duv * (s0 - sr)[:, None]
        nn = p - m.de(sr, milieu(sr))
        j = c.ajouter(p, nn / np.linalg.norm(nn, axis=1, keepdims=True), c.ta[i], u, c.w[i], np.full(len(i), zone))
        reprendre_poids(c, j, m, source, w0)
        suiv = dict(zip(i, j))
        c.t = np.vstack([c.t] + [[[prec[b], prec[a], suiv[a]], [prec[b], suiv[a], suiv[b]]] for a, b in e])
        prec = suiv
    s = m.vers(c.v)[0]
    b = (lis(fin + 0.14, fin + 0.11, s) * ((c.z == zone) & (c.v[:, 0] * m.a[0] > 0)))[:, None]
    c.n = c.n * (1 - b) + c.geometriques(c.v) * b
    c.n /= np.linalg.norm(c.n, axis=1, keepdims=True) + 1e-12


def bras(c, cote):
    return Membre(c.os[cote + ' UpperArm'], c.os[cote + ' Forearm'], np.array([0, 1.0, 0]))


PLAT_X, PLAT_H = (0.115, 0.060), (0.70, 0.735, 0.90, 0.95)


def plat(x, h, avant):
    """Part d'aplat du devant du short des joueuses : ni relief ni plis peints, hérités des joueurs, entre les jambes et au bas du ventre."""
    return lis(*PLAT_X, np.abs(x)) * lis(PLAT_H[0], PLAT_H[1], h) * lis(PLAT_H[3], PLAT_H[2], h) * lis(-0.06, -0.02, avant)


def devant(x, h):
    """Avancée que le devant du short des joueuses ne dépasse pas : le ventre descend droit, puis le milieu rentre entre les cuisses."""
    x = np.abs(x)
    milieu, cuisse = np.interp(h, *VENTRE), np.interp(h, *CUISSE)
    b = lis(0.84, 0.78, h)
    return milieu + (cuisse - milieu) * (lis(0.012, 0.100, x) * (1 - b) + np.clip(x / 0.095, 0, 1) * b) + 0.1 * lis(0.715, 0.685, h)


def aplatir(c):
    """Devant du short, les deux jambes en place : la couture du milieu, partagée, rentre comme le reste ; la lumière y est celle d'une seule surface, presque plane."""
    v2 = c.v.copy()
    k = (c.z == SHORT) & (c.v[:, 2] > 0.02)
    v2[k, 2] = np.minimum(c.v[k, 2], np.maximum(devant(c.v[k, 0], c.v[k, 1]), 0.02))
    c.deplacer(v2)
    b = np.where(c.z == SHORT, plat(c.v[:, 0], c.v[:, 1], c.v[:, 2]), 0)[:, None]
    face = np.column_stack([c.v[:, 0] * 2.2, np.full(len(c.v), -0.06), np.ones(len(c.v))])
    c.n = c.n * (1 - b) + (0.35 * c.geometriques(c.v) + 0.65 * face / np.linalg.norm(face, axis=1, keepdims=True)) * b
    c.n /= np.linalg.norm(c.n, axis=1, keepdims=True) + 1e-12


def galbe(x, h, haut, bas):
    """Forme du volume de la poitrine, d'un seul tenant, de 0 à 1 : plate au milieu, longue vers le haut, plus courte vers le bas."""
    d = h - POITRINE_H
    return np.where(d > 0, np.exp(-(np.abs(d) / haut) ** 2.0), np.exp(-(np.abs(d) / bas) ** 2.2)) * lis(0.150, 0.055, np.abs(x))


def affiner_buste(c):
    """Deux fois plus de points sur le devant du maillot, posés sur une surface lisse : avec ceux d'origine, le profil ferait un angle."""
    devant_ = lambda: (c.z == MAILLOT) & (c.v[:, 2] > 0.03) & (np.abs(c.v[:, 0]) < 0.18) & (c.v[:, 1] > 1.10) & (c.v[:, 1] < 1.43)
    n0, src = len(c.v), np.unique(c.v[devant_()].round(5), axis=0)
    for axe, ou in ((1, (1.165, 1.222, 1.271, 1.316, 1.370)), (0, (-0.091, -0.031, 0.031, 0.091))):
        for a in ou:
            c.couper(c.v[:, axe] - a, devant_()[c.t].all(1), True)
    v2, i = c.v.copy(), np.arange(n0, len(c.v))
    x, h, z = c.v[i].T
    lisse = RBFInterpolator(src[:, :2], src[:, 2], kernel='thin_plate_spline')(c.v[i, :2])
    v2[i, 2] += (lisse - z) * lis(0.145, 0.100, np.abs(x)) * lis(1.42, 1.38, h) * lis(1.12, 1.15, h)
    c.deplacer(v2)


def silhouette(c):
    """Formes des joueuses que l'étape 11 ne donne pas : bras et jambes plus fins, devant du short plat, poitrine d'un seul tenant sous le maillot. Les pieds ne bougent pas."""
    affiner_buste(c)
    v2 = c.v.copy()
    x, h, z = c.v.T
    # jambes : chaque section se resserre autour de son milieu
    for cote in (1, -1):
        k = np.isin(c.z, (GENOU, CHAUSSETTE)) & (x * cote > 0)
        pas = np.arange(0.04, 0.68, 0.02)
        mil = []
        for y in pas:
            q = c.v[k & (np.abs(h - y) < 0.022)][:, [0, 2]]
            mil.append((q.min(0) + q.max(0)) / 2 if len(q) > 5 else mil[-1] if mil else c.v[k][:, [0, 2]].mean(0))
        f = np.interp(h[k], JAMBE[0], JAMBE[1])
        for j, a in ((0, 0), (1, 2)):
            ce = np.interp(h[k], pas, np.array(mil)[:, j])
            v2[k, a] = ce + (c.v[k, a] - ce) * f
    # bras
    for cote, s in (('L', 1), ('R', -1)):
        for deb, bout, (ou, fac) in ((' UpperArm', ' Forearm', BRAS_F[0]), (' Forearm', ' Hand', BRAS_F[1])):
            m = Membre(c.os[cote + deb], c.os[cote + bout], np.array([0, 1.0, 0]))
            long = np.linalg.norm(c.os[cote + bout] - c.os[cote + deb])
            a, q = m.vers(c.v)
            k = (c.z == BRAS) & (x * s > 0) & (a <= long if deb == ' UpperArm' else a > 0) & (a < long * 1.1)
            v2[k] = m.de(a[k], q[k] * np.interp(a[k] / long, ou, fac)[:, None])
    # maillot : haut du buste plus étroit, poitrine
    k = c.z == MAILLOT
    v2[k, 0] *= 1 - 0.035 * lis(1.24, 1.36, h[k])
    v2[k, 2] += POITRINE * galbe(x[k], h[k], 0.090, 0.070) * lis(0.02, 0.06, z[k])
    c.deplacer(v2)
    # épaules : le deltoïde dépasse moins de l'articulation, tissu et peau ensemble
    v2 = c.v.copy()
    for cote, s in (('L', 1), ('R', -1)):
        m = bras(c, cote)
        a, q = m.vers(c.v)
        k = np.isin(c.z, (MAILLOT, MANCHE, RET_MANCHE, BRAS)) & (x * s > 0) & (a < 0.30)
        f = 1 - DELTOIDE * lis(-0.045, 0.030, a) * lis(0.30, 0.20, a)
        q[:, 0] = np.where(q[:, 0] > 0, q[:, 0] * f, q[:, 0])
        v2[k] = m.de(a[k], q[k])
    c.deplacer(v2)
    # lumière du devant du maillot : celle de la surface lissée
    x, h, z = c.v.T
    b = ((c.z == MAILLOT) * lis(0.155, 0.110, np.abs(x)) * lis(1.42, 1.37, h) * lis(1.12, 1.17, h) * lis(0.02, 0.05, z))[:, None]
    c.n = c.n * (1 - b) + c.adoucir(c.geometriques(c.v)) * b
    c.n /= np.linalg.norm(c.n, axis=1, keepdims=True) + 1e-12
    c.plat = True


def buste(c):
    """Volume que le jeu peut ajouter à la poitrine, selon la joueuse (jeu/vue/buste.gdshaderinc). Il pousse droit devant : le numéro et le nom, vus de face, ne bougent pas.
    Deux nombres par sommet, dans le repère de sa surface pour suivre le squelette : direction, puis part du volume et pente ajoutée à la normale."""
    k = c.z == MAILLOT
    x, h, z = c.v.T
    part = np.where(k, galbe(x, h, 0.085, 0.070) * lis(0.02, 0.06, z), 0)
    part[part < 0.004] = 0
    c.ta[k, :3] -= c.n[k] * (c.ta[k, :3] * c.n[k]).sum(1, keepdims=True)
    c.ta[k, :3] /= np.linalg.norm(c.ta[k, :3], axis=1, keepdims=True)
    t, n = c.ta[:, :3], c.n
    bi = np.cross(n, t) * c.ta[:, 3:]
    # normale au plus fort volume, moins celle d'aujourd'hui, telles que les triangles les donnent
    g = c.soude()
    v2 = c.v.copy()
    v2[:, 2] += BUSTE * part
    n0, n1 = c.adoucir(c.geometriques(c.v, g)), c.adoucir(c.geometriques(v2, g))
    m = n + (n1 - n0)
    m /= np.maximum((m * n).sum(1, keepdims=True), 0.2)
    octet = lambda a, e: np.clip(np.round(a / e * 127) + 128, 0, 255)
    nul = part == 0
    dir_ = octet(t[:, 2], 1) + 256 * octet(bi[:, 2], 1)
    plus = np.round(part * 255) + 256 * octet((m * t).sum(1), 0.7) + 65536 * octet((m * bi).sum(1), 0.7)
    c.uv2 = np.column_stack([np.where(nul, 0, dir_), np.where(nul, 0, plus)])


def manches(c, bout, jeu, serre):
    """Glisse l'ourlet le long du bras ; jeu : vide entre la peau et le tissu au bout de la manche ; serre : part de cet ajustement."""
    v0, w0, z0 = c.v.copy(), c.w.copy(), c.z.copy()
    for cote, x in (('L', 1), ('R', -1)):
        m = bras(c, cote)
        ici = np.isin(c.z, (MANCHE, RET_MANCHE)) & (c.v[:, 0] * x > 0)
        s, q = m.vers(c.v)
        peau = (c.z == BRAS) & (c.v[:, 0] * x > 0) & (s < 0.25) & (np.linalg.norm(q, axis=1) < 0.08)
        ce = (q[peau].min(0) + q[peau].max(0)) / 2
        d = q[peau] - ce
        sec = courbe(np.arctan2(d[:, 1], d[:, 0]), np.linalg.norm(d, axis=1))
        milieu = lambda s: np.repeat(ce[None], np.size(s), 0) * np.clip(np.atleast_1d(s) / 0.19, 0.3, 1)[:, None]
        gonfle = lambda s: 1 + 0.06 * (1 - np.clip(np.asarray(s) / 0.19, 0, 1))
        an = np.arctan2(*(q - milieu(s)).T[::-1])
        g = c.soude()
        couture = ici & np.isin(g, g[c.z == MAILLOT])
        fin = c.bord([MANCHE], lambda p: m.vers(p)[0] > 0.17)
        fin = np.unique(fin[c.v[fin[:, 0], 0] * x > 0])
        s_c, s_f = autour(an[couture], s[couture]), autour(an[fin], s[fin])
        t = np.clip((s - s_c(an)) / np.maximum(s_f(an) - s_c(an), 0.02), 0, 1.3)[ici]
        a = an[ici]
        cible = bout + (0.008 * np.cos(a) if serre else 0) # un peu plus longue sur le dessus
        s2 = s_c(a) + np.minimum(t, 1.02) * (cible - s_c(a))
        r1 = np.linalg.norm(q[ici] - milieu(s[ici]), axis=1)
        r2 = sec(a) * gonfle(s2) + jeu
        k = lis(0.05, 0.95, t) * serre
        r3 = r1 * (1 - k) + r2 * k
        r_c = autour(an[couture], np.linalg.norm(q[couture] - milieu(s[couture]), axis=1))(a)
        corde = r_c + (sec(a) * gonfle(cible) + jeu - r_c) * np.clip(t, 0, 1)   # le deltoïde tend la manche
        r3 = np.where(c.z[ici] == MANCHE, r3 + np.maximum(corde - r3, 0) * serre * lis(-0.3, 0.5, np.cos(a)), r3)
        v2 = c.v.copy()
        v2[ici] = m.de(s2, milieu(s2) + r3[:, None] * np.stack([np.cos(a), np.sin(a)], 1))
        v2[couture] = c.v[couture]
        c.deplacer(v2)
        source = np.isin(z0, (MANCHE, BRAS)) & (v0[:, 0] * x > 0) & (m.vers(v0)[0] < 0.27)
        reprendre_poids(c, np.nonzero(ici & ~couture)[0], m, v0[source], w0[source])
        if serre:
            c.t = c.t[~((c.z[c.t[:, 0]] == RET_MANCHE) & (c.v[c.t[:, 0], 0] * x > 0))]  # l'ancien retour rejoignait la peau plus bas : un bord neuf le remplace
            rentrer(c, c.bord([MANCHE], lambda p: (p[:, 0] * x > 0) & (m.vers(p)[0] > 0.085)), lambda p: m.de(m.vers(p)[0][None], milieu(m.vers(p)[0][None]))[0], 0.006)
            prolonger(c, m, BRAS, (0.112, 0.098, 0.082, 0.066), lambda p: (p[:, 0] * x > 0) & (m.vers(p)[0] < 0.25) & (m.vers(p)[0] > 0), sec, milieu, gonfle, 0.05, v0[source], w0[source],
                      dessous(c, m, (c.z == MANCHE) & (c.v[:, 0] * x > 0), milieu, 0.004), 0.004)


def jambes(c, bas):
    """Short raccourci et rapproché de la cuisse, cuisse prolongée dessous."""
    v0, w0, z0 = c.v.copy(), c.w.copy(), c.z.copy()
    for cote, x in (('L', 1), ('R', -1)):
        h0 = 0.86
        m = Membre(c.os[cote + ' Thigh'], c.os[cote + ' Calf'], np.array([0, 0, 1.0]))
        ici = np.isin(c.z, (SHORT, RET_SHORT)) & (np.abs(c.v[:, 0]) < 0.3) & (c.v[:, 0] * x > -1e-4)
        if x < 0:
            ici &= (c.v[:, 0] < -1e-4) | (c.uv[:, 0] < 0.5)
        else:
            ici &= (c.v[:, 0] > 1e-4) | (c.uv[:, 0] > 0.5)
        s, q = m.vers(c.v)
        peau = (c.z == GENOU) & (c.v[:, 0] * x > 0) & (c.v[:, 1] > 0.535) & (c.v[:, 1] < 0.592)
        ce = (q[peau].min(0) + q[peau].max(0)) / 2
        d = q[peau] - ce
        sec = courbe(np.arctan2(d[:, 1], d[:, 0]), np.linalg.norm(d, axis=1))
        s_p = s[peau].mean()
        milieu = lambda s: np.repeat(ce[None], np.size(s), 0) * np.array([1, 1])
        gonfle = lambda s: 1 + 1.35 * np.clip(s_p - np.asarray(s), 0, 0.16)
        an = np.arctan2(*(q - milieu(s)).T[::-1])
        fin = c.bord([SHORT], lambda p: p[:, 1] < 0.66)
        fin = np.unique(fin[c.v[fin[:, 0], 0] * x > 0])
        h_f = autour(an[fin], c.v[fin, 1])
        a, p = an[ici], c.v[ici]
        t = np.clip((h0 - p[:, 1]) / (h0 - h_f(a)), 0, 1.02)
        p2 = p.copy()
        p2[:, 1] = np.where(p[:, 1] < h0, h0 - t * (h0 - bas), p[:, 1])
        # le bassin : un centimètre de moins tout autour, sauf sous le maillot
        k = lis(0.97, 0.90, p[:, 1])
        p2[:, 0] *= 1 - 0.05 * k
        p2[:, 2] = (p2[:, 2] - 0.01) * (1 - 0.05 * k) + 0.01
        s2, q2 = m.vers(p2)
        r1 = np.linalg.norm(q2 - milieu(s2), axis=1)
        r2 = sec(a) * gonfle(s2) + 0.013 + 0.004 * np.cos(a)
        k = lis(0.42, 1.0, t) * 0.92
        r = r1 * (1 - k) + np.minimum(r1, r2) * k
        p3 = m.de(s2, milieu(s2) + r[:, None] * np.stack([np.cos(a), np.sin(a)], 1))
        milieu_x = np.abs(p[:, 0]) < 1e-4  # couture du milieu : elle reste dans le plan de symétrie
        p3[milieu_x] = p2[milieu_x]
        if c.plat:
            p3[:, 2] = np.minimum(p3[:, 2], np.maximum(devant(p3[:, 0], p3[:, 1]), 0.02))
        v2 = c.v.copy()
        v2[ici] = p3
        c.deplacer(v2)
        source = np.isin(z0, (SHORT, GENOU)) & (v0[:, 0] * x > -1e-4)
        bouge = ici & (v0[:len(ici), 1] < h0) if len(ici) == len(v0) else ici & (c.v[:, 1] < h0)
        reprendre_poids(c, np.nonzero(bouge)[0], m, v0[source], w0[source])
        c.t = c.t[~((c.z[c.t[:, 0]] == RET_SHORT) & (c.v[c.t].mean(1)[:, 0] * x > 0))]
        rentrer(c, c.bord([SHORT], lambda p: (p[:, 0] * x > 0) & (p[:, 1] < 0.72)), lambda p: m.de(m.vers(p)[0][None], milieu(m.vers(p)[0][None]))[0], 0.008)
        s_h = lambda h: (m.a[1] - h) / -m.ax[1]
        prolonger(c, m, GENOU, [s_h(h) for h in (0.665, 0.690, 0.715, 0.740)], lambda p: (p[:, 0] * x > 0) & (p[:, 1] > 0.54), sec, milieu, gonfle, 0.06, v0[source], w0[source],
                  dessous(c, m, (c.z == SHORT) & (c.v[:, 0] * x > -1e-4), milieu, 0.0055), 0.018)


def taille(c, creux=0.045):
    """Maillot pris à la taille, bas du maillot net : il ne blouse plus sur le short."""
    k = c.z == MAILLOT
    p = c.v[k]
    h = p[:, 1]
    ce = np.array([0, 0.008])
    f = 1 - creux * np.exp(-((h - 1.115) / 0.062) ** 2) - 0.02 * np.exp(-((h - 1.22) / 0.05) ** 2)
    v2 = c.v.copy()
    v2[k, 0] = ce[0] + (p[:, 0] - ce[0]) * f
    v2[k, 2] = ce[1] + (p[:, 2] - ce[1]) * (1 - (1 - f) * 0.75)
    # bas : rayon égal au tour de hanches du short, plus 6 mm
    an = np.arctan2(p[:, 2] - ce[1], p[:, 0])
    sh = (c.z == SHORT) & (c.v[:, 1] > 0.93) & (c.v[:, 1] < 0.975)
    d = c.v[sh][:, [0, 2]] - ce
    tour = courbe(np.arctan2(d[:, 1], d[:, 0]), np.linalg.norm(d, axis=1), 4)
    r = np.linalg.norm(v2[k][:, [0, 2]] - ce, axis=1)
    b = lis(1.065, 0.99, h)
    dedans = h < 0.0  # le maillot n'a pas de retour : tout son bas suit
    r2 = np.where(dedans, r, r * (1 - b) + (tour(an) + 0.007) * b)
    v2[k, 0], v2[k, 2] = ce[0] + np.cos(an) * r2, ce[1] + np.sin(an) * r2
    c.deplacer(v2)


def decollete(c, rentre):
    """Découpe le V. Le morceau retiré devient la peau, quelques millimètres plus bas ; un bord épais les relie."""
    k = (c.z[c.t[:, 0]] == MAILLOT) & (c.v[c.t].min(1)[:, 2] > 0.0) & (c.v[c.t].max(1)[:, 1] > 1.36)
    f = c.v[:, 1] - (V_BAS + V_PENTE * np.sqrt(c.v[:, 0] ** 2 + 0.006 ** 2) - V_PENTE * 0.006)
    f = np.where(c.v[:, 2] > 0, f, -1.0)
    f = np.where(c.v[:, 2] > 0.004, f, np.minimum(f, -0.005))  # sur la couture d'épaule, le triangle de derrière n'est pas coupé : sans cela, une fente
    cree = c.couper(f, k)
    f = np.r_[f, np.zeros(len(cree))]
    k = (c.z[c.t[:, 0]] == MAILLOT) & (f[c.t].max(1) > 1e-9) & (c.v[c.t].mean(1)[:, 2] > 0.0)
    col = c.bord([MAILLOT], lambda p: p[:, 1] > 1.44)
    col = set(c.soude()[np.unique(col)])
    g = c.soude()
    u = np.unique(c.t[k])
    n = c.geometriques(c.v)
    au_col = np.array([g[i] in col for i in u])
    coupe = np.isin(u, cree)
    prof = np.where(au_col, rentre, 0.0035)
    j = c.ajouter(c.v[u] - n[u] * prof[:, None], c.n[u], c.ta[u], c.uv[u], c.w[u], np.full(len(u), DECOLLETE))
    rang = dict(zip(u, j))
    # bord du tissu : du maillot à la peau
    tri = c.t[k]
    e = np.vstack([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    e = e[np.isin(e, cree).all(1)]
    nb = {}
    for a, b in e:
        nb[(min(a, b), max(a, b))] = nb.get((min(a, b), max(a, b)), 0) + 1
    e = [(a, b) for a, b in e if nb[(min(a, b), max(a, b))] == 1]
    c.t = np.vstack([c.t[~k], np.vectorize(rang.get)(tri)])
    for a, b in e:  # arête du morceau retiré : le tissu voisin est de l'autre côté
        q = np.array([c.v[a], c.v[b], c.v[rang[b]], c.v[rang[a]]])
        no = np.cross(q[3] - q[0], q[1] - q[0])
        no /= np.linalg.norm(no) + 1e-12
        vers = np.array([0, 1.48, 0.06]) - q.mean(0)
        no = no if no @ vers > 0 else -no
        i = c.ajouter(q, np.repeat(no[None], 4, 0), c.ta[[a, b, b, a]], c.uv[[a, b, b, a]], c.w[[a, b, b, a]], np.full(4, MAILLOT))
        for tr in ([i[0], i[1], i[2]], [i[0], i[2], i[3]]):
            fa = np.cross(c.v[tr[2]] - c.v[tr[0]], c.v[tr[1]] - c.v[tr[0]])
            c.t = np.vstack([c.t, [tr if fa @ no > 0 else [tr[0], tr[2], tr[1]]]])
    # la peau a sa place à elle dans la texture, sous le maillot
    d = c.z == DECOLLETE
    c.uv[d] = np.column_stack([0.484 + c.v[d, 0] * 0.5, 0.905 - (c.v[d, 1] - 1.475) * 0.5])
    c.retirer(np.ones(len(c.t), bool))


def envers(c, v):
    """Intérieur de l'encolure : un centimètre de tissu, puis la peau jusque sous le cou. Sans lui, on voit la salle à travers le col dès que la tête penche, au banc surtout. v : vrai si le col est en V."""
    def bande(e, haut, bas, zone, uv, vers):
        """Ruban le long des arêtes e, sommets partagés : l'allègement des bancs perce les morceaux détachés. haut, bas : déplacement des deux bords."""
        g = c.soude()
        u, prem, inv = np.unique(g[e], return_index=True, return_inverse=True)
        o = np.asarray(e).ravel()[prem]
        p = c.v[o]
        h, b = haut(p), bas(haut(p))
        no = vers(p)
        no /= np.linalg.norm(no, axis=1)[:, None]
        i = c.ajouter(np.vstack([h, b]), np.vstack([no, no]), c.ta[np.r_[o, o]], uv(np.vstack([h, b])), c.w[np.r_[o, o]], np.full(2 * len(o), zone))
        for k, l in inv.reshape(-1, 2):
            for tr in ([i[k], i[l], i[l + len(o)]], [i[k], i[l + len(o)], i[k + len(o)]]):
                fa = np.cross(c.v[tr[2]] - c.v[tr[0]], c.v[tr[1]] - c.v[tr[0]])
                c.t = np.vstack([c.t, [tr if fa @ no[k] > 0 else [tr[0], tr[2], tr[1]]]])
    dessus = lambda p: p[:, 1] - (V_BAS + V_PENTE * np.sqrt(p[:, 0] ** 2 + 0.006 ** 2) - V_PENTE * 0.006) > 0.006
    tissu = c.bord([MAILLOT], lambda p: (p[:, 1] > 1.44) & (np.abs(p[:, 0]) < 0.11) & (p[:, 2] < (0.012 if v else 1.0)))
    peau = c.bord([DECOLLETE], dessus) if v else []
    la, ici = lambda p: p, lambda p: p * (0.95, 1, 0.95) - (0, 0.012, 0)
    cou = lambda p: p * (0.2, 1, 0.2) + (0, 0.004, 0)
    ciel = lambda p: np.repeat([[0, 1.0, 0]], len(p), 0)
    place = lambda p: np.column_stack([0.484 + p[:, 0] * 0.5, 0.905 - (np.clip(p[:, 1], 1.44, 1.50) - 1.475) * 0.5])  # celle du décolleté
    libre = lambda p: np.column_stack([0.48 + p[:, 0] * 0.4, 0.055 + np.repeat([-0.03, 0.03], len(p) // 2)])  # un coin vide de la texture
    bande(tissu, la, ici, ENVERS, libre, lambda p: -p * (1, 0, 1))
    bande(tissu, ici, cou, DECOLLETE, place, ciel)
    if len(peau):
        bande(peau, la, cou, DECOLLETE, place, ciel)


def rentrer(c, e, centre, prof):
    """Épaisseur d'un ourlet : bande qui part du bord vers l'axe du membre."""
    for a, b in e:
        q = np.array([c.v[a], c.v[b], c.v[b], c.v[a]])
        q[2] += (centre(q[2]) - q[2]) / np.linalg.norm(centre(q[2]) - q[2]) * prof
        q[3] += (centre(q[3]) - q[3]) / np.linalg.norm(centre(q[3]) - q[3]) * prof
        no = np.cross(q[3] - q[0], q[1] - q[0])
        no /= np.linalg.norm(no) + 1e-12
        i = c.ajouter(q, np.repeat(-no[None], 4, 0), c.ta[[a, b, b, a]], c.uv[[a, b, b, a]], c.w[[a, b, b, a]], c.z[[a, b, b, a]])
        c.t = np.vstack([c.t, [[i[1], i[0], i[3]], [i[1], i[3], i[2]]]])


def gardienne(c):
    """Manches jusqu'au poignet et pantalon droit : la peau des bras et des jambes devient le tissu, décollé du corps."""
    poignets = []
    for cote, x in (('L', 1), ('R', -1)):
        m = Membre(c.os[cote + ' Forearm'], c.os[cote + ' Hand'], np.array([0, 1.0, 0]))
        lon = np.linalg.norm(c.os[cote + ' Hand'] - c.os[cote + ' Forearm'])
        for recul in (0.014, 0.036):
            du = c.z == BRAS
            f = np.where(du & (c.v[:, 0] * x > 0), m.vers(c.v)[0] - lon + recul, -1.0)
            c.couper(f, du[c.t[:, 0]] & (c.v[c.t[:, 0], 0] * x > 0))
        s = m.vers(c.v)[0] - lon
        k = (c.z[c.t[:, 0]] == BRAS) & (c.v[c.t[:, 0], 0] * x > 0)
        mi = s[c.t].mean(1)
        main = c.t[k & (mi > -0.036)]
        u = np.unique(main)
        j = c.ajouter(c.v[u], c.n[u], c.ta[u], c.uv[u], c.w[u], np.full(len(u), BRAS + 100))  # la main garde sa peau, deux centimètres sous la manche
        rang = dict(zip(u, j))
        c.t = np.vstack([c.t[~(k & (mi > -0.014))], np.vectorize(rang.get)(main)])
        poignets.append(m)
    c.t = c.t[~np.isin(c.z[c.t[:, 0]], (RET_MANCHE, RET_SHORT))]
    # jambes : sous le genou, le tissu tombe droit jusqu'à la chaussure
    du = c.z == CHAUSSETTE
    c.couper(np.where(du, 0.098 - c.v[:, 1], -1.0), du[c.t[:, 0]])
    c.t = c.t[~((c.z[c.t[:, 0]] == CHAUSSETTE) & (c.v[c.t].mean(1)[:, 1] < 0.098))]
    n = c.geometriques(c.v)
    v2 = c.v.copy()
    for cote, x in (('L', 1), ('R', -1)):
        m = bras(c, cote)
        k = (c.z == BRAS) & (c.v[:, 0] * x > 0)
        s = m.vers(c.v[k])[0]
        v2[k] += n[k] * (0.0055 * lis(0.122, 0.146, s) + 0.003 * lis(0.16, 0.25, s) - 0.003 * lis(0.146, 0.122, s))[:, None]
        k = np.isin(c.z, (GENOU, CHAUSSETTE)) & (c.v[:, 0] * x > 0)
        p = c.v[k]
        h = p[:, 1]
        pas = np.arange(0.08, 0.76, 0.02)  # milieu et tour moyen de la jambe à chaque hauteur
        mil, ray = [], []
        for y in pas:
            q = p[np.abs(h - y) < 0.022][:, [0, 2]]
            q = q if len(q) > 5 else p[np.argsort(np.abs(h - y))[:12]][:, [0, 2]]
            mil.append((q.min(0) + q.max(0)) / 2)
            ray.append(np.linalg.norm(q - mil[-1], axis=1).mean())
        flou = lambda a: np.convolve(np.pad(a, 3, mode='edge'), np.ones(7) / 7, 'valid')
        mil = np.stack([flou(np.array(mil)[:, i]) for i in (0, 1)], 1)
        ray = flou(np.array(ray))
        ce = np.stack([np.interp(h, pas, mil[:, i]) for i in (0, 1)], 1)
        d = p[:, [0, 2]] - ce
        r = np.linalg.norm(d, axis=1)
        large = np.interp(h, [0.09, 0.20, 0.35, 0.50, 0.60, 0.66], [0.034, 0.028, 0.016, 0.017, 0.015, 0.0145])
        rond = np.interp(h, [0.09, 0.30, 0.50, 0.66], [0.9, 0.6, 0.35, 0.0])
        r2 = r * (1 - rond) + np.interp(h, pas, ray) * rond + np.where(h > 0.682, 0.004, large)
        v2[k, 0], v2[k, 2] = (ce + d / r[:, None] * r2[:, None]).T
    c.deplacer(v2)
    # cuisses : le bas du short rejoint la jambe du pantalon, sans marche ni ombre d'ourlet
    v2, proche, n2 = c.v.copy(), c.n.copy(), c.geometriques(c.v)
    fondu = np.zeros(len(c.v))
    for cote, x in (('L', 1), ('R', -1)):
        m = Membre(c.os[cote + ' Thigh'], c.os[cote + ' Calf'], np.array([0, 0, 1.0]))
        jambe = (c.z == GENOU) & (c.v[:, 0] * x > 0) & (c.v[:, 1] > 0.60) & (c.v[:, 1] < 0.681)
        q = m.vers(c.v[jambe])[1]
        ce = (q.min(0) + q.max(0)) / 2
        milieu = lambda s: np.repeat(ce[None], np.size(s), 0)
        k = (c.z == SHORT) & (c.v[:, 0] * x > 0) & (c.v[:, 1] < 0.705)
        s, q = m.vers(c.v[k])
        d = q - ce
        r, voisin = np.linalg.norm(d, axis=1), cKDTree(c.v[jambe]).query(c.v[k])[1]
        b = lis(0.705, 0.680, c.v[k, 1])
        r2 = np.linalg.norm(m.vers(c.v[jambe][voisin])[1] - ce, axis=1) + 0.0012
        v2[k] = m.de(s, ce + d / r[:, None] * (r * (1 - b) + np.minimum(r, r2) * b)[:, None])
        # normales : celles de la jambe juste plus bas, au même angle, pour les deux tissus
        net = (c.z == GENOU) & (c.v[:, 0] * x > 0) & (c.v[:, 1] > 0.60) & (c.v[:, 1] < 0.652)
        angle = lambda i: (lambda d: d / np.linalg.norm(d, axis=1, keepdims=True))(m.vers(c.v[i])[1] - ce)
        haut = (c.z == GENOU) & (c.v[:, 0] * x > 0) & (c.v[:, 1] >= 0.652)
        for i, b in ((k, b), (haut, 1.0)):
            d2, v3 = cKDTree(angle(net)).query(angle(i), 4)
            p = 1 / (d2 + 0.02)
            proche[i], fondu[i] = (n2[net][v3] * p[..., None]).sum(1) / p.sum(1)[:, None], b
    c.deplacer(v2)
    c.n = c.n * (1 - fondu[:, None]) + proche * fondu[:, None]
    c.n /= np.linalg.norm(c.n, axis=1, keepdims=True) + 1e-12
    for m, x in zip(poignets, (1, -1)):
        e = c.bord([BRAS], lambda p: (p[:, 0] * x > 0) & (m.vers(p)[0] > 0.1))
        rentrer(c, e, lambda p: m.a + m.ax * ((p - m.a) @ m.ax), 0.006)
        bas = c.bord([CHAUSSETTE], lambda p: (p[:, 0] * x > 0) & (p[:, 1] < 0.12))
        ce = c.v[np.unique(bas)].mean(0)
        rentrer(c, bas, lambda p: np.array([ce[0], p[1], ce[2]]), 0.012)
    c.z = np.where(c.z == BRAS + 100, BRAS, c.z)
    c.retirer(np.ones(len(c.t), bool))


if __name__ == '__main__':
    d = json.load(open(sys.argv[1]))
    sortie = {}
    f = Corps(d['corps_f'])
    silhouette(f)
    jambes(f, SHORT_F)
    aplatir(f)
    manches(f, OURLET_F, 0.0045, 1.0)
    taille(f)
    decollete(f, 0.004)
    envers(f, True)
    buste(f)
    sortie['corps_f'] = f.json()
    f.uv2 = None
    gardienne(f)
    buste(f)
    sortie['corps_f_gardienne'] = f.json()
    h = Corps(d['corps'])
    manches(h, OURLET_H, 0.0, 0.0)
    envers(h, False)
    sortie['corps'] = h.json()
    for n, m in sortie.items():
        print(n, len(m['v']) // 3, 'sommets', len(m['i']) // 3, 'triangles')
    json.dump(sortie, open(sys.argv[2], 'w'))
