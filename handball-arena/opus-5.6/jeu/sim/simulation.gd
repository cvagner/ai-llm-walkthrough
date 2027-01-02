class_name Simulation extends Regles
## Intelligence de jeu : attaque placée, montée de balle, combinaisons, défenses, gardien, arbitres,
## et joueurs dirigés par une ou plusieurs personnes (une Commande chacune).

const CH := Terrain.CHAINE
const EXTERIEURS := [Terrain.ALG, Terrain.ALD, Terrain.ARG, Terrain.ARD, Terrain.DC]
const AILES := [Terrain.ALG, Terrain.ALD]
const RECEVEURS_KF := [Terrain.ALG, Terrain.ALD, Terrain.PVT]

var _proche: Joueur = null
var _def_c := [-1, -1]
var _def_lag := [0.0, 0.0]

static func rang(r: int) -> int:
	var k: int = Terrain.RANG[r]
	return 2 if k < 0 else k
## Le pivot, ou l'ailier rentré qui joue à ses côtés.
static func est_pivot(q: Joueur) -> bool:
	return q.role == Terrain.PVT or q.dedans
static func est_ailier(r: int) -> bool:
	return r == Terrain.ALG or r == Terrain.ALD

# ---------- à un de moins
const A_TENIR := [Terrain.DC, Terrain.ARG, Terrain.ARD, Terrain.ALG, Terrain.ALD] ## si plusieurs postes sont vides, le plus central d'abord
static func _sorti(q: Joueur) -> bool:
	return q.exclu == 1 or q.exclu == 2 # à 3, il est déjà en train de rentrer

## À un de moins, pas de pivot : il tient le poste laissé vide, et l'équipe attaque avec deux ailiers et trois arrières. Il reprend le sien au retour de l'exclu.
func _tenir_postes(team: int) -> void:
	var pv := p[team * 7 + Terrain.PVT]
	var r := Terrain.PVT
	if not pv.off:
		for k: int in A_TENIR:
			if _sorti(p[team * 7 + k]): r = k; break
	if r == pv.role or not pv.off and (b.porteur == pv.id or pv.recv or pv.act != 0): # pas au milieu de son action
		return
	var e := tm[team]
	if e.mvt != Appels.RIEN: Appels.finir(self, e)
	e.combo = {}; e.etape = -1; pv.role = r

## Places des défenseurs, par joueur (1 à 6) : x sur l'arc, y distance au but, z vaut 1 pour ceux qui tiennent un bord. Au complet, celles du système choisi.
func places_def(team: int) -> Array[Vector3]:
	var l: Array[Vector3] = [Vector3.ZERO]; var n := 0
	for i in range(1, 7): n += int(not _sorti(p[team * 7 + i]))
	for i in range(1, 7):
		var rd: int = Terrain.RANG_DEF[i]
		if n == 6:
			var s: Vector2 = Terrain.SYS_DEF[def_sys[team]][rd]
			l.append(Vector3(s.x, s.y, 1.0 if rd == 0 or rd == 5 else 0.0))
			continue
		var k := 0 # son rang parmi ceux qui restent
		for j in range(1, 7): k += int(Terrain.RANG_DEF[j] < rd and not _sorti(p[team * 7 + j]))
		var bord := k == 0 or k == n - 1
		l.append(Vector3(Terrain.LARGEUR_DEF[n] * (2.0 * minf(k, n - 1) / (n - 1) - 1.0), 6.35 if bord else 6.6, 1.0 if bord else 0.0))
	return l

## Distance à l'adversaire de champ le plus proche, retenu dans _proche.
func adversaire_proche(q: Joueur) -> float:
	var bd := 1e9
	_proche = null
	var o := (1 - q.team) * 7
	for r in range(1, 7):
		var e := p[o + r]
		if e.off:
			continue
		var d := d2(e.x - q.x, e.z - q.z)
		if d < bd:
			bd = d; _proche = e
	return bd

## La même distance, sans le défenseur pris dans un bloc : il est dans le dos du pivot.
func demarque(m: Joueur) -> float:
	var bd := 1e9
	for r in range(1, 7):
		var o := p[(1 - m.team) * 7 + r]
		if not o.off and o.retenu <= 0.0:
			bd = minf(bd, d2(o.x - m.x, o.z - m.z))
	return bd
## Le pivot à servir : le mieux démarqué des deux quand un ailier est rentré.
func pivot_a_servir(q: Joueur) -> Joueur:
	var best: Joueur = null
	for r in range(1, 7):
		var m := p[q.team * 7 + r]
		if not m.off and m != q and est_pivot(m) and (best == null or demarque(m) > demarque(best)):
			best = m
	return best
## Le joueur de la chaîne de passe au rang k ; personne si l'ailier est rentré.
func voisin(team: int, k: int) -> Joueur:
	var r := coeq(team, CH[k]) if k >= 0 and k <= 4 else null
	return null if r == null or r.dedans else r

func couloir_libre(q: Joueur, r: Joueur, marge: float) -> bool:
	return couloir_vers(q, r.x, r.z, marge)
func couloir_vers(q: Joueur, x: float, z: float, marge: float) -> bool:
	var dx := x - q.x
	var dz := z - q.z
	var l2 := maxf(0.01, dx * dx + dz * dz)
	var o := (1 - q.team) * 7
	for i in range(1, 7):
		var e := p[o + i]
		if e.off:
			continue
		for vol in [0.0, 1.0]: # où il est, puis où sa course l'aura mené quand le ballon passera
			var ex := e.x - q.x
			var ez := e.z - q.z
			var k := clampf((ex * dx + ez * dz) / l2, 0.12, 0.92)
			var dt: float = vol * (0.16 + k * duree_passe(sqrt(l2)))
			ex += e.vx * dt; ez += e.vz * dt
			k = clampf((ex * dx + ez * dz) / l2, 0.12, 0.92)
			if d2(ex - dx * k, ez - dz * k) < marge * (1.0 - 0.15 * vol):
				return false
	return true

## Personne ne s'arrête : autour de sa place, un joueur garde ses appuis en mouvement (ellipse, jamais à vitesse nulle).
## Renvoie un écart en mètres : x dans l'axe du but, y en largeur.
func appuis(q: Joueur, profond: float, large: float, periode: float) -> Vector2:
	var a := TAU * (t / periode + hash1(q.id * 2.9))
	return Vector2(profond * sin(a), large * cos(a))

## La voie du but est-elle libre ? Aucun défenseur devant lui, ni assez près de sa course pour la fermer à temps.
func voie_libre(q: Joueur) -> bool:
	var d: float = dir[q.team]
	var g := Vector2(d * DL - q.x, clampf(q.z, -1.0, 1.0) - q.z)
	var l := g.length()
	if l < 0.5:
		return false
	g /= l
	var bout := l - 5.0 # au-delà, c'est la surface : seul le gardien y défend
	for r in range(1, 7):
		var o := p[(1 - q.team) * 7 + r]
		if o.off:
			continue
		var v := Vector2(o.x - q.x, o.z - q.z)
		var av := v.dot(g)
		if v.length() < 1.7 and av > -0.3: # à portée de bras ou presque : il n'est pas seul
			return false
		if av > 0.1 and av < bout and absf(v.x * g.y - v.y * g.x) < 0.95 + 0.27 * minf(av, 6.0):
			return false
	return true

## Seul face au but : il y va et il tire. Renvoie faux si l'occasion n'existe pas ou s'est refermée.
func _percer(q: Joueur, d: float, zd: float) -> bool:
	if not voie_libre(q):
		if q.ai_mode == 5: # la défense s'est refermée : tirer si c'est encore bon, sinon reprendre le jeu
			q.ai_mode = 0
			if zd < 8.8 and adversaire_proche(q) > 0.9:
				ia_tirer(q, -1)
				return true
			if tm[q.team].st == PLACE and tm[q.team].combo.is_empty(): # en plein enclenchement, chacun a changé de place : il le poursuit
				_decaler(q)
				return true
		return false
	q.ai_mode = 5
	var peut_dribbler := q.drib or not q.dribbled
	if zd < 7.1 or zd < 10.0 and not q.drib and q.steps >= 3 and (q.dribbled or zd < 7.8):
		ia_tirer(q, -1)
		return true
	if not q.drib and q.steps >= 3 and not peut_dribbler: # trop loin et plus d'appuis
		return false
	if not q.drib and not q.dribbled and q.steps >= 2 and zd > 8.6:
		commencer_dribble(q)
	q.tx = d * DL; q.tz = clampf(q.z, -1.0, 1.0); q.tsp = q.vmax; q.face_on = false
	if est_ailier(q.role) and absf(q.z) > 5.0 and not ContreAttaque.de_face(self, q): # l'ailier entre vers l'intérieur pour ouvrir son angle
		q.tx = d * (DL - 3.6); q.tz = signf(q.z) * 5.4
	return true

# ---------- s'engouffrer dans un intervalle, ou l'ouvrir par un contre un
## Longueur de l'arc à 7,5 m du but quand t va de 0 à 1.
const ARC := (PI * 7.5 + 3.0) * 0.5
## Allures du porteur : voie libre (5), s'engouffre (6), va chercher son duel en dribblant (7).
enum { PERCE = 5, ENGOUFFRE = 6, CHERCHE = 7, REMONTE = 8 }

## Avance (en secondes) du porteur sur les défenseurs s'il court vers ce point : positive, il passe avant eux.
func _avance(q: Joueur, c: Vector2) -> float:
	var ici := Vector2(q.x, q.z)
	var l := ici.distance_to(c)
	var att := l / 5.9
	var marge := 9.0
	for r in range(1, 7):
		var o := p[(1 - q.team) * 7 + r]
		if o.off:
			continue
		var v := Vector2(o.x, o.z)
		if Geometry2D.get_closest_point_to_segment(v, ici, c).distance_to(v) < (0.45 if o.retenu > 0.0 else 0.85): # déjà sur sa course
			return -9.0
		marge = minf(marge, 0.22 + maxf(0.0, v.distance_to(c) - 0.95) / 5.2 + (0.4 if o.ai_cd > 0.0 or o.retenu > 0.0 else 0.0) - att)
	return marge

## Intervalle à attaquer directement : celui qui s'ouvre devant lui. Renvoie le point visé (repère de la salle), INF s'il n'y en a pas.
func _son_intervalle(q: Joueur, team: int, d: float, seuil: float) -> Vector2:
	var th := Terrain.arc_t(u_de(q.x, d), d * q.z, 7.5)
	var g := _bornes(team)
	var best := Vector2.INF
	var bs := seuil
	for i in range(1, g.size() - 2): # entre deux défenseurs ; les bords du terrain sont l'affaire de l'ailier
		var c := (g[i] + g[i + 1]) * 0.5
		if (g[i + 1] - g[i]) * ARC < 2.9 or absf(c - th) * ARC > (g[i + 1] - g[i]) * ARC * 0.5 + 0.35:
			continue
		var a := Terrain.arc_point(c, 7.0)
		var pt := Vector2(d * (DL - a.x), d * a.y)
		var s := _avance(q, pt)
		if s > bs:
			bs = s; best = pt
	return best

## Le porteur s'engouffre : il court dans l'intervalle, tire s'il est passé, décale si la défense s'est refermée sur lui.
func _engouffrer(q: Joueur, e: Equipe, team: int, d: float, zd: float) -> bool:
	if q.ai_mode != ENGOUFFRE:
		var bloc := Appels.voie_du_bloc(self, q)
		if q.y > 0.02 or q.contact > 0.0 or zd < 7.6 or est_pivot(q) or bloc == Vector2.INF and (q.essai or q.steps > 1 or q.drib or q.dribbled or zd > 11.8) or zd > 13.0 or q.steps > 2:
			return false
		var lance := t - e.elan < 1.6 or bloc != Vector2.INF # il vient de recevoir d'un partenaire qui a fixé, ou le pivot lui garde la voie
		var pt := bloc if bloc != Vector2.INF else _son_intervalle(q, team, d, -0.16 if lance else -0.02)
		if pt == Vector2.INF or not lance and rnd() > REGLAGE.engouffre:
			return false
		q.essai = true; q.ai_mode = ENGOUFFRE; q.ai_t = 0.0; q.ai_tx = pt.x; q.ai_tz = pt.y
		evt("engouffre", team, q.id)
		if bloc != Vector2.INF: evt("bloc-joue", team, q.id)
	var nd := demarque(q)
	var reste := d2(q.ai_tx - q.x, q.ai_tz - q.z)
	var ferme := not _devant_libre(q) and q.ai_t > 0.18
	if zd < 7.5 and nd > (REGLAGE.gene if _partenaire_ouvert(q) else 1.15) or zd < 8.8 and nd > 2.0 and q.steps >= 2:
		ia_tirer(q, -1)
		return true
	if ferme or q.contact > 0.0 or q.ai_t > 1.3 or not q.drib and q.steps >= 3 or reste < 0.3:
		if zd < 8.2 and nd > 1.5:
			ia_tirer(q, -1)
		elif not Appels.servir_pivot(self, q, e): # un autre défenseur a fermé : le pivot, qui a le sien dans le dos, est peut-être libre
			_decaler(q)
		return true
	if q.steps >= 2 and not q.drib and not q.dribbled and reste > 1.6:
		commencer_dribble(q)
	var vers := Appels.trajet(self, q, e, Vector2(q.ai_tx, q.ai_tz))
	q.tx = vers.x; q.tz = vers.y; q.tsp = q.vmax; q.face_on = false
	return true

## Un voisin ou le pivot est démarqué et la passe est possible.
func _partenaire_ouvert(q: Joueur) -> bool:
	var i := rang(q.role)
	for k in [i - 1, i + 1, 9]:
		var m := pivot_a_servir(q) if k == 9 else voisin(q.team, k)
		if m != null and m != q and couloir_libre(q, m, 0.78):
			var garde := _proche
			var nd := demarque(m) if k == 9 else adversaire_proche(m)
			_proche = garde
			if nd > (1.2 if k == 9 else 1.9):
				return true
	return false

