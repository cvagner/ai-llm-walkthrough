class_name ContreAttaque
## Contre-attaque : le ballon est repris en plein jeu (arrêt, interception, ballon perdu), l'ailier du côté opposé file aussitôt dans son couloir.
##   Passe longue : le gardien, ou le numéro 2 du côté de la récupération (deuxième défenseur depuis la touche, arrière en attaque), lance l'ailier en pointe.
##   Relais : il sert le pivot venu au centre du terrain, qui lance l'ailier.
## Une passe n'est tentée que si elle arrive : ailier devant, personne sous le ballon. Sinon la montée de balle habituelle continue.
## Une récupération sur quelques-unes seulement ; les autres fois l'adversaire se replie à temps (Regles.REGLAGE.ca).

enum { RIEN, COURSE, RELAIS, LANCE } ## l'ailier file ; ballon au pivot ; ballon en l'air vers l'ailier
enum { LONGUE, PIVOT }
const COULOIR := 8.2   ## écart à l'axe du couloir de l'ailier (m)
const ALLURES := [21.0, 18.5, 16.5, 15.0] ## vitesses au sol d'une longue passe, de la plus tendue à la plus haute : elle retombe devant le coureur
const REPOS := 40.0    ## secondes entre deux contre-attaques lancées par une même équipe : l'adversaire pris une fois se replie mieux ensuite
const AXE := 1.2       ## récupération à moins de 1,2 m de l'axe : aucun côté opposé, l'ailier le mieux parti y va

class Etat:
	var etape := 0
	var t0 := 0.0        ## instant de la récupération
	var ailier := -1
	var deux := -1       ## numéro 2 du côté de la récupération
	var cote := 0.0      ## côté de la récupération (signe de z dans la salle), 0 dans l'axe
	var circuit := 0
	var vol := 0.0       ## durée de la passe en l'air vers le coureur, 0 : passe ordinaire
	var allure := 0.0    ## vitesse au sol choisie en armant la passe
	var der := -99.0     ## dernier ballon lancé
	var surpris := false ## l'adversaire tarde à se replier

static func _u(q: Joueur, d: float) -> float:
	return Regles.DL - d * q.x

## Le ballon vient d'être repris en plein jeu par q.
static func partir(s: Simulation, q: Joueur) -> void:
	var e := s.tm[q.team]
	var d: float = s.dir[q.team]
	s.tm[1 - q.team].ca.etape = RIEN; e.ca.etape = RIEN
	if not s.entr.is_empty() or _u(q, d) < 24.0:
		return
	var tir := q.role == Terrain.GB and s.b.tireur >= 0 and s.p[s.b.tireur].team != q.team
	var z := s.p[s.b.tireur].z if tir else q.z # ballon au gardien : le côté est celui d'où venait le tir
	var perso := not s._sans_personne(q.team)
	var surpris: bool = s.rnd() < (Regles.REGLAGE.ca_gardien if q.role == Terrain.GB else Regles.REGLAGE.ca) and s.t - e.ca.der > REPOS
	if not surpris and not perso: # une personne choisit elle-même : ses partenaires font toujours leurs courses
		return
	var a: Joueur = null
	for r in Simulation.AILES:
		var m := s.coeq(q.team, r)
		if m == null or m == q or m.act != 0 or absf(z) > AXE and m.z * z > 0.0:
			continue
		if a == null or _u(m, d) < _u(a, d): a = m
	if a == null:
		return
	var devant := 0 # adversaires déjà rentrés
	for r in range(1, 7):
		var o := s.p[(1 - q.team) * 7 + r]
		if not o.off and _u(o, d) < 22.0: devant += 1
	if devant > 1:
		return
	var ca := e.ca
	ca.etape = COURSE; ca.t0 = s.t; ca.ailier = a.id; ca.cote = signf(z) if absf(z) > AXE else 0.0; ca.vol = 0.0; ca.allure = 0.0; ca.surpris = surpris
	ca.circuit = PIVOT if s.rnd() < Regles.REGLAGE.ca_pivot else LONGUE
	var deux := Terrain.ARD if d * z > 0.0 else Terrain.ARG; var ar := s.coeq(q.team, deux)
	ca.deux = ar.id if ar != null else q.team * 7 + deux
	if surpris: # ils suivaient leur attaque des yeux : chacun met un temps à faire demi-tour, un peu plus du côté où le ballon n'était pas
		for r in range(1, 7):
			var o := s.p[(1 - q.team) * 7 + r]
			if o.off or o.ctrl >= 0: continue
			o.leurre_t = lerpf(Regles.REGLAGE.ca_repli_min, Regles.REGLAGE.ca_repli_max, s.rnd()) + (0.15 if o.z * a.z > 0.0 and absf(o.z) > 2.0 else 0.0); o.ai_cd = maxf(o.ai_cd, o.leurre_t)
			o.leurre = Vector2(o.x + o.vx * 0.3, o.z + o.vz * 0.3)
	s.evt("contre-attaque", q.team, a.id)

