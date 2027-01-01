class_name Feintes
## Feintes de tir (à l'aile, sur un jet de 7 m) et de passe : le ballon ne quitte pas la main.
## À l'aile et pour une passe, le geste part, s'arrête juste avant le lâcher, puis revient : c'est l'avancement du vrai geste (Joueur.at) qui avance
## puis recule. Sur un jet de 7 m, il a le temps d'aller au bout : bras, buste et jambe arrière suivent Gestes.BOUCLE (Joueur.fe_k).
## Combien : deux ou trois de chaque sorte par tranche de quatre minutes, instants tirés au sort ; deux en moyenne sur un jet de 7 m.

const TRANCHE := 240.0
const LACHER := 0.035  ## le bras s'arrête ce temps avant l'instant du lâcher (s)
const ENSEMBLE := 0.13 ## une personne presse PASSE et DUEL ensemble : l'un suit l'autre de ce temps au plus (s), dans n'importe quel ordre
const PASSE := 0.50    ## part du geste où une passe feinte s'arrête ; le ballon partirait à 0,6
const DUREES := { # aller, arrêt, retour (s)
	Gestes.AILIER: [0.14, 0.03, 0.14],
	-1: [0.15, 0.06, 0.17], # passe
}
const MONTEE_AILE := 1.75 ## à l'aile, le bras s'arme plus vite : il faut le temps de feinter avant de retomber
const SAUT_AILE := 4.0    ## et l'impulsion est un peu plus haute (m/s)
const SEPT := [0.20, 0.20, 0.34] ## jet de 7 m : le bras va au bout, le ballon descend, puis le bras se réarme (s) ; entre les deux derniers, un arrêt
const ARRET := [0.27, 0.10, 0.07] ## arrêt, ballon en bas, selon qu'il fait une, deux ou trois feintes (s) ; à deux, jusqu'à 0,12 s de plus
const DEPART := [0.75, 0.42, 0.12] ## et temps qu'il laisse passer après le coup de sifflet avant d'armer le bras (s)
const SERRE := 1.2        ## trois feintes, ou le tir qui presse : la fin du geste est plus vive
const LIMITE := 2.85      ## le ballon doit être parti ce temps après le coup de sifflet (s) : règle 14.4, trois secondes

# ---------- combien
## Le tirage prévoit-il une feinte de cette sorte maintenant ? À l'entraînement, une fois sur deux.
static func prevue(s: Regles, sorte: String) -> bool:
	if not s.entr.is_empty():
		return s.entr.kind == "feinte" or s.fe_alea.randf() < 0.5
	var cle := "%s%d" % [sorte, int(s.clock / TRANCHE)]
	if not s.fe_plan.has(cle):
		var nb := 3 if sorte == "aile" else 2 + s.fe_alea.randi() % 2; var l := [] # toujours trois à l'aile : l'occasion manque parfois
		for i in nb: l.append((floorf(s.clock / TRANCHE) + (i + 0.8 * s.fe_alea.randf()) / nb * 0.65) * TRANCHE)
		s.fe_plan[cle] = l
	var prevus: Array = s.fe_plan[cle]
	return not prevus.is_empty() and s.clock >= prevus[0]
static func _jouee(s: Regles, sorte: String) -> void:
	if s.entr.is_empty(): s.fe_plan["%s%d" % [sorte, int(s.clock / TRANCHE)]].remove_at(0)

# ---------- le geste
static func _arme(q: Joueur) -> float: ## instant du geste où le bras est armé
	return Gestes.TIRS[q.shot].rel * q.ad + Gestes.ARME
static func en_cours(q: Joueur) -> bool:
	return q.fe_n > 0

## Au départ d'un tir : combien de feintes avant de lâcher le ballon.
static func prevoir(s: Regles, q: Joueur) -> void:
	oublier(q)
	if q.shot == Gestes.SEPT_M and s.coup_jete and q.ctrl < 0:
		q.fe_n = nombre(s); q.fe_v = SERRE if q.fe_n == 3 else 1.0; q.fe_arret = ARRET[q.fe_n - 1] + (0.12 * s.fe_alea.randf() if q.fe_n == 2 else 0.0)
		s.fe_sept = 0
	elif q.shot == Gestes.AILIER and absf(q.z) > 4.0 and prevue(s, "aile"):
		_jouee(s, "aile"); a_l_aile(q)
## Jet de 7 m : combien de feintes, tiré au sort une fois par jet.
static func nombre(s: Regles) -> int:
	if s.fe_sept == 0:
		var r := s.fe_alea.randf()
		s.fe_sept = 1 if r < 0.15 else 2 if r < 0.60 else 3
	return s.fe_sept
