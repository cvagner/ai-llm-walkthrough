class_name Appels
## Jeu sans ballon en attaque placée : un seul mouvement à la fois par équipe, suivi dans Equipe.mvt*.
##   Bloc : le pivot attend dos au but, derrière un défenseur. Le porteur vient fixer ce défenseur ; le pivot fait alors un ou deux pas
##   en avant et colle presque son dos à son épaule, puis ne bouge plus. Le porteur part de ce côté : en le suivant, le défenseur bute
##   dans le dos du pivot et doit le contourner. Le porteur prend l'intervalle ou sert le pivot d'une passe à rebond.
##   Rentrée : l'ailier opposé au ballon quitte son coin, longe la défense et s'installe en deuxième pivot.
##   Induction : un arrière sans ballon attaque un défenseur, l'emmène avec lui et ouvre l'intervalle de son voisin.

enum { RIEN, BLOC, RENTREE, INDUCTION }
const FIXE := 5.0 ## distance du porteur au défenseur à partir de laquelle le pivot vient bloquer ; pour une personne, il vient tout de suite
const IMMOBILE := 0.6 ## règle 8.1c : on ne barre le chemin que sur place, du buste ; en deçà de cette allure (m/s), il est planté
const NOMS := ["", "Bloc du pivot", "Rentrée d'ailier", "Induction"]
const ARC := Simulation.ARC

## Point de la salle à la position t de l'arc, à prof mètres du but.
static func _ici(d: float, t: float, prof: float) -> Vector2:
	var a := Terrain.arc_point(t, prof)
	return Vector2(d * (Regles.DL - a.x), d * a.y)
static func _t(q: Joueur, d: float) -> float:
	return Terrain.arc_t(Regles.DL - d * q.x, d * q.z, 7.5)
static func _prof(q: Joueur, d: float) -> float:
	return Terrain.zone_dist(Regles.DL - d * q.x, d * q.z)

## Première ligne de la défense adverse, de gauche à droite : [position sur l'arc, joueur]. En 1-5, un n° 2 aligné avec l'avancé en fait encore partie.
static func _ligne(s: Simulation, team: int) -> Array:
	var d: float = s.dir[team]
	var l := []; var un_cinq := DefenseAvancee.active(s, 1 - team)
	for r in range(1, 7):
		var o := s.p[(1 - team) * 7 + r]
		if not o.off and _prof(o, d) < (DefenseAvancee.ligne(r) if un_cinq else 8.4):
			l.append([_t(o, d), o])
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return l
static func _vis_a_vis(l: Array, t: float) -> int:
	var i := 0
	for k in l.size():
		if absf(l[k][0] - t) < absf(l[i][0] - t): i = k
	return i

static func finir(s: Simulation, e: Regles.Equipe) -> void:
	e.mvt = RIEN; e.mvt_e = 0; e.mvt_j = -1; e.mvt_fin = s.t

## Le pivot bloque, ou il est presque en place.
static func bloc_proche(s: Simulation, e: Regles.Equipe) -> bool:
	return e.mvt == BLOC and (e.mvt_e == 1 or e.mvt_e == 0 and Vector2(s.p[e.mvt_j].x, s.p[e.mvt_j].z).distance_to(e.mvt_p) < 1.6)

static func _lancer(e: Regles.Equipe, type: int, j: Joueur, o: Joueur, c: Joueur, cote: float) -> void:
	e.mvt = type; e.mvt_e = 0; e.mvt_pas = false; e.mvt_d = false; e.mvt_choc = false; e.mvt_t = 0.0; e.mvt_j = j.id; e.mvt_o = o.id if o != null else -1; e.mvt_c = c.id if c != null else -1; e.mvt_s = cote