## Il a attiré un défenseur de plus : le ballon va au partenaire que ce défenseur vient de lâcher, qui arrive lancé.
func _decaler(q: Joueur) -> void:
	var e := tm[q.team]
	var i := rang(q.role)
	var best: Joueur = null
	var bs := 0.0
	var arrete := q.steps >= 2 or q.drib # plus d'appuis en réserve : il doit donner ou tirer maintenant
	for k in [i - 1, i + 1, 9]:
		var m := pivot_a_servir(q) if k == 9 else voisin(q.team, k)
		if m == null or m == q or k == 9 and (est_pivot(q) or Terrain.zone_dist(u_de(m.x, dir[m.team]), m.z) > 8.2) or not couloir_libre(q, m, 0.5 if arrete and k != 9 else 0.78):
			continue
		var s := (0.0 if couloir_libre(q, m, 0.78) else -1.5) + minf(demarque(m) if k == 9 else adversaire_proche(m), 4.0) + (1.6 if voie_libre(m) else 0.0) - (0.9 if k == 9 else 0.0) + rnd() * 0.3
		if s > bs:
			bs = s; best = m
	arreter_dribble(q)
	if Appels.servir_pivot(self, q, e): # le pivot vient de bloquer : l'intervalle est pour lui
		return
	if best != null and lancer_passe(q, best):
		e.elan = t
		if not est_pivot(best):
			e.circ = 1 if rang(best.role) > i else -1
		evt("decalage", q.team, best.id)
		return
	if q.steps >= 2 and not q.dribbled: # il lui reste un dribble : il protège son ballon en attendant une solution
		commencer_dribble(q)
	elif arrete and Terrain.zone_dist(u_de(q.x, dir[q.team]), q.z) < 9.6:
		ia_tirer(q, -1)
		return
	q.ai_t = maxf(q.ai_t, 0.4); q.ai_mode = 3; q.ai_tx = q.x; q.ai_tz = q.z
	passe_voisin(q, e, q.team, 0.35)

# ---------- duels
## Un contre un : sur sa prise de balle, face à un défenseur isolé, surtout quand l'intervalle voisin est ouvert : il sort vers lui,
## attire le défenseur suivant et décale. La roulette est rare, le schwenker plafonné à quatre par match.
func _tenter_duel(q: Joueur, e: Equipe, d: float, zd: float) -> bool:
	var cherche := q.ai_mode == CHERCHE
	if passif or q.y > 0.02 or est_pivot(q) or not cherche and (q.essai or q.steps > 1 or q.drib or q.dribbled):
		return false
	if est_ailier(q.role):
		return _duel_ailier(q, d, zd)
	var nd := adversaire_proche(q)
	var o := _proche
	var but := Vector2(d * DL - q.x, clampf(q.z, -1.0, 1.0) - q.z).normalized()
	var v := Vector2(o.x - q.x, o.z - q.z) / nd if o != null else Vector2.ZERO
	if o == null or zd < 7.9 or zd > 11.6 or nd < 1.15 or nd > 4.4 or o.act != 0 or o.y > 0.02 or v.dot(but) < 0.72 or cherche and q.ai_t > 1.2:
		if cherche: # le défenseur a reculé ou bougé : il a fixé, il donne
			_decaler(q)
		return cherche
	var axe := (but + v).normalized()
	var m := -1.0 if q.lefty else 1.0
	var bras := _sortie_libre(q, o, axe, m)     # la place côté bras fort
	var oppose := _sortie_libre(q, o, axe, -m)
	if not cherche:
		q.essai = true
		if not bras and not oppose:
			return false
		var envie: float = REGLAGE.duel_fort if e.tempo == 1 or t - e.elan < 1.6 else REGLAGE.duel
		if t - e.duel_t < 5.0: # pas deux duels coup sur coup : le ballon tourne d'abord
			envie *= 0.35
		if q.zero_t > 0.0: # posé sur ses deux pieds : il peut partir des deux côtés
			envie = maxf(envie, 0.6)
		if rnd() > envie:
			return false
	if nd > 2.6 or q.steps > 0 and not q.drib: # trop loin, ou déjà un pas de fait : il va le chercher en dribblant et reprend le ballon devant lui
		if not q.drib:
			if q.dribbled:
				return false
			commencer_dribble(q)
		q.ai_mode = CHERCHE; q.tx = o.x; q.tz = o.z; q.tsp = 5.4
		if not cherche:
			q.ai_t = 0.0
		return true
	if not bras and not oppose:
		_decaler(q)
		return true
	var r := rnd()
	if oppose and nd > 1.8 and nb_schwenker < 4 and r < 0.115:
		nb_schwenker += 1
		_duel_contre(q, o, Duels.SCHWENKER, axe, m, rnd() < 0.8)
		return true
	if oppose and nb_roulettes[q.team] < 2 and r < 0.165:
		nb_roulettes[q.team] += 1
		_duel_contre(q, o, Duels.ROULETTE, axe, m, rnd() < 0.6)
		return true
	_duel_contre(q, o, Duels.DEBORD if oppose and (not bras or rnd() < 0.6) else Duels.DEBORD_BRAS, axe, m, rnd() < 0.6)
	return true

## Un contre un de l'ailier, seul avec l'extérieur : il longe la surface, l'axe tourné vers l'intérieur tant que sa sortie mordrait la zone.
func _duel_ailier(q: Joueur, d: float, zd: float) -> bool:
	var nd := adversaire_proche(q)
	var o := _proche
	if o == null or q.steps > 0 or nd < 1.05 or nd > 2.9 or zd < 6.9 or zd > 10.5 or o.act != 0 or o.y > 0.02 or absf(q.z) < 5.0:
		return false
	var but := Vector2(d * DL - q.x, signf(q.z) * 1.2 - q.z).normalized()
	var v := Vector2(o.x - q.x, o.z - q.z) / nd
	if v.dot(but) < 0.2:
		return false
	q.essai = true
	var aide := 9.0 # le deuxième défenseur est-il loin ?
	for r in range(1, 7):
		var o2 := p[(1 - q.team) * 7 + r]
		if o2 != o and not o2.off:
			aide = minf(aide, d2(o2.x - o.x, o2.z - o.z))
	if aide < 2.0 or rnd() > REGLAGE.duel_aile:
		return false
	var tourne := signf(q.z) * d # sens qui ramène vers l'axe du terrain
	var m := -1.0 if q.lefty else 1.0
	for k in 6:
		var axe := (but + v).normalized().rotated(-tourne * deg_to_rad(8.0 * k))
		for type in [Duels.DEBORD, Duels.DEBORD_BRAS]:
			var c := m * (1.0 if type == Duels.DEBORD_BRAS else -1.0)
			var s := Vector2(q.x, q.z) + axe * 2.15 + Vector2(-axe.y, axe.x) * 0.62 * c
			if Terrain.zone_dist(u_de(s.x, d), s.y) > 6.34 and absf(s.y) < 9.6 and u_de(s.x, d) > 0.6 and _sortie_libre(q, o, axe, c):
				_duel_contre(q, o, type, axe, m, rnd() < 0.62)
				return true
	return false

## Personne d'autre que le défenseur visé à l'endroit où le duel débouche (cote : 1 à droite de l'axe, -1 à gauche).
func _sortie_libre(q: Joueur, vise: Joueur, axe: Vector2, cote: float) -> bool:
	var s := Vector2(q.x, q.z) + axe * 2.3 + Vector2(-axe.y, axe.x) * 0.8 * cote
	for r in range(1, 7):
		var o := p[(1 - q.team) * 7 + r]
		if not o.off and o != vise and Vector2(o.x, o.z).distance_to(s) < 1.25:
			return false
	return true

## Lance le duel et la réaction du défenseur : trompé, il suit la feinte ; sinon il ferme le côté de la sortie.
func _duel_contre(q: Joueur, o: Joueur, type: int, axe: Vector2, m: float, ok: bool) -> void:
	lancer_duel(q, type, atan2(axe.y, axe.x), m, ok)
	tm[q.team].duel_t = t
	if o == null:
		return
	var cote := Vector2(-axe.y, axe.x) * m
	var sortie := 1.0 if type == Duels.DEBORD_BRAS else -1.0
	var dep := Vector2(q.du_x, q.du_z)
	var u := Duels.LISTE[type]
	if ok:
		o.leurre = dep + axe * (2.05 if type == Duels.SCHWENKER else 1.78) - cote * sortie * (0.35 if type == Duels.SCHWENKER else 0.55)
		o.leurre_t = u.dur * 0.86; o.ai_cd = u.dur * 0.86 + 0.35; o.foul_cd = maxf(o.foul_cd, u.dur)
		if type == Duels.SCHWENKER: # il saute au contre sur la feinte de tir
			o.saut_t = 0.40 - q.at
	else:
		o.leurre = dep + axe * 1.62 + cote * sortie * 0.55; o.leurre_t = u.dur * 0.9

## Sortie de duel : la voie est ouverte, il tire ; sinon il a fixé et il décale.
func _fin_duel(q: Joueur) -> void:
	var e := tm[q.team]
	var d: float = dir[q.team]
	if q.duel == Duels.PIVOT:
		var v := q.du_vise if q.du_vise != Vector2.INF else viser(q, Gestes.PLONGEANT)
		e.tempo = 0; e.combo = {}; e.etape = -1
		lancer_tir(q, Gestes.PLONGEANT, v.x, v.y, 0.9)
		return
	if q.ctrl >= 0:
		return
	var zd := Terrain.zone_dist(u_de(q.x, d), d * q.z)
	var aide := 9.0 # le plus proche des défenseurs qu'il n'a pas battus
	for r in range(1, 7):
		var o := p[(1 - q.team) * 7 + r]
		if not o.off and o.ai_cd <= 0.0 and o.leurre_t <= 0.0:
			aide = minf(aide, d2(o.x - q.x, o.z - q.z))
	var gene: bool = aide < REGLAGE.gene and _partenaire_ouvert(q) # l'aide est arrivée et quelqu'un est libre : il donne
	var encore := q.steps < 3 or not q.dribbled # il peut encore avancer
	if entr.get("kind", "") == "duel" or not gene and (voie_libre(q) or zd < (9.8 if encore else 8.4) and _devant_libre(q)):
		evt("percee", q.team, q.id)
		if zd > 7.4 and encore and not est_ailier(q.role) and entr.is_empty(): # vis-à-vis battu, encore loin : il s'enfonce avec les appuis qui lui restent
			var a := Terrain.arc_point(Terrain.arc_t(u_de(q.x, d), d * q.z, 7.0), 6.8)
			var file := Vector2(q.vx, q.vz).limit_length(1.0) * 0.5 # il garde un peu de l'élan de sa sortie
			q.ai_mode = ENGOUFFRE; q.ai_t = 0.0; q.essai = true
			q.ai_tx = d * (DL - a.x); q.ai_tz = d * a.y + file.y
			if not q.dribbled:
				commencer_dribble(q)
			return
		ia_tirer(q, -1 if est_ailier(q.role) else Gestes.SUSPENSION)
		return
	_decaler(q)

func _recuperation(q: Joueur) -> void: ContreAttaque.partir(self, q)
func _passe_lancee(q: Joueur, r: Joueur) -> Vector3: return ContreAttaque.lancer(self, q, r)
func arreter_dribble(q: Joueur) -> void:
	if q.drib:
		q.drib = false; q.dribbled = true; q.steps = 0; q.hold_t = 0.0; q.zero_step = false
func commencer_dribble(q: Joueur) -> void:
	q.drib = true; q.hold_t = 0.0
func passe_kungfu(q: Joueur, r: Joueur) -> bool:
	if r != null and r.y <= 0.02 and lancer_passe(q, r):
		q.kf = true
		return true
	return false

# ---------- choix de tir
func choisir_tir(q: Joueur) -> int:
	var d: float = dir[q.team]
	var g := p[(1 - q.team) * 7]
	var u := u_de(q.x, d)
	var w := d * q.z
	var zd := Terrain.zone_dist(u, w)
	var nd := adversaire_proche(q)
	var sortie := DL - absf(g.x)
	var r := rnd()
	if au_sol(q):
		return Gestes.HANCHE if r < 0.3 else Gestes.APPUI
	if est_pivot(q) and zd < 7.6:
		return Gestes.PLONGEANT
	if est_ailier(q.role) and absf(w) > 5.0 and u < 6.0:
		return Gestes.ROUCOULETTE if r < 0.2 else Gestes.AILIER
	if ((sortie > 2.2 and zd < 8.6) or (sortie > 4.8 and zd < 13.0)) and r < 0.6:
		return Gestes.LOB
	if zd < 7.4 and nd > 1.5 and r < 0.3:
		return Gestes.CHABALA
	if q.vitesse() < 1.2:
		return Gestes.HANCHE if r < 0.3 else Gestes.APPUI
	if nd < 1.7:
		return Gestes.DESAXE if r < 0.35 else Gestes.HANCHE if r < 0.55 else Gestes.SUSPENSION
	return Gestes.SUSPENSION

## Écart latéral à viser pour le coin du côté donné (±1) : le ballon passe à marge constante du poteau, vu du tireur.
func coin(q: Joueur, cote: float) -> float:
	var lx := maxf(0.6, DL - absf(q.x))
	var c := lx / d2(lx, cote * 1.2 - q.z)
	var z := cote * (1.5 - clampf(0.30 / c, 0.30, 0.80))
	return q.z + (z - q.z) * (lx + 0.25) / lx # le point visé est 25 cm derrière la ligne

## Point visé dans le but : (hauteur, écart latéral). Le coin choisi est celui que le gardien masque le moins, vu du tireur.
func viser(q: Joueur, type: int) -> Vector2:
	var g := p[(1 - q.team) * 7]
	var best := Vector2(1.0, 0.0)
	var bs := -1.0
	var flou: float = 0.45 if tireur_seul(q) else REGLAGE.choix
	for i in 4:
		var z := coin(q, 1.0 if i & 1 else -1.0)
		var y := 1.68 if i & 2 else 0.24
		var l := Vector2(dir[q.team] * DL - q.x, z - q.z)
		var s := absf(l.normalized().cross(Vector2(g.x - q.x, g.z - q.z))) * 1.5 + (0.2 if y < 1.0 else 0.0) + rnd() * flou + (0.5 if type == Gestes.HANCHE and y < 1.0 else 0.0)
		if s > bs:
			bs = s; best = Vector2(y, z)
	if type == Gestes.LOB:
		best = Vector2(1.7, -g.z * 0.4)
	elif type == Gestes.CHABALA:
		best = Vector2(1.5, clampf(g.z + (-0.5 if rnd() < 0.5 else 0.5), -1.1, 1.1))
	elif type == Gestes.ROUCOULETTE:
		best = Vector2(0.5, 1.05 if q.z < 0.0 else -1.05)
	return best

func ia_tirer(q: Joueur, type: int) -> void:
	var e := tm[q.team]
	e.tempo = 0
	if type < 0:
		type = choisir_tir(q)
	var v := viser(q, type)
	arreter_dribble(q)
	lancer_tir(q, type, v.x, v.y, 0.9)
	e.combo = {}; e.etape = -1

