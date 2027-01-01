class_name Rythme
## Changement de rythme, ballon en main : l'arrière marche en dribblant, à deux mètres de son vis-à-vis, et l'emmène un peu du mauvais côté ;
## puis il part d'un coup dans l'intervalle, à pleine vitesse. Le défenseur endormi met un temps à réagir : il est encore planté quand
## l'attaquant est lancé. Intervalle trop étroit : il part quand même vers lui et joue son un contre un.
## Une fois de temps en temps, pendant la circulation posée ; jamais quand un bloc, une course ou une combinaison est en place.

const ENDORT := 2      ## allure du porteur (Joueur.ai_mode) : il temporise
const MARCHE := 1.15   ## vitesse du temps faible (m/s)
const REPOS := 12.0    ## secondes entre deux changements de rythme d'une même équipe

static func _ici(d: float, t: float, prof: float) -> Vector2:
	var a := Terrain.arc_point(t, prof)
	return Vector2(d * (Regles.DL - a.x), d * a.y)
static func _t(q: Joueur, d: float) -> float:
	return Terrain.arc_t(Regles.DL - d * q.x, d * q.z, 7.5)

## Vrai tant que le porteur joue son changement de rythme.
static func jouer(s: Simulation, q: Joueur, e: Regles.Equipe, d: float, zd: float) -> bool:
	if q.ai_mode == ENDORT:
		return _temporiser(s, q, e, d, zd)
	if q.ai_mode == Simulation.ENGOUFFRE and q.ai_t > 0.2 and s.t - e.rythme_t < 3.5 and e.rythme_j == q.id:
		return _conclure(s, q, d, zd)
	if not s.entr.is_empty() or q.ai_t > Regles.DT * 1.5 or e.st != Regles.PLACE or s.passif or not e.combo.is_empty() or e.mvt != Appels.RIEN or e.passes >= e.fort_a or s.t - e.rythme_t < REPOS:
		return false # envisagé une seule fois, à la prise de balle
	if q.role not in [Terrain.ARG, Terrain.DC, Terrain.ARD] or q.y > 0.02 or q.dribbled or zd < 9.4 or zd > 12.6:
		return false
	var nd := s.adversaire_proche(q)
	var o := s._proche
	if o == null or nd < 1.9 or nd > 4.8 or o.act != 0 or o.ai_cd > 0.0 or Vector2(o.x - q.x, o.z - q.z).normalized().dot(Vector2(d * Regles.DL - q.x, -q.z).normalized()) < 0.75:
		return false
	var cote := _cote(s, q, o, d)
	if cote == 0.0 or s.rnd() > Regles.REGLAGE.rythme:
		return false
	e.rythme_t = s.t; e.rythme_j = q.id; q.essai = true; q.ai_mode = ENDORT; q.ai_t = 0.0; q.ai_tx = -cote # il marche à l'opposé du côté où il partira
	s.commencer_dribble(q)
	s.evt("rythme-lent", q.team, q.id)
	return _temporiser(s, q, e, d, zd)

