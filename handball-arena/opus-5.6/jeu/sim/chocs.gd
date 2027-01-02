class_name Chocs
## Contacts appuyés : ce que subit l'attaquant (élan reçu, allure et appuis perdus, chute) et le geste du défenseur qui le pousse, le tire ou le ceinture.
## La simulation décide de tout ici ; la vue (Desequilibre) n'en montre que le résultat, en direct comme au ralenti.
## Aucun tirage ne passe par Regles.rnd() pour choisir un geste ou une chute : hash1 suffit, et le reste du match garde ses propres tirages.

const DT := Regles.DT
enum { RIEN, POUSSE, TIRE, CEINTURE } ## geste du défenseur
enum { AUCUN, LEGER, FORT, VIOLENT }  ## contact sans faute, faute, faute qui vaut deux minutes
enum { AVANT, ARRIERE }               ## chute : sur les mains, ou sur les fesses

## Une valeur par force de contact. « Un peu plus fort » : réglé pour que les taux d'un match ne bougent pas (voir tests/chocs.gd).
static var REGLAGE := {
	elan = [0.0, 2.2, 2.4, 2.7],      # vitesse donnée dans le sens de la poussée (m/s)
	frein = [1.0, 0.72, 0.62, 0.50],  # part gardée de la vitesse qui va vers le défenseur
	garde = [1.0, 0.55, 0.50, 0.42],  # part gardée de sa course : le choc le coupe dans son élan, d'où qu'il vienne
	allure = [0.32, 0.26, 0.22, 0.15], # part de son allure tant qu'il est touché
	appui = [1.0, 0.30, 0.28, 0.25],  # prise au sol tant qu'il n'a pas rattrapé ses appuis : il part d'un pas
	duree = [0.0, 0.50, 0.68, 0.90],  # temps pour retrouver l'équilibre (s)
	gene = [1.5, 1.6, 1.75, 1.9],     # dispersion de son tir
	passe = [0.0, 0.10, 0.16, 0.24],  # écart de sa passe (m)
	chute = 0.65, chute_tir = 0.8,    # part des fautes à deux minutes qui le font tomber : jeu arrêté, ou retombée d'un tir
}
const DUREE_GESTE := [0.0, 0.44, 0.52, 0.62]
const APRES := 1.3  ## film gardé après une faute à deux minutes, avant que l'arbitre ne montre la sanction : assez pour voir le joueur retomber
const APART := 0.40 ## le temps, après le geste, de retrouver leur écart normal

static func oublier(q: Joueur) -> void:
	q.ch_t = 0.0; q.ch_f = AUCUN; q.ch_g = RIEN; q.ch_tombe = false; q.ge = RIEN; q.ge_t = 0.0; q.ge_v = -1

## Cette faute vaudra-t-elle deux minutes ? Oui si elle est grosse, ou si son auteur n'a plus droit à l'avertissement (Regles.sanction).
static func vaut_deux(s: Regles, o: Joueur, niveau: int) -> bool:
	return niveau > 1 or niveau == 1 and (o.jaune or s.jaunes[o.team] >= 3)
static func faute(s: Regles, h: Joueur, o: Joueur, niveau: int) -> void:
	frapper(s, h, o, VIOLENT if vaut_deux(s, o, niveau) else FORT)

