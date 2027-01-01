class_name Visage extends RefCounted
## Expression d'un visage : regard, paupières, sourcils, joues, lèvres et mâchoire. Les têtes ont déjà tous ces os ; rien d'autre ne les anime.
## Tout se déduit de deux instantanés et de l'heure qu'ils portent : un ralenti ou une rediffusion remontre donc les mêmes expressions, à sa vitesse.
## Chacun a son visage au repos, son rythme de clignement et sa façon de réagir ; au même instant, deux joueurs ne font jamais la même tête.

const I = preload("res://vue/instantane.gd")

static var permis := true      ## faux en image « Très légère » (Allege)
## Hauteur de la tête dans l'image : en dessous de PETIT, le visage reste au repos ; au-dessus de GRAND, l'expression est entière. La caméra du match est à 0,021.
const PETIT := 0.023
const GRAND := 0.029

## Mouvements du visage, dosés de 0 à 1.
enum { FRONCE, HAUSSE, PEINE, PLISSE, CLOS, SOURIT, TOMBE, DENTS_H, DENTS_B, PINCE, SOUFFLE, ETIRE, OUVRE, NB }
## Déplacement des os, en millimètres : vers l'extérieur du visage, vers le haut, vers l'avant. Les os pairs sont décrits une fois.
const GESTES := {
	FRONCE: {"InnerEyebrow": Vector3(-6.0, -8.5, 2.5), "OuterEyebrow": Vector3(-2.0, -2.5, 0.5), "MMiddleEyebrow": Vector3(0, -7.0, 2.0)},
	HAUSSE: {"InnerEyebrow": Vector3(0, 6.0, 0), "OuterEyebrow": Vector3(0, 6.5, 0), "MMiddleEyebrow": Vector3(0, 4.0, 0)},
	PEINE: {"InnerEyebrow": Vector3(-3.0, 8.0, 1.0), "OuterEyebrow": Vector3(0, -3.5, 0), "MMiddleEyebrow": Vector3(0, 3.5, 1.0)},
	PLISSE: {"Cheek": Vector3(0, 6.5, 2.0), "OuterEyebrow": Vector3(0, -2.5, 0)},
	SOURIT: {"MouthCorner": Vector3(11.0, 10.0, -6.0), "Cheek": Vector3(1.5, 7.0, 4.0), "Caninus": Vector3(4.5, 4.5, 1.0), "Upperlip": Vector3(3.0, 1.5, -1.5), "MUpperLip": Vector3(0, 0.5, -1.5), "MouthBottom": Vector3(4.5, 1.5, -2.0), "MBottomLip": Vector3(0, -0.5, -1.5)},
	TOMBE: {"MouthCorner": Vector3(0.5, -5.5, -0.5), "Caninus": Vector3(0, -1.5, 0), "MouthBottom": Vector3(0.5, -1.0, 0), "MBottomLip": Vector3(0, 1.5, 1.0)},
	DENTS_H: {"MUpperLip": Vector3(0, 4.5, 0.5), "Upperlip": Vector3(0.5, 4.5, 0.5), "Caninus": Vector3(0.5, 4.0, 1.0), "MNose": Vector3(0, 1.0, 0)},
	DENTS_B: {"MBottomLip": Vector3(0, -5.0, 0.5), "MouthBottom": Vector3(1.0, -4.5, 0)},
	PINCE: {"MUpperLip": Vector3(0, -1.0, -2.0), "Upperlip": Vector3(0, -1.0, -2.0), "MBottomLip": Vector3(0, 1.2, -2.0), "MouthBottom": Vector3(0, 1.0, -1.5), "MouthCorner": Vector3(1.0, -0.5, -0.5)},
	SOUFFLE: {"MouthCorner": Vector3(-15.0, 0.5, 7.0), "Upperlip": Vector3(-5.0, 0.5, 7.0), "MUpperLip": Vector3(0, 1.0, 8.0), "MBottomLip": Vector3(0, -1.0, 8.0), "MouthBottom": Vector3(-5.0, -0.5, 7.0), "Masseter": Vector3(14.0, 0, 6.0), "Caninus": Vector3(1.0, -1.0, 4.0), "Cheek": Vector3(2.0, -2.0, 3.0)},
	ETIRE: {"MouthCorner": Vector3(7.0, -1.5, -3.0), "Caninus": Vector3(1.5, 0.5, 0), "MouthBottom": Vector3(3.0, -1.5, -1.0), "Upperlip": Vector3(1.5, 0.5, -0.5)},
}
const MACHOIRE := 20.0  ## degrés, bouche grande ouverte
## Œil fermé. La paupière du haut glisse devant le globe (mm) en se redressant (degrés) : si elle tournait seulement avec lui, elle regarderait le sol et resterait dans l'ombre. Celle du bas monte à peine.
const HAUT := [-10.0, Vector3(0, -16.0, 5.5)]
const BAS := [-18.0, Vector3(0, 0, 1.0)]
const SUIT := 46.0      ## degrés d'œil qui valent une paupière entière
const OEIL := [deg_to_rad(28.0), deg_to_rad(20.0)] ## débattement de l'œil : de côté, en hauteur
const VIF := 10.0       ## rad/s : un œil ne saute pas plus vite

