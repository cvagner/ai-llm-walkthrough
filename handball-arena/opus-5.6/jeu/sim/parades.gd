class_name Parades
## Gestes du gardien : lequel choisir, pose du corps à chaque instant, poursuite d'un ballon qui le lobe.
## La pose est calculée ici, dans la simulation : les chocs avec le ballon et l'affichage lisent la même.
## Gestes décrits par T. Popowicz, « Goalkeeping, the first steps », et par le cahier « Handball » de mobilesport.ch (voir ECHANGES.md).

enum { AUCUN, DEUX_MAINS, UNE_MAIN, EXTENSION, BRAS_JAMBE, PIED_MAIN, GRAND_ECART, ETOILE, CORPS, REPLI, DETENTE, ELAN }
const CLES := ["", "deux-mains", "une-main", "extension", "bras-jambe", "pied-main", "grand-ecart", "etoile", "corps", "repli", "detente", "elan"]

## Où part un ballon repoussé, selon le geste : part au-dessus de la barre (choc en hauteur), part à côté du poteau (choc hors de l'axe) ; le reste revient devant.
const DESSUS := [0.03, 0.06, 0.08, 0.03, 0.0, 0.0, 0.0, 0.05, 0.0, 0.45, 0.45, 0.04]
const DEHORS := [0.03, 0.03, 0.05, 0.08, 0.06, 0.05, 0.06, 0.05, 0.02, 0.30, 0.30, 0.04] # au-delà, trop de renvois : chacun lance une montée de balle et sa longue passe à l'ailier

## Écart entre le corps et le ballon au moment du choc (m).
const ALLONGE := [0.0, 0.05, 0.68, 1.02, 0.58, 0.66, 0.92, 0.75, 0.0, 0.2, 0.2, 0.6]

# mesures du personnage affiché, pour une taille de 1 (tests/gardien.gd vérifie qu'elles collent)
const BRAS := 0.675          ## de l'épaule au creux de la main, bras tendu
const JAMBE := 0.812         ## de la hanche à la cheville, jambe tendue
const HANCHE := 0.855        ## hauteur des hanches en garde
const CHEVILLE := 0.104
const GARDE := [Vector3(-0.01, 0.0, -0.21), Vector3(0.03, 0.0, 0.25)] ## pieds en garde, gauche puis droit, dans le repère du joueur
const TANGAGE := 0.14        ## buste en garde
const BASSIN := 0.35         ## part du roulis prise par le bassin, le reste par la colonne
const RETOUR := 0.36         ## durée du retour en garde (s)
const VITE_MAIN := 0.20      ## chemin de la main en un pas, au plus (m) : 12 m/s
const VITE_PIED := 0.17

# ---------- squelette simplifié
## Repère du joueur : x vers l'avant, y vers le haut depuis ses pieds, z vers la droite. Le personnage affiché a x à gauche et z vers l'avant.
static func _l(v: Vector3) -> Vector3:
	return Vector3(v.z, v.y, -v.x)
static func ici(k: Joueur, v: Vector3) -> Vector3:
	var fx := cos(k.yaw); var fz := sin(k.yaw); var dx := v.x - k.x; var dz := v.z - k.z
	return Vector3(dx * fx + dz * fz, v.y - k.y, -dx * fz + dz * fx)
static func salle(k: Joueur, l: Vector3) -> Vector3:
	var fx := cos(k.yaw); var fz := sin(k.yaw)
	return Vector3(k.x + fx * l.x - fz * l.z, k.y + l.y, k.z + fz * l.x + fx * l.z)

## Colonne telle que l'affiche la vue : [taille, poitrine, orientation des épaules], dans le repère du joueur affiché.
static func colonne(k: Joueur) -> Array:
	var e := k.h * 1.0416
	var par := Basis.from_euler(Vector3(k.tronc.x, -k.tronc.y, k.tronc.z * (1.0 - BASSIN)) / 3.0)
	var r := Basis(Vector3(0, 0, 1), k.tronc.z * BASSIN)
	var v := Vector3(0, HANCHE * k.h - k.baisse, 0) + r * Vector3(0, 0.120, -0.002) * e
	r = par * r; v += r * Vector3(0, 0.153, -0.007) * e
	var taille := v
	r = par * r; v += r * Vector3(0, 0.153, -0.011) * e
	return [taille, v, par * r]