static func finir(s: Simulation, e: Regles.Equipe, team: int, code := "") -> void:
	e.ca.etape = RIEN
	if code != "contre-ailier": e.ca.vol = 0.0
	if code != "": s.evt(code, team, e.ca.ailier)

## À chaque pas de l'attaque : la contre-attaque s'arrête quand l'ailier a le ballon, quand le ballon est perdu ou quand elle a trop duré.
static func suivre(s: Simulation, team: int, h: Joueur) -> void:
	var e := s.tm[team]
	if e.ca.etape == RIEN:
		return
	var a := s.p[e.ca.ailier]
	if h == a:
		finir(s, e, team, "contre-ailier")
	elif s.coup_jete or s.att != team or a.off or a.ctrl >= 0 and s.t - e.ca.t0 > 0.1 or s.t - e.ca.t0 > 5.0 or s.b.etat == Regles.B_LIBRE and s.t - e.ca.t0 > 0.5:
		finir(s, e, team)
	elif e.ca.etape == COURSE and h != null and h.role == Terrain.PVT and s.t - e.ca.t0 > 0.2:
		e.ca.etape = RELAIS

# ---------- passe vers un joueur lancé
## Où sera un adversaire dans dt secondes, s'il poursuit son repli vers le but attaqué (d : sens de l'attaque) ; surpris, il ne part qu'ensuite.
static func _plus_tard(o: Joueur, dt: float, d: float) -> Vector2:
	var ici := Vector2(o.x, o.z) + Vector2(o.vx, o.vz) * minf(dt, 0.25)
	var la := Vector2(d * (Regles.DL - 6.5), o.z * 0.7) if o.leurre_t > 0.0 else Vector2(o.tx, o.tz)
	return ici.move_toward(la, o.vmax * maxf(0.0, dt - 0.25 - maxf(0.0, maxf(o.ai_cd, o.leurre_t))))
## À quelle distance du point pt peut être un adversaire dans dt secondes, s'il y court dès qu'il a vu partir la passe.
static func _au_plus_pres(o: Joueur, dt: float, pt: Vector2) -> float:
	var l := (Vector2(o.x, o.z) + Vector2(o.vx, o.vz) * minf(dt, 0.25)).distance_to(pt)
	return l - o.vmax * 0.9 * maxf(0.0, dt - 0.25 - maxf(0.0, o.leurre_t))
## Où sera le coureur dans dt secondes : il atteint son allure en quelques dixièmes, vers le point qu'il vise.
static func _coureur(r: Joueur, dt: float) -> Vector2:
	var vers := Vector2(r.tx - r.x, r.tz - r.z)
	var dir := vers.normalized()
	var v := minf(r.tsp, r.vmax) if r.tsp > 0.0 else r.vmax
	var v0 := clampf(Vector2(r.vx, r.vz).dot(dir), 0.0, v)
	var mont := minf(dt, (v - v0) / r.acc)
	return Vector2(r.x, r.z) + dir * minf(v0 * mont + 0.5 * r.acc * mont * mont + v * (dt - mont), vers.length())