# ---------- choix de passe
func passe_vers(q: Joueur, team: int, role: int) -> bool:
	var i := rang(q.role)
	var j := rang(role)
	var k := i + (1 if j > i else -1)
	var r := coeq(team, CH[clampi(k, 0, 4)])
	if r == null:
		r = coeq(team, role)
	return lancer_passe(q, r)

func meilleure_passe(q: Joueur, e: Equipe, team: int, arrete: bool) -> void:
	var d: float = dir[team]
	var pv := pivot_a_servir(q)
	var zd := Terrain.zone_dist(u_de(q.x, d), d * q.z)
	if pv != null and pv != q and not arrete and zd < 11.0 and rnd() < 0.3 and couloir_libre(q, pv, 0.75) and lancer_passe(q, pv):
		return
	var i := rang(q.role)
	for n in 2:
		var k := i + e.circ
		if k < 0 or k > 4:
			e.circ = -e.circ; k = i + e.circ
		var r := voisin(team, k)
		if r != null and r != q and (couloir_libre(q, r, 0.7) or n == 1):
			lancer_passe(q, r)
			return
		e.circ = -e.circ
	var r := coeq(team, Terrain.DC)
	if r == null or r == q:
		r = coeq(team, Terrain.ARG)
	if r == null or r == q:
		r = coeq(team, Terrain.ARD)
	if r == null or r == q: # arrières exclus : le coéquipier de champ le plus proche
		var bd := 1e9
		for k in range(1, 7):
			var m := p[team * 7 + k]
			if not m.off and m != q and d2(m.x - q.x, m.z - q.z) < bd:
				bd = d2(m.x - q.x, m.z - q.z); r = m
	lancer_passe(q, r)

## Passe au voisin dans le sens de la circulation, jamais par-dessus lui ; au bout de la chaîne, le ballon revient.
func passe_voisin(q: Joueur, e: Equipe, team: int, chance_pivot: float) -> void:
	var d: float = dir[team]
	if est_ailier(q.role) and not q.dedans and q.ctrl < 0 and _ailier_revient(q, e, team):
		return
	var pv := pivot_a_servir(q)
	if pv != null and pv != q and chance_pivot > 0.0 and rnd() < chance_pivot and Terrain.zone_dist(u_de(q.x, d), d * q.z) < 10.5 and couloir_libre(q, pv, 0.75) and lancer_passe(q, pv):
		return
	var i := rang(q.role)
	for c in [e.circ, -e.circ]: # un voisin seul face au but est servi en priorité
		if i + c >= 0 and i + c <= 4:
			var r := voisin(team, i + c)
			if r != null and voie_libre(r) and couloir_libre(q, r, 0.7) and lancer_passe(q, r):
				e.circ = c
				return
	for n in 4: # d'abord un couloir ouvert ; couloirs fermés : garder un temps de plus, puis passer au moins mauvais
		var k := i + e.circ
		if k < 0 or k > 4:
			e.circ = -e.circ; k = i + e.circ
		var r := voisin(team, k)
		if r != null and (n >= 2 or couloir_libre(q, r, 0.85)) and lancer_passe(q, r):
			return
		e.circ = -e.circ
		if n == 1 and q.hold_t < (1.15 if est_ailier(q.role) else 1.0): # il n'attend jamais planté : il recule d'un appui en cherchant
			if q.steps < 3:
				q.tx = q.x - d * 1.2; q.tz = q.z * 0.96; q.tsp = 2.6
			return
	meilleure_passe(q, e, team, false)

## Bornes des intervalles de la défense adverse sur l'arc, triées.
func _bornes(team: int) -> Array[float]:
	var d: float = dir[team]
	var g: Array[float] = [-1.0, 1.0]
	for r in range(1, 7):
		var e := p[(1 - team) * 7 + r]
		if e.off:
			continue
		var eu := u_de(e.x, d)
		var ew := d * e.z
		if Terrain.zone_dist(eu, ew) <= 10.5:
			g.append(Terrain.arc_t(eu, ew, 7.5))
	g.sort()
	return g
## Intervalle libre suivant dans le sens de la circulation.
func intervalle_suivant(q: Joueur, team: int, circ: int) -> float:
	var d: float = dir[team]
	var th := Terrain.arc_t(u_de(q.x, d), d * q.z, 7.5)
	var g := _bornes(team)
	var best := th + circ * 0.1
	var bs := 9.0
	for i in g.size() - 1:
		if g[i + 1] - g[i] < 0.07:
			continue
		var c := (g[i] + g[i + 1]) * 0.5
		var e := (c - th) * circ
		if e > -0.04 and e < bs:
			bs = e; best = c
	return clampf(best, -0.92, 0.92)
## Intervalle le plus proche d'un point de l'arc : le tireur d'une combinaison s'y engage.
func intervalle_proche(team: int, t0: float) -> float:
	var g := _bornes(team)
	var best := t0
	var bs := 9.0
	for i in g.size() - 1:
		var w := g[i + 1] - g[i]
		if w < 0.09:
			continue
		var c := (g[i] + g[i + 1]) * 0.5
		var e := absf(c - t0) - w * 0.5
		if e < bs:
			bs = e; best = c
	return clampf(best, -0.9, 0.9)

# ---------- combinaisons
func lancer_combinaison(team: int, ci: int, vi: int, inverse := false) -> void:
	var e := tm[team]
	var c := Combinaisons.prendre(ci, inverse)
	e.combo = c; e.ci = ci; e.vi = vi if vi >= 0 else int(rnd() * c.v.size())
	e.etape = -1; e.etape_t = 0.0; e.st = PLACE
	cri = {n = c.cri, detail = c.v[e.vi].n, k = c.k, team = team}; cri_n += 1
	var dc := coeq(team, Terrain.DC) # c'est le demi-centre qui annonce ; exclu, le porteur s'en charge
	if dc == null: dc = coeq(team, c.start)
	if dc != null: cri.j = dc.id; dc.crie = 1.3
	evt("combinaison:" + c.k, team, e.vi)

## Chacun de ceux qui touchent le ballon est-il là ? Sans pivot, rien de ce qui passe par lui ou par un deuxième pivot.
func _jouable(team: int, c: Dictionary, vi: int) -> bool:
	if coeq(team, Terrain.PVT) == null and (c.has("pivot") or c.v[vi].has("pivot")): return false
	return c.v[vi].s.all(func(s: Dictionary) -> bool: return coeq(team, s.by) != null)
## Une façon de la jouer, au hasard parmi celles qui sont possibles ; -1 : aucune.
func _variante(team: int, c: Dictionary) -> int:
	var n: int = c.v.size(); var k := int(rnd() * n)
	for i in n:
		if _jouable(team, c, (k + i) % n): return (k + i) % n
	return -1

## Le poste r peut-il lancer un enclenchement ? Jamais le même deux fois de suite, ni s'il manque quelqu'un pour le jouer.
## perso : une personne a le ballon ; elle sert peu ses ailiers, la rentrée d'ailier part donc aussi de l'arrière voisin.
func _enclencher(team: int, r: int, perso := false) -> bool:
	var e := tm[team]
	var l := Combinaisons.depuis(r, perso).filter(func(x: Array) -> bool: return x[0] != e.ci)
	if l.is_empty(): return false
	var x: Array = l[int(rnd() * l.size())]
	var c := Combinaisons.prendre(x[0], x[1])
	var vi := _variante(team, c)
	if vi < 0: return false
	if est_ailier(r) and not couloir_libre(coeq(team, r), coeq(team, c.v[vi].s[0].to), 0.8): return false # de l'aile, la première passe est la plus exposée
	e.passes = 0
	lancer_combinaison(team, x[0], vi, x[1])
	if x.size() > 2: e.etape = x[2]
	return true

## Une personne a le ballon : de temps en temps, après quelques passes, son demi-centre annonce un enclenchement et ses partenaires partent.
## Elle reste libre : si elle joue autre chose, il s'arrête.
func _annoncer_pour(team: int, e: Equipe, h: Joueur) -> void:
	if h == null or h.team != team or h.ctrl < 0:
		e.encl_vu = -1
		return
	if e.encl_vu == h.id: return
	if Appels.bloc_proche(self, e): return # son pivot bloque pour elle, ou arrive : on ne lui retire pas ce bloc
	e.encl_vu = h.id
	if e.st == PLACE and e.combo.is_empty() and not coup_jete and not passif and entr.is_empty() and vs.is_empty() and e.passes >= 2 and Terrain.zone_dist(u_de(h.x, dir[team]), h.z) < 13.0 and rnd() < (REGLAGE.encl_perso_al if est_ailier(h.role) else REGLAGE.encl_perso):
		_enclencher(team, h.role, true)

func _suivre_combinaison(team: int, e: Equipe, h: Joueur) -> void:
	var s: Array = e.combo.v[e.vi].s
	if e.etape < 0:
		if h != null and h.team == team and h.role == e.combo.start:
			e.etape = 0; e.etape_t = 0.0
		e.suivant = -1
		return
	e.etape_t += DT
	if h != null and h.team == team and h.role != s[e.etape].by:
		if e.etape + 1 < s.size() and h.role == s[e.etape + 1].by:
			e.etape += 1; e.etape_t = 0.0
		else:
			e.combo = {}; e.etape = -1
			return
	e.suivant = s[e.etape].get("to", -1)
	if e.etape_t > 5.0:
		e.combo = {}; e.etape = -1

# ---------- porteur du ballon
func ia_porteur(q: Joueur, e: Equipe, team: int) -> void:
	var d: float = dir[team]
	var u := u_de(q.x, d)
	var w := d * q.z
	var zd := Terrain.zone_dist(u, w)
	q.ai_t += DT
	q.stance = 0; q.face_on = true; q.face = atan2(-q.z * 0.6, d * DL - q.x); q.tx = q.x; q.tz = q.z; q.tsp = 0.0
	if q.act != 0:
		return
	if coup_jete:
		if rs.type == "7m":
			if q.ai_t > Feintes.DEPART[Feintes.nombre(self) - 1]: # plus il a de feintes à faire, plus tôt il arme
				ia_tirer(q, Gestes.SEPT_M)
		elif rs.type == "eng": # le ballon part dès le coup de sifflet, vers un arrière
			if q.ai_t > 0.08:
				var r := coeq(team, Terrain.ARG if rnd() < 0.5 else Terrain.ARD)
				if r == null or not lancer_passe(q, r):
					meilleure_passe(q, e, team, true)
		elif rs.type == "renvoi":
			_relance_gardien(q, team, d)
		elif q.ai_t > 0.22:
			meilleure_passe(q, e, team, true)
		return
	if entr.get("kind", "") == "face":
		DuelTir.elan(self, q)
		return
	if entr.get("kind", "") == "tir":
		_porteur_entrainement(q, team, zd, w, d)
		return
	if entr.get("kind", "") == "duel":
		adversaire_proche(q)
		if q.ai_t < 0.03:
			_duel_contre(q, _proche, entr.ci, Vector2(d, 0.0), -1.0 if q.lefty else 1.0, true)
		return
	if e.ca.etape > 0 and ContreAttaque.porteur(self, q, e, team):
		return
	if q.role == Terrain.GB:
		_relance_gardien(q, team, d)
		return
	if not est_pivot(q) and _percer(q, d, zd):
		if q.act == Joueur.TIR:
			evt("tir-voie-libre", team, q.id)
		return
	if q.zero_t > 0.0 and q.y > 0.0: # en l'air pour son appui zéro : il attend de se poser
		return
	if passif and _presser(q, e, team, d, zd):
		return
	if q.ai_mode == REMONTE and _ailier_revient(q, e, team):
		return
	if Feintes.jouer(self, q, e, d, zd) or Rythme.jouer(self, q, e, d, zd) or Appels.lire(self, q, e):
		return
	var nd := adversaire_proche(q)
	if Appels.attendre(self, q, e) and nd > (1.1 if e.mvt == Appels.BLOC else 1.35) and (e.mvt == Appels.BLOC and e.mvt_e == 0 or not _engouffrer(q, e, team, d, zd)): # il fixe le temps que le bloc ou la course se mette en place
		if q.steps < 2:
			if e.mvt == Appels.BLOC: Appels.fixer(self, q, e)
			else: q.tx = q.x + d * 1.0; q.tz = q.z; q.tsp = 2.4 if zd > 9.2 else 0.8
		return
	if q.act != 0:
		return
	if e.mvt != 0 and nd > 1.3 and Appels.servir(self, q, e):
		return
	if e.mvt == Appels.BLOC and (Appels.duel(self, q, e) or e.mvt_e == 1 and e.mvt_t > 0.3 and Appels.voie_du_bloc(self, q) == Vector2.INF and Appels.servir_pivot(self, q, e)):
		return
	if e.st == PLACE and e.combo.is_empty() and (_engouffrer(q, e, team, d, zd) or _tenter_duel(q, e, d, zd)):
		return
	if e.st == MONTEE:
		if zd < 7.4 and nd > 1.2:
			ia_tirer(q, -1)
			return
		if zd > 12.6 or (nd > 3.0 and zd > 7.2):
			for r in AILES:
				var a := coeq(team, r)
				if a != null and a != q and q.ai_t > 0.3 and u_de(a.x, d) < u - 6.0 and adversaire_proche(a) > 4.0 and (absi(rang(q.role) - rang(r)) == 1 or voie_libre(a)) and couloir_libre(q, a, 1.2):
					arreter_dribble(q); lancer_passe(q, a)
					return
			if not q.drib:
				if q.dribbled:
					e.st = PLACE
					return
				commencer_dribble(q)
			q.tx = d * (DL - maxf(6.6, u - 4.0)); q.tz = q.z * 0.82; q.tsp = q.vmax; q.face_on = false
			return
		arreter_dribble(q); e.st = PLACE; q.ai_t = 0.0; q.ai_mode = 0
	if not e.combo.is_empty():
		_porteur_combinaison(q, e, team, zd, d)
		return
	if est_pivot(q):
		if zd < 7.6:
			q.face = q.yaw
			if q.ai_t > 0.08:
				_tir_pivot(q, d, Vector2.INF)
			return
		q.face = atan2(-q.z, d * DL - q.x)
		if q.ai_t > 0.22:
			if zd > 9.5: # servi loin du but : il redonne à un arrière
				meilleure_passe(q, e, team, true)
			else:
				ia_tirer(q, -1)
		return
	var aile := est_ailier(q.role)
	if e.tempo == 0: # temps faible : circulation posée, chacun menace d'un pas puis donne
		if aile:
			if zd < 8.3 and nd > 1.0 and (passif or nd > 3.2):
				ia_tirer(q, -1)
				return
			if q.ai_mode == 0: # il reçoit lancé et fixe son vis-à-vis vers l'intérieur avant de redonner
				q.ai_mode = 3
				if not passif and e.passes >= e.fort_a and rnd() < REGLAGE.encl_al and _enclencher(team, q.role):
					return
				var a := Terrain.arc_point(Terrain.arc_t(u, w, 7.6) * 0.80, 7.5)
				q.ai_tx = d * (DL - a.x); q.ai_tz = d * a.y
			if nd < 1.15: # serré de près : il se dégage d'un appui et redonne aussitôt
				if q.steps < 3:
					q.tx = q.x - d * 1.0; q.tz = q.z; q.tsp = 3.0
				if q.ai_t < 0.12:
					return
			else:
				if q.steps < 3:
					q.tx = q.ai_tx; q.tz = q.ai_tz; q.tsp = 4.8
				if q.ai_t < 0.36:
					return
			e.circ = 1 if q.role == Terrain.ALG else -1
			passe_voisin(q, e, team, 0.0)
			return
		if q.ai_mode == 0:
			var r := rnd()
			q.ai_mode = 3
			if (q.role == Terrain.ARG or q.role == Terrain.ARD) and not passif and e.passes >= 3 and rnd() < 0.07:
				var a := coeq(team, Terrain.ALG if q.role == Terrain.ARG else Terrain.ALD)
				if a != null and u_de(a.x, d) < 3.2 and adversaire_proche(a) > 1.4 and passe_kungfu(q, a):
					return
			var patience: bool = not passif and q.role != Terrain.DC and e.passes <= e.fort_a + 1 and r > 1.0 - REGLAGE.encl_attend # il redonne : le demi-centre annoncera
			if passif or e.passes >= e.fort_a and not patience:
				if not passif and r < (REGLAGE.encl_dc if q.role == Terrain.DC else REGLAGE.encl_ar) and _enclencher(team, q.role):
					return
				e.tempo = 1; e.tempo_n = 0; q.ai_mode = 0; evt("temps-fort", team, q.id)
			else: # il attaque l'intervalle à côté de son vis-à-vis, sur ses trois pas
				var t0 := Terrain.arc_t(u, w, 9.0)
				var a := Terrain.arc_point(lerpf(t0, intervalle_proche(team, t0), 0.6), 8.9)
				q.ai_tx = d * (DL - a.x); q.ai_tz = d * a.y
		if e.tempo == 0:
			if q.steps < 3 and zd > 9.0 and nd > 1.3:
				q.tx = q.ai_tx; q.tz = q.ai_tz; q.tsp = 5.6
			q.armed = q.ai_t > 0.22 and zd < 10.6 and hash1(q.id * 1.7 + e.passes) < 0.7 # bras armé : la défense doit sortir
			if zd < 8.8 and nd > 2.6 and q.ai_t > 0.3:
				ia_tirer(q, -1)
				return
			if q.ai_t > 0.50 + 0.28 * hash1(q.id + e.passes) or nd < 1.25 and q.ai_t > 0.28:
				passe_voisin(q, e, team, 0.08)
			return
	# temps fort : le porteur attaque en accélération l'intervalle libre ; s'il est libre il tire, sinon il fixe et décale
	if aile:
		if q.ai_t < 0.14:
			q.tx = d * (DL - u - 0.6); q.tz = q.z * 0.9; q.tsp = 5.0
			return
		if zd < 8.6 and nd > (1.2 if passif else 2.0):
			ia_tirer(q, -1)
			return
		e.circ = 1 if q.role == Terrain.ALG else -1; e.tempo_n += 1
		if e.tempo_n >= 2:
			e.tempo = 0; e.passes = 1; e.fort_a = 3 + int(rnd() * 3.0)
		passe_voisin(q, e, team, 0.0)
		return
	if q.ai_mode != 4:
		q.ai_mode = 4
		var a := Terrain.arc_point(intervalle_suivant(q, team, e.circ), 7.7)
		q.ai_tx = d * (DL - a.x); q.ai_tz = d * a.y
	if not q.drib and not q.dribbled and q.steps >= 2:
		commencer_dribble(q)
	if q.drib or q.steps < 3:
		q.tx = q.ai_tx; q.tz = q.ai_tz; q.tsp = q.vmax; q.face_on = false
	if zd < 9.0 and nd > 1.9 and q.contact <= 0.0 and q.ai_t > 0.2:
		ia_tirer(q, -1)
		return
	if nd < 1.8 or zd < 8.2 or q.ai_t > 1.0 or q.contact > 0.0:
		arreter_dribble(q)
		if zd < 8.0 and nd > 1.2 and q.contact <= 0.0:
			ia_tirer(q, -1)
			return
		passe_voisin(q, e, team, 0.28)

