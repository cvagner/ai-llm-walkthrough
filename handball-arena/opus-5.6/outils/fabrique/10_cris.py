"""Étape 10 : annonces criées des enclenchements, en Ogg Vorbis. Voix de synthèse Piper « fr_FR-upmc-medium » : Pierre pour
les hommes, Jessica pour les femmes (licence CC BY-SA 4.0, voir assets/sons/LICENCES.md), changée en appel lancé à travers une salle : voix poussée, serrée, un peu d'écho.
Usage : python3 10_cris.py <fr_FR-upmc-medium.onnx> <dossier de sortie>      (paquets piper-tts, numpy, scipy ; ffmpeg requis)
Une voix par équipe : cri_<enclenchement>_0 (plus grave) et cri_<enclenchement>_1 (plus claire) ; cri_f_… pour les femmes."""
import subprocess, sys
import numpy as np
from piper import PiperVoice, SynthesisConfig
from scipy import signal

MODELE, S = sys.argv[1:3]
SR = 44100
# enclenchement : texte dit ; les appels très courts sont répétés, sinon on ne les comprend pas
CRIS = {'espagnole': 'Espagnole !', 'yago': 'Yago, yago !', 'croise-ar-al': 'Croisé, ailier !', 'croise-simple': 'Croisé, croisé !', 'double-croise': 'Double croisé !',
        'rentree-ailier': 'Ailier, rentre !', 'rentree-arriere': 'Arrière, rentre !'}
# accordés ; « yagau » et « l'arrière » : Jessica avalait le reste
AU_FEMININ = {'croise-ar-al': 'Croisé, ailière !', 'rentree-ailier': 'Ailière, rentre !', 'rentree-arriere': "L'arrière, rentre !", 'yago': 'Yagau, yagau !'}
# début du nom, locuteur, hauteur de chaque équipe, textes : une voix qui crie monte ; l'écart distingue les deux équipes
VOIX = [('', 1, (1.14, 1.32), CRIS), ('f_', 0, (1.04, 1.15), CRIS | AU_FEMININ)]
rng = np.random.default_rng(7)
voix = PiperVoice.load(MODELE)


def dire(texte, lenteur, qui):
    x = np.concatenate([m.audio_float_array for m in voix.synthesize(texte, SynthesisConfig(speaker_id=qui, length_scale=lenteur, noise_scale=0.3, noise_w_scale=0.3))])
    i = np.flatnonzero(np.abs(x) > 0.02)
    return x[max(0, i[0] - 300):i[-1] + 1200].astype(float)


def filtre(x, f, sorte, o=2):
    return signal.sosfilt(signal.butter(o, f, sorte, fs=SR, output='sos'), x)


def crier(texte, h, qui):
    x = dire(texte, h * 1.12, qui)  # dit plus lentement, puis relu plus vite : la voix monte sans se presser
    x = signal.resample_poly(x, SR, int(voix.config.sample_rate * h))
    e = np.sqrt(signal.fftconvolve(x ** 2, np.hanning(1764) / 882, 'same').clip(1e-7))
    x = x * (np.median(e[e > 0.02]) / np.maximum(e, 0.02)) ** 0.55  # un cri est fort du début à la fin
    x = filtre(x, 260, 'high')
    x = x + 0.9 * filtre(x, [1700, 4200], 'band')  # la voix poussée gagne des aigus
    x = np.tanh(2.2 * x / np.abs(x).max())
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    echo = filtre(filtre(rng.normal(size=n), 300, 'high', 1), 4200, 'low', 1) * np.exp(-t * 7.5)
    echo[:int(0.016 * SR)] = 0
    y = np.r_[x, np.zeros(int(0.45 * SR))]
    w = signal.fftconvolve(y, echo)[:len(y)]
    y += 0.24 * w * np.sqrt((x ** 2).sum() / (w ** 2).sum())
    y[-int(0.25 * SR):] *= np.cos(np.linspace(0, np.pi / 2, int(0.25 * SR))) ** 2
    return y / np.abs(y).max() * 0.89


for debut, qui, hauteurs, textes in VOIX:
    for k, texte in textes.items():
        for v, h in enumerate(hauteurs):
            y = crier(texte, h, qui)
            subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', 'pipe:0', '-c:a', 'libvorbis', '-q:a', '4', f'{S}/cri_{debut}{k}_{v}.ogg'],
                           input=y.astype(np.float32).tobytes(), check=True)
            print('cri_%-20s %.2f s  moyenne %.1f dB' % (f'{debut}{k}_{v}', len(y) / SR, 20 * np.log10(np.sqrt((y ** 2).mean()))))