## h est bousculé par o. Le geste dépend de l'endroit d'où vient le défenseur : de face il pousse ou ceinture, de côté aussi, par derrière il tire, pousse ou ceinture.
static func frapper(s: Regles, h: Joueur, o: Joueur, force: int) -> void:
	if h.act == Joueur.CHUTE or h.ch_t > 0.0 and h.ch_t < 0.35 and force <= h.ch_f:
		return
	var r := Vector2(h.x - o.x, h.z - o.z) # du défenseur vers lui
	var loin := r.length()
	r = r / loin if loin > 0.05 else Vector2.from_angle(o.yaw)
	var v := Vector2(h.vx, h.vz)
	var cap := v.angle() if v.length() > 1.5 else h.yaw
	var cote := angle_difference(cap, (-r).angle()) # 0 : il arrive sur le défenseur ; ± PI : pris dans le dos
	var de := Regles.hash1(s.t * 7.31 + h.id * 1.7 + o.id * 0.37)
	var geste := POUSSE
	if h.y <= 0.02 and force >= FORT:
		if absf(cote) > 1.9: geste = TIRE if de < 0.4 else CEINTURE if de < 0.7 else POUSSE
		elif absf(cote) > 1.0: geste = CEINTURE if de < 0.45 else POUSSE
		elif de < 0.4 and v.length() < 3.5: geste = CEINTURE
	var d := r
	if geste == POUSSE: # lancé, il part en biais : son élan s'ajoute à la poussée
		if h.y <= 0.02:
			d = (r + v * 0.06).normalized()
			if v.length() > 1.5: # dévié de sa ligne, du côté où il passait
				var flanc := v.normalized().orthogonal(); var ou := r.dot(flanc)
				d = (d + flanc * (1.0 if ou > 0.02 or ou >= -0.02 and de < 0.5 else -1.0) * 0.9).normalized()
	else: # tiré ou ceinturé, il part vers le défenseur mais tombe à côté de lui
		var s0 := signf(r.cross(v)) if absf(r.cross(v)) > 0.3 else 1.0 if de * 10.0 - floorf(de * 10.0) < 0.5 else -1.0
		d = (-r).rotated(-s0 * (1.05 if geste == TIRE else 1.25))
	var vers := -v.dot(r) # vitesse à laquelle il arrive sur lui
	if h.y <= 0.02:
		if vers > 0.0: v += r * vers * (1.0 - REGLAGE.frein[force])
		v *= REGLAGE.garde[force]
		var pousse: Vector2 = d * REGLAGE.elan[force] * clampf(sqrt(o.build / h.build), 0.85, 1.15)
		var le_long := pousse.dot(v.normalized())
		if le_long > 0.0: pousse -= v.normalized() * le_long * 0.8 # poussé dans le dos, il perd l'équilibre : il n'y gagne pas de terrain
		v += pousse
	else: # en l'air, rien ne le retient : il dérive jusqu'à la réception
		v += d * REGLAGE.elan[force] * 0.45
	h.vx = v.x; h.vz = v.y
	h.ch_t = DT; h.ch_f = force; h.ch_d = d; h.ch_g = geste; h.ch_cote = 1.0 if Vector2.from_angle(h.yaw).cross(-r) > 0.0 else -1.0
	h.ch_tir = h.act == Joueur.TIR
	h.ch_tombe = force == VIOLENT and Regles.hash1(s.t * 3.17 + h.id) < (REGLAGE.chute_tir if h.ch_tir else REGLAGE.chute)
	if loin < 1.35:
		o.ge = geste; o.ge_t = DT; o.ge_v = h.id; o.ge_f = force; o.ge_h = h.y - o.y
		if force >= FORT and o.y <= 0.02: # il va au bout de son geste
			o.vx -= r.x * 0.9; o.vz -= r.y * 0.9

## Porteur que ce défenseur s'apprête à toucher, -1 : aucun. Mêmes conditions que Regles._contacts, d'un peu plus loin : l'affichage lève ses mains avant le choc.
static func vise(s: Regles, o: Joueur) -> int:
	var h := s.porteur()
	if h == null or h.team == o.team or h.role == 0 or o.role == 0 or o.off or o.foul_cd > 0.15 or s.phase != Regles.Phase.JEU or s.coup_jete or not s.entr.is_empty(): return -1
	if not (s.commandes[o.ctrl].tir if o.ctrl >= 0 else o.ai_mode == 1) or Vector2(h.x - o.x, h.z - o.z).length_squared() > 2.6: return -1
	if h.y > 0.05 and Vector2(o.x - h.x, o.z - h.z).normalized().dot(Vector2(s.dir[h.team] * Regles.DL - h.x, -h.z).normalized()) > 0.2: return -1 # devant un tireur en l'air, il contre
	return h.id

