class_name Gestes
## Gestes de tir. w : armé, r : lâcher, f : fin de geste, dans le repère du joueur
## (x vers l'avant, y hauteur pour une taille de 1, z côté du bras tireur).
## rel : instant du lâcher (fraction de la durée), jump : impulsion verticale (m/s), v : vitesse du ballon (m/s).

enum { APPUI, SUSPENSION, HANCHE, DESAXE, AILIER, PLONGEANT, LOB, CHABALA, ROUCOULETTE, SEPT_M, KUNGFU }

class Geste:
	var cle: String
	var nom: String
	var dur: float
	var rel: float
	var jump: float
	var v: float
	var w: Vector3
	var r: Vector3
	var f: Vector3
	var pitch: float
	var roll: float
	var lunge: bool
	var fake: float
	var whip: bool
	## Le tireur saute dans la surface, au-delà des défenseurs : il garde son élan.
	var libre: bool
	func _init(c: String, n: String, d: float, re: float, j: float, vit: float, a: Vector3, b: Vector3, e: Vector3, p: float, ro: float, o := {}) -> void:
		cle = c; nom = n; dur = d; rel = re; jump = j; v = vit; w = a; r = b; f = e; pitch = p; roll = ro
		lunge = o.get("lunge", false); fake = o.get("fake", 0.0); whip = o.get("whip", false); libre = o.get("libre", false)

static var TIRS: Array[Geste] = [
	Geste.new("appui", "Tir en appui", 0.52, 0.62, 0.0, 25.0, Vector3(-0.52, 1.50, 0.38), Vector3(0.58, 1.84, 0.34), Vector3(0.55, 1.10, -0.25), 0.34, 0.0, {lunge = true}),
	Geste.new("suspension", "Tir en suspension", 0.66, 0.60, 3.5, 26.0, Vector3(-0.50, 1.52, 0.38), Vector3(0.56, 1.88, 0.36), Vector3(0.55, 1.20, -0.25), 0.26, 0.0),
	Geste.new("hanche", "Tir à la hanche", 0.50, 0.64, 0.0, 23.0, Vector3(-0.40, 1.62, 0.42), Vector3(0.42, 0.98, 0.74), Vector3(0.45, 1.00, -0.35), 0.3, 0.55, {lunge = true, fake = 0.4}),
	Geste.new("desaxe", "Tir désaxé", 0.66, 0.62, 3.3, 23.0, Vector3(-0.44, 1.52, 0.34), Vector3(0.22, 1.80, -0.95), Vector3(0.40, 1.25, -0.85), 0.05, -1.15),
	Geste.new("ailier", "Tir d'ailier", 0.74, 0.70, 3.8, 22.0, Vector3(-0.40, 1.64, 0.44), Vector3(0.50, 1.88, 0.46), Vector3(0.50, 1.25, -0.20), 0.25, -0.6, {libre = true}),
	Geste.new("plongeant", "Tir du pivot en plongeant", 1.22, 0.23, 2.6, 21.0, Vector3(-0.20, 1.30, 0.42), Vector3(0.75, 1.05, 0.30), Vector3(0.80, 0.22, 0.12), 1.15, 0.0, {libre = true}),
	Geste.new("lob", "Lob", 0.70, 0.64, 3.4, 0.0, Vector3(-0.40, 1.62, 0.42), Vector3(0.42, 2.00, 0.30), Vector3(0.44, 1.85, 0.20), 0.12, 0.0, {fake = 0.5, libre = true}),
	Geste.new("chabala", "Chabala", 0.86, 0.62, 3.9, 0.0, Vector3(-0.46, 1.58, 0.40), Vector3(0.56, 1.52, 0.36), Vector3(0.5, 1.78, 0.3), 0.42, 0.0, {fake = 0.4, whip = true, libre = true}),
	Geste.new("roucoulette", "Roucoulette", 0.80, 0.66, 3.6, 8.5, Vector3(-0.36, 1.72, 0.42), Vector3(0.42, 0.86, 0.86), Vector3(0.30, 0.80, 0.30), 0.38, 0.6, {fake = 0.45, whip = true, libre = true}),
	Geste.new("7m", "Jet de 7 m", 0.56, 0.62, 0.0, 25.0, Vector3(-0.42, 1.60, 0.42), Vector3(0.58, 1.84, 0.34), Vector3(0.55, 1.10, -0.25), 0.24, 0.0, {lunge = true}),
	Geste.new("kungfu", "Kung-fu", 0.30, 0.55, 0.0, 23.0, Vector3(0.05, 1.95, 0.36), Vector3(0.52, 1.92, 0.36), Vector3(0.50, 1.30, -0.20), 0.2, 0.0, {libre = true}),
]