## À chaque pas de l'attaque placée : choisit un mouvement ou fait avancer celui qui est en cours.
static func suivre(s: Simulation, team: int, h: Joueur) -> void:
	var e := s.tm[team]
	for r in Simulation.AILES:
		var a := s.p[team * 7 + r]
		if a.dedans and e.mvt != RENTREE and a != h: a.dedans = false
	if e.st != Regles.PLACE or not e.combo.is_empty() or s.coup_jete or s.poss != team:
		if e.mvt != RIEN: finir(s, e)
		e.mvt_vu = -1
		return
	if e.mvt == RIEN:
		_choisir(s, team, e, h)
		return
	e.mvt_t += Regles.DT
	var j := s.p[e.mvt_j]
	if j.off or j.ctrl >= 0 or e.mvt_o >= 0 and s.p[e.mvt_o].off or j == h and e.mvt != RENTREE and not (e.mvt == INDUCTION and e.mvt_e == 0):
		finir(s, e)
		return
	match e.mvt:
		BLOC: _bloc(s, team, e, j, h)
		RENTREE: _rentree(s, team, e, j)
		INDUCTION: _induction(s, team, e, j, h)

static func _choisir(s: Simulation, team: int, e: Regles.Equipe, h: Joueur) -> void:
	if h == null or h.team != team or h.role == Terrain.GB or Simulation.est_pivot(h) or h.act != 0:
		return
	var impose: bool = s.entr.get("kind", "") == "appel" and not s.entr.fait
	var perso := h.ctrl >= 0 # une personne garde le ballon plus longtemps et ne lit pas les intentions : le pivot se propose jusqu'à être en place
	if not impose and (not s.entr.is_empty() or h.id == e.mvt_vu and not (perso and s.t > e.mvt_re) or s.t - e.mvt_fin < (1.2 if perso else 2.5)) or _prof(h, s.dir[team]) > 12.5:
		return
	e.mvt_vu = h.id; e.mvt_re = s.t + 0.5
	var r := s.rnd()
	var type := RIEN
	if impose: type = s.entr.ci
	else:
		var bloc: float = Regles.REGLAGE.bloc_perso if perso else Regles.REGLAGE.bloc
		if r < bloc: type = BLOC
		elif r < bloc + Regles.REGLAGE.induction: type = INDUCTION
		elif r < bloc + Regles.REGLAGE.induction + Regles.REGLAGE.rentree: type = RENTREE
	var parti := false
	match type:
		BLOC: parti = _preparer_bloc(s, team, e, h)
		INDUCTION: parti = _preparer_induction(s, team, e, h)
		RENTREE: parti = _preparer_rentree(s, team, e, h)
	if impose and parti:
		s.entr.fait = true; s.annonce = NOMS[type]; s.annonce_n += 1

## Celui qui va attaquer : la personne aux commandes si elle a le ballon, sinon l'arrière servi ensuite.
static func _servi(s: Simulation, team: int, e: Regles.Equipe, h: Joueur) -> Joueur:
	var i := Simulation.rang(h.role)
	if h.ctrl >= 0:
		return h if i > 0 and i < 4 else null
	var k := 1 if i == 0 else 3 if i == 4 else i + e.circ
	return s.coeq(team, Terrain.CHAINE[k]) if k > 0 and k < 4 else null

# ---------- bloc
## Sa place d'attente, fixe : derrière le défenseur, au bord de la surface.
static func _derriere(o: Joueur, d: float, cote: float) -> Vector2:
	return _ici(d, _t(o, d) + cote * 0.22 / ARC, maxf(6.32, _prof(o, d) - 0.98))
## Là où il pose son bloc : le dos contre l'épaule du défenseur, à peine derrière lui, du côté de l'intervalle.
static func _epaule(o: Joueur, d: float, cote: float) -> Vector2:
	return _ici(d, _t(o, d) + cote * 0.49 / ARC, maxf(6.42, _prof(o, d) - 0.12))
## Sens de l'intervalle le long de la surface, puis vers le terrain.
static func _reperes(q: Joueur, d: float, cote: float) -> Array:
	var t := _t(q, d)
	return [(_ici(d, t + 0.03, 7.0) - _ici(d, t - 0.03, 7.0)).normalized() * cote, (_ici(d, t, 8.0) - _ici(d, t, 7.0)).normalized()]