## Équipe avertie pour jeu passif : moins il reste de passes, moins il attend une bonne position. Après la dernière, il va au but et tire.
func _presser(q: Joueur, e: Equipe, team: int, d: float, zd: float) -> bool:
	var n := JeuPassif.reste(self)
	var nd := adversaire_proche(q)
	if est_pivot(q):
		if n > 0 or zd < 7.6: return false # près de la ligne, il tire déjà tout seul
	elif n > 0:
		if q.ai_t < 0.2 or zd > 9.8 - 0.4 * n or nd < 0.7 + 0.2 * n: return false
		ia_tirer(q, -1); return true
	if zd < 8.0 or q.ai_t > 1.1 and zd < 11.5 or (nd < 1.5 or q.contact > 0.0 or q.steps >= 3 and not q.drib) and zd < 10.5:
		ia_tirer(q, -1); return true
	if not q.drib and not q.dribbled and q.steps >= 2: commencer_dribble(q)
	if q.ai_mode != 4:
		q.ai_mode = 4
		var a := Terrain.arc_point(intervalle_proche(team, Terrain.arc_t(u_de(q.x, d), d * q.z, 7.5)), 7.2)
		q.ai_tx = d * (DL - a.x); q.ai_tz = d * a.y
	q.tx = q.ai_tx; q.tz = q.ai_tz; q.tsp = q.vmax; q.face_on = false; e.combo = {}; e.etape = -1
	return true

## Appui zéro : lancé sans ballon, il prend une impulsion de quelques centimètres juste avant de recevoir et se pose sur les deux pieds
## à la fois. Cette réception ne compte pas dans ses trois pas : il peut enchaîner un un contre un de n'importe quel côté.
func _appui_zero(q: Joueur, e: Equipe, d: float) -> void:
	if q.zero_t > 0.0 or q.y > 0.0 or q.act != 0 or est_pivot(q) or b.kf or e.st == MONTEE or q.vitesse() < 1.0 or d * q.vx < 0.5:
		return
	var reste := d2(b.x - q.x, b.z - q.z) / maxf(1.0, d2(b.vx - q.vx, b.vz - q.vz))
	if reste > 0.13 or reste < 0.05 or Terrain.zone_dist(u_de(q.x, d), q.z) < 7.6 or adversaire_proche(q) < 1.7:
		return
	if hash1(q.id * 2.3 + e.passes * 1.9 + floorf(e.elan) + score[0] * 3.1 + score[1] * 5.7) < REGLAGE.zero:
		var v := (Vector2(q.vx, q.vz) + Vector2(d * 1.6, 0.0)).normalized() * maxf(q.vitesse(), 2.7)
		q.zero_t = DT; q.vy = 1.05; q.vx = v.x; q.vz = v.y

## L'ailier dont la passe est coupée ne lobe pas de près : il repart en dribblant vers son arrière, le long de la touche,
## jusqu'à ce qu'un couloir s'ouvre. Vrai tant qu'il revient.
func _ailier_revient(q: Joueur, e: Equipe, team: int) -> bool:
	var d: float = dir[team]
	var i := rang(q.role)
	var r := voisin(team, 1 if i == 0 else 3)
	if r == null:
		r = coeq(team, Terrain.DC)
	if r == null:
		return false
	if q.ai_mode != REMONTE:
		if couloir_libre(q, r, 0.80) or q.dribbled and not q.drib or q.y > 0.02:
			return false
		if not q.drib and q.hold_t < 0.55: # un temps pour laisser le soutien se placer
			if q.steps < 3:
				q.tx = q.x - d * 1.2; q.tz = q.z * 0.96; q.tsp = 2.6
			return true
		q.ai_mode = REMONTE; q.ai_t = 0.0; evt("ailier-revient", team, q.id)
		if not q.drib:
			commencer_dribble(q)
	var u := u_de(q.x, d)
	if couloir_libre(q, r, 0.80) and (q.ai_t > 0.25 or d2(r.x - q.x, r.z - q.z) > 2.5):
		arreter_dribble(q); e.circ = 1 if i == 0 else -1; q.ai_mode = 0
		lancer_passe(q, r)
		return true
	if q.ai_t > 2.8 or q.contact > 0.0 and q.ai_t > 0.5: # plus de solution : le lobe, en dernier recours
		arreter_dribble(q); q.ai_mode = 0
		return false
	q.tx = d * (DL - minf(u + 2.5, 10.5)); q.tz = signf(q.z) * clampf(absf(q.z) - 0.25, 7.2, 9.3); q.tsp = 4.6
	q.face_on = true; q.face = atan2(r.z - q.z, r.x - q.x)
	return true

## Dos au but, le pivot tourne d'abord sur son pied d'appui, du côté où le défenseur n'est pas ; déjà de face, il plonge aussitôt.
func _tir_pivot(q: Joueur, d: float, vise: Vector2) -> void:
	var axe := atan2(-q.z * 0.8, d * DL - q.x)
	var ecart := angle_difference(axe, q.yaw)
	if absf(ecart) < 0.9:
		if vise == Vector2.INF:
			ia_tirer(q, Gestes.PLONGEANT)
		else:
			lancer_tir(q, Gestes.PLONGEANT, vise.x, vise.y, 0.9)
		return
	adversaire_proche(q)
	var m := 1.0 if ecart > 0.0 else -1.0 # le demi-tour le plus court
	if absf(ecart) > 2.2 and _proche != null:
		var cote := -sin(axe) * (_proche.x - q.x) + cos(axe) * (_proche.z - q.z)
		m = -1.0 if cote > 0.0 else 1.0
	lancer_duel(q, Duels.PIVOT, axe, m, true)
	q.du_vise = vise

## Relance : l'ailier parti seul en contre-attaque, sinon l'arrière démarqué le mieux placé, jamais à plus de 20 m.
func _relance_gardien(q: Joueur, team: int, d: float) -> void:
	q.tx = q.x; q.tz = q.z
	if q.ai_t < 0.35 or q.act != 0:
		return
	var best: Joueur = null
	var bs := -1.0
	for r in EXTERIEURS:
		var a := coeq(team, r)
		if a == null:
			continue
		var nd := adversaire_proche(a)
		var l := d2(a.x - q.x, a.z - q.z)
		var devant := u_de(q.x, d) - u_de(a.x, d)
		var s := -1.0
		if est_ailier(r):
			if nd > 4.5 and devant > 12.0 and l < 30.0 and u_de(a.x, d) < u_de(_proche.x, d) + 1.0:
				s = 50.0
		elif l < 20.0 and l > 3.0:
			s = minf(nd, 6.0) + (0.8 if r == Terrain.DC else 0.0) + devant * 0.08
		if s > bs and couloir_libre(q, a, 1.0):
			bs = s; best = a
	if best == null and q.ai_t > 1.6:
		best = coeq(team, Terrain.DC)
		if best == null:
			best = coeq(team, Terrain.ARG)
	if best != null and lancer_passe(q, best):
		evt("relance-gardien", team, "contre-attaque" if est_ailier(best.role) else "montee")

func _porteur_combinaison(q: Joueur, e: Equipe, team: int, zd: float, d: float) -> void:
	if e.etape < 0:
		if q.ai_t > 0.35:
			passe_vers(q, team, e.combo.start)
		return
	var st: Dictionary = e.combo.v[e.vi].s[e.etape]
	if q.role != st.by:
		return
	var nd := adversaire_proche(q)
	var tir: int = st.get("sh", -1)
	if st.mv.has(q.role):
		var mv: Vector2 = st.mv[q.role]
		if tir == Gestes.SUSPENSION: # tir final : dans l'intervalle ouvert le plus proche de l'écran
			mv = Terrain.arc_point(intervalle_proche(team, Terrain.arc_t(mv.x, mv.y, 7.5)), minf(mv.x, 7.6))
		if d2(d * (DL - mv.x) - q.x, d * mv.y - q.z) > 0.5:
			if q.steps >= 2 and not q.drib and not q.dribbled:
				commencer_dribble(q)
			if q.steps < 3 or q.drib:
				q.tx = d * (DL - mv.x); q.tz = d * mv.y; q.tsp = 6.2
		elif q.drib:
			arreter_dribble(q)
	# le défenseur arrive : passer dans le temps, ou tirer avant le contact
	var presse: bool = not st.get("hold", false) and ((nd < 1.35 and e.etape_t > st.t * 0.6) if tir < 0 else (nd < 2.0 and zd < 9.6 and e.etape_t > st.t * 0.4))
	if e.etape_t >= st.t and tir == Gestes.SUSPENSION and zd > 8.3 and nd > 1.6 and e.etape_t < st.t + 0.5:
		return
	if e.etape_t >= st.t or presse:
		arreter_dribble(q)
		if tir >= 0:
			ia_tirer(q, tir)
			return
		var r := coeq(team, st.to)
		if r == null:
			e.combo = {}; e.etape = -1
		elif d2(r.x - q.x, r.z - q.z) > 1.4 or e.etape_t > st.t + 0.7 or presse:
			if not e.combo.has("fixe") and d2(r.x - q.x, r.z - q.z) > 4.0 and not couloir_libre(q, r, 0.62): # longue passe coupée : il attend qu'elle s'ouvre, puis renonce et le jeu reprend
				if e.etape_t > st.t + 0.55:
					e.combo = {}; e.etape = -1; evt("enclenchement-coupe", team, q.id)
				return
			if lancer_passe(q, r): Appels.au_pivot(self, q, r)

