class_name Duels
## Duels avec ballon, décrits appui par appui. La simulation y lit la course et compte les pas ; la vue y lit les pieds et le buste.
## Repère : origine au départ du geste, a vers l'avant (l'axe du duel), c vers le côté du bras fort d'un droitier. Tout se retourne
## pour l'autre sens. Longueurs en mètres, durées en secondes, angles en degrés (cap positif : vers le côté du bras fort).
## Règle 7.3 : la réception est l'appui 0, puis trois pas au plus. « compte » marque les appuis que l'arbitre compte.

enum { DEBORD, DEBORD_BRAS, ROULETTE, SCHWENKER, PIVOT }
enum { T, A, C, CAP, FLEX, TANG, LACET, ROULIS }
const G := 0
const D := 1

class Duel:
	var cle: String
	var nom: String
	var dur: float
	## t, a, c, cap, flexion (bassin plus bas), buste : tangage avant, torsion vers le bras fort, inclinaison vers le côté
	var corps: Array
	## t de pose, pied, a, c, cap à la pose, cap au lever, compte (1 ou 0), point de contrôle du trajet (facultatif : a, c)
	var pas: Array
	## t, main forte, autre main (repère du joueur : avant, hauteur, côté du bras fort)
	var mains: Array
	## instant de l'impulsion, vitesse verticale
	var saut := []
	## ballon lâché, au sol, repris ; point de rebond (a, c)
	var ballon := []
	## premier appui : celui de la réception
	var t0 := 0.0
	## instant où chaque appui quitte le sol, calculé à la première lecture
	var leves := PackedFloat32Array()
	func _init(k: String, n: String, d: float, co: Array, pa: Array, ma: Array, o := {}) -> void:
		cle = k; nom = n; dur = d; corps = co; pas = pa; mains = ma
		saut = o.get("saut", []); ballon = o.get("ballon", []); t0 = o.get("t0", 0.0)
	## Pas comptés après l'appui de réception.
	func nb_pas() -> int:
		var n := 0
		for x in pas:
			if x[6] == 1 and x[0] > t0 + 0.001 and x[0] <= dur: n += 1
		return n