## Part de son allure tant qu'un défenseur le tient ou qu'il cherche ses appuis.
static func allure(q: Joueur) -> float:
	if q.ch_t <= 0.0: return REGLAGE.allure[0] if q.contact > 0.0 else 1.0
	var k := smoothstep(0.35, 0.95, q.ch_t / REGLAGE.duree[q.ch_f])
	return lerpf(REGLAGE.allure[q.ch_f], REGLAGE.allure[0] if q.contact > 0.0 else 1.0, k)
## Prise au sol : il ne peut ni freiner ni repartir tant qu'il n'a pas rattrapé ses appuis.
static func appui(q: Joueur) -> float:
	return 1.0 if q.ch_t <= 0.0 else lerpf(REGLAGE.appui[q.ch_f], 1.0, smoothstep(0.3, 0.8, q.ch_t / REGLAGE.duree[q.ch_f]))
## Dispersion de son tir (facteur). 0 : rien ne le gêne.
static func gene(q: Joueur) -> float:
	if q.ch_t > 0.0: return maxf(lerpf(REGLAGE.gene[q.ch_f], 1.0, smoothstep(0.5, 1.0, q.ch_t / REGLAGE.duree[q.ch_f])), Regles.REGLAGE.disp_gene if q.contact > 0.0 else 0.0)
	return Regles.REGLAGE.disp_gene if q.contact > 0.0 else 0.0
## Écart de sa passe, en mètres au sol.
static func ecart_passe(s: Regles, q: Joueur) -> Vector2:
	return Vector2(s.rnd_n(), s.rnd_n()) * REGLAGE.passe[q.ch_f] if q.ch_t > 0.0 and q.ch_t < 0.6 else Vector2.ZERO
## Écart minimal entre deux adversaires : réduit pendant un geste, il revient peu à peu, sans les écarter d'un coup.
static func ecart(a: Joueur, c: Joueur, r: float) -> float:
	for q: Joueur in [a, c]:
		if q.ge_t > 0.0 and q.ge_v == (c.id if q == a else a.id):
			r = minf(r, lerpf(0.60 if q.ge == CEINTURE else 0.72, r, smoothstep(0.0, 1.0, (q.ge_t - DUREE_GESTE[q.ge]) / APART)))
	return r

## Un pas de temps, pour chaque joueur.
static func suivre(s: Regles, q: Joueur) -> void:
	if q.ge_t > 0.0:
		q.ge_t += DT
		if q.ge_t > DUREE_GESTE[q.ge] + APART: q.ge = RIEN; q.ge_t = 0.0; q.ge_v = -1
	if q.ch_t <= 0.0: return
	q.ch_t += DT
	if q.ch_tombe:
		if q.ch_tir and q.y > 0.02: q.ch_t = minf(q.ch_t, 0.30) # en l'air, il reste déséquilibré jusqu'à la réception
		elif q.act == Joueur.RIEN and q.y <= 0.02 and q.ch_t > 0.20:
			if s.phase == Regles.Phase.ARRET or q.ch_tir: _tomber(s, q); return
			if q.ch_t > 0.62: q.ch_tombe = false # le jeu continue : il se rattrape et rejoue
	if q.ch_t > REGLAGE.duree[q.ch_f] and not (q.ch_tombe and q.ch_tir): q.ch_t = 0.0; q.ch_f = AUCUN; q.ch_tombe = false