# ---------- tir classique : appui, suspension, aile, jet de 7 m
## Le bras est une chaîne : l'épaule avance d'abord, le coude mène, l'avant-bras reste en arrière puis s'ouvre, le poignet casse
## au lâcher et la main accompagne le ballon vers le bas et l'autre hanche. Vitesses vérifiées dans tests/gestes.gd.
const BRAS := 0.295
const AVANT_BRAS := 0.265
const CHAINE := [ # secondes avant ou après le lâcher, direction du bras, de l'avant-bras (avant, haut, côté fort), poignet (degrés, positif : main couchée en arrière), rotation de l'avant-bras autour de lui-même (degrés ; 360 paume derrière, 270 vers l'extérieur, 180 vers le but), épaule
	[-0.40, Vector3(0.30, -0.90, 0.32), Vector3(0.80, 0.15, -0.58), 10.0, 200.0, Vector3(0.00, 1.44, 0.19)],
	[-0.27, Vector3(-0.10, -0.30, 0.95), Vector3(0.20, 0.95, -0.25), 15.0, 215.0, Vector3(-0.05, 1.46, 0.19)],
	[-0.17, Vector3(-0.50, 0.08, 0.86), Vector3(-0.52, 0.85, 0.05), 25.0, 335.0, Vector3(-0.10, 1.48, 0.17)],
	[-0.12, Vector3(-0.38, 0.16, 0.91), Vector3(-0.72, 0.68, 0.14), 35.0, 325.0, Vector3(-0.08, 1.49, 0.17)],
	[-0.07, Vector3(0.06, 0.28, 0.95), Vector3(-0.72, 0.68, 0.12), 46.0, 290.0, Vector3(0.02, 1.51, 0.17)],
	[-0.03, Vector3(0.50, 0.42, 0.76), Vector3(-0.14, 0.97, 0.16), 50.0, 218.0, Vector3(0.10, 1.52, 0.15)],
	[0.00, Vector3(0.70, 0.46, 0.55), Vector3(0.70, 0.70, 0.10), 27.0, 188.0, Vector3(0.14, 1.52, 0.12)],
	[0.035, Vector3(0.80, 0.30, 0.42), Vector3(0.93, 0.30, -0.22), -26.0, 172.0, Vector3(0.17, 1.51, 0.10)],
	[0.08, Vector3(0.84, 0.02, 0.22), Vector3(0.82, -0.30, -0.48), -52.0, 168.0, Vector3(0.19, 1.49, 0.07)],
	[0.15, Vector3(0.80, -0.36, -0.02), Vector3(0.52, -0.52, -0.68), -46.0, 174.0, Vector3(0.19, 1.46, 0.05)],
	[0.26, Vector3(0.62, -0.72, 0.06), Vector3(0.42, -0.42, -0.80), -18.0, 200.0, Vector3(0.12, 1.45, 0.10)],
]
const ARME := -0.17 ## instant où le bras est armé

static func classique(g: Geste) -> bool:
	return g.cle in ["appui", "suspension", "ailier", "7m"]
## Autres tirs dont le bras s'arme de la même façon.
static func monte(g: Geste) -> bool:
	return g.cle in ["hanche", "desaxe", "lob", "chabala"]