static func _preparer_bloc(s: Simulation, team: int, e: Regles.Equipe, h: Joueur) -> bool:
	var c := _servi(s, team, e, h)
	var pv := s.coeq(team, Terrain.PVT)
	var l := _ligne(s, team)
	if c == null or pv == null or pv.act != 0 or pv.ctrl >= 0 or l.size() < 2:
		return false
	var d: float = s.dir[team]
	var i := _vis_a_vis(l, _t(c, d))
	var bs := -9.0
	var cote := 0
	for k: int in [1, -1]:
		if i + k < 0 or i + k >= l.size():
			continue
		var large: float = absf(l[i + k][0] - l[i][0]) * ARC
		var n := large - 0.45 * _epaule(l[i][1], d, k).distance_to(Vector2(pv.x, pv.z))
		var depart := Vector2(c.x, c.z)
		var bout := _ici(d, l[i][0] + k * minf(large * 0.5 + 0.4, 1.9) / ARC, 6.9)
		var barre := false # un défenseur avancé tient déjà ce couloir
		for r in range(1, 7):
			var x := s.p[(1 - team) * 7 + r]
			var v := Vector2(x.x, x.z)
			if not x.off and x != l[i][1] and Geometry2D.get_closest_point_to_segment(v, depart, bout).distance_to(v) < 0.95: barre = true
		if large > 2.2 and not barre and n > bs:
			bs = n; cote = k
	if cote == 0 or _epaule(l[i][1], d, cote).distance_to(Vector2(pv.x, pv.z)) > 6.0:
		return false
	_lancer(e, BLOC, pv, l[i][1], c, cote)
	return true

## Le ballon est à lui, ou lui arrive.
static func _a_lui(s: Simulation, h: Joueur, c: Joueur) -> bool:
	return c == h or s.b.kind == Regles.K_PASSE and s.b.cible == c.id or h != null and h.act == Joueur.PASSE and h.pass_to == c.id

static func _bloc(s: Simulation, team: int, e: Regles.Equipe, pv: Joueur, h: Joueur) -> void:
	var d: float = s.dir[team]
	var o := s.p[e.mvt_o]
	var c := s.p[e.mvt_c]
	var ici := Vector2(pv.x, pv.z)
	if e.mvt_e == 0:
		if h != null and h != c and h.ctrl >= 0 and h.act == 0: # la personne a donné le ballon ailleurs : il va bloquer pour le nouveau porteur
			if _servi(s, team, e, h) != null: # chez l'ailier, le pivot attend que le ballon revienne
				if not _preparer_bloc(s, team, e, h): finir(s, e)
				return
		var arrive := _a_lui(s, h, c) and (c.ctrl >= 0 or Vector2(c.x - o.x, c.z - o.z).length() < FIXE) # assez près pour que le défenseur doive le suivre
		if e.mvt_pas and not _a_lui(s, h, c): # le ballon est parti ailleurs pendant ses pas
			finir(s, e)
			return
		if not e.mvt_pas: # fixe, dos au but
			e.mvt_p = _derriere(o, d, e.mvt_s)
			if arrive and ici.distance_to(e.mvt_p) < 0.5:
				e.mvt_pas = true; e.mvt_t = 0.0
			elif e.mvt_t > 2.4: finir(s, e)
			return
		var ep := _epaule(o, d, e.mvt_s)
		e.mvt_p = ep + Vector2(o.vx, o.vz) * 0.2 # là où il sera, sinon il court derrière lui sans le rattraper
		if ici.distance_to(ep) < 0.22:
			e.mvt_e = 1; e.mvt_t = 0.0; e.mvt_p = ici; e.mvt_d = false; e.mvt_lit = s.rnd() < Regles.REGLAGE.bloc_lu
			s.evt("bloc", team, pv.id)
		elif e.mvt_t > 1.2:
			finir(s, e)
	elif e.mvt_e == 1: # planté : quand le porteur part de son côté, le défenseur qui le suit bute dans son dos (Regles._buter)
		var l := ici.distance_to(Vector2(o.x, o.z))
		if e.mvt_t < 0.3 and not e.mvt_choc and ici.distance_to(_epaule(o, d, e.mvt_s)) < 0.3: e.mvt_p = _epaule(o, d, e.mvt_s) # il finit de se coller à lui, sans élan
		if l < 0.95 and pv.vitesse() < IMMOBILE: o.retenu = 0.12
		if not _a_lui(s, h, c) and e.mvt_t > 0.2: # le ballon est parti ailleurs : ce bloc ne sert plus
			finir(s, e)
			return
		if l > 1.9 or e.mvt_t > (3.2 if c.ctrl >= 0 else 1.9):
			_rouler(e, pv, d)
	else: # il prend l'intervalle à son tour, le défenseur dans le dos
		if e.mvt_t < 0.35 and ici.distance_to(Vector2(o.x, o.z)) < 1.3: o.retenu = 0.12
		if e.mvt_t > 1.2: finir(s, e)