static var LISTE: Array[Duel] = [
	# menace de tir côté bras, puis débordement à l'opposé ; le bras passe au-dessus du défenseur
	Duel.new("debordement", "Un contre un : passement de bras", 0.76, [
		[0.00, 0.00, 0.00, 0, 0.04, 8, 0, 0], [0.12, 0.42, 0.03, 0, 0.14, 12, 10, 2], [0.31, 0.72, 0.34, 8, 0.17, 10, 34, 15],
		[0.40, 0.84, 0.36, 0, 0.18, 12, 22, 10], [0.60, 1.42, -0.22, -26, 0.12, 15, -14, -15], [0.76, 2.02, -0.60, -12, 0.05, 10, -6, -5]],
		[[0.12, G, 0.46, -0.24, 0, 0, 0], [0.12, D, 0.42, 0.26, 0, 0, 1], [0.31, D, 0.92, 0.80, 14, -22, 1], [0.59, G, 1.80, -0.62, -26, -10, 1], [0.94, D, 2.70, -0.45, 0, 0, 0]],
		[[0.00, Vector3(0.34, 1.20, 0.10), Vector3(0.34, 1.20, -0.10)], [0.12, Vector3(0.28, 1.25, 0.16), Vector3(0.32, 1.22, -0.06)], [0.29, Vector3(-0.16, 1.80, 0.46), Vector3(0.36, 1.35, -0.30)],
		[0.39, Vector3(-0.04, 1.94, 0.34), Vector3(0.42, 1.25, -0.28)], [0.49, Vector3(0.24, 2.02, 0.02), Vector3(0.42, 1.18, -0.32)], [0.61, Vector3(0.36, 1.46, -0.20), Vector3(0.32, 1.30, -0.34)], [0.76, Vector3(0.20, 1.34, 0.18), Vector3(0.36, 1.32, -0.20)]], {t0 = 0.12}),
	# appel à l'opposé, puis départ côté bras, ballon tenu loin du défenseur
	Duel.new("debordement-bras", "Un contre un : départ côté bras", 0.96, [
		[0.00, 0.00, 0.00, 0, 0.04, 8, 0, 0], [0.12, 0.42, 0.00, 0, 0.14, 12, 0, 0], [0.31, 0.72, -0.34, -8, 0.18, 13, -14, -15],
		[0.40, 0.84, -0.36, 0, 0.18, 14, -8, -10], [0.60, 1.42, 0.24, 24, 0.13, 16, 4, 13], [0.82, 2.10, 0.62, 9, 0.09, 13, 14, 5], [0.96, 2.62, 0.66, 0, 0.04, 8, 20, 0]],
		[[0.12, G, 0.42, -0.25, 0, 0, 1], [0.12, D, 0.46, 0.25, 0, 0, 0], [0.31, G, 0.92, -0.80, -14, 22, 1], [0.57, D, 1.66, 0.56, 26, 10, 1], [0.85, G, 2.46, 0.50, 6, 0, 1], [1.14, D, 3.20, 0.75, 0, 0, 0]],
		[[0.00, Vector3(0.34, 1.20, 0.10), Vector3(0.34, 1.20, -0.10)], [0.14, Vector3(0.34, 1.16, 0.02), Vector3(0.32, 1.16, -0.16)], [0.31, Vector3(0.36, 1.12, -0.16), Vector3(0.28, 1.12, -0.36)],
		[0.44, Vector3(0.34, 1.08, 0.10), Vector3(0.34, 1.12, -0.12)], [0.58, Vector3(0.12, 1.10, 0.48), Vector3(0.42, 1.18, -0.26)], [0.80, Vector3(-0.06, 1.42, 0.50), Vector3(0.42, 1.28, -0.28)], [0.96, Vector3(-0.12, 1.62, 0.46), Vector3(0.38, 1.34, -0.28)]], {t0 = 0.12}),
	# il vient au contact, pose le pied d'appel devant le défenseur, tourne dos à lui et ressort de l'autre côté
	Duel.new("roulette", "Roulette", 0.96, [
		[0.00, 0.00, 0.00, 0, 0.05, 8, 0, 0], [0.11, 0.38, 0.03, 8, 0.12, 12, 0, 0], [0.27, 0.80, 0.08, 52, 0.17, 16, 0, 3],
		[0.40, 1.02, -0.06, 128, 0.20, 18, 0, 0], [0.52, 1.18, -0.32, 210, 0.20, 18, 0, -3], [0.64, 1.40, -0.62, 286, 0.17, 16, 0, -3], [0.81, 1.92, -0.80, 344, 0.10, 12, 12, 0], [0.96, 2.48, -0.80, 360, 0.04, 8, 22, 0]],
		[[0.11, D, 0.44, 0.20, 6, 60, 1], [0.27, G, 1.02, -0.10, 58, 292, 1], [0.63, D, 1.60, -0.84, 300, 352, 1, 0.42, -1.05], [0.87, G, 2.34, -0.68, 350, 360, 1], [1.14, D, 3.05, -0.70, 360, 360, 0]],
		[[0.00, Vector3(0.34, 1.20, 0.10), Vector3(0.34, 1.20, -0.10)], [0.14, Vector3(0.27, 1.12, 0.12), Vector3(0.28, 1.10, -0.05)], [0.64, Vector3(0.26, 1.10, 0.13), Vector3(0.28, 1.09, -0.03)],
		[0.82, Vector3(0.02, 1.45, 0.42), Vector3(0.38, 1.30, -0.24)], [0.96, Vector3(-0.14, 1.68, 0.46), Vector3(0.38, 1.36, -0.28)]], {t0 = 0.11}),
	# feinte de tir en suspension : le ballon part au sol avant la retombée, il est repris au rebond à côté du défenseur
	Duel.new("schwenker", "Schwenker", 1.26, [
		[0.00, 0.00, 0.00, 0, 0.03, 8, 0, 0], [0.10, 0.38, 0.00, 0, 0.10, 8, 0, 0], [0.26, 0.80, 0.00, 0, 0.13, 4, 20, 0], [0.34, 0.98, 0.00, 0, 0.02, 0, 36, 0],
		[0.48, 1.18, -0.03, 0, 0.0, -5, 42, 4], [0.64, 1.34, -0.10, -5, 0.0, 12, 0, 0], [0.82, 1.52, -0.26, -14, 0.16, 20, 0, -5], [0.96, 1.80, -0.52, -18, 0.18, 18, 0, -9], [1.10, 2.18, -0.74, -10, 0.12, 14, 6, -5], [1.26, 2.76, -0.86, -2, 0.05, 9, 18, 0]],
		[[0.10, D, 0.46, 0.16, 0, 0, 1], [0.26, G, 0.96, -0.12, 0, 0, 1], [0.80, D, 1.46, 0.02, -8, -18, 0], [0.84, G, 1.60, -0.50, -16, -12, 0], [1.00, D, 2.08, -0.52, -14, -6, 1], [1.17, G, 2.66, -0.84, -6, 0, 1], [1.44, D, 3.40, -0.60, 0, 0, 0]],
		[[0.00, Vector3(0.34, 1.20, 0.10), Vector3(0.34, 1.20, -0.10)], [0.24, Vector3(0.06, 1.35, 0.34), Vector3(0.38, 1.34, -0.22)], [0.38, Vector3(-0.22, 1.84, 0.46), Vector3(0.44, 1.52, -0.28)], [0.45, Vector3(0.02, 1.80, 0.42), Vector3(0.44, 1.45, -0.28)],
		[0.53, Vector3(0.44, 1.32, 0.26), Vector3(0.36, 1.25, -0.28)], [0.64, Vector3(0.50, 0.96, 0.18), Vector3(0.32, 1.12, -0.28)], [0.80, Vector3(0.44, 0.86, 0.12), Vector3(0.36, 0.98, -0.18)], [0.94, Vector3(0.42, 0.95, 0.10), Vector3(0.40, 0.96, -0.08)],
		[1.10, Vector3(0.16, 1.22, 0.32), Vector3(0.36, 1.20, -0.14)], [1.26, Vector3(-0.08, 1.55, 0.44), Vector3(0.38, 1.34, -0.26)]], {t0 = 0.10, saut = [0.34, 2.3], ballon = [0.52, 0.69, 0.94, 1.78, -0.12]}),
	# le pivot, dos au but, tourne sur son pied d'appui en gardant le ballon loin du défenseur, puis pousse vers le but
	Duel.new("pivot", "Rotation du pivot", 0.42, [
		[0.00, 0.00, 0.00, 180, 0.12, 18, 0, 0], [0.09, -0.02, 0.05, 160, 0.20, 24, 4, 3], [0.20, 0.02, 0.16, 92, 0.22, 25, 12, 5], [0.31, 0.10, 0.26, 24, 0.18, 22, 24, 3], [0.42, 0.34, 0.30, 0, 0.08, 20, 34, 0]],
		[[0.00, G, 0.00, 0.20, 180, 0, 0], [0.31, D, 0.30, 0.54, 14, 0, 1, -0.55, 0.30]],
		[[0.00, Vector3(0.34, 1.15, 0.10), Vector3(0.34, 1.15, -0.10)], [0.13, Vector3(0.22, 1.04, 0.20), Vector3(0.25, 1.05, 0.03)], [0.30, Vector3(0.00, 1.20, 0.44), Vector3(0.34, 1.12, -0.14)], [0.42, Vector3(-0.20, 1.50, 0.50), Vector3(0.42, 1.30, -0.26)]]),
]

