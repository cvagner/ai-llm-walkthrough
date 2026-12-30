"""Étape 2 : cycles de déplacement normalisés (phase 0 = pose du pied gauche, durée 1), depuis Rocketbox et 100STYLE.
Usage : python3 2_allures.py <dossier atelier> <dossier style100> <allures.json>"""
import sys, os, json, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from scipy.spatial.transform import Rotation as Q
import bvh
A, S, OUT = sys.argv[1:4]
R = json.load(open(A + '/repos.json')); C = json.load(open(A + '/clips.json'))
N = [o['n'] for o in R]; I = {n: i for i, n in enumerate(N)}; PAR = [o['p'] for o in R]
GQ = Q.from_quat([o['gq'] for o in R]); GO = np.array([o['go'] for o in R]); LO = np.array([o['lo'] for o in R]); LQ = Q.from_quat([o['lq'] for o in R])
OS = ['Bip01', 'Bip01 Pelvis', 'Bip01 Spine', 'Bip01 Spine1', 'Bip01 Spine2', 'Bip01 Neck', 'Bip01 Head'] + [f'Bip01 {c} {x}' for c in 'LR' for x in ('Clavicle', 'UpperArm', 'Forearm', 'Hand', 'Thigh', 'Calf', 'Foot', 'Toe0')]
K = 32
def globales(loc, o):
    """loc : (n, os, 4) rotations locales ; o : (n, 3) position de Bip01. Renvoie rotations et positions globales."""
    n = len(loc); g = np.zeros((n, len(N), 3, 3)); p = np.zeros((n, len(N), 3))
    for j in range(len(N)):
        l = Q.from_quat(loc[:, j]).as_matrix()
        if PAR[j] < 0: g[:, j] = l; p[:, j] = o
        else: g[:, j] = g[:, PAR[j]] @ l; p[:, j] = p[:, PAR[j]] + np.einsum('nij,j->ni', g[:, PAR[j]], LO[j])
    return g, p
RM = GQ.as_matrix()
def deltas(g): return g @ RM.transpose(0, 2, 1)
def locales(d):
    """Écarts globaux (n, os, 3, 3) vers rotations locales."""
    g = d @ RM; l = np.zeros((len(d), len(N), 4))
    for j in range(len(N)): l[:, j] = Q.from_matrix(g[:, j] if PAR[j] < 0 else g[:, PAR[j]].transpose(0, 2, 1) @ g[:, j]).as_quat()
    return l
def signe(l):
    for i in range(1, len(l)): l[i][(l[i] * l[i - 1]).sum(1) < 0] *= -1
    return l
def reech(l, o, t):
    """Lecture d'un cycle fermé (dernière image = première) aux instants t dans [0, 1)."""
    n = len(l) - 1; x = (t % 1) * n; i = np.minimum(x.astype(int), n - 1); f = (x - i)
    a = l[i] * (1 - f)[:, None, None] + l[i + 1] * f[:, None, None]; return a / np.linalg.norm(a, axis=2, keepdims=True), o[i] * (1 - f)[:, None] + o[i + 1] * f[:, None]
def fermer(l, o):
    """Répartit l'écart entre la première et la dernière image sur tout le cycle."""
    n = len(l) - 1; l = signe(l.copy()); s = np.linspace(0, 1, n + 1)
    fin = Q.from_quat(l[-1]); e = (fin.inv() * Q.from_quat(l[0])).as_rotvec()
    for i in range(n + 1): l[i] = (Q.from_quat(l[i]) * Q.from_rotvec(e * (s[i] - 0.0 if i else 0.0))).as_quat()
    return signe(l), o + (o[0] - o[-1])[None] * s[:, None]
def pose_gauche(l, o, vit):
    """Phase de la pose du pied gauche : première image où la pointe ou le talon gauche touche le sol."""
    m = 96; t = np.arange(m) / m; a, b = reech(l, o, t); g, p = globales(a, b)
    bas = np.minimum(p[:, I['Bip01 L Toe0'], 1], p[:, I['Bip01 L Foot'], 1] - 0.10); c = bas < bas.min() + 0.025
    deb = [i for i in range(m) if c[i] and not c[i - 1]]
    lon = [next(k for k in range(1, m + 1) if not c[(i + k) % m]) for i in deb]
    return deb[int(np.argmax(lon))] / m