## Expressions : part de chaque mouvement à pleine intensité.
const EXPRESSIONS := {
	effort = {FRONCE: 0.65, PLISSE: 0.65, DENTS_H: 0.50, DENTS_B: 0.60, ETIRE: 0.60, CLOS: 0.10},
	expire = {FRONCE: 0.55, PLISSE: 0.45, OUVRE: 0.38, SOUFFLE: 0.25, CLOS: 0.08}, # l'autre façon de fournir un effort : il souffle
	joie = {SOURIT: 1.0, PLISSE: 0.50, HAUSSE: 0.15, DENTS_H: 0.20, OUVRE: 0.14},
	crie_sa_joie = {SOURIT: 0.75, PLISSE: 0.65, FRONCE: 0.20, DENTS_H: 0.35, OUVRE: 0.62},
	peine = {PEINE: 0.85, TOMBE: 0.70, CLOS: 0.22, PINCE: 0.20},
	rage = {FRONCE: 0.70, PINCE: 0.75, TOMBE: 0.35, PLISSE: 0.25},
	souffle = {PEINE: 0.50, SOUFFLE: 0.55, OUVRE: 0.14, CLOS: 0.28},
	douleur = {FRONCE: 1.0, PLISSE: 1.0, CLOS: 0.36, DENTS_H: 0.85, DENTS_B: 0.70, ETIRE: 1.0, OUVRE: 0.05},
	guette = {FRONCE: 0.34, PINCE: 0.30, PLISSE: 0.18},
	appelle = {HAUSSE: 0.30, OUVRE: 0.72, DENTS_B: 0.25, SOUFFLE: 0.12},
	siffle = {SOUFFLE: 1.0, HAUSSE: 0.20, PINCE: 0.15},
	severe = {FRONCE: 0.40, PINCE: 0.40, TOMBE: 0.15},
	halete = {OUVRE: 0.24, DENTS_B: 0.12, HAUSSE: 0.08},
}

var impose := {}               ## expressions voulues par un script de contrôle : nom vers intensité
var part := 0.0                ## 0 : trop loin, visage au repos ; 1 : expression entière
var forces := {}               ## expressions montrées à cette image, pour les tests
var dose := PackedFloat32Array() ## mouvements affichés
var yeux := Vector2.ZERO       ## regard dans la tête (rad) : lacet, tangage
var clin := 0.0                ## clignement en cours, 0 à 1

var _sk: Skeleton3D
var _tete: int
var _id := 0
var _role := 0
var _os: Array[int] = []       ## os déplacés
var _repos := PackedVector3Array()
var _dep: Array[PackedVector3Array] = [] ## par mouvement : déplacement de chacun, dans le repère de son parent
var _tourne := {}              ## os qui tournent : mâchoire, yeux, paupières
var _droite := Quaternion.IDENTITY ## tête droite, au repos
var _face := PackedFloat32Array() ## visage au repos de cette personne
var _cote := 0.0               ## un côté réagit un peu plus que l'autre
var _vu := -1.0                ## heure de la simulation à l'image précédente
var _pose := false             ## des os ne sont plus au repos

static func _h(x: float) -> float: return Regles.hash1(x)