## Fraction du geste vers secondes autour du lâcher ; seule la montée du bras s'étire ou se resserre selon le tir.
static func temps_chaine(g: Geste, q: float) -> float:
	var t := (q - g.rel) * g.dur
	if monte(g):
		return minf(ARME, remap(q, 0.0, g.rel * 0.42, CHAINE[0][0], ARME))
	return t if t > ARME else remap(t, -g.rel * g.dur, ARME, CHAINE[0][0], ARME)

## Bras au temps t : [direction du bras, de l'avant-bras, poignet, rotation de l'avant-bras, épaule], sans à-coup d'une clé à l'autre.
static func chaine(t: float) -> Array:
	return _enchainer(CHAINE, t)
static func _enchainer(l: Array, t: float) -> Array:
	var i := 0
	t = clampf(t, l[0][0], l[-1][0])
	while i < l.size() - 2 and t >= l[i + 1][0]:
		i += 1
	var h: float = l[i + 1][0] - l[i][0]
	var u: float = (t - l[i][0]) / h
	var r := []
	for j in range(1, l[0].size()):
		var v = l[i][j] * (2.0 * u * u * u - 3.0 * u * u + 1.0) + _pente(l, i, j) * (h * (u * u * u - 2.0 * u * u + u)) + l[i + 1][j] * (3.0 * u * u - 2.0 * u * u * u) + _pente(l, i + 1, j) * (h * (u * u * u - u * u))
		r.append(v.normalized() if j < 3 and v is Vector3 else v)
	return r
static func _pente(l: Array, i: int, j: int) -> Variant:
	if i == 0 or i == l.size() - 1 or l[i].size() > l[0].size(): # une clé plus longue que les autres marque un arrêt
		return l[i][j] * 0.0
	var h0: float = l[i][0] - l[i - 1][0]
	var h1: float = l[i + 1][0] - l[i][0]
	return ((l[i][j] - l[i - 1][j]) * (h1 / h0) + (l[i + 1][j] - l[i][j]) * (h0 / h1)) / (h0 + h1)