## Une personne peut encore la demander tant que le bras n'est pas armé : après, il retomberait avant d'avoir tiré.
static func possible_en_l_air(q: Joueur) -> bool:
	return q.shot == Gestes.AILIER and not q.released and q.fe_n == 0 and q.fe_nb == 0 and q.at < _arme(q) - 0.06
static func a_l_aile(q: Joueur) -> void:
	q.fe_n = 1; q.vy = maxf(q.vy, SAUT_AILE - Regles.G * q.at)
	var d: Array = DUREES[Gestes.AILIER]
	var vol := (q.vy + sqrt(maxf(0.0, q.vy * q.vy + 2.0 * Regles.G * q.y))) / Regles.G # temps avant de retomber
	q.fe_v = clampf((d[0] + d[1] + d[2]) / maxf(0.1, vol - maxf(0.0, _arme(q) - q.at) / MONTEE_AILE + Gestes.ARME - 0.10), 1.0, 1.5)
static func oublier(q: Joueur) -> void:
	q.fe_n = 0; q.fe_t = 0.0; q.fe_v = 1.0; q.fe_de = 0.0; q.fe_av = 0.0; q.fe_k = 0.0; q.fe_arret = ARRET[1]; q.fe_seul = false; q.fe_vu = false; q.fe_nb = 0; q.fe_cote = 0.0; q.fe_fini = false

## Le bras est armé et la personne garde TIR enfoncé sur un jet de 7 m : il feinte tant qu'elle tient. Elle relâche : il tire.
static func tenir(s: Regles, q: Joueur, vise: Vector2) -> void:
	var g := Gestes.TIRS[Gestes.SEPT_M]
	q.act = Joueur.TIR; q.ad = g.dur; q.shot = Gestes.SEPT_M; q.released = false; q.armed = false; q.arme0 = true
	oublier(q)
	q.at = _arme(q); q.fe_n = 1; q.fe_seul = true
	viser(s, q, vise)
## Elle relâche : la feinte qui part devient le tir ; sinon le bras se réarme aussitôt, et il tire.
static func lacher(s: Regles, q: Joueur, vise: Vector2, force: float) -> void:
	viser(s, q, vise); q.power = force; q.fe_seul = false; q.fe_n = 1
	q.fe_v = SERRE; q.fe_arret = 0.0
	if q.fe_t < SEPT[0]: q.at = _arme(q) + Gestes.ALLER * q.fe_t / SEPT[0]; q.fe_n = 0; q.fe_k = 0.0

static func viser(s: Regles, q: Joueur, vise: Vector2) -> void:
	var k := s.p[(1 - q.team) * 7]
	if not k.bit or k.act != Joueur.PARADE: q.fe_cote = 0.0 # il s'est remis en garde
	q.aim = Vector3(s.dir[q.team] * (Regles.DL + 0.25), vise.x, vise.y if q.fe_cote == 0.0 or not s.vise_seul(q) else s.coin(q, q.fe_cote))
	q.face = atan2(q.aim.z - q.z, q.aim.x - q.x); q.face_on = true

## Passe retenue : le bras est parti, le ballon reste.
static func retenir(q: Joueur) -> void:
	oublier(q)
	q.fe_n = 1; q.fe_seul = true; q.fe_de = q.at
static func lancer_passe(s: Simulation, q: Joueur, r: Joueur) -> bool:
	if not s.lancer_passe(q, r): return false
	retenir(q)
	return true

## Un pas du geste, feintes comprises.
static func avancer(s: Regles, q: Joueur) -> void:
	if q.fe_n <= 0:
		q.at += Regles.DT
		return
	if s.b.etat != Regles.B_TENU or s.b.porteur != q.id or s.phase != Regles.Phase.JEU or q.ch_t > 0.0 and q.ch_f >= Chocs.FORT: # sifflé, secoué par une faute ou dépossédé : il n'insiste pas
		if q.fe_seul: q.act = 0; q.face_on = false
		oublier(q)
		return
	var tir := q.act == Joueur.TIR
	var bas := _arme(q) if tir else 0.0
	if q.fe_t <= 0.0 and q.at < bas:
		q.at = minf(bas, q.at + Regles.DT * (MONTEE_AILE if q.shot == Gestes.AILIER else 1.0))
		return
	if tir and q.shot == Gestes.SEPT_M:
		_au_bout(s, q, bas)
		return
	if q.fe_t <= 0.0: q.fe_de = maxf(bas, q.at)
	var d: Array = DUREES[q.shot if tir else -1]
	q.fe_t += Regles.DT * q.fe_v
	var haut := Gestes.TIRS[q.shot].rel * q.ad - LACHER if tir else maxf(PASSE * q.ad, q.fe_de)
	var u := q.fe_t
	if u < d[0]: q.at = lerpf(q.fe_de, haut, smoothstep(0.0, 1.0, u / d[0]))
	elif u < d[0] + d[1]: q.at = haut
	else: q.at = lerpf(haut, bas, smoothstep(0.0, 1.0, (u - d[0] - d[1]) / d[2]))
	q.fe_av = q.at - bas
	if u >= d[0] and not q.fe_vu:
		q.fe_vu = true; q.fe_nb += 1
		if tir: _gardien(s, q)
		else: _defenseurs(s, q)
	if u < d[0] + d[1] + d[2]: return
	q.fe_t = 0.0; q.fe_vu = false; q.fe_av = 0.0; q.at = bas
	if not tir:
		oublier(q); q.act = 0; q.at = 0.0; q.face_on = false; q.fe_fini = true
	else: q.fe_n -= 1