func construire(sk: Skeleton3D, noms: Dictionary, id: int, role: int) -> void:
	_sk = sk; _id = id; _role = role; _tete = noms["Bip01 Head"]
	var tete := sk.get_bone_global_rest(_tete)
	_droite = tete.basis.get_rotation_quaternion()
	var place := {}
	for g in GESTES:
		for n: String in GESTES[g]:
			for c: String in ([""] if n.begins_with("M") and n != "MouthCorner" and n != "MouthBottom" and n != "Masseter" else ["L", "R"]):
				var i: int = noms["Bip01 " + c + n]
				if not place.has(i): place[i] = _os.size(); _os.append(i); _repos.append(sk.get_bone_rest(i).origin)
	_cote = (_h(id * 7.7 + 2.0) - 0.5) * 0.24
	for g in NB:
		var l := PackedVector3Array(); l.resize(_os.size())
		for n: String in GESTES.get(g, {}):
			for c: String in ["", "L", "R"]:
				var nom := "Bip01 " + c + n
				if not noms.has(nom) or not place.has(noms[nom]): continue
				var v: Vector3 = GESTES[g][n] * 0.001
				var s := 1.0 if c == "L" else -1.0 if c == "R" else 0.0
				if s != 0.0: v = Vector3(v.x * s, v.y, v.z) * (1.0 + s * _cote)
				l[place[noms[nom]]] = sk.get_bone_global_rest(sk.get_bone_parent(noms[nom])).basis.inverse() * v
		_dep.append(l)
	for n: String in ["MJaw", "LEye", "REye", "LEyeBlinkTop", "REyeBlinkTop", "LEyeBlinkBottom", "REyeBlinkBottom"]:
		var i: int = noms["Bip01 " + n]
		var r := sk.get_bone_rest(i); var autour := r.origin # la paupière tourne autour de son œil
		if "Blink" in n: autour = sk.get_bone_rest(noms["Bip01 " + n[0] + "Eye"]).origin
		_tourne[n] = [i, r, autour]
	dose.resize(NB); _face.resize(NB)
	_face[CLOS] = lerpf(0.05, 0.19, _h(id * 3.1 + 0.4)); _face[FRONCE] = 0.20 * _h(id * 5.3 + 1.1); _face[HAUSSE] = 0.14 * _h(id * 2.9 + 4.2)
	_face[TOMBE] = 0.16 * _h(id * 4.7 + 0.9); _face[OUVRE] = 0.035 * _h(id * 6.1 + 3.3); _face[PINCE] = 0.18 * _h(id * 8.3 + 5.1)

## Part de l'image qu'occupe la tête, ramenée entre 0 (trop loin) et 1.
func _proche(p: Node3D) -> float:
	if not permis or not p.is_visible_in_tree(): return 0.0
	var cam := p.get_viewport().get_camera_3d()
	if cam == null: return 0.0
	var v := p.global_position + Vector3(0, 1.6, 0) - cam.global_position
	if v.dot(cam.global_basis.z) > 0.0: return 0.0 # derrière la caméra
	return smoothstep(PETIT, GRAND, 0.125 / (maxf(0.1, v.length()) * tan(deg_to_rad(cam.fov * 0.5))))

## Met le visage à l'image, une fois la tête posée. f et g : deux instantanés, a : position entre les deux.
func maj(p: Node3D, f: PackedFloat32Array, g: PackedFloat32Array, o: int, a: float) -> void:
	part = _proche(p)
	if part <= 0.0:
		if _pose: _reposer()
		return
	var t := lerpf(f[I.TEMPS], g[I.TEMPS], a) if g[I.TEMPS] - f[I.TEMPS] < 0.1 else g[I.TEMPS]
	var dt := t - _vu
	var coupe := _vu < 0.0 or dt < 0.0 or dt > 0.25 # autre moment du film, ou visage qu'on ne montrait pas : rien à raccorder
	_vu = t
	forces = _humeur(f, g, o, a, t) if impose.is_empty() else impose
	var but := _face.duplicate()
	for n: String in forces:
		var w: float = forces[n]
		if w > 0.003 and EXPRESSIONS.has(n):
			var e: Dictionary = EXPRESSIONS[n]
			for m: int in e: but[m] += e[m] * w
	for m in NB:
		but[m] = minf(but[m], 1.0)
		dose[m] = but[m] if coupe else dose[m] + (but[m] - dose[m]) * (1.0 - exp(-dt * (16.0 if m == OUVRE else 11.0)))
	_regarder(p, f, g, o, a, t, dt, coupe)
	clin = impose.get("clin", 0.0) if not impose.is_empty() else cligner(t)
	_poser()

# ---------- ce que ressent le joueur
## Monte en douceur de a à b, tient, puis s'efface de c à d.
static func _vague(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))

