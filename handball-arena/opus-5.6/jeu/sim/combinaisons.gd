class_name Combinaisons
## Combinaisons d'attaque placée, dans le repère d'attaque (u = distance au but, w < 0 à gauche).
## Étape : by = porteur, t = délai avant l'action, to = passe à ce poste, sh = tir, hold = attendre la course du partenaire, mv = courses.
## Espagnole, yago et croisé arrière-ailier : fiches f196 et f703, captures de match ; données reprises telles quelles de la version Fable 5.2.
## Les suivantes : fiches f846 et f673 (croisé simple), f382 (double croisé, long renversement), f1190, f672 et f1425 (rentrées d'ailier), f1637 (rentrée
## d'arrière). Le double croisé des trois arrières n'a pas de fiche : il enchaîne deux croisés simples.
## cri : ce que lance le demi-centre. ecran : celui qui vient de donner fait écran pour celui qui croise derrière lui. fixe : jamais inversée.
## pivot : il faut un pivot, ou quelqu'un vient en jouer un deuxième ; jamais joué à un de moins.

const A := Terrain.ALG
const B := Terrain.ARG
const C := Terrain.DC
const D := Terrain.ARD
const E := Terrain.ALD
const P := Terrain.PVT

static var LISTE := [
	{k = "espagnole", n = "L'espagnole", cri = "Espagnole", start = C, v = [
		{n = "l'ailier croise, l'arrière tire", s = [
			{by = C, t = 1.5, hold = true, to = A, mv = {C: Vector2(8.4, -3.4), A: Vector2(10.2, -4.2), B: Vector2(10.8, -0.6), D: Vector2(10.4, 5.4)}},
			{by = A, t = 0.55, to = B, mv = {C: Vector2(8.1, -3.5), A: Vector2(9.4, -1.6), B: Vector2(9.8, 1.2), D: Vector2(10.8, 6.4)}},
			{by = B, t = 0.6, sh = Gestes.SUSPENSION, mv = {C: Vector2(8.1, -3.5), B: Vector2(7.0, 1.6), A: Vector2(9.6, -1.0), D: Vector2(9.6, 5.0)}}]},
		{n = "l'arrière croise et tire", s = [
			{by = C, t = 1.1, hold = true, to = B, mv = {C: Vector2(8.2, -3.8), B: Vector2(10.4, -3.0), A: Vector2(10.4, -6.6), D: Vector2(10.4, 4.6)}},
			{by = B, t = 0.8, sh = Gestes.SUSPENSION, mv = {C: Vector2(8.0, -3.8), B: Vector2(7.4, 0.2), A: Vector2(9.6, -4.4), D: Vector2(9.8, 3.8)}}]},
		{n = "l'ailier croise et tire", s = [
			{by = C, t = 1.5, hold = true, to = A, mv = {C: Vector2(8.4, -3.4), A: Vector2(10.2, -4.2), B: Vector2(11.6, -1.6)}},
			{by = A, t = 0.85, sh = Gestes.SUSPENSION, mv = {C: Vector2(8.1, -3.5), A: Vector2(7.6, -0.8), B: Vector2(9.4, 2.0)}}]},
		{n = "le demi-centre tire", s = [
			{by = C, t = 0.85, sh = Gestes.SUSPENSION, mv = {C: Vector2(7.8, -2.6), A: Vector2(10.4, -5.0), B: Vector2(11.0, -2.0)}}]},
	]},
	{k = "yago", n = "Yago", cri = "Yago", fixe = true, pivot = true, start = C, v = [
		{n = "renversement : entrée à droite, tir de l'ailier gauche", s = [
			{by = C, t = 0.55, to = D, mv = {C: Vector2(10.6, 2.0), D: Vector2(10.8, 6.0), B: Vector2(11.2, -2.4), P: Vector2(8.6, -3.6), A: Vector2(1.7, -9.2)}},
			{by = D, t = 0.75, hold = true, to = B, mv = {D: Vector2(9.6, 5.4), C: Vector2(6.8, 3.2), B: Vector2(10.6, -0.8), P: Vector2(9.8, -5.6), A: Vector2(1.7, -9.2)}},
			{by = B, t = 0.85, to = P, mv = {B: Vector2(7.9, -2.0), C: Vector2(6.8, 3.2), P: Vector2(9.0, -6.0), A: Vector2(2.0, -9.0), D: Vector2(10.2, 5.6)}},
			{by = P, t = 0.4, to = A, mv = {P: Vector2(7.9, -6.4), B: Vector2(7.9, -2.0), C: Vector2(6.8, 3.2), A: Vector2(2.3, -8.8)}},
			{by = A, t = 0.06, sh = Gestes.AILIER, mv = {A: Vector2(2.8, -8.2), C: Vector2(6.8, 3.2)}}]},
		{n = "l'arrière fixe et décale l'ailier", s = [
			{by = C, t = 0.50, to = B, mv = {C: Vector2(10.4, 1.4), B: Vector2(11.4, -3.6), P: Vector2(7.0, -2.6), A: Vector2(1.7, -9.2), D: Vector2(10.4, 5.6)}},
			{by = B, t = 1.0, to = A, mv = {B: Vector2(7.5, -5.8), C: Vector2(6.8, 2.4), P: Vector2(6.9, -3.8), A: Vector2(2.2, -8.9), D: Vector2(9.6, 4.8)}},
			{by = A, t = 0.06, sh = Gestes.AILIER, mv = {A: Vector2(2.8, -8.2), C: Vector2(6.8, 2.4), P: Vector2(6.9, -3.8)}}]},
		{n = "relais au pivot, tir en plongeant", s = [
			{by = C, t = 0.50, to = B, mv = {C: Vector2(10.4, 1.4), B: Vector2(11.4, -3.6), P: Vector2(7.0, -2.6), D: Vector2(10.4, 5.6)}},
			{by = B, t = 1.0, hold = true, to = P, mv = {B: Vector2(8.2, -5.2), C: Vector2(6.8, 2.4), P: Vector2(6.8, -2.2), A: Vector2(2.2, -8.9), D: Vector2(9.6, 4.8)}},
			{by = P, t = 0.12, sh = Gestes.PLONGEANT, mv = {P: Vector2(6.8, -2.2), C: Vector2(6.8, 2.4)}}]},
		{n = "l'arrière tire derrière le bloc", s = [
			{by = C, t = 0.50, to = B, mv = {C: Vector2(10.4, 1.4), B: Vector2(11.4, -3.6), P: Vector2(7.0, -2.6), D: Vector2(10.4, 5.6)}},
			{by = B, t = 0.9, sh = Gestes.SUSPENSION, mv = {B: Vector2(7.8, -4.6), C: Vector2(6.8, 2.4), P: Vector2(6.9, -3.4), D: Vector2(9.6, 4.8)}}]},
	]},
	{k = "croise-ar-al", n = "Croisé arrière-ailier", cri = "Croisé ailier", start = D, v = [
		{n = "passe à l'opposé, l'arrière gauche tire", s = [
			{by = D, t = 1.6, to = E, mv = {D: Vector2(7.2, 7.2), E: Vector2(11.6, 6.4), B: Vector2(12.4, -6.0), C: Vector2(12.2, 0.4)}},
			{by = E, t = 0.80, to = B, mv = {E: Vector2(9.6, 1.4), D: Vector2(3.0, 9.0), B: Vector2(8.4, -2.0), C: Vector2(12.4, 1.0)}},
			{by = B, t = 0.12, sh = Gestes.SUSPENSION, mv = {B: Vector2(7.6, -1.6), E: Vector2(9.6, 1.4), D: Vector2(1.8, 9.2), C: Vector2(12.4, 1.0)}}]},
	]},
	{k = "croise-simple", n = "Croisé simple", cri = "Croisé", ecran = true, start = C, v = [
		{n = "l'arrière gauche fixe, le demi-centre croise et tire", s = [
			{by = C, t = 0.40, to = B, mv = {C: Vector2(11.4, -0.6), B: Vector2(10.2, -5.4), D: Vector2(11.2, 5.2), P: Vector2(6.9, 0.9), A: Vector2(1.8, -9.2)}},
			{by = B, t = 0.85, hold = true, to = C, mv = {B: Vector2(8.7, -2.5), C: Vector2(10.5, -4.5), D: Vector2(10.6, 4.4), P: Vector2(6.9, 0.9), A: Vector2(1.9, -9.1)}},
			{by = C, t = 0.55, sh = Gestes.SUSPENSION, mv = {C: Vector2(7.5, -4.9), B: Vector2(8.3, -2.2), D: Vector2(10.4, 3.6), P: Vector2(6.9, 0.9), A: Vector2(2.1, -9.0)}}]},
		{n = "le demi-centre croise et décale l'ailier gauche", s = [
			{by = C, t = 0.40, to = B, mv = {C: Vector2(11.4, -0.6), B: Vector2(10.2, -5.4), D: Vector2(11.2, 5.2), P: Vector2(6.9, 0.9), A: Vector2(1.7, -9.2)}},
			{by = B, t = 0.85, hold = true, to = C, mv = {B: Vector2(8.7, -2.5), C: Vector2(10.5, -4.5), D: Vector2(10.6, 4.4), P: Vector2(6.9, 0.9), A: Vector2(1.8, -9.2)}},
			{by = C, t = 0.70, to = A, mv = {C: Vector2(7.5, -5.5), B: Vector2(8.3, -2.2), D: Vector2(10.4, 3.6), A: Vector2(2.2, -8.9)}},
			{by = A, t = 0.06, sh = Gestes.AILIER, mv = {A: Vector2(2.8, -8.2), B: Vector2(8.3, -2.2)}}]},
		{n = "le demi-centre fixe, l'arrière gauche croise et tire", s = [
			{by = C, t = 0.95, hold = true, to = B, mv = {C: Vector2(8.5, -3.2), B: Vector2(10.7, -2.0), D: Vector2(11.2, 5.4), P: Vector2(6.9, 2.0), A: Vector2(1.8, -9.2)}},
			{by = B, t = 0.65, sh = Gestes.SUSPENSION, mv = {B: Vector2(7.5, 0.3), C: Vector2(8.2, -3.4), D: Vector2(10.2, 5.0), P: Vector2(6.9, 2.4), A: Vector2(1.9, -9.1)}}]},
	]},
	{k = "double-croise", n = "Double croisé", cri = "Double croisé", ecran = true, start = C, v = [
		{n = "les trois arrières croisent, l'arrière droit tire au centre", s = [
			{by = C, t = 0.90, hold = true, to = B, mv = {C: Vector2(8.7, -3.2), B: Vector2(10.9, -2.0), D: Vector2(11.6, 4.8), P: Vector2(6.9, -0.6), A: Vector2(1.8, -9.2), E: Vector2(1.8, 9.2)}},
			{by = B, t = 0.85, hold = true, to = D, mv = {B: Vector2(8.7, 2.3), D: Vector2(10.9, 1.5), C: Vector2(8.5, -3.6), P: Vector2(6.9, -0.9)}},
			{by = D, t = 0.60, sh = Gestes.SUSPENSION, mv = {D: Vector2(7.5, -0.9), B: Vector2(8.3, 2.5), C: Vector2(8.8, -4.6), P: Vector2(6.9, -2.2)}}]},
		{n = "long renversement, l'arrière gauche tire", s = [
			{by = C, t = 0.45, to = D, mv = {C: Vector2(11.2, 1.0), D: Vector2(10.0, 4.8), E: Vector2(4.4, 8.9), B: Vector2(11.8, -5.6), P: Vector2(6.9, 1.4)}},
			{by = D, t = 0.85, hold = true, to = C, mv = {D: Vector2(8.7, 1.9), C: Vector2(10.4, 3.9), E: Vector2(7.4, 8.4), B: Vector2(12.0, -5.4), P: Vector2(6.9, 1.4)}},
			{by = C, t = 0.85, hold = true, to = E, mv = {C: Vector2(8.5, 5.9), E: Vector2(9.9, 4.9), D: Vector2(8.4, 1.6), B: Vector2(12.0, -5.0), P: Vector2(6.9, 1.2)}},
			{by = E, t = 0.60, to = B, mv = {E: Vector2(9.4, 2.4), B: Vector2(10.2, -3.9), D: Vector2(8.4, 1.2), A: Vector2(1.9, -9.1), C: Vector2(7.6, 7.2)}},
			{by = B, t = 0.25, sh = Gestes.SUSPENSION, mv = {B: Vector2(7.5, -2.6), A: Vector2(2.1, -9.0), D: Vector2(9.2, 2.4)}}]},
	]},
	{k = "rentree-ailier", n = "Rentrée d'ailier", cri = "Ailier, rentre", start = A, relais = B, v = [
		{n = "l'ailier gauche traverse et tire au centre", s = [
			{by = A, t = 0.30, to = B, mv = {A: Vector2(3.4, -8.8), B: Vector2(10.6, -5.4), C: Vector2(11.8, -0.4)}},
			{by = B, t = 0.50, to = C, mv = {B: Vector2(9.9, -4.9), A: Vector2(8.3, -6.0), C: Vector2(11.0, 0.0), D: Vector2(11.6, 5.8)}},
			{by = C, t = 0.55, to = D, mv = {C: Vector2(10.3, 0.4), A: Vector2(8.9, -2.4), B: Vector2(10.6, -5.0), D: Vector2(10.6, 5.4), P: Vector2(6.9, -0.8)}},
			{by = D, t = 0.80, hold = true, to = A, mv = {D: Vector2(8.9, 5.2), A: Vector2(8.7, 1.9), C: Vector2(11.0, -0.4), P: Vector2(6.9, -1.0), E: Vector2(1.8, 9.2)}},
			{by = A, t = 0.20, sh = Gestes.SUSPENSION, mv = {A: Vector2(7.3, 1.9), P: Vector2(6.9, -1.0)}}]},
		{n = "l'ailier gauche attire son défenseur, l'arrière tire derrière le bloc", pivot = true, s = [
			{by = A, t = 0.30, to = B, mv = {A: Vector2(4.0, -8.5), B: Vector2(10.8, -5.6), C: Vector2(11.6, -0.6)}},
			{by = B, t = 0.40, to = C, mv = {B: Vector2(11.2, -5.6), A: Vector2(8.2, -5.4), C: Vector2(11.0, -0.6)}},
			{by = C, t = 0.70, hold = true, to = B, mv = {C: Vector2(10.6, -0.2), A: Vector2(8.8, -1.2), B: Vector2(9.8, -6.3), P: Vector2(6.7, -4.6)}},
			{by = B, t = 0.50, sh = Gestes.SUSPENSION, mv = {B: Vector2(7.4, -5.8), P: Vector2(6.7, -4.4), A: Vector2(8.6, 0.6), C: Vector2(10.8, 0.4)}}]},
		{n = "l'ailier gauche se glisse en deuxième pivot et conclut", pivot = true, s = [
			{by = A, t = 0.30, to = B, mv = {A: Vector2(3.0, -8.4), B: Vector2(10.6, -5.4), C: Vector2(11.8, 0.0)}},
			{by = B, t = 0.50, to = C, mv = {B: Vector2(9.9, -4.9), A: Vector2(5.8, -6.4), C: Vector2(11.0, 0.4), P: Vector2(6.9, 2.0)}},
			{by = C, t = 0.95, hold = true, to = A, mv = {C: Vector2(9.0, 0.3), A: Vector2(6.7, -2.4), B: Vector2(10.4, -5.6), D: Vector2(10.2, 5.2), P: Vector2(6.9, 2.4)}},
			{by = A, t = 0.10, sh = Gestes.PLONGEANT, mv = {A: Vector2(6.6, -2.2), P: Vector2(6.9, 2.4)}}]},
	]},
	{k = "rentree-arriere", n = "Rentrée d'arrière", cri = "Arrière, rentre", pivot = true, start = D, v = [
		{n = "l'arrière droit bloque en deuxième pivot, l'arrière gauche tire", s = [
			{by = D, t = 0.35, to = C, mv = {D: Vector2(10.0, 4.6), C: Vector2(11.4, 0.8), B: Vector2(11.6, -5.4), P: Vector2(6.9, 1.6)}},
			{by = C, t = 0.95, hold = true, to = B, mv = {C: Vector2(9.8, 3.0), D: Vector2(6.8, -1.4), B: Vector2(10.7, -4.4), P: Vector2(6.8, 2.8), E: Vector2(1.8, 9.2)}},
			{by = B, t = 0.60, sh = Gestes.SUSPENSION, mv = {B: Vector2(7.5, -1.6), D: Vector2(6.7, -2.9), P: Vector2(6.8, 2.8), C: Vector2(9.6, 4.2)}}]},
		{n = "l'arrière droit, deuxième pivot, est servi et conclut", s = [
			{by = D, t = 0.35, to = C, mv = {D: Vector2(10.0, 4.6), C: Vector2(11.4, 0.8), B: Vector2(11.6, -5.4), P: Vector2(6.9, 1.6)}},
			{by = C, t = 0.95, hold = true, to = B, mv = {C: Vector2(9.8, 3.0), D: Vector2(6.8, -1.4), B: Vector2(10.7, -4.4), P: Vector2(6.8, 2.8), E: Vector2(1.8, 9.2)}},
			{by = B, t = 0.70, hold = true, to = D, mv = {B: Vector2(8.5, -2.4), D: Vector2(6.7, -3.0), P: Vector2(6.8, 2.8), C: Vector2(10.0, 3.6)}},
			{by = D, t = 0.10, sh = Gestes.PLONGEANT, mv = {D: Vector2(6.6, -2.8), P: Vector2(6.8, 2.8)}}]},
	]},
]