static func _rouler(e: Regles.Equipe, pv: Joueur, d: float) -> void:
	e.mvt_e = 2; e.mvt_t = 0.0; e.mvt_p = _ici(d, _t(pv, d) + e.mvt_s * 0.75 / ARC, 6.45)

## Un contre un dans l'intervalle gardé : le défenseur suit le porteur et vient choquer le pivot. Tenté une fois par bloc.
static func duel(s: Simulation, q: Joueur, e: Regles.Equipe) -> bool:
	if e.mvt != BLOC or e.mvt_e != 1 or e.mvt_c != q.id or e.mvt_d or q.act != 0 or q.y > 0.02 or q.contact > 0.0 or q.steps > 1 and not q.drib:
		return false
	var o := s.p[e.mvt_o]
	var pv := s.p[e.mvt_j]
	var l := Vector2(o.x - q.x, o.z - q.z).length()
	if l < 1.35 or l > 3.3 or o.act != 0:
		return false
	var pt := voie_du_bloc(s, q)
	if pt == Vector2.INF:
		return false
	var v := (pt - Vector2(q.x, q.z)).normalized()
	for r in range(1, 7): # un second défenseur monte sur lui ou ferme déjà la sortie
		var x := s.p[(1 - q.team) * 7 + r]
		var ou := Vector2(x.x, x.z)
		if not x.off and x != o and Geometry2D.get_closest_point_to_segment(ou, Vector2(q.x, q.z), pt).distance_to(ou) < 1.25:
			return false
	var cote := signf(v.cross(Vector2(pv.x - o.x, pv.z - o.z))) # l'intervalle est à sa droite (1) ou à sa gauche (-1)
	var m := -1.0 if q.lefty else 1.0
	var type := Duels.DEBORD_BRAS if cote == m else Duels.DEBORD
	if not q.drib and q.steps + Duels.LISTE[type].nb_pas() > 3: # il lui faudrait un pas de trop
		return false
	e.mvt_d = true
	if s.rnd() > Regles.REGLAGE.bloc_duel:
		return false
	s._duel_contre(q, o, type, v.rotated(-cote * 0.28), m, true)
	o.leurre = Vector2(o.x, o.z).lerp(Vector2(pv.x, pv.z), 1.25); o.leurre_t = 0.75; o.ai_cd = 1.0
	s.evt("bloc-duel", q.team, q.id)
	return true

## Passe à rebond au pivot, dans l'intervalle qu'il vient d'ouvrir : le défenseur bloqué reste dans son dos.
static func servir_pivot(s: Simulation, q: Joueur, e: Regles.Equipe) -> bool:
	if e.mvt != BLOC or e.mvt_e < 1 or e.mvt_c != q.id or q.act != 0 or e.mvt_e == 1 and e.mvt_t < 0.3 and not e.mvt_choc:
		return false
	var pv := s.p[e.mvt_j]
	var l := Vector2(pv.x - q.x, pv.z - q.z).length()
	if l < 1.8 or l > 6.5 or not s.couloir_libre(q, pv, 0.42):
		return false
	if e.mvt_e == 1: _rouler(e, pv, s.dir[q.team])
	if not s.lancer_passe(q, pv):
		return false
	au_pivot(s, q, pv)
	return true