func _porteur_entrainement(q: Joueur, team: int, zd: float, w: float, d: float) -> void:
	var g: int = entr.shot
	if g == Gestes.KUNGFU:
		if q.ai_t > 0.6:
			passe_kungfu(q, coeq(team, Terrain.ALG))
		return
	var aile := g == Gestes.AILIER or g == Gestes.ROUCOULETTE
	var pres := aile or g == Gestes.CHABALA or g == Gestes.LOB
	if q.ai_t > 0.25 and (q.steps < 3 or q.drib):
		q.tx = d * (DL - 2.0); q.tz = q.z * 0.6; q.tsp = 6.0
		if aile:
			q.tx = d * (DL - 3.1); q.tz = d * (-7.3 if w < 0.0 else 7.3)
		if pres and not aile and not q.drib and not q.dribbled:
			commencer_dribble(q)
	if g == Gestes.PLONGEANT:
		q.tx = q.x; q.tz = q.z; q.tsp = 0.0; q.face = q.yaw
		if q.ai_t > 0.35:
			_tir_pivot(q, d, Vector2.INF)
		return
	if (zd < (6.72 if aile else 6.75) or q.ai_t > 2.4) if pres else q.ai_t > (0.95 if g == Gestes.SUSPENSION or g == Gestes.DESAXE else 0.62):
		ia_tirer(q, g)

# ---------- attaque, défense, gardien
func ia_attaque(team: int, h: Joueur) -> void:
	var e := tm[team]
	var d: float = dir[team]
	var bu := u_de(b.x, d)
	var bw := d * b.z
	if e.st == MONTEE and bu < 13.0 and b.etat != B_VOL:
		e.st = PLACE
	if e.st == MONTEE or coup_jete:
		e.tempo = 0
	elif passif: e.tempo = 1 # avertie : chacun arrive lancé
	_annoncer_pour(team, e, h)
	if not e.combo.is_empty():
		_suivre_combinaison(team, e, h)
	else:
		e.suivant = -1
	Appels.suivre(self, team, h)
	ContreAttaque.suivre(self, team, h)
	var perce := h != null and h.team == team and (h.act == Joueur.DUEL or h.ai_mode >= PERCE and h.ctrl < 0 or h.ctrl >= 0 and d * h.vx > 3.5 and bu < 11.5) # le porteur attaque un intervalle
	var mvs: Dictionary = {}
	if not e.combo.is_empty() and e.etape >= 0:
		mvs = e.combo.v[e.vi].s[e.etape].mv
	for i in range(1, 7):
		var q := p[team * 7 + i]
		if q.off or q == h or q.act == Joueur.TIR or q.ctrl >= 0:
			continue
		var r := q.role
		var base: Vector2 = Terrain.BASE_ATT[r]
		var aile := est_ailier(r)
		var u := base.x
		var w := base.y
		var sp := 4.4
		if e.st == MONTEE:
			sp = q.vmax
			if aile:
				u = 2.4
			elif r == Terrain.PVT:
				u = 7.2; w = 0.0
			else:
				u = maxf(base.x, bu - 2.5)
		elif r == Terrain.PVT:
			var vers_aile := h != null and (est_ailier(h.role) or absi(rang(h.role) - 2) == 1 and signi(rang(h.role) - 2) == e.circ) # le ballon est à l'aile ou y va
			var tp := clampf(Terrain.arc_t(bu, bw, 6.8) * (0.62 if vers_aile else 0.45), -0.46, 0.46)
			if DefenseAvancee.active(self, 1 - team): tp = DefenseAvancee.pivot(self, 1 - team, tp)
			if e.mvt == Appels.RENTREE and e.mvt_e > 0: # un ailier est rentré : chacun sa moitié
				tp = -e.mvt_s * maxf(0.17, absf(tp))
			var a := Terrain.arc_point(tp, 6.85)
			u = a.x; w = a.y
			if e.tempo == 0: # le pivot travaille le long des 6 m, d'un intervalle à l'autre
				var a2 := Terrain.arc_point(clampf(Terrain.arc_t(u, w, 6.85) + 0.13 * sin(t * 1.25 + team * 2.0), -0.45, 0.45), 6.85)
				u = a2.x; w = a2.y
		elif aile:
			if h != null and e.tempo == 0: # l'ailier prend son élan quand le ballon s'éloigne, et revient dans le coin quand il arrive
				var ecart := absi(rang(r) - rang(h.role)) if h.role != Terrain.PVT else 2
				if ecart >= 2:
					u = 3.6 + 0.9 * sin(t * 0.9 + r); w = signf(w) * 8.7
				sp = 5.0
		else:
			# prise de balle en mouvement : le prochain servi arrive lancé, les autres reprennent leur élan en reculant
			var suivant := h != null and rang(h.role) + e.circ == rang(r) and h.role != Terrain.PVT
			# face à une défense avancée, les arrières prennent plus de champ ; face à une 0-6, ils restent menaçants
			var recul: float = [0.6, 1.4, 1.8][def_sys[1 - team]]
			u = base.x - 1.1 + recul * 0.4 if suivant and h.ai_t > 0.12 else base.x + recul
			sp = 5.4 if suivant else 4.2 if e.tempo == 0 else 5.2
			if e.tempo == 1:
				u += 0.7
			if e.tempo == 1 and h != null and Terrain.RANG[h.role] >= 0 and rang(r) == rang(h.role) + e.circ: # temps fort : le suivant arrive lancé
				u = base.x - 1.9; w = base.y * 0.9; sp = 6.4
			if perce and absi(rang(r) - rang(h.role)) == 1: # le porteur fixe : le voisin garde sa largeur et démarre pour recevoir lancé
				u = base.x - 0.7; w = base.y * 1.06; sp = 5.8
			var ailier := h if h != null and est_ailier(h.role) and not h.dedans else p[b.cible] if b.kind == K_PASSE and b.cible >= 0 and p[b.cible].team == team and est_ailier(p[b.cible].role) else null
			if ailier != null and absi(rang(r) - rang(ailier.role)) == 1: # il vient en soutien de son ailier, à quatre ou cinq mètres, dans un couloir de passe ouvert
				u = clampf(u_de(ailier.x, d) + 4.6, 6.9, 8.0 + recul * 0.9); w = signf(base.y) * 6.8; sp = 6.4
				for k in [[0.0, 1.0], [0.6, 1.14], [1.0, 1.0], [1.4, 1.2], [2.0, 1.08], [2.8, 1.0], [3.4, 0.86]]: # plus haut et plus large tant qu'un défenseur coupe la passe
					if couloir_vers(ailier, d * (DL - u - k[0]), d * w * k[1], 1.15):
						u += k[0]; w *= k[1]
						break
		if auto and e.st != MONTEE:
			u = maxf(0.6, u + e.jit[r].x); w += e.jit[r].y
		if e.st != MONTEE and r != Terrain.PVT: # course d'élan : il avance et recule sans jamais s'arrêter
			var a := appuis(q, 0.40 if aile else 0.62, 0.30 if aile else 0.42, 2.0 if aile else 1.9)
			u = maxf(0.7, u + a.x); w = clampf(w + a.y, -9.6, 9.6)
		var combi := false
		if mvs.has(r):
			var mv: Vector2 = mvs[r]
			u = mv.x; w = mv.y; sp = 6.4; combi = true
			if (r == Terrain.PVT or r == e.combo.start or e.combo.has("ecran") and e.etape > 0 and r == e.combo.v[e.vi].s[e.etape - 1].by) and adversaire_proche(q) < 1.2: # écran : le défenseur pris dans le bloc est retenu un instant
				_proche.ai_cd = maxf(_proche.ai_cd, 0.6)
		q.tx = d * (DL - u); q.tz = d * w; q.tsp = sp
		if q.recv and b.kind == K_PASSE and b.cible == q.id and not combi:
			q.tx = b.tx; q.tz = b.tz; q.tsp = 6.0
			_appui_zero(q, e, d)
		q.stance = 1 if est_pivot(q) and e.st != MONTEE else 0
		q.face = atan2(b.z - q.z, b.x - q.x); q.ai_mode = 0
		if e.st == MONTEE:
			q.face_on = q.vitesse() < 3.2 or q.recv
		else: # en attaque placée, on reste face au but, ouvert vers le ballon, même en reculant
			var au_but := atan2(-q.z * 0.6, d * DL - q.x)
			q.face_on = true
			if not est_pivot(q): # le pivot, lui, joue face au ballon
				q.face = au_but + clampf(angle_difference(au_but, q.face), -1.0, 1.0)
		if e.mvt != 0 and e.mvt_j == q.id:
			Appels.mener(self, e, q)
		elif combi and r == Terrain.PVT and q.act == 0 and q.vitesse() < Appels.IMMOBILE and adversaire_proche(q) < 1.15:
			Appels.ecran(e, q, _proche)
		if e.ca.etape > 0: ContreAttaque.mener(self, e, q, h)
	if h != null and h.team == team and h.ctrl < 0:
		ia_porteur(h, e, team)

var eng_t := -9.0 ## dernier engagement sifflé
func ia_defense(team: int, h: Joueur) -> void:
	if coup_jete and rs.type == "eng": eng_t = t
	var at := 1 - team
	var da: float = dir[at]
	var places := places_def(team)
	var bt := Terrain.arc_t(u_de(b.x, da), da * b.z, 7.0)
	var un_cinq := DefenseAvancee.active(self, team)
	var pl := DefenseAvancee.placer(self, team, bt) if un_cinq else PackedVector2Array()
	var bu := u_de(b.x, da)
	var c: Joueur = h if h != null and h.team == at else (p[b.cible] if b.kind == K_PASSE and b.cible >= 0 else null)
	var cu := 0.0
	var cw := 0.0
	var czd := 99.0
	var proche := -1
	if c != null and c.role != Terrain.GB and not coup_jete:
		cu = u_de(c.x, da); cw = da * c.z; czd = Terrain.zone_dist(cu, cw)
		var ct := Terrain.arc_t(cu, cw, 7.0)
		var nd := 9.0
		for r in range(1, 7):
			var q := p[team * 7 + r]
			if q.off:
				continue
			var s0 := places[r]
			var e := (DefenseAvancee.ecart(pl[r].x, ct, r) if un_cinq and s0.z == 0.0 else absf(clampf(bt * 0.8, -0.6, 0.6) - ct) * 0.6 if s0.y > 7.5 else absf(s0.x + (bt - s0.x) * 0.36 - ct)) + (1.0 if q.ai_cd > 0.0 else 0.0) + d2(q.x - c.x, q.z - c.z) * 0.012
			if e < nd:
				nd = e; proche = r
	# temps de réaction à chaque changement de porteur, plus long quand une combinaison vient de déplacer la défense
	var cid := c.id if c != null else -1
	if cid != _def_c[team]:
		_def_c[team] = cid; _def_lag[team] = 0.5 if not tm[at].combo.is_empty() and tm[at].etape >= 1 else 0.16
	if _def_lag[team] > 0.0:
		_def_lag[team] -= DT; proche = -1
	if h != null and h == c and czd < 11.0 and proche >= 0 and voie_libre(c): # personne devant lui : le mieux placé court fermer la voie
		var but := Vector2(da * DL - c.x, -c.z).normalized()
		var pt := Vector2(c.x, c.z) + but * 1.6
		var md := 99.0
		for r in range(1, 7):
			var q := p[team * 7 + r]
			if q.off or q.y > 0.02 or q.act != 0:
				continue
			var e := pt.distance_to(Vector2(q.x, q.z)) + (1.5 if q.ai_cd > 0.0 else 0.0)
			if e < md:
				md = e; proche = r
	var aide := _aide(team, h if h == c else null, proche)
	if aide < 0: # personne n'a lu l'action : seul le vis-à-vis, s'il n'est pas battu, défend sur le porteur
		aide = 0
		if h.act == Joueur.DUEL and h.du_ok or h.ai_mode == ENGOUFFRE and t - tm[at].duel_t < 1.6:
			proche = -1
	for r in range(1, 7):
		var q := p[team * 7 + r]
		if q.off:
			continue
		var s0 := places[r]
		var tt := s0.x
		var dd := s0.y
		var mode := 0
		q.retenu = maxf(0.0, q.retenu - DT)
		var sp := 5.2
		if un_cinq and s0.z == 0.0:
			tt = pl[r].x; dd = pl[r].y; sp = DefenseAvancee.allure(self, team, r, bt)
		elif dd > 9.0:
			tt = clampf(bt * 0.8, -0.6, 0.6)
		elif dd > 7.5:
			tt += (bt - tt) * 0.45
		else: # l'extérieur ne se resserre que si le ballon est à l'opposé ; de son côté, il garde l'ailier
			var garde_aile: bool = s0.z > 0.0 and bt * tt > 0.0 and absf(bt) > 0.12
			if tm[at].mvt == Appels.RENTREE and tm[at].mvt_e > 0 and s0.z > 0.0 and tt * tm[at].mvt_s > 0.0: # son ailier est rentré : il resserre avec lui
				garde_aile = false; tt *= 0.8
			tt += (bt - tt) * (0.05 if garde_aile else 0.36)
		if q.saut_t > 0.0:
			q.saut_t -= DT
			if q.saut_t <= 0.0 and q.act == 0 and q.y <= 0.02:
				_contrer(q, 2.9)
		if q.leurre_t > 0.0: # pris dans un duel : il suit la feinte, ou ferme la sortie s'il l'a lue
			q.leurre_t -= DT
			var lu := q.ai_cd <= 0.0
			q.tx = q.leurre.x; q.tz = q.leurre.y; q.tsp = q.vmax if lu else 3.4; q.ai_mode = 1 if lu else 0; q.stance = 2; q.face_on = true; q.face = atan2(b.z - q.z, b.x - q.x)
			if q.ai_cd > 0.0:
				q.ai_cd -= DT
			if q.ctrl < 0:
				continue
		if q.ai_cd > 0.0:
			q.ai_cd -= DT; sp = 1.5
		elif r == proche and czd < 11.8: # sort à 8 ou 9 m et attend le porteur, sans monter plus haut
			dd = clampf(czd - 0.85, dd, maxf(dd, DefenseAvancee.sortie(self, team, r) if un_cinq else 9.1 if passif else 8.5)); tt = Terrain.arc_t(cu, cw, dd); mode = 1 if h == c else 0; sp = q.vmax
		elif r == aide: # le défenseur suivant quitte son vis-à-vis pour fermer l'intervalle attaqué
			dd = clampf(czd - 1.2, 6.45, 8.0); tt = Terrain.arc_t(u_de(_pt_aide.x, da), da * _pt_aide.y, dd); mode = 1; sp = q.vmax
		elif h != null and h == c and czd < 11.0 and tm[at].mvt == Appels.BLOC and tm[at].mvt_e == 1 and tm[at].mvt_o == q.id and tm[at].mvt_c == h.id:
			var vers := Terrain.arc_t(u_de(h.x + h.vx * 0.3, da), da * (h.z + h.vz * 0.3), 7.0) # bloqué : son joueur part du côté du bloc, il le suit et se jette dans le dos du pivot
			if (vers - Terrain.arc_t(u_de(q.x, da), da * q.z, 7.0)) * tm[at].mvt_s > 0.03:
				tt = vers; mode = 1; sp = 4.6
		if q.ctrl >= 0:
			continue
		var ap := appuis(q, 0.14, 0.36, 1.7) * (0.2 if tm[at].dos_o == q.id and tm[at].dos_j >= 0 else 1.0) # pas chassés permanents le long de sa zone ; un dos contre lui, il se campe
		var a := Terrain.arc_point(tt + ap.y / 11.7, dd + 0.14 + ap.x)
		var x := da * (DL - a.x)
		var z := da * a.y
		var loin := d2(x - q.x, z - q.z)
		var menace := d2(b.x - q.x, b.z - q.z)
		if loin > 6.0:
			sp = q.vmax
		if loin > 5.0 and menace > 9.0:
			q.ai_bk = false
		elif loin < 3.0 or menace < 7.0: # danger proche : repli à reculons, face au porteur
			q.ai_bk = true
		q.tx = x; q.tz = z
		if rs.type == "eng" and t - eng_t < 4.0:
			_eviter_centre(q, da)
		if coup_jete and rs.type != "renvoi":
			if d2(x - rs.x, z - rs.z) < 3.3 and dd > 6.9:
				var a3 := _a_trois_metres(x, z)
				q.tx = a3.x; q.tz = a3.y
		q.tsp = sp; q.ai_mode = mode; q.face_on = q.ai_bk; q.face = atan2(b.z - q.z, b.x - q.x)
		q.stance = (2 if mode == 1 or (c != null and d2(c.x - q.x, c.z - q.z) < 4.0) else 1) if bu < 15.0 else 0
		if c != null and c.act == Joueur.TIR and not c.released and c.at > 0.1 and q.act == 0 and q.y <= 0.02:
			var libre := Gestes.TIRS[c.shot].libre
			if d2(c.x - q.x, c.z - q.z) < (1.3 if libre else 2.3) and (r == proche or not libre):
				_contrer(q, 3.1 if Gestes.TIRS[c.shot].jump > 0.0 else 0.0)