# ---------- feinte franche du jet de 7 m
## Le bras va au bout comme pour tirer, mais la main garde le ballon : il descend devant les genoux, où l'autre main le rejoint, le corps penché à
## fond sur la jambe avant. Un arrêt, puis le bras se réarme par l'arrière. D'après une feinte filmée pendant un match (voir ECHANGES.md).
## k : 0 bras armé, 1 instant où le ballon partirait, 2 ballon en bas, 3 fin de l'arrêt, 4 bras de nouveau armé. Mêmes colonnes que CHAINE.
const ALLER := 0.19 ## temps du vrai tir parcouru de k = 0 à k = 1 (s)
const BOUCLE := [
	[0.000, Vector3(-0.50, 0.08, 0.86), Vector3(-0.52, 0.85, 0.05), 25.0, 335.0, Vector3(-0.10, 1.48, 0.17)],
	[0.263, Vector3(-0.38, 0.16, 0.91), Vector3(-0.72, 0.68, 0.14), 35.0, 325.0, Vector3(-0.08, 1.49, 0.17)],
	[0.526, Vector3(0.06, 0.28, 0.95), Vector3(-0.72, 0.68, 0.12), 46.0, 290.0, Vector3(0.02, 1.51, 0.17)],
	[0.737, Vector3(0.50, 0.42, 0.76), Vector3(-0.14, 0.97, 0.16), 48.0, 218.0, Vector3(0.10, 1.52, 0.15)],
	[0.895, Vector3(0.70, 0.46, 0.55), Vector3(0.70, 0.70, 0.10), 30.0, 190.0, Vector3(0.16, 1.51, 0.12)],
	[1.000, Vector3(0.80, 0.34, 0.45), Vector3(0.90, 0.42, -0.10), 12.0, 180.0, Vector3(0.20, 1.49, 0.11)],
	[1.350, Vector3(0.90, -0.20, 0.25), Vector3(0.90, -0.35, -0.25), -10.0, 176.0, Vector3(0.34, 1.39, 0.10)],
	[2.000, Vector3(0.45, -0.88, 0.10), Vector3(0.50, -0.78, -0.36), -6.0, 184.0, Vector3(0.50, 1.15, 0.10), true],
	[3.000, Vector3(0.40, -0.90, 0.12), Vector3(0.48, -0.78, -0.40), -4.0, 186.0, Vector3(0.50, 1.14, 0.10), true],
	[3.280, Vector3(0.05, -0.97, 0.25), Vector3(0.74, -0.25, -0.60), 6.0, 198.0, Vector3(0.24, 1.34, 0.16)],
	[3.740, Vector3(-0.22, -0.42, 0.88), Vector3(0.10, 0.90, -0.15), 15.0, 222.0, Vector3(-0.02, 1.45, 0.19)],
	[4.000, Vector3(-0.50, 0.08, 0.86), Vector3(-0.52, 0.85, 0.05), 25.0, 335.0, Vector3(-0.10, 1.48, 0.17)],
]
const PENCHE := [ # k, buste : en avant et torsion (rad), bassin : penché (rad), avancé et baissé (m), pied arrière : recul et hauteur (m)
	[0.0, -0.16, -0.75, 0.00, 0.16, 0.00, 0.00, 0.00],
	[0.5, 0.00, -0.45, 0.04, 0.18, 0.00, 0.03, 0.10],
	[1.0, 0.32, 0.30, 0.16, 0.21, 0.01, 0.12, 0.26],
	[1.5, 0.66, 0.52, 0.32, 0.24, 0.05, 0.24, 0.43],
	[2.0, 0.82, 0.52, 0.42, 0.26, 0.09, 0.30, 0.48, true],
	[3.0, 0.82, 0.48, 0.42, 0.26, 0.10, 0.30, 0.44, true],
	[3.35, 0.40, 0.00, 0.20, 0.21, 0.04, 0.14, 0.22],
	[3.72, 0.02, -0.55, 0.05, 0.17, 0.01, 0.03, 0.08],
	[4.0, -0.16, -0.75, 0.00, 0.16, 0.00, 0.00, 0.00],
]
static func boucle(k: float) -> Array:
	return _enchainer(BOUCLE, k)
static func main_boucle(k: float) -> Vector3:
	var c := boucle(k)
	return c[4] + c[0] * BRAS + c[1] * AVANT_BRAS
## Corps pendant la feinte, et pendant le tir lui-même : jusqu'au lâcher, rien ne les distingue.
static func penche(k: float) -> Array:
	return _enchainer(PENCHE, k)
## Jet de 7 m : k pour un geste avancé de q ; -1 avant que le bras soit armé.
static func k_sept(q: float) -> float:
	var t := temps_chaine(TIRS[SEPT_M], q) - ARME
	return -1.0 if t < 0.0 else t / ALLER if t < ALLER else 1.0 + 0.7 * smoothstep(0.0, 1.0, (t - ALLER) / 0.19)

## Directions des doigts et de la paume pour un bras de la chaîne.
static func main_chaine(c: Array) -> Array:
	var charniere: Vector3 = (c[0] as Vector3).cross(c[1]).normalized() # axe du coude
	var pli: Vector3 = (c[1] * (c[0] as Vector3).dot(c[1]) - c[0]).normalized()
	var dos := charniere * cos(deg_to_rad(c[3])) + pli * sin(deg_to_rad(c[3]))
	var e: float = deg_to_rad(c[2])
	return [c[1] * cos(e) - dos * sin(e), dos * cos(e) + c[1] * sin(e)]