def ranger(nom, l, o, duree, vit, sortie):
    l, o = fermer(l, o); f = pose_gauche(l, o, vit); a, b = reech(l, o, np.arange(K) / K + f); a = signe(a)
    b[:, 0] -= b[:, 0].mean(); b[:, 2] -= b[:, 2].mean()
    g, p = globales(a, b); bas = min(p[:, I['Bip01 L Toe0'], 1].min(), p[:, I['Bip01 R Toe0'], 1].min()); b[:, 1] -= bas - 0.004
    v = float(np.hypot(*vit)); sortie[nom] = dict(duree=duree, avant=round(vit[0], 3), droite=round(vit[1], 3), foulee=round(v * duree, 3), o=b.round(4).tolist(), q=a[:, [I[x] for x in OS]].round(5).tolist())
    print(f"{nom:14s} avant {vit[0]:5.2f} droite {vit[1]:5.2f} m/s, cycle {duree:.2f} s, foulée {v*duree:.2f} m, bassin {b[:,1].min():.2f}-{b[:,1].max():.2f}")
sortie = {}
for nom, clip in (('marche_lente', 'm_walk_slow_01'), ('marche', 'm_walk_neutral'), ('trot', 'm_run_slow_01'), ('course', 'm_run_neutral'), ('sprint', 'm_run_fast_01')):
    c = C['clips'][clip]; l = np.array([i['q'] for i in c['im']]).reshape(-1, len(N), 4); o = np.array([i['o'] for i in c['im']]); d = o[-1] - o[0]; n = len(o) - 1
    o = o - np.linspace(0, 1, n + 1)[:, None] * d * [1, 0, 1]; ranger(nom, l, o, c['L'], (d[2] / c['L'], -d[0] / c['L']), sortie)
# ---------- 100STYLE : même mouvement, autre squelette
MAP = {'Bip01': 'Hips', 'Bip01 Pelvis': 'Hips', 'Bip01 Spine': 'Chest', 'Bip01 Spine1': 'Chest2', 'Bip01 Spine2': 'Chest4', 'Bip01 Neck': 'Neck', 'Bip01 Head': 'Head'}
for c, n in (('L', 'Left'), ('R', 'Right')):
    MAP.update({f'Bip01 {c} Clavicle': n + 'Collar', f'Bip01 {c} UpperArm': n + 'Shoulder', f'Bip01 {c} Forearm': n + 'Elbow', f'Bip01 {c} Hand': n + 'Wrist', f'Bip01 {c} Thigh': n + 'Hip', f'Bip01 {c} Calf': n + 'Knee', f'Bip01 {c} Foot': n + 'Ankle', f'Bip01 {c} Toe0': n + 'Toe'})
SUIV = {'Clavicle': 'UpperArm', 'UpperArm': 'Forearm', 'Forearm': 'Hand', 'Thigh': 'Calf', 'Calf': 'Foot', 'Foot': 'Toe0'}
def aligne(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); v = np.cross(a, b); s = np.linalg.norm(v)
    return np.eye(3) if s < 1e-6 else Q.from_rotvec(v / s * np.arctan2(s, a @ b)).as_matrix()
