class_name DuelTir
## Duel au tir : à 6 m, seul devant le gardien, le tireur choisit son coin pendant son envol. Le gardien anticipe légèrement :
## peu avant le lâcher, il commence à partir d'un côté, le plus souvent celui qui est visé. Changer de coin à ce moment-là le prend à contre-pied.
## L'état est dans Simulation.vs. Le ralenti et la vue immersive n'appartiennent qu'à l'affichage (jeu.gd).

enum { ELAN, ARME, VOL, FINI }
const LECTURE := 0.20 ## le gardien s'engage ce temps avant le lâcher (s)
const COIN := Vector2(1.22, 0.80) ## de combien le viseur s'écarte du centre du but : largeur, hauteur
const CENTRE := 0.98

const TRANCHE := 240.0 ## en match : un à trois duels par tranche de quatre minutes, le nombre tiré au sort
const REPOS := 30.0    ## entre deux duels, au moins

## Un tir demandé par une personne devient-il un duel ? À 6 m, face au but, seul devant le gardien, quand le tirage de la tranche le prévoit.
static func propose(s: Simulation, q: Joueur, c: Commande) -> bool:
	if not s.vs_actif or not s.vs.is_empty() or s.coup_jete or c.geste >= 0 and c.geste != Gestes.SUSPENSION:
		return false
	var n := int(s.clock / TRANCHE)
	if not s.vs_plan.has(n): # instants à partir desquels un tir à 6 m devient un duel ; le premier vient tôt, pour qu'il y en ait au moins un
		var nb := 1 + s.vs_alea.randi() % 3
		var l := []
		for i in nb: l.append(n * TRANCHE + TRANCHE * (minf(0.25, 0.75 / nb) * s.vs_alea.randf() if i == 0 else (i + s.vs_alea.randf()) / nb * 0.75))
		s.vs_plan[n] = l
	var k := s.p[(1 - q.team) * 7]
	var prevus: Array = s.vs_plan[n]
	if prevus.is_empty() or s.clock < prevus[0] or s.clock < s.vs_fin + REPOS or not a_six_metres(s, q, clampf((s.clock - prevus[0]) / 40.0, 0.0, 1.0), clampf((s.clock - prevus[0] - 40.0) / 50.0, 0.0, 2.0) if s.vs_fin < n * TRANCHE else 0.0) or k.off or k.act != 0:
		return false
	prevus.remove_at(0); s.vs_fin = s.clock
	ouvrir(s, q, s.commandes.find(c))
	s.annonce = "Duel ! Joueur %d : tenez une direction, puis tirez. Joueur %d, au but : choisissez où plonger" % [s.vs.com + 1, s.vs.com2 + 1] if s.vs.com2 >= 0 else "Duel au tir !" if c.validera else "Duel ! Choisissez votre coin avec les directions"
	s.annonce_n += 1
	return true

## Au sol, à moins de 8 m et sans défenseur entre lui et le but. attente : de 0 à 1, un duel qui tarde à venir se contente d'un peu moins de place, et de 8,6 m.
## encore : de 0 à 2, toujours aucun duel ; 9 m et un défenseur tout proche suffisent alors, puis n'importe quel tir au sol de près, pour qu'il y en ait un.
static func a_six_metres(s: Simulation, q: Joueur, attente := 0.0, encore := 0.0) -> bool:
	var d: float = s.dir[q.team]
	if q.y > 0.02 or absf(q.z) > 4.6 + 0.8 * encore or Terrain.zone_dist(Regles.DL - d * q.x, q.z) > 8.0 + 0.6 * attente + 0.4 * encore:
		return false
	var ici := Vector2(q.x, q.z)
	for r in range(1, 7):
		var o := s.p[(1 - q.team) * 7 + r]
		var ou := Vector2(o.x, o.z)
		if not o.off and Geometry2D.get_closest_point_to_segment(ou, ici, Vector2(d * Regles.DL, q.z * 0.2)).distance_to(ou) < 0.75 - 0.45 * attente - 0.15 * encore:
			return false
	return true

## La personne vise ou garde le but : ses directions ne déplacent plus personne.
static func dirige(s: Simulation, c: Commande) -> bool:
	return not s.vs.is_empty() and s.vs.e <= ARME and s.vs.com >= 0 and s.entr.is_empty() and (c == s.commandes[s.vs.com] or s.vs.com2 >= 0 and c == s.commandes[s.vs.com2])

## com : la personne qui tire ; com2 : celle de l'équipe d'en face, qui prend le gardien.
static func ouvrir(s: Simulation, q: Joueur, com: int) -> void:
	var com2 := -1
	for i in s.commandes.size():
		if s.commandes[i].team != q.team and s.entr.is_empty(): com2 = i
	if com2 >= 0: s.commandes[com2].vise_auto = true
	s.vs = {q = q.id, k = (1 - q.team) * 7, com = com, com2 = com2, e = ELAN, t = 0.0, y = CENTRE, z = 0.0, ant = 0, lu = false, valide = false, res = ""}
	if com >= 0 and com < s.commandes.size(): s.commandes[com].vise_auto = true # rien n'est encore tenu