## Épaule du côté c (1 : droite) ; elle monte avec la main.
static func epaule(k: Joueur, c: float, col: Array, main_y: float) -> Vector3:
	var haut := clampf((main_y / k.h * 0.96 - 1.45) / 0.6, 0.0, 1.0)
	return _l(col[1] + col[2] * Vector3(-c * (0.215 - 0.012 * haut), 0.107 + 0.056 * haut, 0.0) * k.h * 1.0416)
## Le bras ne s'étire pas et la main reste devant l'épaule, comme à l'écran.
static func borner(k: Joueur, c: float, col: Array, m: Vector3) -> Vector3:
	var ep := epaule(k, c, col, m.y)
	var devant := _l(col[2] * Vector3(0, 0, 1))
	m += devant * maxf(0.0, 0.13 - (m - ep).dot(devant))
	return ep + (m - ep).limit_length(BRAS * k.h)

## Volumes du gardien que le ballon peut toucher : [centre dans la salle, rayon].
static func volumes(k: Joueur) -> Array:
	var col := colonne(k)
	var r := [[k.mg, 0.13], [k.md, 0.13], [salle(k, _l(col[1] + col[2] * Vector3(0, 0.0, 0.02))), 0.19], [salle(k, _l(col[0])), 0.18], [salle(k, _l(col[1] + col[2] * Vector3(0, 0.33, 0.05) * k.h)), 0.13]]
	for i in 2:
		var c := -1.0 if i == 0 else 1.0
		var m: Vector3 = k.mg if i == 0 else k.md
		r.append([(m + salle(k, epaule(k, c, col, m.y - k.y))) * 0.5, 0.10])
		var pied: Vector3 = salle(k, GARDE[i]).lerp(k.pieds[i], k.pj)
		var hanche := salle(k, Vector3(0.0, HANCHE * k.h - k.baisse, c * 0.1))
		r.append([pied + Vector3(0, 0.08, 0), 0.125])
		r.append([(pied + hanche) * 0.5, 0.12])
	return r

# ---------- choix du geste
## y : hauteur du ballon ; u : écart latéral ; dispo : temps entre la réaction et le ballon ; pres : tireur à bout portant.
static func choisir(s: Regles, y: float, u: float, dispo: float, pres: bool) -> int:
	if pres and y > 0.45 and s.rnd() < 0.62:
		return ETOILE
	if y > 1.30:
		if u < 0.42 and dispo > 0.05: return DEUX_MAINS
		return EXTENSION if u > 1.05 and s.rnd() < 0.6 else UNE_MAIN
	if u < 0.34:
		return CORPS
	if y > Regles.MI_HAUT:
		return EXTENSION if u > 0.95 or u > 0.65 and s.rnd() < 0.3 else BRAS_JAMBE
	if u > 0.95 or u > 0.6 and s.rnd() < 0.35:
		return GRAND_ECART
	return PIED_MAIN

## Lance un geste vers le point ou (dans la salle), de l'instant debut à l'instant fin. Il part de la pose du moment : jamais de saut.
static func engager(s: Regles, k: Joueur, geste: int, ou: Vector3, debut: float, fin: float, tenue := 0.55) -> void:
	if k.pt <= 0.01: k.tronc = Vector3(TANGAGE, 0.0, 0.0); k.baisse = 0.0
	if k.pj <= 0.01:
		for i in 2: k.pieds[i] = salle(k, GARDE[i])
	k.act = Joueur.PARADE; k.at = 0.0; k.sv_r = debut; k.sv_d = fin; k.ad = fin + tenue; k.sv_on = true; k.sv = ou
	k.geste = geste; k.lu = 0.0; k.lit = 0.0; k.sv_j = -1.0; k.suit = false; k.garde = false
	var z := ici(k, ou).z
	if absf(z) > 0.05 or k.gc == 0.0: k.gc = 1.0 if z >= 0.0 else -1.0
	k.but = Vector2(k.x, k.z); k.cap = k.yaw
	_partir(k)
	s.evt("parade:" + CLES[geste], k.team, k.id)