## État du corps à l'instant t : a, c, cap, flexion, tangage, torsion, inclinaison (courbe passant par tous les points).
static func corps(type: int, t: float) -> PackedFloat32Array:
	var k: Array = LISTE[type].corps
	var i := 0
	while i < k.size() - 2 and t > k[i + 1][T]:
		i += 1
	var r := PackedFloat32Array()
	r.resize(8)
	r[0] = t
	var p: Array = k[i]
	var q: Array = k[i + 1]
	var h: float = q[T] - p[T]
	var u := clampf((t - p[T]) / h, 0.0, 1.0)
	var av: Array = k[maxi(i - 1, 0)]
	var ap: Array = k[mini(i + 2, k.size() - 1)]
	for j in range(1, 8):
		var m0: float = (q[j] - av[j]) / (q[T] - av[T]) * h
		var m1: float = (ap[j] - p[j]) / (ap[T] - p[T]) * h
		var u2 := u * u
		var u3 := u2 * u
		r[j] = (2.0 * u3 - 3.0 * u2 + 1.0) * p[j] + (u3 - 2.0 * u2 + u) * m0 + (3.0 * u2 - 2.0 * u3) * q[j] + (u3 - u2) * m1
	return r

## Les deux mains à l'instant t : [forte, autre], dans le repère du joueur.
static func mains(type: int, t: float) -> Array[Vector3]:
	var k: Array = LISTE[type].mains
	var i := 0
	while i < k.size() - 2 and t > k[i + 1][0]:
		i += 1
	var u := smoothstep(k[i][0], k[i + 1][0], t)
	return [(k[i][1] as Vector3).lerp(k[i + 1][1], u), (k[i][2] as Vector3).lerp(k[i + 1][2], u)]