## Avant la fin de la course d'élan : 0 ; puis part de l'envol déjà passée, 1 au lâcher.
static func avancement(s: Simulation) -> float:
	var q := s.p[s.vs.q]
	return 0.0 if s.vs.e == ELAN else 1.0 if s.vs.e > ARME else clampf(q.at / (Gestes.TIRS[q.shot].rel * q.ad), 0.0, 1.0)

## Vitesse du jeu pendant l'envol. Au clavier et à la manette : presque arrêté le temps de viser, un peu moins lent une fois le gardien parti, puis normal dès que TIR est pressé.
## Au doigt : la même lenteur jusqu'à la frappe.
static func allure(s: Simulation) -> float:
	var av := avancement(s)
	if s.vs.valide: return 1.0
	if not s.commandes[maxi(0, s.vs.com)].validera: return lerpf(0.17, 1.0, smoothstep(0.70, 1.0, av))
	return lerpf(lerpf(LENT, MOINS_LENT, smoothstep(DEPART - 0.04, DEPART + 0.06, av)), 1.0, smoothstep(0.92, 1.0, av))
const LENT := 0.07
const MOINS_LENT := 0.28
const DEPART := 0.5 ## part de l'envol passée quand le gardien s'engage

static func suivre(s: Simulation) -> void:
	var v := s.vs
	var q := s.p[v.q]
	v.t += Regles.DT
	if v.e == ELAN and q.act == Joueur.TIR:
		v.e = ARME; v.t = 0.0
	if v.e == ARME and q.released:
		v.e = VOL; v.t = 0.0
	if v.e <= ARME and s.entr.is_empty() and (s.porteur() != q or s.phase != Regles.Phase.JEU): # sifflé avant le lâcher : le jeu reprend sa vue normale
		_rendre(s, v); s.vs = {}
		return
	if v.e <= ARME and (s.porteur() != q or s.phase != Regles.Phase.JEU) or v.e == VOL and (s.b.kind != Regles.K_TIR or s.phase != Regles.Phase.JEU or v.t > 1.2):
		v.res = "but" if s.b.etat == Regles.B_FILET else "arrêt" if s.p[v.k].act == Joueur.PARADE else "manqué"
		v.e = FINI; v.t = 0.0
		if v.com >= 0:
			s.annonce = ("But à contre-pied" if v.ant == -signf(v.z - s.p[v.k].z * 0.5) else "But") if v.res == "but" else "Le gardien est parti du bon côté" if v.res == "arrêt" and v.ant == signf(v.z) and v.ant != 0 else "Arrêt du gardien" if v.res == "arrêt" else "Raté"
			s.annonce_n += 1
	var c: Commande = s.commandes[v.com] if v.com >= 0 and v.com < s.commandes.size() else null
	if v.e >= VOL:
		_rendre(s, v)
		if v.e == FINI and v.t > (1.2 if v.res == "but" else 0.35) and s.entr.is_empty(): s.vs = {} # ballon repoussé : le match continue
		return
	if v.com2 >= 0: s.commandes[v.com2].arme = true
	_viser(s, v, q, c)
	if v.e == ARME:
		q.aim.y = v.y; q.aim.z = v.z
		if not v.lu and Gestes.TIRS[q.shot].rel * q.ad - q.at <= LECTURE: _anticiper(s, v, q)

static func _rendre(s: Simulation, v: Dictionary) -> void:
	for i: int in [v.com, v.com2]:
		if i >= 0 and i < s.commandes.size(): s.commandes[i].arme = false

## Direction tenue par la personne qui garde le but, dans le repère de la salle : x vers +z, y vers le haut, de -1 à 1.
static func _garde(s: Simulation, v: Dictionary) -> Vector2:
	if v.com2 < 0 or s.commandes[v.com2].vise_auto:
		return Vector2.ZERO
	var c := s.commandes[v.com2]
	var w := Vector2(c.vise_h, c.vise_v * 2.0 - 1.0)
	w = (w * w.length() / maxf(0.01, maxf(absf(w.x), absf(w.y)))).clamp(-Vector2.ONE, Vector2.ONE)
	return Vector2(w.x * s.dir[s.p[v.q].team], w.y)

