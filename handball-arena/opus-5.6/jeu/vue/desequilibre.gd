class_name Desequilibre
## Ce que la vue ajoute au corps d'un joueur bousculé (Chocs) : le buste part dans le sens de la poussée, le corps le suit, un pied s'écarte pour le rattraper,
## puis tout revient d'aplomb. Et le défenseur qui pousse, tire ou ceinture engage son buste dans le geste. La chute, elle, suit les clés de Chocs.
## Tout se calcule d'après l'instantané, sans mémoire : le ralenti redonne exactement ce qui s'est passé.
## Repère du squelette : +z vers l'avant, +x à gauche.

const I = preload("res://vue/instantane.gd")
const BUSTE := [0.0, 9.0, 17.0, 25.0]  ## inclinaison du buste (degrés), selon la force
const CORPS := [0.0, 4.0, 8.0, 13.0]   ## puis du corps entier, autour des appuis
const PLI := [0.0, 0.02, 0.045, 0.08]  ## bassin plus bas (m)
const PAS := [0.0, 0.07, 0.14, 0.20]   ## écart du pied de rattrapage (m)
const TORSION := [0.0, 8.0, 15.0, 22.0]

class Etat:
	var axe := Vector3.ZERO    ## sens de la poussée, vu par le joueur
	var buste := Vector3.ZERO  ## tangage, lacet, roulis à ajouter (rad)
	var bascule := 0.0         ## inclinaison du corps entier (rad)
	var pli := 0.0
	var pas := 0.0             ## avancée du pied de rattrapage, 0 à 1
	var ecart := 0.0           ## son écart (m)

static func _l(f: PackedFloat32Array, g: PackedFloat32Array, k: int, a: float) -> float:
	return lerpf(f[k], g[k], a) if f[k] > 0.0 else g[k] * a if g[k] > 0.0 else 0.0

## Rien à ajouter : null.
static func etat(f: PackedFloat32Array, g: PackedFloat32Array, o: int, a: float, cap: float) -> Etat:
	var t := _l(f, g, o + I.CH_T, a); var ge := _l(f, g, o + I.GE_T, a)
	if t <= 0.0 and ge <= 0.0: return null
	var e := Etat.new()
	if t > 0.0:
		var n := int(g[o + I.CH_F])
		var d: float = Chocs.REGLAGE.duree[n]
		var l := Vector2(g[o + I.CH_X], g[o + I.CH_Z]).rotated(-cap) # devant, à droite
		e.axe = Vector3(-l.y, 0.0, l.x)
		var vif := smoothstep(0.0, 0.11, t) * (1.0 - smoothstep(0.30 * d, 0.80 * d, t)) - 0.16 * smoothstep(0.62 * d, 0.80 * d, t) * (1.0 - smoothstep(0.84 * d, d, t)) # le buste part d'abord, puis se redresse un peu trop
		var suit := smoothstep(0.03, 0.34 * d, t) * (1.0 - smoothstep(0.44 * d, 0.92 * d, t))
		if int(g[o + I.ACTION]) == Joueur.CHUTE: # la chute prend le relais
			var r := 1.0 - smoothstep(0.0, 0.22, lerpf(f[o + I.AT] if int(f[o + I.ACTION]) == Joueur.CHUTE else 0.0, g[o + I.AT], a))
			vif *= r; suit *= r
		var b := deg_to_rad(BUSTE[n]) * vif
		var cote := g[o + I.CH_COTE] # 1 : touché à droite
		var tord := -cote if int(g[o + I.CH_G]) == Chocs.TIRE else cote * (1.0 - absf(l.x) * 0.6) # épaule tirée en arrière, ou poussée devant
		e.buste = Vector3(b * l.x, deg_to_rad(TORSION[n]) * tord * vif, b * l.y)
		e.bascule = deg_to_rad(CORPS[n]) * suit; e.pli = PLI[n] * suit
		e.pas = smoothstep(0.06, 0.30 * d, t) * (1.0 - smoothstep(0.60 * d, d, t)); e.ecart = PAS[n]
	if ge > 0.0:
		var k: float = Chocs.geste(ge, int(g[o + I.GE])) * [0.0, 0.5, 1.0, 1.0][int(g[o + I.GE_F])]
		match int(g[o + I.GE]):
			Chocs.POUSSE: e.buste.x += 0.26 * k; e.pli += 0.03 * k
			Chocs.TIRE: e.buste.x += lerpf(0.24, -0.20, smoothstep(0.12, 0.40, ge)) * k; e.pli += 0.05 * k # il tend le bras, puis se rejette en arrière
			Chocs.CEINTURE: e.buste.x += 0.36 * k; e.pli += 0.11 * k
	return e

## Rotation du corps entier autour de ses appuis, dans le repère du squelette.
static func rotation(e: Etat) -> Transform3D:
	var axe := Vector3(e.axe.z, 0.0, -e.axe.x)
	return Transform3D(Basis(axe.normalized(), e.bascule), Vector3.ZERO) if e.bascule > 0.0005 and axe.length() > 0.01 else Transform3D.IDENTITY

## Le pied du côté où il part s'écarte pour repasser sous le corps ; il se lève pour se déplacer, il ne glisse pas.
static func rattraper(e: Etat, jambes: Array) -> void:
	if e.pas <= 0.0: return
	var i := 0 if e.axe.x > 0.0 else 1
	if absf(e.axe.x) < 0.35: i = 0 if ((jambes[0][0] as Vector3).z > (jambes[1][0] as Vector3).z) == (e.axe.z > 0.0) else 1 # poussé droit devant ou derrière : le pied le plus avancé dans ce sens
	jambes[i][0] = (jambes[i][0] as Vector3) + e.axe * e.ecart * e.pas + Vector3(0.0, 0.05 * sin(PI * e.pas), 0.0)

## Pieds d'une chute : tangence exacte au sol quelle que soit la pointe. corps : Chocs.corps ; w : part de la chute.
static func pieds(p: Personnage, corps: Array, jambes: Array, w: float) -> void:
	for i in 2:
		var v: Vector4 = corps[5] if (i == 0) == p.lefty else corps[4]
		var cote := 1.0 if i == 0 else -1.0
		var rep := p.sk.get_bone_global_rest(p.b["L Foot" if i == 0 else "R Foot"])
		var tourne := Basis(Vector3.RIGHT, v.w)
		var bas := 0.0
		for e: Vector3 in Personnage.SEMELLE: bas = minf(bas, (tourne * e).y)
		var cheville := Vector3(cote * absf(v.z), maxf(v.y - bas, 0.055), v.x)
		jambes[i][0] = (jambes[i][0] as Vector3).lerp(cheville, w)
		jambes[i][1] = (jambes[i][1] as Quaternion).slerp((Basis(Vector3.UP, 0.16 * cote) * tourne * rep.basis).get_rotation_quaternion(), w)

## Part de la chute dans la pose : elle entre et sort sans à-coup.
static func poids(t: float) -> float:
	return smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(Chocs.FIN - 0.16, Chocs.FIN, t))