# ---------- chute
## Décrite image clé par image clé, le long d'un axe au sol qui part de l'aplomb du bassin au début de la chute ; a > 0 : devant lui.
## t, inclinaison du corps (degrés, positif vers l'avant), hauteur du bassin, avancée du bassin, main forte, autre main (a, hauteur, côté fort),
## pied fort, autre pied (a, hauteur de la semelle, côté fort, pointe vers le bas en degrés).
## Mains et pieds sont donnés sur l'axe, pas depuis le bassin : un appui posé garde la même place d'une clé à l'autre et ne glisse pas.
const CLES := [
	[ # poussé : un pas pour se rattraper, trop court ; genou, mains, poitrine ; il se relève en passant par les genoux
		[0.00, 14, 0.90, 0.00, Vector3(0.34, 1.12, 0.38), Vector3(0.36, 1.20, -0.42), Vector4(0.08, 0.00, 0.13, 0), Vector4(-0.26, 0.03, -0.11, 30)],
		[0.16, 31, 0.80, 0.36, Vector3(0.84, 1.00, 0.36), Vector3(0.92, 1.05, -0.38), Vector4(0.08, 0.00, 0.13, 35), Vector4(0.28, 0.09, -0.12, 5)],
		[0.28, 47, 0.66, 0.63, Vector3(1.18, 0.60, 0.32), Vector3(1.22, 0.58, -0.34), Vector4(0.10, 0.02, 0.14, 75), Vector4(0.46, 0.00, -0.13, 20)],
		[0.40, 64, 0.44, 0.87, Vector3(1.40, 0.14, 0.30), Vector3(1.44, 0.10, -0.32), Vector4(0.16, 0.03, 0.14, 105), Vector4(0.46, 0.00, -0.13, 60)],
		[0.50, 75, 0.30, 1.02, Vector3(1.50, 0.05, 0.30), Vector3(1.54, 0.05, -0.32), Vector4(0.28, 0.04, 0.14, 125), Vector4(0.46, 0.02, -0.13, 100)],
		[0.66, 86, 0.22, 1.18, Vector3(1.52, 0.05, 0.33), Vector3(1.56, 0.05, -0.34), Vector4(0.42, 0.10, 0.14, 145), Vector4(0.48, 0.12, -0.13, 145)],
		[0.84, 89, 0.20, 1.26, Vector3(1.52, 0.05, 0.35), Vector3(1.56, 0.05, -0.35), Vector4(0.46, 0.08, 0.14, 150), Vector4(0.48, 0.14, -0.13, 150)],
		[1.08, 88, 0.20, 1.27, Vector3(1.52, 0.05, 0.35), Vector3(1.56, 0.05, -0.35), Vector4(0.46, 0.00, 0.14, 140), Vector4(0.48, 0.00, -0.13, 140)],
		[1.34, 80, 0.33, 1.16, Vector3(1.52, 0.05, 0.33), Vector3(1.56, 0.05, -0.34), Vector4(0.50, 0.00, 0.14, 120), Vector4(0.52, 0.00, -0.13, 115)],
		[1.54, 74, 0.47, 1.07, Vector3(1.52, 0.06, 0.30), Vector3(1.56, 0.05, -0.33), Vector4(0.62, 0.05, 0.15, 90), Vector4(0.56, 0.00, -0.13, 95)],
		[1.72, 60, 0.52, 1.10, Vector3(1.50, 0.34, 0.26), Vector3(1.54, 0.26, -0.30), Vector4(1.04, 0.10, 0.15, 20), Vector4(0.60, 0.00, -0.13, 80)],
		[1.90, 46, 0.58, 1.17, Vector3(1.44, 0.58, 0.20), Vector3(1.50, 0.46, -0.28), Vector4(1.32, 0.00, 0.15, 0), Vector4(0.62, 0.00, -0.13, 70)],
		[2.12, 27, 0.76, 1.26, Vector3(1.48, 0.70, 0.22), Vector3(1.50, 0.68, -0.26), Vector4(1.32, 0.00, 0.14, 0), Vector4(0.70, 0.01, -0.12, 60)],
		[2.36, 8, 0.90, 1.34, Vector3(1.48, 0.90, 0.25), Vector3(1.48, 0.90, -0.26), Vector4(1.32, 0.00, 0.13, 0), Vector4(1.16, 0.06, -0.12, 15)],
		[2.55, 0, 0.93, 1.35, Vector3(1.47, 0.95, 0.26), Vector3(1.47, 0.95, -0.26), Vector4(1.32, 0.00, 0.12, 0), Vector4(1.36, 0.00, -0.12, 0)],
	],
	[ # tiré en arrière, ou poussé de face : il recule d'un pas, s'assoit, roule sur le dos, puis ramène ses pieds sous lui
		[0.00, -10, 0.89, 0.00, Vector3(0.30, 1.28, 0.44), Vector3(0.32, 1.38, -0.46), Vector4(0.12, 0.00, 0.13, 0), Vector4(-0.08, 0.02, -0.12, 10)],
		[0.14, -19, 0.80, -0.18, Vector3(0.06, 1.26, 0.55), Vector3(0.10, 1.36, -0.57), Vector4(0.12, 0.00, 0.13, -12), Vector4(-0.28, 0.06, -0.13, 5)],
		[0.28, -27, 0.60, -0.42, Vector3(-0.44, 0.90, 0.48), Vector3(-0.34, 0.98, -0.51), Vector4(0.12, 0.00, 0.14, -28), Vector4(-0.34, 0.00, -0.14, 0)],
		[0.40, -34, 0.36, -0.60, Vector3(-0.96, 0.42, 0.43), Vector3(-0.90, 0.48, -0.46), Vector4(0.14, 0.02, 0.14, -35), Vector4(-0.28, 0.01, -0.14, -14)],
		[0.50, -40, 0.18, -0.70, Vector3(-1.10, 0.07, 0.40), Vector3(-1.07, 0.09, -0.42), Vector4(0.13, 0.08, 0.14, -35), Vector4(-0.08, 0.10, -0.14, -25)],
		[0.64, -55, 0.14, -0.78, Vector3(-1.14, 0.05, 0.40), Vector3(-1.12, 0.05, -0.42), Vector4(0.06, 0.28, 0.15, -30), Vector4(0.00, 0.34, -0.15, -25)],
		[0.84, -50, 0.14, -0.80, Vector3(-1.14, 0.05, 0.40), Vector3(-1.12, 0.05, -0.42), Vector4(-0.04, 0.12, 0.15, -20), Vector4(-0.10, 0.16, -0.15, -15)],
		[1.06, -37, 0.14, -0.80, Vector3(-1.14, 0.05, 0.40), Vector3(-1.12, 0.05, -0.42), Vector4(-0.14, 0.00, 0.15, -8), Vector4(-0.24, 0.00, -0.15, -5)],
		[1.32, -32, 0.14, -0.79, Vector3(-1.13, 0.05, 0.40), Vector3(-1.08, 0.10, -0.40), Vector4(-0.20, 0.01, 0.15, 0), Vector4(-0.30, 0.00, -0.15, 0)],
		[1.52, -14, 0.18, -0.75, Vector3(-1.04, 0.14, 0.44), Vector3(-0.52, 0.52, -0.28), Vector4(-0.32, 0.00, 0.15, 0), Vector4(-0.38, 0.00, -0.15, 0)],
		[1.72, 20, 0.33, -0.63, Vector3(-0.60, 0.42, 0.46), Vector3(-0.22, 0.62, -0.28), Vector4(-0.32, 0.00, 0.15, 0), Vector4(-0.38, 0.00, -0.15, 0)],
		[1.92, 40, 0.51, -0.48, Vector3(-0.12, 0.56, 0.30), Vector3(-0.10, 0.56, -0.28), Vector4(-0.32, 0.00, 0.15, 0), Vector4(-0.38, 0.00, -0.15, 0)],
		[2.14, 27, 0.73, -0.40, Vector3(-0.12, 0.70, 0.27), Vector3(-0.12, 0.70, -0.27), Vector4(-0.32, 0.00, 0.14, 0), Vector4(-0.38, 0.00, -0.14, 0)],
		[2.38, 7, 0.90, -0.36, Vector3(-0.22, 0.90, 0.26), Vector3(-0.22, 0.90, -0.26), Vector4(-0.32, 0.00, 0.13, 0), Vector4(-0.38, 0.00, -0.13, 0)],
		[2.55, 0, 0.93, -0.35, Vector3(-0.23, 0.95, 0.26), Vector3(-0.23, 0.95, -0.26), Vector4(-0.32, 0.00, 0.12, 0), Vector4(-0.38, 0.00, -0.12, 0)],
	],
]
const FIN := 2.55
const SOL := [0.50, 0.50] ## le corps touche le sol

