"""Étape 9 : sons du jeu, en Ogg Vorbis. Le public et le sifflet viennent d'enregistrements libres (voir assets/sons/LICENCES.md) ; ballon, poteau, filet, crissements, corne et tambours sont calculés ici.
Usage : python3 9_sons.py <dossier des enregistrements> <assets/sons> [poteau : seulement ce son]      (ffmpeg requis)"""
import subprocess, sys
import numpy as np
from scipy import signal
E, S = sys.argv[1:3]; SR = 44100; rng = np.random.default_rng(7)

def lire(f, a=0.0, d=None):
    c = ['ffmpeg', '-v', 'error', '-ss', str(a)] + (['-t', str(d)] if d else []) + ['-i', f'{E}/{f}', '-ac', '2', '-ar', str(SR), '-f', 'f32le', '-']
    return np.frombuffer(subprocess.run(c, capture_output=True, check=True).stdout, np.float32).reshape(-1, 2).astype(float)
def ecrire(nom, x, crete=0.89, q=5):
    x = np.asarray(x, float); x = x / max(np.abs(x).max(), 1e-9) * crete; m = x.ndim == 1
    c = ['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1' if m else '2', '-i', '-', '-c:a', 'libvorbis', '-q:a', str(q), f'{S}/{nom}.ogg']
    subprocess.run(c, input=x.astype(np.float32).tobytes(), check=True); r = np.sqrt((x ** 2).mean()); print('%-18s %5.2f s  crête %.2f  moyenne %5.1f dB' % (nom, len(x) / SR, np.abs(x).max(), 20 * np.log10(r + 1e-9)))
def filtre(x, bas=None, haut=None, o=2):
    if bas: x = signal.sosfilt(signal.butter(o, bas, 'high', fs=SR, output='sos'), x, axis=0)
    if haut: x = signal.sosfilt(signal.butter(o, haut, 'low', fs=SR, output='sos'), x, axis=0)
    return x
def fondu(x, a, b):
    n, m = int(a * SR), int(b * SR); e = np.ones(len(x)); e[:n] = np.sin(np.linspace(0, np.pi / 2, n)) ** 2 if n else 1; 
    if m: e[-m:] = np.cos(np.linspace(0, np.pi / 2, m)) ** 2
    return x * (e[:, None] if x.ndim == 2 else e)
def boucle(x, f=1.5):
    """raccorde la fin sur le début, à puissance constante"""
    n = int(f * SR); t = np.linspace(0, np.pi / 2, n)[:, None]; r = x[:-n].copy(); r[:n] = x[:n] * np.sin(t) + x[-n:] * np.cos(t); return r
def egaliser(x, force=0.8, pas=0.5):
    """ramène les variations lentes de niveau, pour une boucle régulière"""
    n = int(pas * SR); e = np.sqrt(signal.fftconvolve((x ** 2).mean(1), np.hanning(2 * n) / n, 'same').clip(1e-9)); return x * ((np.median(e) / e) ** force)[:, None]
# ---------- la salle : réponse d'un grand gymnase plein (1,5 s), ajoutée aux sons secs
n = int(1.6 * SR); t = np.arange(n) / SR; SALLE = np.stack([filtre(rng.normal(size=n), 150, 5200, 1) * np.exp(-t * 4.6) for _ in (0, 1)], 1); SALLE[:int(0.018 * SR)] = 0; SALLE /= np.sqrt((SALLE ** 2).sum(0))
def salle(x, part=0.35, queue=1.0):
    y = np.r_[x, np.zeros(int(queue * SR))]; w = signal.fftconvolve(y, SALLE.mean(1))[:len(y)]; return fondu(y + part * w * np.sqrt((x ** 2).sum()) / max(np.sqrt((w ** 2).sum()), 1e-9), 0, 0.25)
def bruit(d): return rng.normal(size=int(d * SR))
def env(d, tau, a=0.001): t = np.arange(int(d * SR)) / SR; return np.minimum(t / a, 1) * np.exp(-t / tau)
def modes(d, l): t = np.arange(int(d * SR)) / SR; return sum(g * np.sin(2 * np.pi * f * t + p) * np.exp(-t / tau) for f, g, tau, p in l)
# ---------- ballon : peau souple, cavité d'air, sol souple
def rebond(k):
    f = 1 + 0.05 * k; d = 0.22; t = np.arange(int(d * SR)) / SR; g = np.sin(2 * np.pi * np.cumsum(62 + 85 * f * np.exp(-t / 0.018)) / SR) * np.exp(-t / 0.045)
    return salle(g + 0.35 * modes(d, [(318 * f, 1, 0.020, 0), (547 * f, 0.6, 0.013, 1), (910 * f, 0.35, 0.008, 2)]) + 0.30 * filtre(bruit(d), 500, 3800) * env(d, 0.006), 0.30)