const OPPOSE := [Terrain.GB, E, D, C, B, A, P] ## poste d'en face, de l'autre côté du terrain
static var _inverses := {}

## La combinaison i, jouée de l'autre côté si on le demande : mêmes courses, postes et côtés échangés.
static func prendre(i: int, inverse := false) -> Dictionary:
	if not inverse: return LISTE[i]
	if not _inverses.has(i):
		var c: Dictionary = LISTE[i].duplicate(true)
		c.start = OPPOSE[c.start]; c.inverse = true
		for v: Dictionary in c.v:
			v.n = v.n.replace("gauche", "#").replace("droite", "gauche").replace("droit", "gauche").replace("#", "droit")
			for e: Dictionary in v.s:
				e.by = OPPOSE[e.by]
				if e.has("to"): e.to = OPPOSE[e.to]
				var mv := {}
				for r: int in e.mv: mv[OPPOSE[r]] = Vector2(e.mv[r].x, -e.mv[r].y)
				e.mv = mv
		_inverses[i] = c
	return _inverses[i]

## Celles qui partent du poste r : [indice, inversée]. Une combinaison du demi-centre se joue des deux côtés ; yago compte double, pour rester aussi fréquente.
## relais : aussi celles que le poste r peut prendre à la deuxième étape, le ballon déjà chez lui : [indice, inversée, étape].
static func depuis(r: int, relais := false) -> Array:
	var l := []
	for i in LISTE.size():
		var c: Dictionary = LISTE[i]
		if c.start == r:
			l.append([i, false])
			if c.has("fixe"): l.append([i, false])
		if not c.has("fixe") and OPPOSE[c.start] == r: l.append([i, true])
		if relais and c.has("relais") and r in [c.relais, OPPOSE[c.relais]]: l.append([i, r != c.relais, 1])
	return l