static var _table := [] ## valeurs et pentes des clés, colonne par colonne
static func _lire(l: Array) -> Array:
	var x: Array[PackedFloat32Array] = []
	for k: Array in l:
		var v := PackedFloat32Array([k[0], k[1], k[2], k[3]])
		for j in [4, 5]: v.append_array([k[j].x, k[j].y, k[j].z])
		for j in [6, 7]: v.append_array([k[j].x, k[j].y, k[j].z, k[j].w])
		x.append(v)
	var m: Array[PackedFloat32Array] = []
	for i in x.size(): # pentes qui ne dépassent jamais les clés : un appui posé reste immobile, une hauteur nulle ne devient pas négative
		var p := PackedFloat32Array(); p.resize(18)
		if i > 0 and i < x.size() - 1:
			for j in range(1, 18):
				var a := (x[i][j] - x[i - 1][j]) / (x[i][0] - x[i - 1][0]); var b := (x[i + 1][j] - x[i][j]) / (x[i + 1][0] - x[i][0])
				p[j] = 2.0 * a * b / (a + b) if a * b > 0.0 else 0.0
		elif i == 0:
			for j in range(1, 18): p[j] = (x[1][j] - x[0][j]) / (x[1][0] - x[0][0])
		m.append(p)
	return [x, m]