## Au lâcher, à cinq mètres, il est trop tard pour réagir : tout dépend du départ. Une personne au but plonge là où elle le demande ;
## le gardien automatique parti du bon côté finit une fois sur deux sur le ballon, parti de l'autre il ne revient pas. Resté au centre, il attend le ballon.
static func plonger(s: Simulation, k: Joueur, q: Joueur) -> bool:
	var v := s.vs
	if v.is_empty() or v.q != q.id:
		return false
	if v.com2 < 0:
		if v.ant == 0: return false
		var but := 0.0 if absf(v.z) < 0.3 else signf(v.z)
		if v.ant == but and s.rnd() < Regles.REGLAGE.vs_fin: _plonge_vers(s, k, q, Vector2(q.aim.z, q.aim.y))
		elif v.ant != but: # il va au bout de son plongeon, du mauvais côté
			_plonge_vers(s, k, q, Vector2(v.ant * COIN.x, CENTRE + (s.rnd() - 0.4) * COIN.y))
		return true
	var w := _garde(s, v)
	if w.length() < 0.3:
		v.ant = 0
		return false
	v.ant = int(signf(w.x)) if absf(w.x) > 0.3 else 0
	_plonge_vers(s, k, q, Vector2(w.x * COIN.x, CENTRE + w.y * COIN.y))
	return true

## Il coupe la trajectoire du ballon vers ce point du but (largeur, hauteur), là où il se trouve.
static func _plonge_vers(s: Simulation, k: Joueur, q: Joueur, ou: Vector2) -> void:
	var d: float = s.dir[q.team]
	var plan := k.x - d * 0.3
	var tv := absf(plan - s.b.x) / maxf(4.0, absf(s.b.vx))
	var coin := Vector3(d * Regles.DL, ou.y, ou.x)
	var pt := Vector3(s.b.x, s.b.y, s.b.z).lerp(coin, clampf((plan - s.b.x) / (coin.x - s.b.x), 0.0, 1.0))
	s._parer(k, Vector3(plan, maxf(0.12, pt.y), clampf(pt.z, k.z - 1.7, k.z + 1.7)), 0.0, tv, false)
	k.sv_d = maxf(tv * 0.95, 0.15); k.ad = k.sv_d + 0.55; k.bit = false

## La mire est là où la personne la place ; rien de tenu : elle reste où elle est. Une fois validée, elle ne bouge plus.
static func _viser(s: Simulation, v: Dictionary, q: Joueur, c: Commande) -> void:
	if c == null:
		return
	c.arme = true
	if v.valide:
		return
	if not c.vise_auto:
		var ou := point(s, c); v.z = ou.x; v.y = ou.y
	if c.valide and v.e == ARME: v.valide = true

## Point du but visé : largeur, hauteur. Au doigt, du cercle au carré : une direction vaut un bord du but, une diagonale un coin.
static func point(s: Simulation, c: Commande) -> Vector2:
	var w := Vector2(c.vise_h, c.vise_v * 2.0 - 1.0)
	if not c.validera: w *= w.length() / maxf(0.01, maxf(absf(w.x), absf(w.y)))
	w = w.clamp(-Vector2.ONE, Vector2.ONE)
	return Vector2(s.dir[c.team] * w.x * COIN.x, CENTRE + w.y * COIN.y)

static func _anticiper(s: Simulation, v: Dictionary, q: Joueur) -> void:
	v.lu = true
	var k := s.p[v.k]
	var vise := signf(v.z - k.z * 0.5) if absf(v.z) > 0.3 else 1.0 if s.rnd() < 0.5 else -1.0
	var r := s.rnd()
	if v.com2 >= 0: # une personne garde le but : il penche du côté qu'elle tient, et elle peut encore changer d'avis
		var w := _garde(s, v)
		v.ant = int(signf(w.x)) if absf(w.x) > 0.3 else 0
	else: v.ant = int(vise if r < Regles.REGLAGE.vs_juste else -vise if r < Regles.REGLAGE.vs_juste + Regles.REGLAGE.vs_faux else 0.0)
	if v.ant == 0 or k.off:
		return
	Parades.engager(s, k, Parades.ELAN, Vector3(k.x - s.dir[q.team] * 0.3, 1.25, k.z + v.ant * 0.85), 0.0, 0.36, 1.04)
	k.but = Vector2(k.x, k.z + v.ant * 0.5); k.tsp = 3.4

## Élan d'entraînement : trois pas vers le but, puis la suspension.
static func elan(s: Simulation, q: Joueur) -> void:
	var d: float = s.dir[q.team]
	if s.vs.is_empty():
		ouvrir(s, q, 0)
		if not s.entr.has("vu"): # la consigne, une fois
			s.entr.vu = true; s.annonce = "Placez la mire, surveillez le gardien, puis tirez" if s.commandes[0].validera else "Choisissez votre coin avec les directions, et surveillez le gardien"; s.annonce_n += 1
	q.tx = d * (Regles.DL - 6.0); q.tz = q.z * 0.8; q.tsp = 5.6; q.face_on = false
	if Terrain.zone_dist(Regles.DL - d * q.x, q.z) < 7.2 and q.y <= 0.02 and q.act == 0:
		s.lancer_tir(q, Gestes.SUSPENSION, s.vs.y, s.vs.z, 0.9)