## Meilleure passe de q vers r, qui court : [point de chute, durée du vol, adversaires entre ce point et le but, trajectoire sûre, allure].
## elan : temps avant que le ballon ne quitte la main.
static func passe(s: Simulation, q: Joueur, r: Joueur, elan: float, allures := ALLURES) -> Array:
	var d: float = s.dir[q.team]
	var de := Vector2(q.x, q.z) + Vector2(q.vx, q.vz) * elan * 0.5 # il finit de freiner en armant
	var best := []
	for v: float in allures:
		var tv := 0.6
		var pt := Vector2.ZERO
		for i in 6: # le point de chute dépend de la durée du vol, et la durée du point de chute
			pt = _coureur(r, elan + tv)
			tv = clampf(de.distance_to(pt) / v, 0.12, 2.2)
		var sur := true
		var gene := 0
		for k in range(1, 7):
			var o := s.p[(1 - q.team) * 7 + k]
			if o.off:
				continue
			for i in range(1, 15):
				var f := i / 14.0
				var y := 1.9 + (1.42 * r.h - 1.9) * f + 0.5 * Regles.G * tv * tv * f * (1.0 - f)
				if y > 2.25 * o.h + 0.25: continue
				var b := de.lerp(pt, f)
				if _plus_tard(o, elan + tv * f, d).distance_to(b) < (1.3 if f < 0.3 else 1.0): sur = false
				elif f > 0.7 and _au_plus_pres(o, elan + tv * f, b) < 0.4: sur = false # il lâche son repli pour le ballon qui retombe
			var l := _plus_tard(o, elan + tv, d) - pt
			if l.length() < 2.6 and d * l.x > -0.8: # à la réception, il l'aurait sur lui
				gene += 1
				continue
			var g := (Vector2(d * (Regles.DL - 3.0), signf(pt.y) * 2.5) - pt).normalized()
			var av := l.dot(g)
			if av > -0.2 and absf(l.cross(g)) < 1.0 + 0.27 * minf(maxf(av, 0.0), 6.0): gene += 1
		if best.is_empty() or sur and (not best[3] or gene == 0): best = [pt, tv, gene, sur, v]
		if sur and gene == 0: break
	return best

## Passe lancée par l'ordinateur ou par une personne vers l'ailier qui file : (x, z) du point de chute et durée du vol. INF : passe ordinaire.
static func lancer(s: Simulation, q: Joueur, r: Joueur) -> Vector3:
	var ca := s.tm[q.team].ca
	ca.vol = 0.0
	if ca.etape == RIEN or r.id != ca.ailier:
		return Vector3.INF
	var l := passe(s, q, r, 0.0, [ca.allure]) if ca.allure > 0.0 else passe(s, q, r, 0.0)
	ca.allure = 0.0
	ca.etape = LANCE; ca.vol = l[1]; ca.der = s.t
	s.evt("contre-relais" if q.role == Terrain.PVT else "contre-longue", q.team, q.id)
	return Vector3(clampf(l[0].x, -19.0, 19.0), clampf(l[0].y, -9.4, 9.4), l[1])

# ---------- courses
## Couloir du pivot vers le relais, à prof mètres du but : celui où aucun adversaire ne barre ni sa route ni la passe du porteur, près de l'axe de préférence.
static func _vers_relais(s: Simulation, q: Joueur, porte: Joueur, d: float, prof: float, cote: float) -> Vector2:
	var ici := Vector2(q.x, q.z)
	var de := Vector2(porte.x, porte.z)
	var best := Vector2(d * (Regles.DL - prof), 0.0)
	var bs := -9.0
	for z: float in [0.0, 1.4, -1.4, 2.8, -2.8]:
		var la := Vector2(d * (Regles.DL - prof), z)
		var libre := 2.2
		var vue := 1.6
		for r in range(1, 7):
			var o := s.p[(1 - q.team) * 7 + r]
			var v := Vector2(o.x, o.z)
			if o.off: continue
			vue = minf(vue, Geometry2D.get_closest_point_to_segment(v, de, ici.lerp(la, 0.5)).distance_to(v))
			if d * (o.x - q.x) > 0.3: libre = minf(libre, Geometry2D.get_closest_point_to_segment(v, ici, la).distance_to(v))
		var n := libre + vue - 0.12 * absf(z) - 0.08 * absf(z - q.tz) + (0.1 if z * cote > 0.0 else 0.0)
		if n > bs:
			bs = n; best = la
	return best