def style(fic, a, b):
    noms, par, off, G, P = bvh.poses(f'{S}/{fic}.bvh'); J = {n: i for i, n in enumerate(noms)}; G = G[a:b + 1]; P = P[a:b + 1]
    ex = (P[:, J['LeftHip']] - P[:, J['RightHip']]) + (P[:, J['LeftShoulder']] - P[:, J['RightShoulder']]); ex[:, 1] = 0
    ang = np.arctan2(-ex[:, 2].mean(), ex[:, 0].mean()); Y = Q.from_rotvec([0, -ang, 0]).as_matrix(); G = Y @ G; P = P @ Y.T  # face vers +z
    d = np.broadcast_to(np.eye(3), (len(G), len(N), 3, 3)).copy()
    for j, n in enumerate(N):
        if n in MAP:
            s = J[MAP[n]]; m = np.eye(3); x = n.split()[-1]
            if x in SUIV:
                k = I[n.replace(x, SUIV[x])]; t = next(i for i in range(len(noms)) if par[i] == s); m = aligne(GO[k] - GO[j], off[t])
            elif x == 'Hand': m = aligne(GO[j] - GO[I[n.replace('Hand', 'Forearm')]], off[s])
            d[:, j] = G[:, s] @ m
        elif PAR[j] >= 0: d[:, j] = d[:, PAR[j]]
    h = P[:, J['Hips']]; T = (b - a) / 60.0; v = (h[-1] - h[0]) / T; n = len(h) - 1
    o = (h - np.linspace(0, 1, n + 1)[:, None] * (h[-1] - h[0]) * [1, 0, 1]); o = o * (GO[0][1] / 0.98); return d, o, T, (v[2], -v[0])
def miroir(d, o):
    M = np.diag([-1.0, 1, 1]); e = d.copy()
    for j, n in enumerate(N):
        k = I.get(n.replace(' L ', ' R ') if ' L ' in n else n.replace(' R ', ' L '), j); e[:, j] = M @ d[:, k] @ M
    return e, o * [-1, 1, 1]
def ampli(d, k, os):
    e = d.copy()
    for n in os:
        j = I[n]; m = Q.from_matrix(d[:, j]).mean(); e[:, j] = (m * Q.from_rotvec((m.inv() * Q.from_matrix(d[:, j])).as_rotvec() * k)).as_matrix()
    return e
JAMBES = [f'Bip01 {c} {x}' for c in 'LR' for x in ('Thigh', 'Calf')]
d, o, T, v = style('BentKnees_BR', 579, 630); ranger('arriere', locales(d), o, T, v, sortie)
ranger('arriere_vite', locales(ampli(d, 1.75, JAMBES)), o, T * 0.72, (v[0] * 1.75 / 0.72, v[1]), sortie)
d, o, T, v = style('BentKnees_SR', 2358, 2391); v = (0.0, v[1])
ranger('droite', locales(d), o, T, v, sortie); e, oe = miroir(d, o); ranger('gauche', locales(e), oe, T, (0.0, -v[1]), sortie)
d2 = ampli(d, 1.7, JAMBES); ranger('droite_vite', locales(d2), o, T * 0.8, (0.0, v[1] * 1.7 / 0.8), sortie); e, oe = miroir(d2, o); ranger('gauche_vite', locales(e), oe, T * 0.8, (0.0, -v[1] * 1.7 / 0.8), sortie)
# ---------- sur place : boucles longues à 15 images par seconde
for nom, clip, a, b in (('attente', 'm_idle_breathe_01', 0, 2.73), ('attente2', 'm_idle_neutral_01', 0, 10), ('joie', 'm_cheer_01', 0, 6), ('joie2', 'm_cheer_03', 0, 4.2), ('bravo', 'm_claphands_01', 0, 5), ('assis', 'm_sit_chair_idle_neutral_01', 0, 10)):
    c = C['clips'][clip]; l = np.array([i['q'] for i in c['im']]).reshape(-1, len(N), 4); o = np.array([i['o'] for i in c['im']]); fps = (len(l) - 1) / c['L']; i0 = int(a * fps); i1 = min(len(l) - 1, int(b * fps))
    l, o = fermer(l[i0:i1 + 1], o[i0:i1 + 1]); D = (i1 - i0) / fps; k = int(D * 15); a2, b2 = reech(l, o, np.arange(k) / k); b2[:, 0] -= b2[0, 0]; b2[:, 2] -= b2[0, 2]
    sortie[nom] = dict(duree=D, o=b2.round(4).tolist(), q=signe(a2)[:, [I[x] for x in OS]].round(5).tolist()); print(f"{nom:14s} {D:.2f} s, {k} images")
json.dump(dict(os=OS, clips=sortie), open(OUT, 'w'))