## Deux contre un : son défenseur est pris dans le bloc et un voisin vient fermer l'intervalle. Le pivot, qu'il laisse seul, reçoit le ballon.
static func lire(s: Simulation, q: Joueur, e: Regles.Equipe) -> bool:
	if e.mvt != BLOC or e.mvt_e != 1 or e.mvt_c != q.id or e.mvt_t < 0.45 or not e.mvt_lit:
		return false
	var d: float = s.dir[q.team]
	var pv := s.p[e.mvt_j]
	var la := _ici(d, _t(pv, d) + e.mvt_s * 0.6 / ARC, 6.6) # là où le pivot va recevoir
	var vient := false
	for r in range(1, 7):
		var x := s.p[(1 - q.team) * 7 + r]
		if x.off or x.id == e.mvt_o:
			continue
		var v := Vector2(x.x, x.z)
		if v.distance_to(la) < 1.25: # le voisin est resté sur le pivot : au porteur de tirer
			return false
		vient = vient or v.distance_to(Vector2(q.x, q.z)) < 2.4 and _prof(x, d) > 7.2
	return vient and servir_pivot(s, q, e)

## La passe part vers le pivot qui bloque : à rebond, dans l'intervalle, le défenseur dans son dos.
static func au_pivot(s: Simulation, q: Joueur, pv: Joueur) -> void:
	var e := s.tm[q.team]
	if e.mvt != BLOC or e.mvt_e < 1 or e.mvt_j != pv.id:
		return
	if e.mvt_e == 1: _rouler(e, pv, s.dir[q.team])
	q.rebond = Vector2(pv.x - q.x, pv.z - q.z).length() < 6.5
	s.evt("bloc-pivot", q.team, pv.id)

## Couloir ouvert par le bloc posé pour ce porteur, INF s'il n'y en a pas.
static func voie_du_bloc(s: Simulation, q: Joueur) -> Vector2:
	var e := s.tm[q.team]
	if e.mvt != BLOC or e.mvt_e != 1 or e.mvt_c != q.id:
		return Vector2.INF
	var d: float = s.dir[q.team]
	var t0 := _t(s.p[e.mvt_j], d)
	var large := 9.0
	for x in _ligne(s, q.team):
		var m: float = (x[0] - t0) * e.mvt_s * ARC
		if m > 0.2: large = minf(large, m)
	if large < 1.7:
		return Vector2.INF
	var pt := _ici(d, t0 + e.mvt_s * minf(large * 0.5, 1.35) / ARC, 6.9)
	return pt if s._avance(q, pt) > -0.7 else Vector2.INF

## Vers l'intervalle : il contourne d'abord le bloc, assez large pour que le défenseur ne puisse pas le toucher.
static func trajet(s: Simulation, q: Joueur, e: Regles.Equipe, but: Vector2) -> Vector2:
	if e.mvt != BLOC or e.mvt_e != 1 or e.mvt_c != q.id:
		return but
	var d: float = s.dir[q.team]
	var o := s.p[e.mvt_o]
	var po := _prof(o, d)
	if _prof(q, d) < po + 0.15:
		return but
	var bord := (Terrain.arc_t(Regles.DL - d * but.x, d * but.y, 7.5) - _t(o, d)) * e.mvt_s * ARC
	return _ici(d, _t(o, d) + e.mvt_s * clampf(bord, 1.35, 1.7) / ARC, po + 0.1)

## En attendant le bloc, il vient sur son défenseur, un peu du côté opposé : c'est en repartant qu'il l'emmènera dans le pivot.
static func fixer(s: Simulation, q: Joueur, e: Regles.Equipe) -> void:
	var o := s.p[e.mvt_o]
	if q.steps > 0 and not q.drib and not q.dribbled: # il garde ses trois pas pour l'intervalle
		s.commencer_dribble(q)
	var r := _reperes(o, s.dir[q.team], e.mvt_s)
	var pt: Vector2 = Vector2(o.x, o.z) + (r[1] as Vector2) * 2.3 - (r[0] as Vector2) * 0.2
	q.tx = pt.x; q.tz = pt.y; q.tsp = 3.6 if pt.distance_to(Vector2(q.x, q.z)) > 0.8 else 1.6

## Le mouvement prévu pour lui n'est pas encore en place : il garde le ballon un instant de plus.
static func attendre(s: Simulation, q: Joueur, e: Regles.Equipe) -> bool:
	if e.mvt_c != q.id or q.steps > 2 or q.essai:
		return false
	return e.mvt == BLOC and (e.mvt_e == 0 and q.ai_t < 1.1 or e.mvt_e == 1 and e.mvt_t < 0.25) or e.mvt == INDUCTION and e.mvt_e < 2 and q.ai_t < 0.55