## Tir du pivot : poussée, extension, lâcher bras tendu, puis les mains touchent le sol, les bras plient et la poitrine glisse.
## Renvoie, t secondes après l'impulsion : inclinaison du corps (rad), hauteur du bassin, puis dans l'axe du corps incliné
## (avant, vers la tête, côté fort) la main forte, l'autre main, le pied fort et l'autre pied, en mètres depuis le bassin.
const PLONGEON := [ # t, inclinaison en degrés, main forte, autre main, pied fort, autre pied
	[0.00, 16.0, Vector3(-0.28, 0.66, 0.48), Vector3(0.38, 0.58, -0.28), Vector3(0.24, -0.66, 0.12), Vector3(-0.14, -0.90, -0.10)],
	[0.12, 30.0, Vector3(-0.30, 0.84, 0.46), Vector3(0.42, 0.62, -0.30), Vector3(0.10, -0.68, 0.13), Vector3(-0.24, -0.88, -0.10)],
	[0.21, 43.0, Vector3(0.06, 1.05, 0.40), Vector3(0.34, 0.42, -0.36), Vector3(-0.10, -0.72, 0.13), Vector3(-0.28, -0.84, -0.10)],
	[0.28, 52.0, Vector3(0.44, 0.94, 0.32), Vector3(0.22, 0.30, -0.36), Vector3(-0.20, -0.74, 0.13), Vector3(-0.30, -0.82, -0.10)],
	[0.40, 66.0, Vector3(0.58, 0.62, 0.14), Vector3(0.40, 0.46, -0.32), Vector3(-0.30, -0.72, 0.13), Vector3(-0.32, -0.78, -0.11)],
	[0.58, 80.0, Vector3(0.52, 0.74, 0.28), Vector3(0.52, 0.72, -0.28), Vector3(-0.38, -0.64, 0.13), Vector3(-0.36, -0.70, -0.12)],
	[0.76, 90.0, Vector3(0.12, 0.66, 0.32), Vector3(0.12, 0.64, -0.32), Vector3(-0.46, -0.52, 0.13), Vector3(-0.42, -0.58, -0.12)],
	[1.00, 90.0, Vector3(0.11, 0.42, 0.34), Vector3(0.11, 0.40, -0.34), Vector3(-0.42, -0.56, 0.13), Vector3(-0.40, -0.60, -0.12)],
	[1.22, 90.0, Vector3(0.11, 0.38, 0.34), Vector3(0.11, 0.36, -0.34), Vector3(-0.30, -0.66, 0.13), Vector3(-0.28, -0.70, -0.12)],
]
const BASSIN := 0.93 ## hauteur du bassin debout, pour une taille de 1
const COUCHE := 0.16 ## hauteur du bassin allongé sur le ventre
static func hauteur_plongeon(t: float) -> float:
	return maxf(COUCHE, BASSIN - 0.05 + 2.6 * t - 4.905 * t * t)

## Se relever : part de la dernière image du plongeon. k de 0 à 1 ; mains et pieds sont donnés dans la salle, depuis l'aplomb du bassin.
const RELEVER := [ # k, inclinaison, bassin, main forte, autre main, pied fort, autre pied (avant, hauteur, côté fort)
	[0.00, 90.0, 0.16, Vector3(0.38, 0.05, 0.34), Vector3(0.36, 0.05, -0.34), Vector3(-0.66, 0.46, 0.13), Vector3(-0.70, 0.44, -0.12)],
	[0.24, 74.0, 0.38, Vector3(0.52, 0.04, 0.30), Vector3(0.50, 0.04, -0.30), Vector3(-0.42, 0.14, 0.14), Vector3(-0.66, 0.08, -0.12)],
	[0.46, 56.0, 0.52, Vector3(0.56, 0.05, 0.28), Vector3(0.52, 0.06, -0.28), Vector3(0.04, 0.02, 0.16), Vector3(-0.56, 0.05, -0.12)],
	[0.70, 34.0, 0.70, Vector3(0.40, 0.55, 0.26), Vector3(0.36, 0.60, -0.26), Vector3(0.12, 0.00, 0.14), Vector3(-0.36, 0.05, -0.12)],
	[1.00, 0.0, 0.93, Vector3(0.12, 0.95, 0.26), Vector3(0.12, 0.95, -0.26), Vector3(0.06, 0.00, 0.12), Vector3(-0.06, 0.00, -0.12)],
]
static func _entre(l: Array, t: float) -> Array:
	var i := 0
	while i < l.size() - 2 and t > l[i + 1][0]:
		i += 1
	var u := clampf((t - l[i][0]) / (l[i + 1][0] - l[i][0]), 0.0, 1.0)
	var r := []
	for j in l[i].size():
		r.append(lerp(l[i][j], l[i + 1][j], u))
	return r