static func _partir(k: Joueur) -> void:
	k.de_tronc = k.tronc; k.de_baisse = k.baisse; k.de_mg = k.mg_l; k.de_md = k.md_l
	for i in 2: k.de_pieds[i] = k.pieds[i]; k.cale[i] = false

## Détente prévue pour être au plus haut quand le ballon arrive.
static func sauter(k: Joueur, v: float, au_plus_tot: float) -> void:
	k.sv_v = v; k.sv_j = maxf(au_plus_tot, k.sv_d - v / Regles.G)

# ---------- à chaque pas
static func en_vol(s: Regles) -> bool:
	return s.b.etat == Regles.B_VOL and s.b.kind == Regles.K_TIR

## Trompé, ou lobé : le temps qu'il lui faut pour comprendre, qu'il soit en garde ou déjà parti du mauvais côté.
static func comprendre(s: Regles, k: Joueur) -> void:
	if k.lu <= 0.0: return
	k.lu -= Regles.DT
	if k.lu <= 0.0 and en_vol(s): reprendre(s, k)

## Avant le déplacement : comprendre qu'on est trompé, sauter, suivre le ballon, se remettre en garde.
static func suivre(s: Regles, k: Joueur) -> void:
	var vole := en_vol(s)
	if k.sv_j >= 0.0 and k.at >= k.sv_j and k.y <= 0.02:
		var vol := 2.0 * k.sv_v / Regles.G; var v := Vector2(k.but.x - k.x, k.but.y - k.z) / vol # l'appel l'emmène là où il doit être
		v = v.limit_length(4.6); k.vx = v.x; k.vz = v.y
		k.sv_j = -1.0; k.vy = k.sv_v; k.y = 0.021
	if k.suit:
		var lobe := k.geste == REPLI or k.geste == DETENTE
		if vole and (lobe or k.at > k.sv_d - 0.10): # le bras va vers le ballon, et le suit quand il passe
			k.sv = Vector3(s.b.x + s.b.vx * 0.03, s.b.y + s.b.vy * 0.03, s.b.z + s.b.vz * 0.03) + k.manque
		if lobe and vole:
			k.ad = maxf(k.ad, k.at + RETOUR + 0.12)
			if k.sv_j < 0.0 and k.y <= 0.0 and (k.at > k.sv_d - 0.15 or ici(k, k.sv).x < 0.0): # passé au-dessus : il court derrière jusqu'à la ligne
				var fond := (1.0 if s.b.vx > 0.0 else -1.0) * (Regles.DL - 0.35)
				k.but = Vector2(clampf(s.b.x + s.b.vx * 0.15 + sin(k.yaw) * k.gc * 0.45, -absf(fond), absf(fond)), clampf(s.b.z + s.b.vz * 0.15 - cos(k.yaw) * k.gc * 0.45, -1.5, 1.5)) # le ballon du côté du bras tendu, pas sur la tête
		if not vole or k.at > k.sv_d + (1.0 if lobe else 0.12):
			k.ad = minf(k.ad, k.at + RETOUR + 0.22); k.suit = false
		var e := angle_difference(k.yaw, atan2(s.b.z - k.z, s.b.x - k.x)); var vu := 1.9 if lobe else 0.75 # lobé, il recule face au jeu et ne s'ouvre que de trois quarts
		if absf(e) > vu and Regles.d2(s.b.x - k.x, s.b.z - k.z) > 0.35: # il pivote du côté où le ballon passe, et le garde à la vue
			k.cap = k.yaw + (signf(e) if absf(e) < 2.4 else k.gc) * minf(absf(e) - vu, 0.07 if lobe else PI)
	if not k.garde and k.at > k.ad - RETOUR and k.y <= 0.0:
		k.garde = true; k.but = Vector2(k.x + k.vx * 0.12, k.z + k.vz * 0.12)
		_partir(k)
	if k.y > 0.0: k.ad = maxf(k.ad, k.at + RETOUR) # d'abord retomber
	k.tx = k.but.x; k.tz = k.but.y; k.face = k.cap; k.face_on = true