## Qui aide ? Le porteur bat son vis-à-vis ou s'engouffre : le défenseur le plus proche de son point d'arrivée, hors vis-à-vis. 0 : personne ; -1 : l'action n'a pas été lue.
var _pt_aide := Vector2.ZERO
var _aide_de := [-1, -1] ## porteur contre lequel l'aide est envisagée
var _aide_lue := [false, false] ## l'action a été lue : quelqu'un vient aider
var _aide_t := [-9.0, -9.0] ## dernier instant où quelqu'un aidait
func _aide(team: int, h: Joueur, proche: int) -> int:
	if h == null or h.role == Terrain.GB or est_pivot(h) or coup_jete:
		_aide_de[team] = -1
		return 0
	var d: float = dir[h.team]
	if h.act == Joueur.DUEL and h.at > 0.34: # il lit la sortie du duel avec un temps de retard
		var axe := Vector2.from_angle(h.du_cap)
		_pt_aide = Vector2(h.du_x, h.du_z) + axe * 2.5 + Vector2(-axe.y, axe.x) * h.du_m * (0.8 if h.duel == Duels.DEBORD_BRAS else -0.8)
	elif h.act == 0 and h.ai_mode == ENGOUFFRE and h.ctrl < 0 and h.ai_t > 0.16:
		_pt_aide = Vector2(h.ai_tx, h.ai_tz)
	elif h.act == 0 and h.ctrl >= 0 and d * h.vx > 3.8 and Terrain.zone_dist(u_de(h.x, d), h.z) < 9.8:
		_pt_aide = Vector2(h.x + h.vx * 0.35, h.z + h.vz * 0.35)
	else:
		if not (h.act == 0 and h.ai_mode == ENGOUFFRE): # la sortie de duel prolonge la même action
			_aide_de[team] = -1
		return 0
	if _aide_de[team] != h.id: # lit-il l'action à temps ? Tiré une fois par action
		_aide_de[team] = h.id; _aide_lue[team] = rnd() < REGLAGE.aide
	if not _aide_lue[team]:
		return -1
	var best := 0
	var bd := 4.2
	for r in range(1, 7):
		var o := p[team * 7 + r]
		if o.off or r == proche or o.ai_cd > 0.0 or o.leurre_t > 0.0 or o.ctrl >= 0 or o.act != 0:
			continue
		var l := d2(o.x - _pt_aide.x, o.z - _pt_aide.y)
		if l < bd:
			bd = l; best = r
	if best > 0 and t - _aide_t[team] > 1.0:
		evt("aide", team, team * 7 + best)
	if best > 0:
		_aide_t[team] = t
	return best

func _contrer(q: Joueur, saut: float) -> void:
	q.act = Joueur.CONTRE; q.at = 0.0; q.ad = 0.55
	if saut > 0.0:
		q.vy = saut; q.y = 0.021

func ia_gardien(g: Joueur, team: int, h: Joueur) -> void:
	if g.off or g.act == Joueur.PARADE or g == h:
		return
	var s: float = -dir[team]
	var gx := s * DL
	var dx := b.x - gx
	var dz := b.z
	var d := maxf(0.01, d2(dx, dz))
	var tk: int = entr.shot if entr.get("kind", "") == "tir" else -1
	var sortie := 3.3 if tk == Gestes.LOB or tk == Gestes.CHABALA else 3.0 if tk == Gestes.ROUCOULETTE else 2.7 if d > 22.0 else clampf(0.55 + (d - 6.0) * 0.1, 0.6, 1.25)
	if h != null and h.team != team and h.role != Terrain.GB and sortie < 2.0 and Terrain.zone_dist(DL - s * h.x, h.z) < 9.6 and adversaire_proche(h) > 1.7: # duel : le gardien sort réduire l'angle
		sortie = 2.5 if absf(h.z) < 5.0 else 1.5
	elif h != null and h.team != team and est_pivot(h) and sortie < 1.7 and Terrain.zone_dist(DL - s * h.x, h.z) < 7.8: # ballon au pivot : il avance d'un pas pour fermer l'angle
		sortie = 1.7
	var arme: bool = tk < 0 and vs.is_empty() and h != null and h.team != team and h.act == Joueur.TIR and not h.released and h.shot != Gestes.SEPT_M and Terrain.zone_dist(DL - s * h.x, h.z) < 8.0 and tireur_seul(h)
	if arme: sortie += 0.5 # le tireur arme, seul face à lui : un pas vers le ballon pour fermer l'angle
	g.tx = gx + dx / d * sortie; g.tz = clampf(dz / d * sortie * 1.25, -1.25, 1.25) * (0.4 if sortie > 2.0 else 1.0)
	if absf(b.z) > 5.0 and s * dx > -6.0 and sortie < 1.6 and (h == null or h.team != team): # ballon à l'aile : contre le premier poteau, un pied devant la ligne
		g.tx = gx - s * maxf(0.45, sortie * 0.5); g.tz = signf(b.z) * 1.18
	if coup_jete and rs.type == "7m" and rs.team != team:
		g.tx = gx - s * 2.2; g.tz = 0.0
	g.tsp = 4.8 if arme else 4.0; g.face_on = true; g.face = atan2(b.z - g.z, b.x - g.x); g.stance = 0
	if b.etat == B_LIBRE and Terrain.zone_dist(DL - s * b.x, b.z) < Terrain.R6:
		g.tx = b.x; g.tz = b.z; g.tsp = g.vmax

func _ballon_libre() -> void:
	if Terrain.zone_dist(DL - absf(b.x), b.z) <= Terrain.R6 - 0.2:
		return
	for team in 2:
		var best: Joueur = null
		var bd := 1e9
		for r in range(1, 7):
			var q := p[team * 7 + r]
			if q.off or q.ctrl >= 0:
				continue
			var d := d2(q.x - b.x, q.z - b.z)
			if d < bd:
				bd = d; best = q
		if best != null:
			best.tx = b.x + b.vx * 0.25; best.tz = b.z + b.vz * 0.25; best.tsp = best.vmax; best.face_on = false

# ---------- ballon arrêté : chacun rejoint la place que la règle lui donne
func _ia_arret() -> void:
	_placer_arret(-1)
	if not proces.is_empty():
		_laisser_voir()

## Pendant une sanction, les joueurs proches s'arrêtent et regardent ; ceux qui sont entre l'arbitre et la table s'écartent.
func _laisser_voir() -> void:
	var a := p[proces.arb]
	var ici: Vector2 = proces.get("pt", Vector2(a.x, a.z))
	var f := vers_table(ici.x, ici.y)
	var n := Vector2(-f.y, f.x)
	for i in 14:
		var q := p[i]
		if q.off:
			continue
		var v := Vector2(q.x, q.z) - ici
		if v.length() > 7.0:
			continue
		var lat := v.dot(n)
		var gene := v.dot(f) > -0.8 and absf(lat) < 2.0
		if i == rs.exec and not gene: # le lanceur rejoint sa place
			continue
		q.tx = q.x; q.tz = q.z; q.face_on = true; q.stance = 0; q.face = atan2(-v.y, -v.x)
		if gene:
			var pt := ici + f * v.dot(f) + n * (2.6 if lat > 0.0 else -2.6)
			q.tx = pt.x; q.tz = pt.y; q.tsp = 2.8

## Place d'un défenseur trop proche d'un jet : à 3,3 m, toujours entre le ballon et le but (règles 10.4, 11.5 et 13.8).
func _a_trois_metres(x: float, z: float) -> Vector2:
	var j := Vector2(rs.x, rs.z)
	var g := (Vector2(dir[rs.team] * DL, 0.0) - j).normalized()
	return j + ((Vector2(x, z) - j) + g * 4.0).normalized() * 3.3

## Après un but, celui qui revient en défense passe par les côtés : le rond central reste libre pour l'engagement.
## d : sens d'attaque de l'équipe qui engage.
## Il passe entre l'arrière, qui reçoit la première passe à 5 m du centre, et l'ailier.
const LARGE_CENTRE := 6.3
func _eviter_centre(q: Joueur, d: float) -> void:
	if q.x * d > 1.5: # déjà dans son camp
		return
	var k := clampf((0.0 - q.x) / (q.tx - q.x), 0.0, 1.0) if absf(q.tx - q.x) > 0.1 else 0.0
	var passe := lerpf(q.z, q.tz, k) # où sa course droite couperait la ligne médiane
	if absf(passe) >= LARGE_CENTRE and absf(q.z) >= LARGE_CENTRE - 1.0:
		return
	var cote := signf(q.z) if absf(q.z) > 1.0 else signf(q.tz) if absf(q.tz) > 0.5 else 1.0 if q.id & 1 else -1.0
	q.tx = d * (-5.0 if q.x * d < -6.0 else 1.8); q.tz = cote * clampf(maxf(absf(passe), absf(q.z)), LARGE_CENTRE + 0.5, 8.0) # il s'écarte dès le départ
	if absf(q.z) < LARGE_CENTRE - 0.5 and q.x * d > -4.5: # trop près du rond : d'abord s'en écarter
		q.tx = q.x

func _placer_arret(sauf: int) -> void:
	var d: float = dir[rs.team]
	for i in 14:
		var q := p[i]
		if q.off or i == sauf:
			continue
		q.stance = 0; q.ai_mode = 0; q.ctrl = -1
		if b.etat == B_TENU and b.porteur == i: # celui qui tient le ballon fait face au jeu, ou à celui qui va le recevoir
			q.face = atan2(-q.z * 0.6, d * DL - q.x) if i == rs.exec else atan2(p[rs.exec].z - q.z, p[rs.exec].x - q.x)
		elif d2(b.x - q.x, b.z - q.z) > 0.8:
			q.face = atan2(b.z - q.z, b.x - q.x)
		if i == rs.exec:
			if rs.type == "renvoi":
				q.tx = -d * 17.2; q.tz = 0.0
			else:
				q.tx = rs.x; q.tz = rs.z
		elif q.role == Terrain.GB:
			q.tx = -d * 19.2 if q.team == rs.team else d * (DL - 3.1 if rs.type == "7m" else 19.2); q.tz = 0.0
		elif q.team == rs.team:
			var base: Vector2 = Terrain.BASE_ATT[q.role]
			var u := base.x
			var w := base.y
			if rs.type == "eng": # règle 10.3 : l'équipe reste dans son camp jusqu'au coup de sifflet
				var ap := appuis(q, 0.30, 0.34, 2.1)
				q.tx = -d * ((1.7 if u > 9.0 else 1.1) + ap.x); q.tz = d * ((2.6 if q.role == Terrain.PVT else w * 0.95) + ap.y)
			elif rs.type == "renvoi": # les ailiers partent, les arrières se proposent dans leur moitié de terrain
				u = 11.0 if est_ailier(q.role) else 16.0 if q.role == Terrain.PVT else 26.5 if q.role == Terrain.DC else 24.0
				q.tx = d * (DL - u); q.tz = d * w * (0.95 if est_ailier(q.role) else 0.8)
			else:
				if (rs.type == "7m" or rs.type == "jf") and Terrain.zone_dist(u, w) < 9.5:
					var a := Terrain.arc_point(Terrain.arc_t(u, w, 9.6), 9.6)
					u = a.x; w = a.y
					if absf(w) > 9.6: # dans le coin, rester sur le terrain
						w = 9.6 * signf(w); u = 5.05
				var ap := appuis(q, 0.26, 0.34, 2.1)
				q.tx = d * (DL - u - (0.3 if rs.type == "7m" or rs.type == "jf" else 0.0) - ap.x); q.tz = d * clampf(w + ap.y, -9.7, 9.7)
				var ici := Vector2(q.tx - rs.x, q.tz - rs.z) # il laisse la place du lanceur libre
				if ici.length() < 1.3:
					ici = ici.normalized() * 1.3 if ici.length() > 0.05 else Vector2(-d * 1.3, 0.0)
					q.tx = rs.x + ici.x; q.tz = rs.z + ici.y
		else:
			var s0 := places_def(q.team)[q.id % 7]
			if rs.type == "7m":
				s0 = Vector3((Terrain.RANG_DEF[q.id % 7] - 2.5) * 0.17, 9.6, 0.0)
			var ap := appuis(q, 0.12, 0.32, 1.9)
			var a := Terrain.arc_point(s0.x + ap.y / 11.7, s0.y + 0.12 + ap.x)
			if rs.type == "7m": # règle 14.8 : à 3 m au moins de la ligne des 7 m
				var ecart := maxf(0.0, absf(a.y) - 0.5)
				if ecart < 3.3:
					a.x = maxf(a.x, 7.0 + sqrt(3.3 * 3.3 - ecart * ecart))
			var x := d * (DL - a.x)
			var z := d * a.y
			if rs.type != "7m" and rs.type != "renvoi":
				if d2(x - rs.x, z - rs.z) < 3.3 and s0.y > 6.9:
					var a3 := _a_trois_metres(x, z)
					x = a3.x; z = a3.y
				var ici := Vector2(q.x - rs.x, q.z - rs.z) # trop près : s'éloigner d'abord du ballon, tout en rejoignant sa place
				if ici.length() < 3.2 and s0.y > 6.9 and rs.t > rs.wait - 0.9:
					var fuite := ici.normalized() * 3.5 if ici.length() > 0.1 else Vector2(d * 3.5, 0.0)
					x = rs.x + fuite.x; z = rs.z + fuite.y
			q.tx = x; q.tz = z; q.stance = 1 if d2(x - q.x, z - q.z) < 2.2 else 0
		if rs.tmo and rs.t < rs.wait - 3.6: # temps mort : chaque équipe devant son banc
			q.tx = (7.5 if q.team == 1 else -7.5) + (q.role - 3) * 0.75; q.tz = -9.3 + (q.role & 1) * 0.9; q.stance = 0
		if rs.type == "eng" and q.team != rs.team and q.role != Terrain.GB:
			_eviter_centre(q, d)
		var reste := d2(q.tx - q.x, q.tz - q.z)
		if reste < 2.6:
			q.ai_bk = true
		elif reste > 4.0:
			q.ai_bk = false
		q.face_on = q.ai_bk or (q.role == Terrain.GB and reste < 6.0)
		var eng := rs.type == "eng"
		var delai := 0.25 + 0.9 * hash1(q.id * 3.7 + score[0] + score[1]) if eng else 0.15 * hash1(q.id * 1.3)
		var allure := 0.86 + 0.28 * hash1(q.id * 5.1 + score[1])
		if eng and q.team != rs.team and q.role != Terrain.GB and q.x * d < 1.5 and rs.t >= delai: # repli : il sprinte pour être rentré au coup de sifflet
			q.tsp = 6.4
			continue
		q.tsp = 1.3 if rs.t < delai else 1.6 if reste < 1.6 else clampf(reste / maxf(0.4, rs.wait - rs.t - 0.4), 2.6 * allure, q.vmax)