## Corps du pivot, tir puis relevé, dans la salle : [inclinaison (rad), hauteur du bassin, main forte, autre main, pied fort, autre pied].
static func corps_plongeon(t: float) -> Array:
	var l := _entre(PLONGEON, t)
	var a := deg_to_rad(l[1])
	var h := hauteur_plongeon(t)
	var r := [a, h]
	for j in range(2, 6):
		var v: Vector3 = l[j]
		r.append(Vector3(v.x * cos(a) + v.y * sin(a), maxf(0.04, h - v.x * sin(a) + v.y * cos(a)), v.z))
	return r
static func corps_relever(k: float) -> Array:
	var l := _entre(RELEVER, k)
	return [deg_to_rad(l[1]), l[2], l[3], l[4], l[5], l[6]]

## Position de la main tireuse dans le repère du joueur (z positif : côté du bras fort), q = avancement de 0 à 1.
static func main_tir(g: Geste, q: float) -> Vector3:
	var rr := g.rel
	if classique(g):
		var c := chaine(temps_chaine(g, q))
		return c[4] + c[0] * BRAS + c[1] * AVANT_BRAS
	if monte(g): # même montée de bras que le tir classique, puis la frappe propre au geste
		var arme := chaine(ARME)
		var w: Vector3 = arme[4] + arme[0] * BRAS + arme[1] * AVANT_BRAS
		if q < rr * 0.5:
			var c := chaine(temps_chaine(g, q))
			return c[4] + c[0] * BRAS + c[1] * AVANT_BRAS
		return _frappe(g, w, q)
	if q < rr * 0.55:
		return Vector3(0.2, 1.25, 0.25).lerp(g.w, smoothstep(0.0, 1.0, q / (rr * 0.36)))
	return _frappe(g, g.w, q)

static func _frappe(g: Geste, w: Vector3, q: float) -> Vector3:
	var rr := g.rel
	if q < rr:
		var a := maxf(0.0, (q - rr * 0.55) / (rr * 0.45))
		if g.whip:
			a = smoothstep(0.0, 1.0, (a - 0.5) / 0.5)
		elif g.fake > 0.0:
			var fq := (g.fake - rr * 0.55) / (rr * 0.45)
			a = 0.72 * smoothstep(0.0, 1.0, a / fq) if a < fq else lerpf(0.72, 1.0, smoothstep(0.0, 1.0, (a - fq) / (1.0 - fq)))
		else:
			a = a * a
		var c := _coude(g, w)
		var b1 := 1.0 - a
		return w * (b1 * b1) + c * (2.0 * a * b1) + g.r * (a * a)
	# la main garde une partie de sa vitesse au lâcher, puis ralentit en accompagnant le ballon : tangente continue, arrêt en douceur
	var u := clampf((q - rr) / (1.0 - rr), 0.0, 1.0)
	var elan := ((g.r - _coude(g, w)).normalized() * SUITE * (1.0 - rr) * g.dur).limit_length(1.6)
	var u2 := u * u
	return g.r + (g.f - g.r) * (u2 * (3.0 - 2.0 * u)) + elan * (u * (1.0 - u) * (1.0 - u))
const SUITE := 8.0 ## vitesse de la main juste après le lâcher, en m/s

## Point de contrôle de la frappe : le coude part devant, la main passe à l'extérieur de l'épaule ; tir désaxé : au-dessus de la tête.
static func _coude(g: Geste, w: Vector3) -> Vector3:
	var m := (w + g.r) * 0.5
	return Vector3(m.x - 0.05, m.y + 0.42, m.z) if g.r.z < 0.0 else Vector3(m.x - 0.05, m.y - 0.1, maxf(w.z, g.r.z) + 0.34)