static func _a(type: int, t: float) -> PackedFloat32Array:
	if _table.is_empty(): _table = [_lire(CLES[0]), _lire(CLES[1])]
	var x: Array[PackedFloat32Array] = _table[type][0]; var m: Array[PackedFloat32Array] = _table[type][1]
	t = clampf(t, 0.0, FIN)
	var i := 0
	while i < x.size() - 2 and t > x[i + 1][0]: i += 1
	var h := x[i + 1][0] - x[i][0]; var u := (t - x[i][0]) / h; var u2 := u * u; var u3 := u2 * u
	var r := PackedFloat32Array(); r.resize(18)
	for j in range(1, 18):
		r[j] = (2.0 * u3 - 3.0 * u2 + 1.0) * x[i][j] + (u3 - 2.0 * u2 + u) * h * m[i][j] + (3.0 * u2 - 2.0 * u3) * x[i + 1][j] + (u3 - u2) * h * m[i + 1][j]
	return r

## Corps à l'instant t, depuis l'aplomb du bassin : [inclinaison (rad), hauteur du bassin, main forte, autre main, pied fort, autre pied].
static func corps(type: int, t: float) -> Array:
	var r := _a(type, t)
	return [deg_to_rad(r[1]), r[2], Vector3(r[4] - r[3], r[5], r[6]), Vector3(r[7] - r[3], r[8], r[9]), Vector4(r[10] - r[3], r[11], r[12], deg_to_rad(r[13])), Vector4(r[14] - r[3], r[15], r[16], deg_to_rad(r[17]))]

static func _tomber(s: Regles, q: Joueur) -> void:
	var a := q.ch_d.angle()
	var c := cos(angle_difference(q.yaw, a))
	q.ch_type = AVANT if c > (0.45 if q.ch_g == TIRE else -0.1) else ARRIERE
	q.ch_cap = a if q.ch_type == AVANT else wrapf(a + PI, -PI, PI)
	q.ch_v = Vector2(q.vx, q.vz)
	q.act = Joueur.CHUTE; q.at = 0.0; q.ad = FIN; q.ch_tombe = false; q.stance = 0; q.recv = false; q.face_on = false; q.armed = false; q.drib = false
	if s.b.etat == Regles.B_LIBRE and s.phase == Regles.Phase.ARRET and Vector2(s.b.x - q.x, s.b.z - q.z).length() < 0.9: # le ballon lui échappe, hors de sa chute
		var v := q.ch_d.rotated(0.9 * q.ch_cote) * 2.4
		s.b.vx = v.x; s.b.vz = v.y; s.b.vy = maxf(s.b.vy, 0.0)
	s.evt("chute", q.team, q.id)