func _humeur(f: PackedFloat32Array, g: PackedFloat32Array, o: int, a: float, t: float) -> Dictionary:
	var r := {}
	var act := int(g[o + I.ACTION]); var td := lerpf(f[o + I.AT], g[o + I.AT], a) if int(f[o + I.ACTION]) == act else g[o + I.AT]
	var q := td / maxf(0.01, g[o + I.AD])
	var vite := Vector2(g[o + I.VX], g[o + I.VZ]).length()
	if _id >= 14: return _arbitrer(g, o, t)
	var gout := _h(_id * 9.1 + floorf(t * 0.31)) # change toutes les trois secondes : deux gestes de suite ne se ressemblent pas
	# contact subi, chute : la douleur monte d'un coup et passe lentement
	var mal := 0.0
	var ch := lerpf(f[o + I.CH_T], g[o + I.CH_T], a) if f[o + I.CH_T] > 0.0 and g[o + I.CH_T] > f[o + I.CH_T] else g[o + I.CH_T]
	if ch > 0.0: mal = [0.0, 0.28, 0.62, 0.95][int(g[o + I.CH_F])] * _vague(ch, 0.02, 0.16, 0.35, 1.1)
	if act == Joueur.CHUTE: mal = maxf(mal, lerpf(0.55, 1.0, _vague(td, 0.30, 0.55, 0.9, 1.6)) * (1.0 - 0.75 * smoothstep(1.5, 2.5, td)))
	mal *= lerpf(0.75, 1.0, _h(_id * 2.3 + 8.0))
	# effort : tir, saut, duel, contre, parade, geste de défense, sprint
	var dur := 0.0
	match act:
		Joueur.TIR: dur = 0.95 * smoothstep(0.05, 0.40, q) * (1.0 - smoothstep(0.70, 1.0, q))
		Joueur.DUEL: dur = 0.50 * smoothstep(0.0, 0.25, q) * (1.0 - smoothstep(0.8, 1.0, q))
		Joueur.CONTRE: dur = 0.75 * smoothstep(0.0, 0.25, q) * (1.0 - smoothstep(0.75, 1.0, q))
		Joueur.PARADE: dur = 0.85 * smoothstep(0.0, 0.15, q)
		Joueur.PASSE: dur = 0.18
		Joueur.RELEVE: dur = 0.35 * (1.0 - q)
	if _role == 0: dur = maxf(dur, 0.85 * lerpf(f[o + I.P_T], g[o + I.P_T], a))
	elif g[o + I.Y] > 0.05 and act != Joueur.CHUTE: dur = maxf(dur, 0.45)
	if g[o + I.GE_T] > 0.0: dur = maxf(dur, 0.60 * _vague(g[o + I.GE_T], 0.0, 0.10, 0.35, 0.7))
	dur = maxf(dur, 0.22 * smoothstep(5.2, 7.5, vite))
	# ce qui vient de se passer : chacun le comprend à son heure, et le montre à sa façon
	var joie := 0.0; var depit := 0.0; var fait := int(g[I.FAIT])
	var cri := 0.5; var style := 0.0
	if fait > 0:
		var de := g[I.FAIT_S]; var x := _h(de * 91.0 + _id * 3.7); var y := _h(de * 53.0 + _id * 5.9); style = _h(de * 37.0 + _id * 7.3)
		var age: float = g[I.FAIT_T] - (1.0 - a) * (g[I.TEMPS] - f[I.TEMPS]) if g[I.TEMPS] - f[I.TEMPS] < 0.1 else g[I.FAIT_T]
		var bon := int(g[I.FAIT_E]) == int(_id >= 7); var tireur := int(g[I.FAIT_J]) == _id; var gardien := int(g[I.FAIT_G]) == _id
		var tard := 0.04 + 0.14 * x if tireur or gardien else 0.12 + 0.42 * x # le ralenti d'un but commence 0,9 s après lui
		if fait == I.UN_BUT:
			if bon: joie = (1.0 if tireur else lerpf(0.35, 0.90, y)) * _vague(age, tard, tard + 0.38, 2.2 + 1.6 * y, 4.4 + 1.8 * x); cri = 0.85 if tireur else 0.9 * x
			else: depit = (0.95 if gardien else lerpf(0.30, 0.80, y)) * _vague(age, tard + 0.08, tard + 0.55, 2.6 + 1.8 * x, 5.2 + 1.5 * y)
		else: # arrêt, contre, poteau ou tir à côté : le tireur surtout s'en veut, et celui qui l'a arrêté savoure
			if tireur: depit = 0.90 * _vague(age, tard + 0.15, tard + 0.6, 1.5 + y, 2.9 + y)
			elif not bon: depit = 0.45 * y * _vague(age, tard + 0.2, tard + 0.9, 1.3, 2.4)
			elif gardien: joie = 0.85 * _vague(age, tard + 0.35, tard + 0.8, 1.7, 3.0); cri = 0.75
			elif fait != I.MANQUE: joie = 0.40 * y * _vague(age, tard + 0.3, tard + 0.9, 1.3, 2.4); cri = 0.2
	if g[o + I.HORS] > 0.5: depit = maxf(depit, 0.55); joie *= 0.3 # exclu
	# ce qui l'emporte
	joie *= 1.0 - mal; depit *= 1.0 - mal
	dur *= (1.0 - 0.85 * mal) * (1.0 - 0.75 * maxf(joie, depit))
	var pris := maxf(maxf(joie, depit), maxf(mal, dur))
	r.douleur = mal
	var bouche := smoothstep(0.35, 0.65, gout)
	r.effort = dur * (1.0 - bouche); r.expire = dur * bouche
	var hurle := smoothstep(0.45, 0.75, cri)
	r.crie_sa_joie = joie * hurle; r.joie = joie * (1.0 - hurle)
	r.peine = depit * (1.0 - smoothstep(0.36, 0.46, style)); r.souffle = depit * smoothstep(0.74, 0.84, style)
	r.rage = maxf(0.0, depit - r.peine - r.souffle)
	r.guette = (1.0 - pris) * (maxf(0.35, g[o + I.VEILLE]) if _role == 0 else 0.75 if g[o + I.POSTURE] > 0.5 else 0.45 if g[o + I.PORTE] > 0.5 else 0.10)
	# essoufflé : la bouche s'entrouvre avec la course, au rythme de sa respiration
	r.halete = (1.0 - 0.8 * pris) * lerpf(0.15, 1.0, smoothstep(1.5, 6.5, vite)) * (0.65 + 0.35 * sin(t * lerpf(3.6, 5.2, _h(_id * 1.9)) + _id * 2.1))
	# il annonce l'enclenchement : deux mots, la bouche suit les syllabes
	var c := g[o + I.CRIE]
	if c > 0.0:
		var e := I.CRI - c
		var voix := _vague(e, 0.0, 0.10, 0.85, 1.05) * (0.58 + 0.42 * sin(e * 21.0 - 0.6))
		r.appelle = voix; r.guette *= 0.3; r.halete = 0.0
	return r