## Distance horizontale entre le corps et la pointe du pied au-delà de laquelle la jambe d'appui, talon levé, ne touche plus le sol.
const PORTEE := 0.60
## De la cheville à la pointe du pied : un pied posé pivote autour de sa pointe.
const POINTE := 0.15

static func _pointe(x: Array) -> Vector2:
	return Vector2(x[2], x[3]) + POINTE * Vector2.from_angle(deg_to_rad(x[4]))

## Cheville d'un pied posé dont le cap a tourné.
static func _cheville(x: Array, cap: float) -> Vector2:
	return _pointe(x) - POINTE * Vector2.from_angle(deg_to_rad(cap))

## Un appui quitte le sol à temps pour le pas suivant, à l'impulsion d'un saut, ou dès que le corps s'en est trop éloigné.
static func _lever(type: int, i: int) -> float:
	var u := LISTE[type]
	var x: Array = u.pas[i]
	var fin := 99.0
	for j in range(i + 1, u.pas.size()):
		if u.pas[j][1] == x[1]:
			fin = u.pas[j][0] - 0.20
			break
	if not u.saut.is_empty() and x[0] < u.saut[0]:
		fin = minf(fin, u.saut[0])
	var t: float = x[0] + 0.07
	while t < minf(fin, u.dur):
		var k := corps(type, t)
		var k0 := corps(type, t - 0.02)
		var loin := Vector2(k[1], k[2]).distance_to(_pointe(x))
		if loin > PORTEE and loin > Vector2(k0[1], k0[2]).distance_to(_pointe(x)):
			return t
		t += 1.0 / 120.0
	return maxf(x[0] + 0.07, fin)

## Un pied à l'instant t : [a, hauteur, c, cap, présence]. Présence : 0 tant que la course normale le guide, 1 quand le geste le tient.
static func pied(type: int, cote: int, t: float) -> PackedFloat32Array:
	var avant: Array = []
	var apres: Array = []
	var d := LISTE[type]
	if d.leves.is_empty():
		for i in d.pas.size():
			d.leves.append(_lever(type, i))
	var leve := 99.0
	for i in d.pas.size():
		var x: Array = d.pas[i]
		if x[1] != cote:
			continue
		if x[0] <= t:
			avant = x
			leve = d.leves[i]
		elif apres.is_empty():
			apres = x
	if avant.is_empty():
		if apres.is_empty():
			return PackedFloat32Array([0, 0, 0, 0, 0])
		var w := smoothstep(apres[0] - 0.12, apres[0], t)
		return PackedFloat32Array([apres[2], 0.10 * (1.0 - w), apres[3], apres[4], w])
	if t < leve or apres.is_empty():
		var fin: float = leve if leve < 99.0 else LISTE[type].dur
		var cap := lerpf(avant[4], avant[5], smoothstep(avant[0], fin, t))
		var ch := _cheville(avant, cap)
		return PackedFloat32Array([ch.x, 0.0, ch.y, cap, 1.0])
	var u: float = smoothstep(leve, apres[0], t)
	var p := _cheville(avant, avant[5])
	var q := Vector2(apres[2], apres[3])
	var c := Vector2(apres[7], apres[8]) if apres.size() > 7 else (p + q) * 0.5
	var v := p * (1.0 - u) * (1.0 - u) + c * 2.0 * u * (1.0 - u) + q * u * u
	return PackedFloat32Array([v.x, 0.13 * sin(PI * u), v.y, lerpf(avant[5], apres[4], u), 1.0])