## Jet de 7 m : une feinte franche. Le geste lui-même attend, bras armé ; la boucle est parcourue à part, puis le tir repart de là.
static func _au_bout(s: Regles, q: Joueur, bas: float) -> void:
	q.at = bas
	q.fe_t += Regles.DT * (q.fe_v if q.fe_k > 1.0 else 1.0)
	var u := q.fe_t - SEPT[0]; var fin: float = SEPT[1] + q.fe_arret
	if u < 0.0: q.fe_k = q.fe_t / SEPT[0]
	elif u < SEPT[1]: q.fe_k = 2.0 - pow(1.0 - u / SEPT[1], 1.35)
	elif u < fin: q.fe_k = 2.0 + (u - SEPT[1]) / q.fe_arret
	else: q.fe_k = 3.0 + Regles.liss((u - fin) / SEPT[2])
	if u >= 0.0 and not q.fe_vu:
		q.fe_vu = true; q.fe_nb += 1
		_gardien(s, q)
	if u < fin + SEPT[2]: return
	q.fe_t = 0.0; q.fe_vu = false; q.fe_k = 0.0
	if not q.fe_seul: q.fe_n -= 1
	if q.hold_t + SEPT[0] + fin + SEPT[2] + absf(Gestes.ARME) > LIMITE: q.fe_n = 0; q.fe_seul = false # plus le temps d'une autre

# ---------- ceux d'en face
## Le gardien s'y laisse prendre, ou tressaille seulement ; le tireur, lui, le voit.
static func _gardien(s: Regles, q: Joueur) -> void:
	var k := s.p[(1 - q.team) * 7]
	s.evt("feinte-" + ("7m" if q.shot == Gestes.SEPT_M else "aile"), q.team, q.id)
	if k.off or k.bit and k.act == Joueur.PARADE: return
	k.bit = false
	var d: float = s.dir[q.team]
	var cote := 1.0 if s.rnd() < 0.5 else -1.0
	if q.shot == Gestes.AILIER: cote = signf(q.z) * (1.0 if s.rnd() < 0.75 else -1.0) # face à un ailier, il ferme d'abord le premier poteau
	if s.rnd() < (Regles.REGLAGE.mord_7m if q.shot == Gestes.SEPT_M else Regles.REGLAGE.mord_aile):
		k.bit = true; k.gc = cote
		var franche := q.shot == Gestes.SEPT_M # le bras va au bout : il y met tout, souvent jusqu'au grand écart, et n'est pas relevé quand le vrai tir part
		var haut := s.rnd() < (0.3 if franche else 0.5)
		Parades.engager(s, k, Parades.UNE_MAIN if haut else Parades.GRAND_ECART if franche else Parades.PIED_MAIN, Vector3(k.x - d * 0.3, 1.5 if haut else 0.16 if franche else 0.45, k.z + cote * (0.85 if franche else 0.7)), 0.03, 0.30 if franche else 0.24, 0.85 if franche else 0.55)
		k.but = Vector2(k.x, clampf(k.z + cote * 0.35, -1.5, 1.5)); k.tsp = 3.0 # son poids part avec ses bras
		s.evt("feinte-prise", q.team, k.id)
		if franche and not q.fe_seul: q.fe_n = 1; q.fe_arret = ARRET[1] # il est parti : c'est le moment
		if franche and q.ctrl < 0: q.aim.y = 0.35 if haut else 1.65
		q.fe_cote = -cote
		if q.ctrl < 0 or s.vise_seul(q): q.aim.z = s.coin(q, -cote)
	elif s.rnd() < 0.6: # un sursaut, sans quitter sa place
		Parades.engager(s, k, Parades.ELAN, Vector3(k.x - d * 0.3, 1.25, k.z + cote * 0.3), 0.02, 0.16, Parades.RETOUR + 0.05)