## L'arbitre gonfle les joues quand il siffle ; il garde un visage fermé quand il sanctionne.
func _arbitrer(g: PackedFloat32Array, o: int, t: float) -> Dictionary:
	var sig := int(g[o + I.SIGNE]); var s := 0.0; var b := g[I.BALLON]; var autre := (29 - _id) * I.N
	if g[I.SIFFLE] >= 0.0: # un seul des deux, sauf s'ils sont aussi près l'un que l'autre
		var qui := int(g[I.SIFFLEUR])
		s = _vague(g[I.SIFFLE], 0.0, 0.13, 0.32, 0.60) * (float(qui == _id) if qui >= 0 else smoothstep(-1.2, 1.2, absf(g[autre + I.X] - b) - absf(g[o + I.X] - b)))
	return {siffle = s, severe = (1.0 - s) * (0.85 if sig >= Regles.DEUX_JOUEUR or sig == Regles.TEMPS else 0.25), halete = 0.35 * (1.0 - s) * smoothstep(2.0, 5.0, Vector2(g[o + I.VX], g[o + I.VZ]).length()) * (0.6 + 0.4 * sin(t * 4.1 + _id))}

# ---------- yeux
## Paupières à l'instant t : un clignement toutes les deux à six secondes, parfois deux de suite. Ne dépend que de l'heure et de la personne.
func cligner(t: float) -> float:
	var pas := lerpf(2.9, 4.7, _h(_id * 4.3 + 6.0)); var x := t / pas + _h(_id * 1.3) * 7.0
	var n := floorf(x); var h := _h(n * 1.7 + _id * 11.3)
	var e := (x - n - 0.72 * h) * pas
	var c := _clin(e)
	return maxf(c, _clin(e - 0.30)) if _h(n * 2.9 + _id * 6.7) < 0.16 else c