## Course de l'ailier, du pivot et du numéro 2, à la place de leur montée habituelle.
static func mener(s: Simulation, e: Regles.Equipe, q: Joueur, h: Joueur) -> void:
	var ca := e.ca
	var d: float = s.dir[q.team]
	var u := _u(q, d)
	if q.id == ca.ailier:
		q.face_on = false
		if q.recv and s.b.kind == Regles.K_PASSE and s.b.cible == q.id and ca.vol > 0.0: # il règle sa course pour croiser le ballon sans ralentir
			var v := Vector2(s.b.tx - q.x, s.b.tz - q.z)
			var reste := ca.vol - s.b.vol
			if reste > 0.03 and v.length() > 0.15:
				var la := Vector2(q.x, q.z) + v + v.normalized() * 2.0
				q.tx = la.x; q.tz = la.y; q.tsp = clampf(v.length() / reste, 2.5, q.vmax)
			else: q.tx = q.x + q.vx * 0.5; q.tz = q.z + q.vz * 0.5; q.tsp = q.vmax
			return
		q.tx = d * (Regles.DL - 7.8); q.tz = (signf(q.z) if absf(q.z) > 1.0 else -ca.cote) * COULOIR; q.tsp = q.vmax
		if u > 20.0: q.tz = lerpf(q.z, q.tz, 0.6) # il gagne son couloir en avançant, sans crochet
		if u < 10.5: # arrivé trop tôt : il attend, tourné vers le ballon
			q.face_on = true; q.face = atan2(s.b.z - q.z, s.b.x - q.x)
	elif q.recv:
		return
	elif q.role == Terrain.PVT and ca.etape == COURSE: # relais central : devant le ballon, dans l'axe
		var porte := h if h != null else s.p[ca.deux]
		var loin := _u(porte, d) - u
		var la := _vers_relais(s, q, porte, d, maxf(14.0, _u(porte, d) - 11.0), ca.cote)
		q.tx = la.x; q.tz = la.y; q.tsp = q.vmax if loin < 8.0 else 3.6
		q.face_on = loin > 5.0; q.face = atan2(s.b.z - q.z, s.b.x - q.x)
	elif q.id == ca.deux and h != null and h.role != Terrain.GB and h.role != Terrain.PVT and s.t - ca.t0 < 0.9: # il se propose tout près de celui qui a récupéré
		q.tx = h.x + d * 2.0; q.tz = h.z + (signf(q.z - h.z) if absf(q.z - h.z) > 0.5 else -ca.cote) * 3.6; q.tsp = 5.0

## Au bout de sa course, l'ailier parti seul rentre vers l'axe et défie le gardien de face, plus souvent qu'il ne tire de son aile.
static func de_face(s: Simulation, q: Joueur) -> bool:
	var ca := s.tm[q.team].ca
	return ca.ailier == q.id and ca.vol > 0.0 and s.t - ca.t0 < 7.0 and Regles.hash1(ca.t0 * 7.3 + q.id) < 0.65