def main(k): d = 0.12; return salle(0.9 * filtre(bruit(d), 350 + 60 * k, 2600) * env(d, 0.012, 0.0008) + 0.5 * modes(d, [(170 + 14 * k, 1, 0.022, 0), (420, 0.4, 0.012, 1)]), 0.22, 0.7)
def tir(k): d = 0.26; v = filtre(bruit(d), 500, 2600 + 300 * k) * np.sin(np.pi * np.linspace(0, 1, int(d * SR)) ** 0.55) ** 3; m = np.zeros(int(d * SR)); c = main(k)[:int(0.12 * SR)]; i = int(0.10 * SR); m[i:i + len(c)] = c; return salle(0.55 * v / np.abs(v).max() + m, 0.25, 0.7)
def parade(k): d = 0.2; return salle(filtre(bruit(d), 180, 1700 + 200 * k) * env(d, 0.020) + 0.9 * modes(d, [(118 + 9 * k, 1, 0.035, 0), (240, 0.5, 0.02, 1)]), 0.35)
def poteau(k):
    # claquement sec : le ballon s'écrase sur un tube d'acier de 8 cm. Attaque large bande de quelques millisecondes, claque de la peau du ballon,
    # puis des modes de tube nombreux, inharmoniques et très amortis (10 à 30 ms) : aucune note tenue, donc pas de cloche.
    d = 0.24; r = np.random.default_rng(100 + k); n = int(d * SR); t = np.arange(n) / SR
    clic = filtre(r.normal(size=n), 1400, 11000) * np.exp(-t / 0.0016)
    claque = filtre(r.normal(size=n), 420, 3600) * np.minimum(t / 0.0006, 1) * np.exp(-t / 0.0075)
    corps_ = np.sin(2 * np.pi * np.cumsum(150 + 170 * np.exp(-t / 0.006)) / SR) * np.exp(-t / 0.016)
    f = np.sort(np.exp(r.uniform(np.log(520), np.log(5200), 34))); tube = sum(r.uniform(.4, 1) * (900 / x) ** 0.35 * np.sin(2 * np.pi * x * t + r.uniform(0, 6.3)) * np.exp(-t / (0.026 * (700 / x) ** 0.45)) for x in f)
    cadre = sum(np.sin(2 * np.pi * x * t + p) * np.exp(-t / 0.045) for x, p in ((233 + 7 * k, 0), (371 + 11 * k, 1), (588 - 9 * k, 2)))   # le but entier vibre à peine
    u = lambda x: x / np.abs(x).max()
    x = u(1.0 * u(clic) + 0.95 * u(claque) + 0.60 * u(corps_) + 0.42 * u(tube) + 0.07 * u(cadre))
    return salle(np.tanh(3.2 * x), 0.17, 0.6)   # saturé : sec et fort à la fois
def filet(k):
    d = 0.55; x = filtre(bruit(d), 1800, 9000) * np.minimum(np.arange(int(d * SR)) / (0.03 * SR), 1) * np.exp(-np.arange(int(d * SR)) / SR / 0.13); g = np.zeros(int(d * SR)); i = (rng.random(70) ** 1.7 * d * 0.9 * SR).astype(int); g[i] = rng.normal(size=70); return salle(0.5 * x + 1.2 * signal.fftconvolve(g, env(0.01, 0.0016) * bruit(0.01))[:len(x)], 0.25, 0.6)
def crissement(k):
    # semelle de gomme : adhérence et glissement, note qui monte puis casse
    d = 0.07 + 0.035 * k; t = np.arange(int(d * SR)) / SR; q = t / d; f0 = 1250 + 230 * k; f = f0 * (0.86 + 0.32 * q ** 0.7 + 0.05 * np.sin(2 * np.pi * 34 * t)) * (1 + 0.012 * filtre(bruit(d), None, 300)); p = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(p) + 0.45 * np.sin(2 * p + .4) + 0.28 * np.sin(3 * p + 1) + 0.10 * np.sin(5 * p); return salle(x * np.sin(np.pi * q ** 0.6) ** 0.8 + 0.12 * filtre(bruit(d), 1500, 7000) * np.sin(np.pi * q), 0.5)
def corne():
    d = 1.5; t = np.arange(int(d * SR)) / SR; x = sum(signal.sawtooth(2 * np.pi * f * t * (1 + 0.002 * np.sin(2 * np.pi * 5 * t))) for f in (277, 349, 415)); return salle(filtre(x, 180, 2600) * np.minimum(t / 0.03, 1) * np.minimum((d - t) / 0.12, 1), 0.5, 1.4)