## Il a compris : meilleur point qu'il puisse atteindre sur la trajectoire réelle, en reculant, en sautant ou en plongeant.
static func reprendre(s: Regles, k: Joueur) -> void:
	var b := s.b; var sgn := 1.0 if b.vx > 0.0 else -1.0
	var x := b.x; var y := b.y; var z := b.z; var vx := b.vx; var vy := b.vy; var vz := b.vz; var eff := b.effet
	var mieux := INF; var ou := Vector3(x, y, z); var quand := 0.1
	var leve: float = Regles.REGLAGE.leve + Regles.REGLAGE.releve * clampf(k.baisse / 0.25, 0.0, 1.0) # se redresser et tendre le bras prend du temps : c'est souvent ce qui lui manque
	var pris := k.baisse > 0.12 # il s'est baissé : s'il n'a pas le temps de se relever, il tend le bras sans sauter
	var appel := leve if pris else 0.08; var saut: float = Regles.REGLAGE.detente
	for i in range(1, 100):
		vy -= Regles.G * Regles.DT; x += vx * Regles.DT; y += vy * Regles.DT; z += vz * Regles.DT
		if y < Regles.BR:
			y = Regles.BR; vy = -vy * 0.72
			if eff:
				eff = false
				var l := maxf(0.01, Regles.d2(b.cx - x, b.cz - z)); var v := maxf(5.5, Regles.d2(vx, vz) * 0.95)
				vx = (b.cx - x) / l * v; vz = (b.cz - z) / l * v; vy = maxf(vy, 2.6)
			else: vx *= 0.86; vz *= 0.86
		if sgn * x > Regles.DL: break
		var t := i * Regles.DT
		var pas := 7.0 * t * t if t < 0.32 else 0.72 + 4.4 * (t - 0.32)
		var loin := maxf(0.0, Regles.d2(x - k.x, z - k.z) - pas)
		var tau := clampf(t - appel, 0.0, 0.25); var tendu := smoothstep(0.0, leve, t)
		var ecart := Vector2(maxf(0.0, loin - 0.2), y - 1.47 * k.h + (0.06 if pris else 0.0) - maxf(0.0, saut * tau - 4.9 * tau * tau)).length() - BRAS * k.h * tendu if y > 1.35 else loin - 1.2 * tendu
		ecart = maxf(ecart, 0.0) + 0.15 * t # à portée égale, au plus tôt
		if ecart < mieux: mieux = ecart; ou = Vector3(x, y, z); quand = t
	k.manque = Vector3(s.rnd_n(), -0.4 - absf(s.rnd_n()), s.rnd_n()) * (Regles.REGLAGE.manque_bas if k.bit else Regles.REGLAGE.manque) # surpris, il est plutôt trop court
	var l := ici(k, ou); var c := k.gc; var manque := k.manque
	var geste := DETENTE if l.x > -0.5 else REPLI
	if ou.y <= 1.35 and b.y < 1.7: geste = EXTENSION if ou.y > Regles.MI_HAUT else GRAND_ECART if absf(l.z) > 0.6 else PIED_MAIN
	engager(s, k, geste, ou + manque, 0.0, maxf(leve, quand), 0.75)
	k.manque = manque; k.gc = c if absf(l.z) < 0.12 else 1.0 if l.z > 0.0 else -1.0
	k.suit = true; k.bit = false
	var v := Vector2(ou.x - k.x, ou.z - k.z)
	if geste == DETENTE or geste == REPLI: v += Vector2(sin(k.yaw), -cos(k.yaw)) * k.gc * 0.35 # le ballon passe du côté du bras tendu
	else: v = v.limit_length(maxf(0.0, v.length() - 0.55))
	k.but = Vector2(sgn * minf(sgn * (k.x + v.x), Regles.DL - 0.35), clampf(k.z + v.y, -1.6, 1.6)); k.tsp = 5.0
	if geste in [DETENTE, REPLI] and ou.y > 1.45 * k.h + BRAS * k.h and (not pris or quand > appel + 0.12):
		sauter(k, clampf(sqrt(2.0 * Regles.G * (ou.y - 1.40 * k.h - BRAS * k.h)), 1.2, saut), appel)