static func _clin(e: float) -> float: # elle tombe vite et remonte deux fois moins vite
	return smoothstep(0.0, 0.07, e) * (1.0 - smoothstep(0.10, 0.25, e)) if e > 0.0 and e < 0.25 else 0.0

## Les yeux vont au point fixé avant la tête, puis reviennent à mesure qu'elle se tourne. Par instants ils se posent un peu à côté.
func _regarder(p: Node3D, f: PackedFloat32Array, g: PackedFloat32Array, o: int, a: float, t: float, dt: float, coupe: bool) -> void:
	var tete := _sk.get_bone_global_pose(_tete)
	var vers := Vector3(lerpf(f[o + I.R_X], g[o + I.R_X], a), lerpf(f[o + I.R_Y], g[o + I.R_Y], a), lerpf(f[o + I.R_Z], g[o + I.R_Z], a))
	var v := _droite * (tete.affine_inverse() * (p.to_local(vers)) - Vector3(_tourne.LEye[2].x, _tourne.LEye[2].y, 0.0)) # vu de la tête, redressée
	var l := Vector2(atan2(v.x, v.z), atan2(v.y, Vector2(v.x, v.z).length()))
	var k := 1.0 - smoothstep(1.2, 1.9, absf(l.x)) # dans son dos : il regarde devant lui
	var n := floorf(t * 1.15 + _h(_id * 2.7) * 5.0)
	var but := Vector2(clampf(l.x * k + (_h(n * 1.3 + _id) - 0.5) * 0.10, -OEIL[0], OEIL[0]), clampf(l.y * k + (_h(n * 2.1 + _id) - 0.5) * 0.05, -OEIL[1], OEIL[1]))
	yeux = but if coupe else yeux + ((but - yeux) * (1.0 - exp(-dt * 26.0))).limit_length(VIF * dt)

# ---------- os
func _poser() -> void:
	_pose = true
	var n := _os.size(); var l := _repos.duplicate()
	for m in NB:
		var w := dose[m] * part
		if w > 0.003 and GESTES.has(m):
			var d := _dep[m]
			for i in n: l[i] += d[i] * w
	for i in n: _sk.set_bone_pose_position(_os[i], l[i])
	_tourner("MJaw", deg_to_rad(MACHOIRE) * dose[OUVRE] * part)
	var bas := -yeux.y / deg_to_rad(SUIT) # la paupière suit l'œil qui monte ou qui descend
	var haut := clampf(dose[CLOS] + 0.22 * dose[PLISSE] - 0.28 * dose[HAUSSE] + bas * (0.75 if bas > 0.0 else 0.5), -0.18, 0.9)
	haut = lerpf(haut, 1.0, clin) * part
	var dessous := lerpf(clampf(maxf(dose[CLOS] * 0.5, dose[PLISSE] * 0.75) - maxf(0.0, bas) * 0.6, -0.4, 1.0), 1.0, clin) * part
	var q := Quaternion(Vector3.UP, yeux.x * part) * Quaternion(Vector3.RIGHT, -yeux.y * part)
	for c: String in ["L", "R"]:
		var e: Array = _tourne[c + "Eye"]
		_sk.set_bone_pose_rotation(e[0], _droite.inverse() * q * _droite * (e[1] as Transform3D).basis.get_rotation_quaternion())
		_tourner(c + "EyeBlinkTop", deg_to_rad(HAUT[0]) * haut, HAUT[1] * haut)
		_tourner(c + "EyeBlinkBottom", deg_to_rad(BAS[0]) * dessous, BAS[1] * dessous)

## Penche un os autour de son pivot, vers le bas si l'angle est positif, et le déplace (mm).
func _tourner(nom: String, angle: float, glisse := Vector3.ZERO) -> void:
	var e: Array = _tourne[nom]; var r: Transform3D = e[1]; var inv := _droite.inverse()
	var q := Quaternion(inv * Vector3.RIGHT, angle)
	_sk.set_bone_pose_rotation(e[0], q * r.basis.get_rotation_quaternion())
	_sk.set_bone_pose_position(e[0], (e[2] as Vector3) + q * (r.origin - (e[2] as Vector3)) + inv * (glisse * 0.001))

func _reposer() -> void:
	for i in _os.size(): _sk.set_bone_pose_position(_os[i], _repos[i])
	for n in _tourne: _sk.reset_bone_pose(_tourne[n][0])
	_pose = false; _vu = -1.0; clin = 0.0; yeux = Vector2.ZERO; forces = {}
	dose.fill(0.0)