## Le vis-à-vis suit le ballon qui ne part pas ; celui du receveur se jette vers son joueur.
static func _defenseurs(s: Regles, q: Joueur) -> void:
	s.evt("feinte-passe", q.team, q.id)
	var r := s.p[q.pass_to]; var vers := Vector2(r.x - q.x, r.z - q.z).normalized(); var d: float = s.dir[q.team]
	var o := _proche_de(s, q, 3.4)
	q.fe_pris = false
	if o != null and o.ctrl < 0 and o.act == 0 and s.rnd() < Regles.REGLAGE.mord_passe:
		q.fe_pris = true
		_leurrer(o, Vector2(o.x, o.z) + Vector2(vers.x * 0.3, vers.y) * 1.15, 0.50)
		s.evt("feinte-prise", q.team, o.id)
	var v := _proche_de(s, r, 3.5)
	if v != null and v != o and v.ctrl < 0 and v.act == 0:
		_leurrer(v, Vector2(v.x, v.z).lerp(Vector2(r.x + d * 0.8, r.z), 0.4), 0.35)
static func _leurrer(o: Joueur, ou: Vector2, duree: float) -> void:
	o.leurre = ou; o.leurre_t = duree; o.ai_cd = duree + 0.05; o.retenu = duree + 0.25
static func _proche_de(s: Regles, q: Joueur, loin: float) -> Joueur:
	var best: Joueur = null
	for i in range(1, 7):
		var o := s.p[(1 - q.team) * 7 + i]; var l := Regles.d2(o.x - q.x, o.z - q.z)
		if not o.off and l < loin: loin = l; best = o
	return best

# ---------- feinte de passe d'un porteur dirigé par l'ordinateur
## Vrai si le porteur feinte une passe, ou enchaîne après l'avoir fait.
static func jouer(s: Simulation, q: Joueur, e: Regles.Equipe, d: float, zd: float) -> bool:
	if q.fe_fini:
		q.fe_fini = false
		return _enchainer(s, q, e, d, zd)
	if not s.entr.is_empty() and (s.entr.kind != "feinte" or s.entr.fait): return false
	if q.ai_t < 0.12 or q.ai_t > 0.45 or e.st != Regles.PLACE or s.passif or s.coup_jete or not e.combo.is_empty() or e.mvt != Appels.RIEN or q.ai_mode == Simulation.ENGOUFFRE:
		return false
	if q.role not in [Terrain.ARG, Terrain.DC, Terrain.ARD] or q.y > 0.02 or q.drib or q.dribbled or q.contact > 0.0 or q.steps > 2 or zd < 8.0 or zd > 12.0 or not prevue(s, "passe"):
		return false
	var nd := s.adversaire_proche(q); var o := s._proche
	if o == null or nd < 1.3 or nd > 3.4 or o.act != 0 or o.leurre_t > 0.0: return false
	var i := Simulation.rang(q.role)
	for c: int in [e.circ, -e.circ]: # il regarde d'un côté, et joue de l'autre
		var r := s.voisin(q.team, i + c); var autre := s.voisin(q.team, i - c)
		if r == null or autre == null or not s.couloir_libre(q, r, 0.5) or not s.couloir_libre(q, autre, 0.7): continue
		if not lancer_passe(s, q, r): return false
		if s.entr.is_empty(): _jouee(s, "passe")
		else: s.entr.fait = true
		q.fe_sens = c
		return true
	return false

## Le défenseur est parti : l'intervalle qu'il a laissé, sinon le partenaire de l'autre côté.
static func _enchainer(s: Simulation, q: Joueur, e: Regles.Equipe, d: float, zd: float) -> bool:
	var nd := s.adversaire_proche(q); var o := s._proche; var i := Simulation.rang(q.role)
	var autre := s.voisin(q.team, i - q.fe_sens)
	if q.fe_pris and o != null and nd < 4.5 and zd > 7.6 and autre != null:
		var cote := signf(Rythme._t(autre, d) - Rythme._t(q, d))
		var pt := Rythme._voie(s, q, o, d, cote)
		if pt != Vector2.INF:
			q.essai = true; q.ai_mode = Simulation.ENGOUFFRE; q.ai_t = 0.0; q.ai_tx = pt.x; q.ai_tz = pt.y; e.elan = s.t
			s.evt("feinte-passe-perce", q.team, q.id)
			return s._engouffrer(q, e, q.team, d, zd)
	if autre != null and s.couloir_libre(q, autre, 0.6) and s.lancer_passe(q, autre):
		e.circ = -q.fe_sens; e.elan = s.t
		s.evt("feinte-passe-donne", q.team, q.id)
		return true
	return false