## Il tombe, glisse à peine, puis se relève : la course du bassin est celle des clés, rejointe depuis l'élan qu'il avait.
static func avancer_chute(s: Regles, q: Joueur) -> void:
	var t0 := q.at
	q.at += DT
	var v := (_a(q.ch_type, q.at)[3] - _a(q.ch_type, t0)[3]) / DT
	var k := smoothstep(0.0, 0.18, q.at)
	var vs := (q.ch_v * (1.0 - k)).limit_length(3.2) + Vector2.from_angle(q.ch_cap) * v * k
	q.vx = vs.x; q.vz = vs.y; q.x += vs.x * DT; q.z += vs.y * DT
	q.y = 0.0; q.vy = 0.0
	var rot := clampf(angle_difference(q.yaw, q.ch_cap) * (1.0 - exp(-DT * 11.0)), -6.5 * DT, 6.5 * DT)
	q.yaw = wrapf(q.yaw + rot, -PI, PI); q.tour = q.tour * 0.991 + rot
	q.tx = q.x; q.tz = q.z
	if q.at >= q.ad:
		q.act = Joueur.RIEN; q.at = 0.0; q.vx = 0.0; q.vz = 0.0; q.ph = 0.02; q.ch_t = 0.0; q.ch_f = AUCUN
		s.evt("releve", q.team, q.id)

## Un corps allongé prend de la place : les autres s'en écartent, au lieu de lui marcher dessus.
static func degager(s: Regles) -> void:
	for q: Joueur in s.p:
		if q.act != Joueur.CHUTE or q.at < 0.12 or q.at > 2.1: continue
		var k := corps(q.ch_type, q.at)
		var f := Vector2.from_angle(q.yaw); var ici := Vector2(q.x, q.z)
		var tete: Vector2 = ici + f * sin(k[0]) * 0.72; var pieds: Vector2 = ici + f * (k[4].x + k[5].x) * 0.5
		for o: Joueur in s.p:
			if o == q or o.act == Joueur.CHUTE or o.off and not o.attend or o.y > 0.5: continue
			var e := Vector2(o.x, o.z)
			if e.distance_squared_to(ici) > 4.0: continue
			var v := e - Geometry2D.get_closest_point_to_segment(e, tete, pieds)
			var l := v.length()
			if l < 0.64 and l > 0.001:
				var p := v / l * minf(0.64 - l, 0.035)
				o.x += p.x; o.z += p.y

