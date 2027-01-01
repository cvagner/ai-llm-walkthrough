"""Mèches de cheveux : préparation commune aux étapes 4 (joueurs) et 12 (joueuses)."""
import numpy as np
from PIL import Image
from scipy import ndimage as nd


def meches(im):
    """éclaircit les pans presque noirs des mèches, qui dessinaient des fentes, et prolonge leur couleur dans les zones transparentes"""
    a = np.asarray(im).astype(float) / 255; o = a[..., 3] > 0.5; l = a[..., :3] @ [0.3, 0.59, 0.11]; med = np.median(l[o]); teinte = np.median(a[o][:, :3], 0)
    bas = nd.gaussian_filter(l * o, 9) / np.maximum(nd.gaussian_filter(o.astype(float), 9), 1e-3); a[..., :3] *= np.clip(0.92 * med / np.maximum(bas, 1e-3), 1, 3.5)[..., None]
    l = a[..., :3] @ [0.3, 0.59, 0.11]; k = np.clip((0.62 * med - l) / (0.45 * med), 0, 1)[..., None] * 0.85; grain = 0.75 + 0.5 * nd.gaussian_filter(np.random.default_rng(3).random(l.shape), (5, 0.7)) ; a[..., :3] = a[..., :3] * (1 - k) + teinte * grain[..., None] * k
    i = nd.distance_transform_edt(~o, return_distances=False, return_indices=True); a[..., :3] = np.where(o[..., None], a[..., :3], a[..., :3][i[0], i[1]]); return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), 'RGBA')