static func _temporiser(s: Simulation, q: Joueur, e: Regles.Equipe, d: float, zd: float) -> bool:
	var nd := s.adversaire_proche(q)
	var o := s._proche
	if q.contact > 0.0 or nd < 1.25 or not q.drib: # le défenseur est monté sur lui : il donne
		q.ai_mode = 0; s._decaler(q)
		return true
	if q.ai_t < 0.9 + 0.5 * Regles.hash1(q.id * 3.1 + floorf(e.rythme_t)):
		var bord := _ici(d, _t(q, d) + q.ai_tx * 0.2, zd) # le long de la défense, en reculant un peu s'il en est trop près
		var v := (bord - Vector2(q.x, q.z)).normalized() + Vector2(-d, 0.0) * clampf(11.1 - zd, 0.0, 0.9)
		v = v.normalized() * 1.5
		q.tx = q.x + v.x; q.tz = q.z + v.y; q.tsp = MARCHE
		return true
	var cote := _cote(s, q, o, d)
	var pt := _voie(s, q, o, d, cote) if cote != 0.0 else Vector2.INF
	q.ai_t = 0.0; e.elan = s.t
	if o.ctrl < 0 and o.act == 0: # endormi : planté, encore tourné du côté où il l'emmenait
		o.leurre_t = lerpf(Regles.REGLAGE.rythme_min, Regles.REGLAGE.rythme_max, s.rnd()); o.ai_cd = o.leurre_t; o.retenu = o.leurre_t + 0.3 # battu, il ne compte plus que s'il est sur sa course
		o.leurre = Vector2(o.x + o.vx * 0.15, o.z + o.vz * 0.15)
	s.evt("rythme", q.team, q.id)
	if pt != Vector2.INF:
		q.ai_mode = Simulation.ENGOUFFRE; q.ai_tx = pt.x; q.ai_tz = pt.y
		return s._engouffrer(q, e, q.team, d, zd)
	q.ai_mode = Simulation.CHERCHE
	return s._tenter_duel(q, e, d, zd)

## Lancé, son vis-à-vis dans le dos : il finit lui-même dès qu'il est assez près et que personne ne se dresse devant lui.
## Faux : il continue sa course, ou décale si un autre défenseur a fermé (Simulation._engouffrer).
static func _conclure(s: Simulation, q: Joueur, d: float, zd: float) -> bool:
	if zd > 8.9 or q.contact > 0.0 or s.demarque(q) < 1.0:
		return false
	var g := Vector2(d * Regles.DL - q.x, clampf(q.z, -1.0, 1.0) - q.z).normalized()
	for r in range(1, 7):
		var o := s.p[(1 - q.team) * 7 + r]
		var v := Vector2(o.x - q.x, o.z - q.z)
		if not o.off and v.dot(g) > 0.1 and v.length() < 3.0 and absf(v.cross(g)) < (0.5 if o.retenu > 0.0 else 0.75): return false
	s.ia_tirer(q, -1)
	s.evt("rythme-tir", q.team, q.id)
	return true

## Largeur libre d'un côté du défenseur (m), jusqu'à son voisin ou jusqu'au bord.
static func _large(s: Simulation, o: Joueur, d: float, cote: float) -> float:
	var t := _t(o, d)
	var l := (0.92 - t * cote) * Simulation.ARC
	for r in range(1, 7):
		var x := s.p[o.team * 7 + r]
		var m := (_t(x, d) - t) * cote * Simulation.ARC
		if not x.off and x != o and m > 0.2 and Terrain.zone_dist(Regles.DL - d * x.x, x.z) < 10.5: l = minf(l, m)
	return l

## Point visé derrière lui, d'un côté : au milieu de l'intervalle, sans passer à portée de bras de personne. INF : trop étroit.
static func _voie(s: Simulation, q: Joueur, o: Joueur, d: float, cote: float) -> Vector2:
	var large := _large(s, o, d, cote)
	if large < 2.3:
		return Vector2.INF
	var pt := _ici(d, _t(o, d) + cote * clampf(large * 0.5 + 0.2, 1.3, 2.1) / Simulation.ARC, 6.9)
	var ici := Vector2(q.x, q.z)
	for r in range(1, 7):
		var x := s.p[o.team * 7 + r]
		var v := Vector2(x.x, x.z)
		if not x.off and Geometry2D.get_closest_point_to_segment(v, ici, pt).distance_to(v) < (0.85 if x == o else 1.0):
			return Vector2.INF
	return pt

## Côté où partir, dans le sens de l'arc : le plus large où il passe ; à défaut, le plus large où un duel débouche ; 0 : aucun.
static func _cote(s: Simulation, q: Joueur, o: Joueur, d: float) -> float:
	var best := 0.0
	var bs := 1.8
	for c: float in [1.0, -1.0]:
		var l := _large(s, o, d, c) + (2.0 if _voie(s, q, o, d, c) != Vector2.INF else 0.0)
		if l > bs:
			bs = l; best = c
	return best