## Pose du corps et cibles des mains. g et d : mains en garde (ou autour du ballon bloqué), dans le repère du joueur, hauteur pour une taille de 1.
static func poser(s: Regles, k: Joueur, g: Vector3, d: Vector3) -> Array:
	k.pt = minf(1.0, k.pt + Regles.DT / 0.09)
	if (k.geste == REPLI or k.geste == DETENTE and k.sv_j < 0.0 and k.at > k.sv_d) and k.y <= 0.0 and not k.garde: # il recule en courant : ses jambes gardent leur foulée
		k.pj = maxf(0.0, k.pj - Regles.DT / 0.12)
		if k.pj == 0.0:
			for i in 2: k.pieds[i] = salle(k, GARDE[i]); k.de_pieds[i] = k.pieds[i]
	else: k.pj = minf(1.0, k.pj + Regles.DT / 0.09)
	var h := Vector3(1, k.h, 1); var a := 0.0
	if k.garde: # un pied, puis l'autre, reviennent sous le corps
		a = clampf((k.at - k.ad + RETOUR) / (RETOUR - 0.03), 0.0, 1.0); var e := Regles.liss(a)
		k.tronc = k.de_tronc.lerp(Vector3(TANGAGE, 0.0, 0.0), e); k.baisse = lerpf(k.de_baisse, 0.0, e)
		for i in 2:
			var tot: bool = (i == 1) != (k.gc > 0.0) # d'abord le pied d'appel
			var f := Regles.liss((a - (0.0 if tot else 0.42)) / 0.58)
			var but := salle(k, GARDE[i])
			var long := k.de_pieds[i].distance_to(but)
			k.pieds[i] = k.de_pieds[i].lerp(but, f) + Vector3(0, 0.09 * sin(PI * f) * minf(1.0, long * 3.0), 0)
			k.cap_p[i] = lerpf(k.cap_p[i], 0.0, f)
		_tenir(k)
		return [k.de_mg.lerp(g, e), k.de_md.lerp(d, e)]
	a = Regles.liss((k.at - k.sv_r) / maxf(0.05, k.sv_d - k.sv_r))
	var ab := a # le bras d'abord ; les jambes, qui relèvent le corps, suivent
	if k.geste == REPLI or k.geste == DETENTE: ab = Regles.liss(k.at / (Regles.REGLAGE.leve + 0.08 * clampf(k.de_baisse / 0.25, 0.0, 1.0))); a = Regles.liss(k.at / (Regles.REGLAGE.leve + Regles.REGLAGE.releve * clampf(k.de_baisse / 0.25, 0.0, 1.0)))
	var c := k.gc; var l := ici(k, k.sv); var u := clampf(l.z * c, -0.4, 1.5); var y := maxf(0.05, l.y)
	var loin := clampf((u - 0.45) / 0.65, 0.0, 1.0)
	# pose finale : buste, bassin, pied côté ballon (avant, haut, écart), son ouverture, pied d'appel, libre (il quitte le sol après cette part du geste), autre main
	var tr := Vector3.ZERO; var bas := 0.0; var p1 := Vector3.INF; var o1 := 0.0; var p2 := Vector3.INF; var o2 := 0.0; var libre := 2.0; var m2 := Vector3.ZERO; var m1 := l
	match k.geste:
		DEUX_MAINS:
			var devant := maxf(l.x, lerpf(0.40, 0.24, clampf((y / k.h - 1.75) / 0.25, 0.0, 1.0))) # à hauteur du visage, les mains restent loin devant
			tr = Vector3(-0.02, 0.15 * c, 0.42 * u); bas = -0.05; m2 = Vector3(devant, y - 0.02, l.z - 0.20 * c); m1 = Vector3(devant, y, l.z + 0.02 * c)
		UNE_MAIN:
			tr = Vector3(0.02, 0.22 * c, 0.24 + 0.52 * loin); bas = -0.03; p1 = Vector3(0.16, 0.30 - 0.10 * loin, 0.42 + 0.12 * loin); o1 = 0.5; m2 = Vector3(0.36, 1.60 * k.h, 0.06 * c)
		EXTENSION:
			tr = Vector3(0.06, 0.32 * c, 0.66 + 0.40 * loin); bas = 0.08 + 0.18 * clampf(1.3 - y, 0.0, 0.6); p1 = Vector3(0.06, 0.08, 0.40); o1 = 0.6; p2 = Vector3(-0.10, 0.20, -0.74); o2 = 0.3; libre = 0.35; m2 = Vector3(0.36, minf(y + 0.30, 1.75), l.z - 0.45 * c)
		BRAS_JAMBE:
			tr = Vector3(0.08, 0.16 * c, 0.12 + 0.30 * loin); bas = 0.02; p1 = Vector3(0.22, clampf(y - 0.42, 0.28, 0.72), clampf(u + 0.02, 0.42, 0.74)); o1 = 0.7; m1.y += 0.05; m2 = Vector3(0.24, 1.86 * k.h, -0.40 * c)
		PIED_MAIN:
			tr = Vector3(0.36, 0.22 * c, 0.24 + 0.20 * loin); bas = 0.27; p1 = Vector3(0.14, maxf(0.0, y - 0.16), clampf(u, 0.46, 0.80)); o1 = 0.95; m1 = Vector3(maxf(0.36, l.x), y + 0.26, l.z * 0.86); m2 = Vector3(0.34, 1.34 * k.h, -0.36 * c)
		GRAND_ECART:
			tr = Vector3(0.26, 0.16 * c, 0.22 + 0.24 * loin); bas = 0.50; p1 = Vector3(0.08, maxf(0.0, minf(y - 0.16, 0.25)), 0.84); o1 = 1.0; p2 = Vector3(-0.04, 0.0, -0.72); o2 = 0.9; libre = 0.0; m1 = Vector3(maxf(0.34, l.x), y + 0.14, l.z * 0.92); m2 = Vector3(0.34, 0.98 * k.h, -0.52 * c)
		ETOILE:
			var vol := clampf(k.y / 0.10, 0.0, 1.0)
			tr = Vector3(-0.02, 0.0, 0.10 + 0.35 * loin); bas = -0.03; p1 = Vector3(0.18, 0.26 * vol, 0.66); o1 = 0.6; p2 = Vector3(0.12, 0.22 * vol, -0.66); o2 = 0.6; libre = 0.0; m2 = Vector3(0.24, 1.78 * k.h, -0.72 * c)
			m1 = Vector3(0.24, 1.78 * k.h, 0.72 * c).lerp(l, Regles.liss((k.at - k.lit) / 0.12)) # bras écartés d'abord, puis la main va au ballon
		CORPS:
			var au_sol := clampf((0.95 - y) / 0.6, 0.0, 1.0)
			tr = Vector3(lerpf(0.12, 0.62, au_sol), 0.0, 0.30 * u); bas = lerpf(0.02, 0.34, au_sol); m1 = Vector3(maxf(0.40, l.x), y, l.z + 0.08 * c); m2 = Vector3(maxf(0.40, l.x), y, l.z - 0.10 * c)
			if au_sol > 0.2: p1 = Vector3(0.06, 0.0, 0.13); p2 = Vector3(0.06, 0.0, -0.13); libre = 0.0
		REPLI, DETENTE:
			var arc := clampf((y - 1.3) / 0.6, 0.0, 1.0) * clampf(1.2 - l.x, 0.0, 1.0) # quand le ballon passe au-dessus, le dos se creuse
			m1 = l.lerp(Vector3(0.05, 2.3 * k.h, clampf(l.z, -0.5, 0.5)), clampf((-l.x - 0.3) / 0.5, 0.0, 1.0)) # hors de portée derrière lui : le bras reste tendu en l'air
			m1.z = lerpf(m1.z, c * maxf(0.24, m1.z * c), clampf((1.95 * k.h - m1.y) / 0.15, 0.0, 1.0) * clampf((0.30 - m1.x) / 0.15, 0.0, 1.0)) # la main passe à côté de la tête
			tr = Vector3(lerpf(0.10, -0.30, arc), 0.30 * c, 0.14 + 0.40 * clampf(absf(l.z) - 0.1, 0.0, 0.7)); bas = -0.05 if k.de_baisse < 0.12 else 0.06; m2 = Vector3(0.22, 1.86 * k.h, -0.42 * c)
			if k.geste == REPLI: p1 = Vector3(0.14, 0.26, 0.24); o1 = 0.3; p2 = Vector3(-0.16, 0.04, -0.14); libre = 0.0
			else: p1 = Vector3(0.10, 0.0, 0.26); p2 = Vector3(-0.22, 0.0, -0.22); libre = 0.45
		ELAN: # il penche avant le tir : prêt à partir de ce côté
			tr = Vector3(0.12, 0.15 * c, 0.30); bas = 0.08; p1 = Vector3(0.06, 0.0, 0.52); o1 = 0.5; m2 = Vector3(0.34, 1.55 * k.h, -0.18 * c)
	k.tronc = k.de_tronc.lerp(Vector3(tr.x, tr.y, tr.z * c), ab)
	k.baisse = lerpf(k.de_baisse, bas, a)
	for i in 2:
		var pres: bool = (i == 1) == (c > 0.0)
		var p := p1 if pres else p2
		if p == Vector3.INF: # pied d'appui : il ne bouge pas
			k.pieds[i] = Vector3(k.pieds[i].x, maxf(0.0, k.pieds[i].y - 0.05), k.pieds[i].z)
			continue
		if k.cale[i]: continue
		var f := a if pres else Regles.liss((a - libre) / maxf(0.05, 1.0 - libre))
		var but := salle(k, Vector3(p.x, p.y, p.z * c))
		var v := k.de_pieds[i].lerp(but, f) + Vector3(0, 0.05 * sin(PI * f), 0)
		k.pieds[i] += (v - k.pieds[i]).limit_length(VITE_PIED)
		k.cap_p[i] = lerpf(k.cap_p[i], o1 if pres else o2, f)
		if f >= 1.0 and k.pieds[i].y <= 0.004: k.cale[i] = true # posé : il ne glisse plus
	_tenir(k)
	var col := colonne(k)
	m1 = borner(k, c, col, m1); m2 = borner(k, -c, col, m2)
	var md := (m1 if c > 0.0 else m2) / h; var mg := (m2 if c > 0.0 else m1) / h
	return [k.de_mg.lerp(mg, ab), k.de_md.lerp(md, ab)]