def grosse_caisse(g=1.0): d = 0.7; t = np.arange(int(d * SR)) / SR; return g * (np.sin(2 * np.pi * np.cumsum(56 + 60 * np.exp(-t / 0.025)) / SR) * np.exp(-t / 0.17) + 0.22 * filtre(bruit(d), 200, 1500) * env(d, 0.014))
def tambours():
    # deux mesures de quatre temps à 120, répétées trois fois : boum, boum, boum-boum-boum, et la foule tape sur chaque temps
    T = 0.5; L = int(12 * SR); x = np.zeros((L + SR * 2, 2))
    def poser(s, t, g, pan): i = int(t * SR); x[i:i + len(s), 0] += s * g * (1 - pan); x[i:i + len(s), 1] += s * g * (1 + pan)
    for r in range(3):
        for b, g in ((0, 1), (1, .8), (2, 1), (2.5, .7), (3, .95), (4, 1), (5, .8), (6, 1), (6.5, .7), (7, .95), (7.5, .5)):
            for i in range(3): poser(grosse_caisse(), (r * 8 + b) * T + abs(rng.normal(0, 0.006)), g * 0.9, rng.uniform(-.5, .5))
        for b in range(8):
            for i in range(170): d = 0.035; poser(filtre(bruit(d), rng.uniform(700, 1100), rng.uniform(2200, 4200)) * env(d, rng.uniform(.004, .009)), max(0, (r * 8 + b) * T + rng.normal(0.012, 0.022)), rng.uniform(.03, .13), rng.uniform(-.9, .9))
    y = np.stack([signal.fftconvolve(x[:, c], SALLE[:, c])[:len(x)] for c in (0, 1)], 1); y = x + 0.5 * y * np.sqrt((x ** 2).sum() / (y ** 2).sum()); y[:len(x) - L] += y[L:]; return y[:L]
# ---------- public
V1 = 'Wielerstadion_Amsterdam_algemene_sfeer_van_een_wielerwedstrijd_SoundCloud_Beeld_en_Geluid.ogg'; V2 = 'Wielerstadion_Amsterdam_afkeurende_reacties_bij_een_wielerwedstrijd_SoundCloud_Beeld_en_Geluid.ogg'
Z = 'Circuit_Zandvoort_algemene_sfeer_van_een_wielerwedstrijd_SoundCloud_Beeld_en_Geluid.ogg'; C = 'Concertgebouw_Amsterdam_applaus_en_geroezemoes_SoundCloud_Beeld_en_Geluid.ogg'; A = 'Sound_Effects_Applause_after_a_concert.ogg'; D = 'Applaus_en_juichen_in_de_Kleine_Doelenzaal_SoundCloud_Beeld_en_Geluid.ogg'
def murmure(d=32):
    """conversations de la salle : dix couches du même brouhaha, décalées et de hauteurs voisines, donc plus aucune voix reconnaissable"""
    s = egaliser(filtre(lire(C, 121.5, 8.5), 90), 0.9); L = int((d + 1.5) * SR); x = np.zeros((L, 2))
    for k in range(10):
        v = signal.resample(s, int(len(s) / rng.uniform(0.88, 1.12)))[:, ::rng.choice((1, -1))]; i = -rng.integers(0, len(v)); 
        while i < L:
            w = fondu(v, 1.2, 1.2); a, b = max(i, 0), min(i + len(w), L); x[a:b] += w[a - i:b - i]; i += len(w) - int(1.2 * SR)
    return boucle(x)
def poteaux():
    for k in range(4): ecrire(f'poteau_{k}', poteau(k), q=7)
def main_():
    poteaux()
    for k in range(4): ecrire(f'rebond_{k}', rebond(k - 1.5))
    for k in range(3): ecrire(f'main_{k}', main(k)); ecrire(f'tir_{k}', tir(k)); ecrire(f'parade_{k}', parade(k))
    for k in range(2): ecrire(f'filet_{k}', filet(k))
    for k in range(5): ecrire(f'crissement_{k}', crissement(k))
    ecrire('corne', corne()); ecrire('tambours', tambours(), q=4)
    s = lire('218318_splicesound_referee_whistle_blow_gymnasium.wav').mean(1); i = np.argmax(np.abs(s) > 0.05); s = s[max(0, i - 200):]; ecrire('sifflet_long', fondu(s[:int(1.15 * SR)], 0, 0.3))
    c = s[:int(0.30 * SR)].copy(); c = fondu(c, 0, 0.03); ecrire('sifflet_court', salle(c, 0.25, 0.7))
    ecrire('murmure', murmure(), q=4); ecrire('applaudissements', boucle(egaliser(lire(A, 3, 24))), q=4)
    ecrire('pression', boucle(egaliser(filtre(lire(V2, 52, 17.5), 120, 1900, 3), 0.7), 2.0), q=4)   # foule qui gronde et encourage : monte avec l'action
    ecrire('but_0', fondu(lire(V1, 6.0, 13), 0.05, 5), q=5); ecrire('but_1', fondu(lire(Z, 25.2, 8.4), 0.04, 3.5), q=5)
    for k, (a, d) in enumerate(((14.0, 3.6), (34.2, 4.0), (82.5, 3.8))): ecrire(f'oh_{k}', fondu(filtre(lire(V2, a, d), 120, 1500, 4), 0.09, 2.6), q=5)   # sans les sifflets du public : il reste la voix de la foule
    ecrire('gronde', boucle(egaliser(filtre(lire(V2, 33, 14.5), 150), 0.6), 2.0), q=4)   # réprobation, sifflets compris
    ecrire('bravo', fondu(lire(D, 1.4, 7), 0.3, 3), q=4)
poteaux() if 'poteau' in sys.argv[3:] else main_()