## Il a le ballon et un partenaire va profiter du mouvement : il fixe, puis le sert quand le bloc est posé ou que la course peut partir.
static func servir(s: Simulation, q: Joueur, e: Regles.Equipe) -> bool:
	if e.mvt != BLOC and e.mvt != INDUCTION or e.mvt_vu != q.id or e.mvt_c == q.id or e.mvt_e > 1:
		return false
	var c := s.p[e.mvt_c]
	if c.off or q.ai_t > 1.3:
		finir(s, e)
		return false
	var pv := s.p[e.mvt_j]
	var pret := e.mvt == INDUCTION and q.ai_t > 0.35 or e.mvt == BLOC and (e.mvt_e == 1 or Vector2(pv.x, pv.z).distance_to(e.mvt_p) < 0.6)
	if pret and s.couloir_libre(q, c, 0.8) and s.lancer_passe(q, c):
		e.elan = s.t; e.circ = 1 if Simulation.rang(c.role) > Simulation.rang(q.role) else -1
		return true
	q.essai = true
	if q.steps < 2: # il menace droit devant lui pour garder son vis-à-vis
		q.tx = q.x + s.dir[q.team] * 1.0; q.tz = q.z; q.tsp = 2.6 if _prof(q, s.dir[q.team]) > 9.4 else 0.8
	return true

# ---------- rentrée d'ailier
static func _preparer_rentree(s: Simulation, team: int, e: Regles.Equipe, h: Joueur) -> bool:
	if s.coeq(team, Terrain.PVT) == null: return false # à un de moins, personne ne quitte sa place pour jouer pivot
	var i := Simulation.rang(h.role)
	var r := Terrain.ALD if i < 2 or i == 2 and e.circ < 0 else Terrain.ALG # l'ailier à l'opposé du ballon
	var a := s.coeq(team, r)
	if a == null or a.ctrl >= 0 or a.act != 0 or a.recv or absi(i - Simulation.rang(r)) < 2:
		return false
	_lancer(e, RENTREE, a, null, null, 1.0 if r == Terrain.ALD else -1.0)
	return true

## Intervalle où il s'installe : le plus proche du milieu de sa moitié d'arc.
static func _place_rentree(s: Simulation, team: int, cote: float) -> float:
	var l := _ligne(s, team)
	var best := cote * 0.17
	var bs := 9.0
	for k in range(1, l.size()):
		var m: float = (l[k][0] + l[k - 1][0]) * 0.5
		if absf(m - cote * 0.2) < bs and absf(m) < 0.45:
			bs = absf(m - cote * 0.2); best = m
	return best

static func _rentree(s: Simulation, team: int, e: Regles.Equipe, a: Joueur) -> void:
	var d: float = s.dir[team]
	var devant: float = 7.15 if s.def_sys[1 - team] == 2 else 7.7 # il longe la première ligne
	var ta := _t(a, d)
	if e.mvt_e == 0: # il sort de son coin
		e.mvt_p = _ici(d, e.mvt_s * 0.64, devant)
		if absf(ta) < 0.72 or e.mvt_t > 2.2:
			e.mvt_e = 1; e.mvt_t = 0.0; a.dedans = true
	elif e.mvt_e == 1:
		var but := _place_rentree(s, team, e.mvt_s)
		e.mvt_p = _ici(d, ta + clampf(but - ta, -0.2, 0.2), devant)
		if absf(but - ta) * ARC < 0.7 or e.mvt_t > 2.2:
			e.mvt_e = 2; e.mvt_t = 0.0
			s.evt("rentree", team, a.id)
	else: # deuxième pivot
		e.mvt_p = _ici(d, _place_rentree(s, team, e.mvt_s) + 0.05 * sin(s.t * 1.6), 6.75)
		if e.mvt_t > 4.5:
			finir(s, e)