func _ia_arbitres() -> void:
	var d: float = dir[maxi(poss, 0)]
	var bu := u_de(b.x, d)
	var champ := p[14] if d > 0.0 else p[15]
	var but := p[15] if d > 0.0 else p[14]
	var sc := 1.0 if champ.z >= 0.0 else -1.0
	var sb := 1.0 if but.z >= 0.0 else -1.0
	var x := d * (DL - (minf(bu, 13.0) + 8.5))
	var z := sc * (9.0 if absf(champ.x) > DL - 0.2 and absf(champ.z) < 3.0 else 6.5)
	if rs.type == "7m" and (coup_jete or phase == Phase.ARRET):
		x = d * (DL - 9.5); z = sc * 7.0
	_mener_arbitre(champ, x, z)
	x = d * (DL + 0.7); z = sb * 5.2
	if absf(but.x) < DL + 0.3: # contourne la surface
		z = sb * 9.0
		if absf(but.z) < 8.2 and Terrain.zone_dist(DL - d * but.x, but.z) < 8.0:
			x = but.x
	_mener_arbitre(but, x, z)
	JeuPassif.signaler(self, champ)
	if not proces.is_empty(): # il s'approche du fautif, puis montre sa sanction sur place
		var a := p[proces.arb]
		var o := p[proces.liste[proces.i][0]]
		var v := Vector2(a.x - o.x, a.z - o.z)
		if o.attend: # il se place de l'autre côté du joueur par rapport à la table : il les voit tous les deux
			proces.pt = Vector2(o.x, o.z) - vers_table(o.x, o.z) * 1.5 + Vector2(1.5 * proces.cote, 0.0)
		var pt: Vector2 = proces.get("pt", Vector2(a.x, a.z))
		var va: bool = Vector2(a.x, a.z).distance_to(pt) > 0.2 and proces.t < PR_JOUEUR
		a.tx = pt.x if va else a.x; a.tz = pt.y if va else a.z; a.tsp = 5.2; a.acc = 15.0; a.va = 0
		a.face_on = a.vitesse() < 1.2; a.face = atan2(b.z - a.z, b.x - a.x)
		if proces.t > -0.3:
			a.face_on = true; a.face = atan2(-12.4 - a.z, -a.x) if a.sig == DEUX_TABLE or a.sig == ROUGE_TABLE else atan2(-v.y, -v.x)

## Un arbitre ne suit pas chaque passe : il attend que sa place s'éloigne, s'y rend, puis se tourne vers le ballon.
## Un petit écart se fait face au jeu, à pas chassés ou à reculons. Pour courir, il se tourne d'abord.
func _mener_arbitre(a: Joueur, x: float, z: float) -> void:
	var l := d2(x - a.x, z - a.z)
	var ballon := atan2(b.z - a.z, b.x - a.x)
	a.acc = 6.0; a.face_on = true
	if a.sig != AUCUN and a.sig != PASSIF or phase == Phase.ARRET and rs.t < 0.35 and a.va < 2: # il montre sa décision sur place ; l'autre la regarde
		a.va = 0; a.tx = a.x; a.tz = a.z; a.tsp = 1.0
		return
	if l < 0.2: a.va = 0
	elif l > 4.5: a.va = 2
	elif l > 2.0 and a.va == 0: a.va = 1
	if a.va == 0:
		a.tx = a.x; a.tz = a.z; a.tsp = 1.0
		var ecart := absf(angle_difference(a.yaw, ballon))
		a.pivote = ecart > (0.05 if a.pivote else 0.45)
		a.face = ballon if a.pivote else a.yaw
		return
	a.tx = x; a.tz = z; a.pivote = true
	var frein := 0.4 + sqrt(5.0 * l) # il ralentit avant d'arriver
	if a.va == 1:
		a.face = ballon; a.tsp = minf(1.5, frein)
		return
	a.face = atan2(z - a.z, x - a.x)
	a.tsp = minf(frein, lerpf(5.0 if l > 7.0 else 3.2, 0.9, smoothstep(0.5, 1.2, absf(angle_difference(a.yaw, a.face)))))

# ---------- joueurs dirigés
func _attribuer_joueurs() -> void:
	for q in p:
		q.ctrl = -1
	for c in commandes:
		c.joueur = -1
	if auto:
		return
	var h := porteur()
	for i in commandes.size():
		var c := commandes[i]
		if poss != c.team:
			_choisir_defenseur(c, h)
		elif _partenaire(c) != null:
			_choisir_attaquant(c, _partenaire(c), h)
		else:
			if h != null and h.team == c.team and h.role != Terrain.GB:
				c.joueur = h.id
			c.choisi = -1
		if c.joueur >= 0 and p[c.joueur].ctrl >= 0:
			c.joueur = -1
		if c.joueur >= 0:
			p[c.joueur].ctrl = i

## L'autre personne de la même équipe, s'il y en a une.
func _partenaire(c: Commande) -> Commande:
	for a in commandes:
		if a != c and a.team == c.team:
			return a
	return null

## Joueur de champ libre le plus proche du ballon, hors ceux déjà pris.
func _proche_du_ballon(team: int, sauf: int) -> int:
	var bd := 1e9
	var best := -1
	for r in range(1, 7):
		var q := p[team * 7 + r]
		if q.off or q.id == sauf or q.ctrl >= 0:
			continue
		var d := d2(q.x - b.x, q.z - b.z)
		if d < bd:
			bd = d; best = q.id
	return best

func _choisir_defenseur(c: Commande, h: Joueur) -> void:
	var cur := c.choisi if c.choisi >= 0 and not p[c.choisi].off and p[c.choisi].ctrl < 0 else -1
	var autre := c.changer or c.feinte
	if c.aide and cur >= 0 and h != null and h.id != c.vu: # le ballon a changé de mains : prendre le défenseur concerné, s'il est nettement mieux placé
		c.vu = h.id
		var k := _proche_du_ballon(c.team, cur)
		if k >= 0 and d2(p[k].x - b.x, p[k].z - b.z) + 2.0 < d2(p[cur].x - b.x, p[cur].z - b.z):
			autre = true
	if cur < 0 or autre:
		var k := _proche_du_ballon(c.team, cur)
		if k >= 0:
			cur = k
	c.choisi = cur; c.joueur = cur

## Deux personnes attaquent ensemble : le ballon passe de l'une à l'autre ; entre joueurs automatiques, la dernière qui l'a eu le suit.
func _choisir_attaquant(c: Commande, a: Commande, h: Joueur) -> void:
	if not c.meneur and not a.meneur:
		c.meneur = true
	if c.choisi < 0 or p[c.choisi].off or p[c.choisi].team != c.team or c.choisi == a.choisi and not c.meneur:
		c.choisi = _proche_du_ballon(c.team, a.choisi)
	if h != null and h.team == c.team and h.role != Terrain.GB:
		if h.id == a.choisi:
			c.meneur = false; a.meneur = true
		elif h.id == c.choisi or c.meneur:
			c.choisi = h.id; c.meneur = true; a.meneur = false
	if h != null and h.id != c.choisi and (c.changer or c.feinte): # sans ballon : prendre un autre coéquipier, dans la direction tenue
		var bs := -1e9
		var de := p[c.choisi]
		for r in range(1, 7):
			var q := p[c.team * 7 + r]
			if q.off or q.id in [c.choisi, a.choisi, h.id]:
				continue
			var v := Vector2(q.x - de.x, q.z - de.z)
			var n := -v.length() + 1.5 * (v.x * c.mx + v.y * c.mz)
			if n > bs:
				bs = n; c.choisi = q.id
	c.joueur = -1 if coup_jete and (h == null or h.id != c.choisi) else c.choisi # sur un jet, le jeu place les autres

## Coéquipier visé : dans la direction tenue, en préférant les voisins de poste ; sans direction, le plus proche.
func receveur_vise(q: Joueur, mx: float, mz: float) -> Joueur:
	var ml := d2(mx, mz)
	var best: Joueur = null
	var bs := -1e9
	var ci: int = Terrain.RANG[q.role]
	if ml <= 0.2 and q.ctrl >= 0: # sans direction, d'abord la personne qui joue avec lui
		var a := _partenaire(commandes[q.ctrl])
		if a != null and a.choisi >= 0 and a.choisi != q.id and not p[a.choisi].off:
			return p[a.choisi]
	for r in range(1, 7):
		var m := p[q.team * 7 + r]
		if m.off or m == q:
			continue
		var dx := m.x - q.x
		var dz := m.z - q.z
		var d := maxf(0.01, d2(dx, dz))
		var s := -d
		if ml > 0.2:
			var co := (dx * mx + dz * mz) / (d * ml)
			if co < 0.1:
				continue
			s = co * 10.0 - d * 0.12
		s += ContreAttaque.attrait(self, q, m, mx, mz)
		var cj: int = Terrain.RANG[m.role]
		if ci >= 0 and cj >= 0 and absi(ci - cj) > 1 and tm[q.team].st == PLACE:
			s -= 7.0 * (absi(ci - cj) - 1)
		if s > bs:
			bs = s; best = m
	return best