# ---------- mains, dans le repère du joueur (avant, hauteur, droite)
## Renvoie [gauche, droite, vitesse de rejointe]. tenu : il a le ballon, sa main forte le garde contre lui.
static func mains(q: Joueur, gauche: Vector3, droite: Vector3, taux: float, tenu: bool) -> Array:
	if q.act == Joueur.CHUTE:
		var m := corps(q.ch_type, q.at)
		var fo: Vector3 = m[2]; var au: Vector3 = m[3]
		if q.lefty: return [Vector3(fo.x, fo.y, -fo.z), au, lerpf(13.0, 60.0, smoothstep(0.0, 0.25, q.at))]
		return [au, fo, lerpf(13.0, 60.0, smoothstep(0.0, 0.25, q.at))]
	var k: float = vigueur(q.ch_t, q.ch_f) * [0.0, 0.45, 0.75, 1.0][q.ch_f]
	if k <= 0.0: return [gauche, droite, taux]
	var l := q.ch_d.rotated(-q.yaw) # sens de la poussée vu par lui : x devant, y à droite
	var bat := 0.13 * sin(q.ch_t * 15.0)
	for i in 2:
		var c := -1.0 if i == 0 else 1.0
		if q.act != Joueur.RIEN and (c > 0.0) != q.lefty: continue # il tire ou il passe : seul l'autre bras est libre
		var du_cote := clampf(l.y * c, -1.0, 1.0) # 1 : bras du côté où il part, il cherche un appui ; -1 : bras opposé, levé en balancier
		var but := Vector3(0.24 + 0.16 * l.x, 1.36 - 0.30 * du_cote + 0.10 * maxf(0.0, -l.x) + bat * c, c * (0.50 + 0.05 * du_cote)) # jamais tout à fait tendu
		var w := k
		if tenu and (c > 0.0) != q.lefty: w *= 0.22 # le ballon ne quitte pas sa main
		elif tenu: w *= 0.8
		if i == 0: gauche = gauche.lerp(but, w)
		else: droite = droite.lerp(but, w)
	return [gauche, droite, minf(taux, 20.0) if not tenu and q.act == Joueur.RIEN else taux]

## Part du déséquilibre : monte d'un coup, tient, puis s'efface quand les appuis reviennent dessous.
static func vigueur(t: float, f: int) -> float:
	if t <= 0.0 or f == AUCUN: return 0.0
	var d: float = REGLAGE.duree[f]
	return smoothstep(0.0, 0.20, t) * (1.0 - smoothstep(0.42 * d, d, t))
## Part du geste du défenseur.
static func geste(t: float, g: int) -> float:
	return 0.0 if t <= 0.0 or g == RIEN else smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.55 * DUREE_GESTE[g], DUREE_GESTE[g], t))

## Le défenseur pose les mains sur lui : sur le buste pour pousser, à l'épaule pour le tirer, autour de la taille pour le ceinturer.
static func mains_geste(s: Regles, q: Joueur, gauche: Vector3, droite: Vector3, taux: float) -> Array:
	var k := geste(q.ge_t, q.ge)
	if k <= 0.0 or not q.act in [Joueur.RIEN, Joueur.CONTRE]: return [gauche, droite, taux]
	var v := s.p[q.ge_v]
	var l := Vector2(v.x - q.x, v.z - q.z).rotated(-q.yaw)
	var n := l.normalized(); var loin := l.length(); var h := v.h / q.h; var y := (v.y - q.y) / q.h
	var g := gauche; var d := droite
	match q.ge:
		POUSSE:
			var bras := minf(loin - 0.16, 0.50 + 0.26 * smoothstep(0.03, 0.20, q.ge_t)) # les bras se tendent et accompagnent
			var t := Vector2(-n.y, n.x) * 0.13
			g = Vector3(n.x * bras - t.x, y + 1.28 * h, n.y * bras - t.y); d = Vector3(n.x * bras + t.x, y + 1.34 * h, n.y * bras + t.y)
		TIRE: # une main accroche l'épaule, puis ramène à lui
			var bras := lerpf(minf(loin - 0.10, 0.72), 0.34, smoothstep(0.14, 0.44, q.ge_t))
			var m := Vector3(n.x * bras, y + 1.34 * h, n.y * bras)
			if l.y >= 0.0: d = m; g = g.lerp(Vector3(0.40, 1.10, -0.26), 0.6)
			else: g = m; d = d.lerp(Vector3(0.40, 1.10, 0.26), 0.6)
		CEINTURE:
			var bras := minf(loin + 0.02, 0.64)
			var t := Vector2(-n.y, n.x) * 0.20
			g = Vector3(n.x * bras - t.x, y + 1.02 * h, n.y * bras - t.y); d = Vector3(n.x * bras + t.x, y + 1.10 * h, n.y * bras + t.y)
	var f: float = [0.0, 0.55, 1.0, 1.0][q.ge_f]
	return [gauche.lerp(g, k * f), droite.lerp(d, k * f), 30.0]