# ---------- porteur
## Vrai tant que le porteur joue la contre-attaque ; faux : montée de balle habituelle.
static func porteur(s: Simulation, q: Joueur, e: Regles.Equipe, team: int) -> bool:
	var ca := e.ca
	var d: float = s.dir[team]
	var age := s.t - ca.t0
	var pv := s.coeq(team, Terrain.PVT)
	var relais := q.role == Terrain.PVT
	var lanceur := q.role == Terrain.GB or q.id == ca.deux
	if not lanceur and not relais: # il a récupéré ailleurs : il donne au numéro 2, tout proche
		var m := s.p[ca.deux]
		var l := Regles.d2(m.x - q.x, m.z - q.z)
		if age > 0.9 or m.off or m.act != 0:
			finir(s, e, team, "contre-abandon")
			return false
		if l > 1.8 and l < 10.0 and s.couloir_libre(q, m, 0.7) and s.adversaire_proche(m) > 1.2 and s.lancer_passe(q, m): return true
		_avancer(s, q, d, 2.4)
		return true
	var a := s.p[ca.ailier]
	var l := passe(s, q, a, 0.6 * Regles.duree_passe(Vector2(a.x - q.x, a.z - q.z).length() + 6.0))
	var ou := Regles.DL - d * float(l[0].x)
	var bon: bool = l[3] and l[2] == 0 and ou > 9.5 and ou < (21.0 if relais else 19.0) and Vector2(q.x, q.z).distance_to(l[0]) < 31.0
	if relais: # une touche : il contrôle, se tourne et lance
		if bon and q.ai_t > 0.10 and s.lancer_passe(q, a):
			ca.allure = l[4]
			return true
		if q.ai_t > 0.9 and age > 1.8: # le pivot qui a récupéré lui-même laisse à l'ailier le temps de partir
			finir(s, e, team, "contre-abandon")
			return false
		_avancer(s, q, d, 3.0)
		return true
	var tard := age > 1.2 # l'autre circuit, si celui qu'il cherchait ne s'est pas ouvert
	if (ca.circuit == PIVOT or tard) and age > 0.3 and pv != null and pv.act == 0 and pv.ctrl < 0 and passe(s, pv, a, 0.8)[2] == 0: # inutile si l'ailier est déjà rejoint
		var c := Regles.d2(pv.x - q.x, pv.z - q.z)
		if _u(pv, d) < _u(q, d) - (1.5 if age > 0.6 else 3.0) and c > 4.0 and c < 17.0 and s.couloir_libre(q, pv, 0.9) and s.adversaire_proche(pv) > 1.3:
			s.arreter_dribble(q)
			if s.lancer_passe(q, pv): return true
	if (ca.circuit == LONGUE or tard) and age > 0.45 and bon:
		s.arreter_dribble(q)
		if s.lancer_passe(q, a):
			ca.allure = l[4]
			return true
	if age > (2.1 if ca.surpris else 1.3) or q.hold_t > 2.5 or q.contact > 0.0: # repli à temps : inutile d'attendre davantage
		finir(s, e, team, "contre-abandon")
		return false
	if q.role != Terrain.GB: _avancer(s, q, d, 2.2 if ca.circuit == PIVOT and not tard else 3.6) # avant un relais, il laisse le pivot prendre de l'avance
	return true

## En cherchant sa passe, il avance de deux appuis puis en dribblant, tourné vers l'avant.
static func _avancer(s: Simulation, q: Joueur, d: float, v: float) -> void:
	if q.steps >= 2 and not q.drib and not q.dribbled: s.commencer_dribble(q) # il n'attend pas planté : il remonte en dribblant
	if q.drib or q.steps < 2: q.tx = q.x + d * 2.0; q.tz = q.z; q.tsp = v + 1.0 if q.drib else v
	q.face = atan2(s.p[s.tm[q.team].ca.ailier].z - q.z, d * 14.0)

## Bonus d'un partenaire visé par une personne pendant la contre-attaque. Aucune direction tenue : l'ailier s'il est joignable, sinon le pivot au relais, à sa hauteur ou devant.
## Direction tenue : la distance de l'ailier ne le dessert plus, mais l'écart entre la direction et lui compte double : viser un autre joueur sert cet autre joueur.
static func attrait(s: Simulation, q: Joueur, m: Joueur, mx: float, mz: float) -> float:
	var ca := s.tm[q.team].ca
	if ca.etape == RIEN or q == m or m.id != ca.ailier and m.role != Terrain.PVT:
		return 0.0
	var d: float = s.dir[q.team]
	var libre := Regles.d2(mx, mz) <= 0.2
	if m.id != ca.ailier:
		return (30.0 if libre else 1.0) if _u(m, d) < _u(q, d) + 0.5 and s.couloir_libre(q, m, 0.8) else 0.0
	var v := Vector2(m.x - q.x, m.z - q.z)
	var l := passe(s, q, m, 0.6 * Regles.duree_passe(v.length() + 6.0))
	var sur: bool = l[3] and l[2] <= 1 and Regles.DL - d * float(l[0].x) > 8.0 and s.t - ca.t0 > 0.5
	if libre:
		return 60.0 if sur else 0.0
	return 0.12 * v.length() + (1.4 if sur else 0.5) - 4.6 * absf(Vector2(mx, mz).angle_to(v))