func _diriger(c: Commande) -> void:
	if c.joueur < 0:
		c.arme = false
		return
	var q := p[c.joueur]
	if DuelTir.dirige(self, c): # ses directions servent à viser, ou à plonger
		return
	var h := porteur()
	var d: float = dir[c.team]
	var ml := minf(1.0, d2(c.mx, c.mz))
	c.immobile = 0.0 if ml > 0.2 else c.immobile + DT
	if q != h and poss == c.team: # attaquant sans ballon : il se démarque, et va de lui-même vers une passe qui lui est destinée
		if ml > 0.2:
			q.tx = q.x + c.mx / ml * 3.0; q.tz = q.z + c.mz / ml * 3.0; q.tsp = q.vmax * ml
		elif q.recv and b.kind == K_PASSE and b.cible == q.id:
			q.tx = b.tx; q.tz = b.tz; q.tsp = 6.0
		else:
			q.tx = q.x; q.tz = q.z; q.tsp = 0.0
		q.stance = 0; q.ai_mode = 0; q.face_on = q.vitesse() < 3.2 or q.recv; q.face = atan2(b.z - q.z, b.x - q.x)
		return
	if q != h:
		if ml > 0.2:
			q.tx = q.x + c.mx / ml * 3.0; q.tz = q.z + c.mz / ml * 3.0; q.tsp = q.vmax * ml
		else:
			q.tx = q.x; q.tz = q.z; q.tsp = 0.0
		q.stance = 2; q.face_on = true; q.face = atan2(b.z - q.z, b.x - q.x); q.ai_mode = 1 if c.tir else 0
		if c.contre and q.act == 0 and q.y <= 0.02:
			_contrer(q, 3.2)
		return
	q.stance = 0
	var libre := not coup_jete and q.act == 0
	if ml > 0.2 and libre and not c.arme:
		q.tx = q.x + c.mx / ml * 3.0; q.tz = q.z + c.mz / ml * 3.0; q.tsp = q.vmax * ml
	elif not c.arme or coup_jete:
		q.tx = q.x; q.tz = q.z; q.tsp = 0.0
	if q.act == 0:
		q.face_on = true; q.face = atan2(-q.z * 0.6, d * DL - q.x) if c.arme or ml < 0.2 else atan2(c.mz, c.mx)
	var veut := c.dribble
	if c.aide and not veut: # il dribble de lui-même dès qu'il court plus de deux pas, et reprend le ballon quand il s'arrête
		veut = c.immobile < 0.2 if q.drib else ml > 0.2 and q.steps >= 2 and not q.dribbled
		if not q.drib and q.dribbled and q.steps >= 3: # plus de dribble ni de pas : il reste sur place
			q.tx = q.x; q.tz = q.z; q.tsp = 0.0
	elif c.aide and not q.drib and q.dribbled:
		veut = false
	if veut and libre and not c.arme:
		if not q.drib:
			if q.dribbled:
				faute_ballon(q, "reprise-dribble", "Reprise de dribble")
				return
			commencer_dribble(q)
	elif q.drib:
		arreter_dribble(q)
	if q.act == Joueur.TIR and q.fe_seul: # jet de 7 m : il feinte tant que TIR est tenu
		c.arme = c.tir; c.charge = minf(1.0, c.charge + DT / 0.8)
		if not c.tir: Feintes.lacher(self, q, _visee(q, c, q.shot), 0.6 + 0.4 * c.charge)
	elif (c.tir or c.feinte) and q.act == Joueur.TIR and Feintes.possible_en_l_air(q):
		Feintes.a_l_aile(q) # TIR ou DUEL, en l'air
	if c.tir and q.act == 0:
		if not c.arme:
			c.arme = true; c.charge = 0.0; arreter_dribble(q)
		c.charge = minf(1.0, c.charge + DT / 0.8); q.armed = true
		if coup_jete and rs.type == "7m" and c.charge > 0.38: Feintes.tenir(self, q, _visee(q, c, Gestes.SEPT_M))
	elif c.arme and not q.fe_seul:
		c.arme = false
		if q.act == 0:
			var type := Gestes.SEPT_M if coup_jete and rs.type == "7m" else geste_permis(q, c.geste) if c.geste >= 0 else choisir_tir(q)
			var vise := _visee(q, c, type)
			if DuelTir.propose(self, q, c):
				lancer_tir(q, Gestes.SUSPENSION, DuelTir.CENTRE, 0.0, 0.95)
			elif type == Gestes.PLONGEANT and q.y <= 0.02:
				_tir_pivot(q, d, vise)
			else:
				lancer_tir(q, type, vise.x, vise.y, 0.6 + 0.4 * c.charge)
			tm[c.team].combo = {}; tm[c.team].etape = -1
	c.duel_t = Feintes.ENSEMBLE if c.feinte else maxf(0.0, c.duel_t - DT)
	if c.passe and q.act == Joueur.DUEL and c.duel_t > 0.0: q.act = 0; q.at = 0.0 # DUEL juste avant PASSE : le duel n'a pas vraiment commencé
	if c.passe and q.act == 0:
		c.arme = false
		var e := tm[c.team]
		# pendant un enclenchement, sa passe va au partenaire prévu, même lancé vers le but ; elle vise un autre en glissant le pouce ou en poussant franchement de côté
		var libre_de := c.vers_x != 0.0 or c.vers_z != 0.0 or c.vers().length() >= 0.2 and c.mx * d < 0.35 * c.vers().length()
		var r: Joueur = coeq(c.team, e.suivant) if not e.combo.is_empty() and e.suivant >= 0 and not libre_de else null
		if r == null:
			r = receveur_vise(q, c.vers().x, c.vers().y)
		if r != null:
			arreter_dribble(q)
			if lancer_passe(q, r): Appels.au_pivot(self, q, r)
	if (c.feinte or c.passe and c.duel_t > 0.0) and q.act == Joueur.PASSE and not q.released and q.fe_n == 0: # PASSE et DUEL ensemble : le ballon reste dans la main
		Feintes.retenir(q)
	elif c.feinte and not c.passe and libre and q.act == 0:
		_duel_demande(q, c, d)
	if c.kungfu and libre and q.act == 0:
		var best: Joueur = null
		var bd := 1e9
		for r in RECEVEURS_KF:
			var m := coeq(c.team, r)
			if m == null or m == q:
				continue
			var e := d2(m.x - q.x, m.z - q.z) - (((m.x - q.x) * c.mx + (m.z - q.z) * c.mz) / ml if ml > 0.2 else 0.0)
			if e < bd:
				bd = e; best = m
		if best != null:
			arreter_dribble(q); passe_kungfu(q, best)
	if c.combi and not coup_jete and not _enclencher(c.team, q.role): # un enclenchement qui part du porteur, sinon n'importe lequel
		var n := Combinaisons.LISTE.size(); var k := int(rnd() * n)
		for i in n: # la première possible à partir de celle tirée : toutes le sont au complet
			var x: Dictionary = Combinaisons.LISTE[(k + i) % n]
			if range(x.v.size()).any(func(vi: int) -> bool: return _jouable(c.team, x, vi)): c.combinaison = (k + i) % n; break
	if c.combinaison >= 0 and c.combinaison < Combinaisons.LISTE.size() and not coup_jete:
		var vi := _variante(c.team, Combinaisons.LISTE[c.combinaison])
		if vi >= 0: lancer_combinaison(c.team, c.combinaison, vi)
		else: dire("%s : impossible à un de moins" % Combinaisons.LISTE[c.combinaison].n, 1.8)

## Point du but que vise une personne : (hauteur, écart latéral).
func _visee(q: Joueur, c: Commande, type: int) -> Vector2:
	if c.aide and c.vise_auto: return viser(q, type)
	var d: float = dir[q.team]; var cote := 1.0 if q.z > 0.4 else -1.0 if q.z < -0.4 else (1.0 if q.lefty else -1.0) * d
	return Vector2(0.2 + clampf(c.vise_v, 0.0, 1.0) * 1.55, absf(coin(q, 1.0 if -cote * c.vise_h > 0.0 else -1.0)) * -cote * clampf(c.vise_h, -1.0, 1.0))

## Duel demandé aux commandes : pendant l'armé, un schwenker ; vers un côté, le débordement de ce côté ; sinon, une roulette.
func _duel_demande(q: Joueur, c: Commande, d: float) -> void:
	var but := Vector2(d * DL - q.x, clampf(q.z, -1.0, 1.0) - q.z).normalized()
	var m := -1.0 if q.lefty else 1.0
	var type := Duels.ROULETTE
	if c.arme:
		type = Duels.SCHWENKER
	elif c.vers().length() > 0.2:
		var v := c.vers().normalized()
		if v.dot(but) > -0.5:
			type = Duels.DEBORD_BRAS if but.cross(v) * m > 0.0 else Duels.DEBORD
	var u := Duels.LISTE[type]
	if type == Duels.SCHWENKER and (q.dribbled or q.drib) or not q.drib and q.steps + (1 if type == Duels.SCHWENKER else u.nb_pas()) > 3:
		return # il lui faudrait un pas de trop, ou un second dribble
	c.arme = false
	var o: Joueur = _proche if adversaire_proche(q) < 3.0 else null
	var axe := but
	if o != null and Vector2(o.x - q.x, o.z - q.z).normalized().dot(but) > 0.6:
		axe = (but + Vector2(o.x - q.x, o.z - q.z).normalized()).normalized()
	else:
		o = null
	_duel_contre(q, o, type, axe, m, rnd() < 0.65)

func _ia_jeu() -> void:
	var h := porteur()
	_attribuer_joueurs()
	if coup_jete and rs.type == "7m":
		var garde := h.ctrl if h != null else -1
		_placer_arret(h.id if h != null else -1)
		if h != null:
			h.ctrl = garde
			if garde < 0:
				ia_porteur(h, tm[h.team], h.team)
	else:
		var at := b.last_team if poss < 0 else poss
		ia_attaque(at, h); ia_defense(1 - at, h)
		ia_gardien(p[0], 0, h); ia_gardien(p[7], 1, h)
		if b.etat == B_LIBRE:
			_ballon_libre()
	for c in commandes:
		if not auto and phase == Phase.JEU:
			if c.systeme or c.combi and poss != c.team:
				def_sys[c.team] = (def_sys[c.team] + 1) % 3
				evt("systeme", c.team, def_sys[c.team])
			_diriger(c)
			if c.temps_mort:
				temps_mort(c.team)
		c.vider()
	if phase != Phase.JEU:
		return
	# l'équipe automatique menée demande un temps mort
	if half == 1 and poss >= 0 and _sans_personne(poss) and score[1 - poss] - score[poss] >= 3 and tmo_mt[poss] == 0 and rnd() < 0.002:
		temps_mort(poss)
	if not entr.is_empty():
		entr.t += DT
		if (poss != 0 or entr.t > 12.0) and entr.reset <= 0.0:
			entr.reset = 1.2

func _sans_personne(team: int) -> bool:
	if not auto:
		for c in commandes:
			if c.team == team:
				return false
	return true

# ---------- entraînement : rejoue une combinaison ou un tir
func entrainer(kind: String, a: int, vi := 0) -> void:
	creer_joueurs()
	for c in commandes: c.vider()
	entr = {kind = kind, ci = a, vi = vi, shot = a if kind == "tir" else -1, reset = 0.0, t = 0.0, hold = false}
	score = [0, 0]; clock = 0.0; half = 0; ev.clear(); sons.clear()
	preparer_entrainement()

func preparer_entrainement() -> void:
	entr.reset = 0.0; entr.t = 0.0; entr.fait = false
	phase = Phase.JEU; auto = true; dir = [1.0, -1.0]; coup_jete = false; poss = 0; JeuPassif.effacer(self); rs.type = ""
	for q in p:
		q.ctrl = -1; Chocs.oublier(q); Feintes.oublier(q)
		if q.arbitre:
			continue
		q.role = q.id % 7; q.off = false; q.exclu = 0; q.attend = false; q.assis = false; q.dedans = false; q.retenu = 0.0; q.bute = 0.0; q.act = 0; q.y = 0.0; q.vx = 0.0; q.vy = 0.0; q.vz = 0.0; q.drib = false; q.recv = false; q.sv_on = false; q.contact = 0.0; q.ai_cd = 0.0; q.stance = 0
		if q.team == 0:
			var base: Vector2 = Terrain.BASE_ATT[q.role]
			q.x = -19.0 if q.role == 0 else DL - base.x; q.z = 0.0 if q.role == 0 else base.y; q.yaw = 0.0
		else:
			q.x = 19.2; q.z = 0.0; q.yaw = PI
			if q.role != 0:
				var s0: Vector2 = Terrain.SYS_DEF[def_sys[1]][Terrain.RANG_DEF[q.role]]
				var a := Terrain.arc_point(s0.x, s0.y)
				q.x = DL - a.x; q.z = a.y
		q.tx = q.x; q.tz = q.z
	tm = [Equipe.new(), Equipe.new()]
	var qui := Terrain.DC
	var g: int = entr.shot
	if entr.kind == "combo":
		qui = Combinaisons.prendre(entr.ci, entr.get("inverse", false)).start
	elif entr.kind == "appel":
		qui = Terrain.ARG if entr.ci == Appels.INDUCTION else Terrain.DC
	elif entr.kind == "face": # lancé seul vers le gardien, chaque fois d'un autre endroit
		p[qui].x = DL - 10.4; p[qui].z = lerpf(-3.4, 3.4, rnd()); p[qui].yaw = atan2(-p[qui].z, 10.4); p[qui].vx = 4.6; p[qui].vz = -p[qui].z * 0.3
		p[7].x = DL - 1.6; p[7].z = p[qui].z * 0.15; vs = {}
		for r in range(1, 7):
			_ecarter(p[7 + r], r)
			if r != qui: _ecarter(p[r], r)
	elif entr.kind == "duel": # lancé vers un défenseur isolé
		p[qui].x = DL - 10.6; p[qui].z = 0.0; p[qui].vx = 4.0
		for r in range(1, 7):
			if r == 3:
				p[7 + r].x = DL - 8.75; p[7 + r].z = 0.0; p[7 + r].tx = p[7 + r].x; p[7 + r].tz = 0.0
			elif absf(p[7 + r].z) < 3.4:
				_ecarter(p[7 + r], r)
	elif g == Gestes.AILIER or g == Gestes.ROUCOULETTE:
		qui = Terrain.ALG
		var a := p[qui]
		a.x = DL - 1.7; a.z = -9.3
		for r in range(1, 7): # l'ailier seul face au gardien, son défenseur en retard
			var o := p[7 + r]
			if r == Terrain.ALD:
				o.ai_cd = 1.4
				var c := Terrain.arc_point(-0.55, 6.4)
				o.x = DL - c.x; o.z = c.y; o.tx = o.x; o.tz = o.z
			else:
				_ecarter(o, r)
		if g == Gestes.ROUCOULETTE:
			p[7].x = DL - 2.7; p[7].z = -1.9
	elif g == Gestes.PLONGEANT:
		qui = Terrain.PVT
		var a := p[qui]
		a.x = DL - 6.85; a.z = 0.0; a.tx = a.x; a.tz = 0.0; a.yaw = PI
	elif g == Gestes.KUNGFU:
		qui = Terrain.ARG
	elif g >= 0:
		var a := p[qui]
		var seul := g == Gestes.CHABALA or g == Gestes.LOB
		a.x = DL - (12.5 if seul else 13.4 if g == Gestes.SUSPENSION or g == Gestes.DESAXE else 11.8); a.z = -1.0 if g == Gestes.CHABALA else 0.4
		if seul:
			for r in range(1, 7):
				_ecarter(p[7 + r], r)
	p[14].x = DL - 16.0; p[14].z = 5.5; p[15].x = DL + 0.7; p[15].z = 5.2
	if g == Gestes.SEPT_M:
		entr.hold = true; poser_au_centre(); b.x = DL - 8.4; b.z = 0.7
		reprise("7m", 0, 0.0, 0.0)
		return
	poss = -1; donner(p[qui]); tm[0].st = PLACE; p[qui].zero_step = entr.kind in ["duel", "face"]
	for i in 30: # le ballon est déjà dans la main au début de l'exercice
		poser_mains(p[qui], true)
	var m := main_ballon(p[qui])
	b.x = m.x; b.y = m.y; b.z = m.z; b.pris = true
	if entr.kind == "combo":
		lancer_combinaison(0, entr.ci, entr.vi, entr.get("inverse", false))

func _ecarter(o: Joueur, r: int) -> void:
	o.off = true; o.x = 2.0 + r; o.z = -10.6

# ---------- duel au tir
var vs := {} ## duel en cours entre un tireur et le gardien ; vide : aucun
var vs_actif := false ## duels pendant le match
var vs_plan := {}     ## par tranche de quatre minutes : instants à partir desquels le prochain tir à 6 m devient un duel
var vs_fin := -99.0   ## temps de jeu du dernier duel
var vs_alea := RandomNumberGenerator.new() ## tirage à part : le déroulement du match ne dépend pas de ce réglage
func preparer_duels(actif: bool, graine: int) -> void:
	vs = {}; vs_plan = {}; vs_fin = -99.0; vs_actif = actif; vs_alea.seed = graine
func pas() -> void:
	if not vs.is_empty(): DuelTir.suivre(self)
	if entr.is_empty(): _tenir_postes(0); _tenir_postes(1)
	super()
func _plongeon_choisi(k: Joueur, q: Joueur) -> bool:
	return DuelTir.plonger(self, k, q)
func _precision(q: Joueur) -> float:
	return 0.45 if not vs.is_empty() and vs.q == q.id else 1.0