# ---------- induction
static func _preparer_induction(s: Simulation, team: int, e: Regles.Equipe, h: Joueur) -> bool:
	var c := _servi(s, team, e, h)
	if c == null:
		return false
	var i := Simulation.rang(c.role)
	var m: Joueur = null
	for k: int in [e.circ, -e.circ]: # le voisin suivant, sinon celui qui vient de donner
		if i + k > 0 and i + k < 4 and m == null:
			var x := s.coeq(team, Terrain.CHAINE[i + k])
			if x != null and x.ctrl < 0: m = x
	var l := _ligne(s, team)
	if m == null or m == c or l.size() < 3:
		return false
	var d: float = s.dir[team]
	var cote := signf(_t(m, d) - _t(c, d))
	var j := _vis_a_vis(l, _t(c, d)) + int(cote)
	if cote == 0.0 or j < 0 or j >= l.size():
		return false
	_lancer(e, INDUCTION, m, l[j][1], c, cote)
	return true

static func _induction(s: Simulation, team: int, e: Regles.Equipe, m: Joueur, h: Joueur) -> void:
	var d: float = s.dir[team]
	var o := s.p[e.mvt_o]
	var c := s.p[e.mvt_c]
	e.mvt_p = _ici(d, _t(o, d) + e.mvt_s * 0.55 / ARC, _prof(o, d) + 1.05)
	if e.mvt_e == 0: # il part quand le ballon part
		if c == h or s.b.kind == Regles.K_PASSE and s.b.cible == c.id:
			e.mvt_e = 1; e.mvt_t = 0.0
		elif e.mvt_t > 1.6:
			finir(s, e)
	elif e.mvt_e == 1:
		if Vector2(m.x - o.x, m.z - o.z).length() < 2.8 and m.vitesse() > 3.0:
			e.mvt_e = 2; e.mvt_t = 0.0
			if o.act == 0 and o.ctrl < 0 and s.rnd() < Regles.REGLAGE.mordu: # il suit la course et laisse son intervalle
				var pt := _ici(d, _t(o, d) + e.mvt_s * 1.6 / ARC, _prof(o, d) + 0.4)
				o.leurre = pt; o.leurre_t = 0.8; o.ai_cd = 0.8; e.elan = s.t
				s.evt("induction", team, m.id)
			else:
				s.evt("induction-lue", team, m.id)
		elif e.mvt_t > 1.1:
			finir(s, e)
	elif e.mvt_t > 0.45:
		finir(s, e)

## Pendant un enclenchement, le pivot en place barre la route au défenseur le plus proche : dos contre lui, face au ballon.
static func ecran(e: Regles.Equipe, q: Joueur, o: Joueur) -> void:
	q.stance = 3; q.face_on = true; q.face = atan2(q.z - o.z, q.x - o.x)
	e.dos_j = q.id; e.dos_o = o.id; e.dos_r = Regles.DOS

## Course du joueur en mouvement, à la place de son placement habituel.
static func mener(s: Simulation, e: Regles.Equipe, q: Joueur) -> void:
	if e.mvt == INDUCTION and e.mvt_e == 0 or q.recv and s.b.kind == Regles.K_PASSE and s.b.cible == q.id:
		return
	q.tx = e.mvt_p.x; q.tz = e.mvt_p.y
	if e.mvt == BLOC:
		q.tsp = 5.6 if e.mvt_e == 0 else 0.55 if e.mvt_e == 1 else 5.0
		var r := _reperes(q, s.dir[q.team], e.mvt_s)
		q.face_on = true
		if e.mvt_e == 1: # le dos au défenseur, les épaules à 45 degrés de la ligne des 6 m, puis presque à 90 : il voit encore le porteur et peut tirer
			var ouvre := deg_to_rad(lerpf(38.0, 8.0, smoothstep(0.0, 0.6, e.mvt_t)))
			q.face = ((r[0] as Vector2) * cos(ouvre) + (r[1] as Vector2) * sin(ouvre)).angle()
			if q.vitesse() < IMMOBILE: q.stance = 3
		elif e.mvt_e == 0: # dos au but, il commence à tourner en faisant ses pas
			q.face = ((r[1] as Vector2) + (r[0] as Vector2) * (0.75 if e.mvt_pas else 0.0)).angle()
	elif e.mvt == RENTREE:
		q.tsp = 7.0 if e.mvt_e < 2 else 3.4; q.face_on = e.mvt_e == 2
	else:
		q.tsp = q.vmax; q.face_on = false