## La jambe ne s'allonge pas : quand le corps s'éloigne, le pied d'appui se lève et le suit.
static func _tenir(k: Joueur) -> void:
	for i in 2:
		var hanche := salle(k, Vector3(0.0, HANCHE * k.h - k.baisse, -0.1 if i == 0 else 0.1))
		var v: Vector3 = k.pieds[i] + Vector3(0, CHEVILLE * k.h, 0) - hanche
		if v.length() > JAMBE * k.h: k.pieds[i] = hanche + v.limit_length(JAMBE * k.h) - Vector3(0, CHEVILLE * k.h, 0)
		k.pieds[i].y = maxf(0.0, k.pieds[i].y)

## Hors parade, la pose s'efface : les jambes reprennent leur foulée.
static func relacher(k: Joueur) -> void:
	if k.pt <= 0.0: return
	k.pj = maxf(0.0, k.pj - Regles.DT / 0.13); k.pt = maxf(0.0, k.pt - Regles.DT / 0.13)
	if Vector2(k.pieds[0].x - k.x, k.pieds[0].z - k.z).length() > 1.5: k.pj = 0.0; k.pt = 0.0 # replacé ailleurs
	if k.pt == 0.0: k.tronc = Vector3(TANGAGE, 0.0, 0.0); k.baisse = 0.0; k.geste = AUCUN
