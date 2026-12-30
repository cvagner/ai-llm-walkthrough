"""Inscriptions au sol et bandeau lumineux. Usage : python3 3b_salle.py <police.ttf> <dossier assets/salle>"""
import sys
from PIL import Image, ImageDraw, ImageFont
P, O = sys.argv[1:3]; F = lambda n: ImageFont.truetype(P, n)
# planche 2048 x 1024 : rond central à gauche, deux inscriptions à droite ; le placement est fait par sol.gdshader
im = Image.new('RGBA', (2048, 1024), (255, 255, 255, 0)); d = ImageDraw.Draw(im); m = 1024 / 4.2
r = 2.0 * m; d.ellipse((512 - r, 512 - r, 512 + r, 512 + r), fill=(8, 34, 92, 235)); r = 1.9 * m; d.ellipse((512 - r, 512 - r, 512 + r, 512 + r), outline=(0, 178, 169, 255), width=18)
for t, y, c in (('HANDBALL', 512 - 0.40 * m, (255, 255, 255, 255)), ('ARENA', 512 + 0.44 * m, (0, 200, 190, 255))): d.text((512, y), t, font=F(210), fill=c, anchor='mm')
for i, t in enumerate(('NORDIALE', 'KORVA')): d.text((1536, 256 + 512 * i), t, font=F(min(300, int(300 * 860 / d.textlength(t, font=F(300))))), fill=(255, 255, 255, 205), anchor='mm')
im.save(O + '/marques.webp', quality=94, exact=True)
W, H = 4096, 256; im = Image.new('RGB', (W, H), (6, 20, 60)); d = ImageDraw.Draw(im); x = 0
for t, f, c in (('NORDIALE', (0, 150, 144), (255, 255, 255)), ('HANDBALL ARENA', (8, 30, 90), (128, 216, 212)), ('KORVA', (176, 24, 38), (255, 235, 190)), ('HÉRONS – ATLAS', (8, 30, 90), (255, 255, 255))):
    d.rectangle((x, 0, x + 1024, H), fill=f); d.text((x + 512, H / 2 + 4), t, font=F(150), fill=c, anchor='mm'); x += 1024
im.save(O + '/bandeau.webp', quality=92)
# banderoles des supporters : huit toiles de 1024 x 192, l'une sous l'autre
B = [('ALLEZ LES HÉRONS', (0, 150, 144), (255, 255, 255)), ('KOP TURQUOISE', (243, 246, 248), (0, 130, 125)), ('LE 8e JOUEUR, C\'EST NOUS', (10, 42, 110), (128, 216, 212)), ('ICI, ON JOUE À SEPT', (243, 246, 248), (10, 42, 110)),
     ('ALLEZ ATLAS', (190, 28, 42), (244, 197, 66)), ('TRIBU ROUGE', (26, 26, 32), (244, 197, 66)), ('PLUS VITE, PLUS HAUT, ATLAS', (244, 197, 66), (122, 15, 28)), ('TOUS EN DÉFENSE', (0, 150, 144), (10, 42, 110))]
im = Image.new('RGB', (1024, 192 * 8)); d = ImageDraw.Draw(im)
for i, (t, f, c) in enumerate(B):
    y = i * 192; d.rectangle((0, y, 1024, y + 191), fill=f); d.rectangle((0, y + 6, 1024, y + 13), fill=c); d.rectangle((0, y + 178, 1024, y + 185), fill=c)
    d.text((512, y + 98), t, font=F(min(150, int(150 * 940 / d.textlength(t, font=F(150))))), fill=c, anchor='mm')
im.save(O + '/banderoles.webp', quality=92)
