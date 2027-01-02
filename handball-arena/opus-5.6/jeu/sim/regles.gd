class_name Regles extends RefCounted
## Simulation à pas fixe (1/60 s) et déterministe : ballon, règles, arrêts et reprises du jeu.
## Aucune dépendance à l'affichage : les tests la font tourner sans fenêtre.
## Les numéros de règle renvoient au livret de l'arbitrage FFHandball (édition d'octobre 2025).

const DT := 1.0 / 60.0
const G := 9.81
const DL := Terrain.DEMI_L
const LIMITE_ZONE := Terrain.R6 + 0.05 ## aplomb du corps : au-delà, il est dans la surface même les pieds joints
## Un pied qui touche la ligne est dans la surface (règle 6.1). Avancée des pieds devant l'aplomb du corps, mesurée sur
## les personnages affichés : 20 cm dos au but, 32 cm de côté ou de face.
const PIED_DOS := 0.20
## Écart entre deux adversaires, de centre à centre ; dans un bloc, le dos du pivot touche presque l'épaule du défenseur.
const CORPS := 0.9
const DOS := 0.50
const PIED_FACE := 0.32
const JEU_PIED := 0.035 ## entre le pied et la ligne
const DRIB_HZ := 1.8

enum { B_TENU, B_VOL, B_LIBRE, B_FILET }
enum { RET_AU_SOL, RET_RAMASSE, RET_EN_MAIN, RET_LANCE, RET_RENDU }
enum { K_RIEN, K_PASSE, K_TIR }
enum { MONTEE, PLACE }
enum Phase { MENU, JEU, ARRET, FIN }

class Ballon:
	var x := 0.0
	var y := 1.0
	var z := 0.0
	var vx := 0.0
	var vy := 0.0
	var vz := 0.0
	var w := Vector3.ZERO      ## rotation (rad/s)
	var q := Quaternion.IDENTITY
	var etat := B_LIBRE
	var porteur := -1
	var kind := K_RIEN
	var cible := -1
	var tireur := -1
	var last_team := 0
	var last_p := -1
	var vol := 0.0
	var vu := 0                ## adversaires qui ont déjà tenté l'interception (bits)
	var effet := false
	var cx := 0.0
	var cz := 0.0
	var rebonds := 0
	var tir := 0
	var hit_cd := 0.0
	var tx := 0.0
	var tz := 0.0
	var libre_t := 0.0
	var kf := false
	var lache := Vector3.ZERO  ## dribble : point où la main lâche le ballon (zéro : dans la main)
	var sol := Vector3.ZERO    ## dribble : point de rebond
	var rebond := false        ## passe à rebond en vol
	var trajet := 0.0          ## dribble : part du trajet main-sol, 0 dans la main, 1 au sol
	var sens := 0              ## dribble : 1 descend, -1 remonte
	var pris := false          ## la main l'a rejoint : il en est solidaire

class Equipe:
	var st := MONTEE
	var combo := {}
	var ci := -1
	var vi := 0
	var etape := -1
	var etape_t := 0.0
	var circ := 1
	var passes := 0
	var suivant := -1
	var tempo := 0
	var tempo_n := 0
	var duel_t := -9.0     ## instant du dernier duel
	var elan := -9.0       ## instant du dernier décalage : celui qui le reçoit attaque aussitôt
	var fort_a := 4
	# mouvement sans ballon en cours (Appels)
	var mvt := 0
	var mvt_e := 0         ## étape
	var mvt_t := 0.0       ## temps passé dans l'étape
	var mvt_j := -1        ## joueur en mouvement
	var mvt_o := -1        ## défenseur visé
	var mvt_c := -1        ## partenaire à qui il profite
	var mvt_s := 1.0       ## côté de l'intervalle visé, dans le sens de l'arc
	var mvt_p := Vector2.ZERO ## point visé, dans la salle
	var mvt_pas := false   ## bloc : il fait ses pas en avant
	var mvt_choc := false  ## bloc : le défenseur a buté dans son dos
	var mvt_lit := false   ## bloc : le porteur verra que le pivot est seul (Appels.lire)
	# bloc : ces deux-là se touchent presque ; leur écart revient peu à peu à la normale ensuite
	var dos_j := -1
	var dos_o := -1
	var dos_r := CORPS
	var mvt_d := false     ## bloc : le un contre un a été envisagé
	var mvt_re := 0.0      ## une personne garde le ballon : instant où un nouvel appel peut lui être proposé
	var mvt_vu := -1       ## prise de balle déjà examinée
	var mvt_fin := -9.0
	var encl_vu := -1      ## personne au ballon pour qui un enclenchement a déjà été envisagé
	var ca := ContreAttaque.Etat.new()
	var avance := DefenseAvancee.Etat.new()
	var rythme_t := -99.0  ## dernier changement de rythme (Rythme) : instant, joueur
	var rythme_j := -1
	var jit := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

class Reprise:
	var type := ""
	var team := 0
	var x := 0.0
	var z := 0.0
	var t := 0.0
	var wait := 0.0
	var exec := -1
	var tmo := false
	# retour du ballon à l'exécutant
	var etape := RET_AU_SOL
	var qui := -1               ## joueur qui le ramasse
	var et := 0.0               ## temps passé dans l'étape
	var duree := 0.0
	var dehors := 0.0           ## temps passé hors de portée des joueurs (tribune, derrière les panneaux)
	var de := Vector3.ZERO

var p: Array[Joueur] = []
## Match féminin : à choisir avant creer_joueurs. Ballon de taille 2, tailles des joueuses de l'EHF EURO 2024 (du 15e au 85e centile à chaque poste),
## tirs à 88 % (meilleurs tirs des deux EURO 2024 : 114,26 et 129,5 km/h), courses à 94 % et sauts à 96 %, ces deux valeurs estimées (meilleurs sprints : 30,24 et 31,6 km/h).
var feminin := false:
	set(v):
		if v == feminin: return
		feminin = v; p.clear()
		br = Terrain.BALLON_R_F if v else Terrain.BALLON_R; force_tir = 0.88 if v else 1.0; force_saut = 0.96 if v else 1.0
var br := Terrain.BALLON_R ## rayon du ballon
var force_tir := 1.0
var force_saut := 1.0
var b := Ballon.new()
var tm: Array[Equipe] = [Equipe.new(), Equipe.new()]
var rs := Reprise.new()
var commandes: Array[Commande] = []
var phase := Phase.MENU
var clock := 0.0
var chrono_arrete := false       ## règle 2.8 : temps arrêté pour une exclusion, une disqualification ou un temps mort, jusqu'au coup de sifflet suivant
var half := 0
var half_len := 300.0
var score := [0, 0]
var dir := [1.0, -1.0]
var poss := 0
var att := -1                   ## équipe qui a eu le ballon en dernier : change à chaque attaque, pas à chaque arrêt
var coup_jete := false          ## jet en cours d'exécution (entre le sifflet et le lâcher)
# refus de jeu (JeuPassif)
var passif_max := 15.0          ## temps d'attaque avant l'avertissement (s), selon la durée du match
var passif_t := 0.0             ## temps d'attaque, puis temps écoulé depuis l'avertissement
var passif := false             ## l'équipe est avertie : les arbitres ont le bras levé
var passif_n := 0               ## passes comptées depuis
var passif_c := false           ## passe ou tir contré, personne n'a encore le ballon
var def_sys := [0, 2]
var auto := false
var t := 0.0
var msg := ""
var msg_t := 0.0
var ev: Array[Dictionary] = []
var ev_n := 0                   ## événements publiés depuis le début : la vue sait lesquels elle n'a pas encore lus
var sons: Array[String] = []    ## événements depuis la dernière lecture par la vue
var annonce := ""
var annonce_n := 0
## Enclenchement que le demi-centre vient de lancer à voix haute : n, son nom ; detail, la variante ; team ; j, celui qui crie.
var cri := {}
var cri_n := 0
var jaunes := [0, 0]
var tmo_total := [0, 0]
var tmo_mt := [0, 0]
var arret_t := 0.0
var filet_t := -9.0
var filet := Vector3.ZERO
var ferveur := 0.0
var entr := {}                  ## entraînement : {kind, ci, vi, shot, reset, t, hold}
var alea := RandomNumberGenerator.new()

# ---------- utilitaires
func rnd() -> float:
	return alea.randf()
func rnd_n() -> float:
	return (alea.randf() + alea.randf() + alea.randf() + alea.randf() - 2.0) * 0.866
static func hash1(n: float) -> float:
	var v := sin(n * 127.1 + 311.7) * 43758.5453
	return v - floorf(v)
static func d2(ax: float, az: float) -> float:
	return sqrt(ax * ax + az * az)
static func liss(v: float) -> float:
	var a := clampf(v, 0.0, 1.0)
	return a * a * (3.0 - 2.0 * a)
func u_de(x: float, d: float) -> float:
	return DL - d * x
func evt(code: String, team: int, a: Variant = null) -> void:
	if ev.size() >= 12000: # match long : on oublie le début
		ev = ev.slice(6000)
	ev.append({t = t, c = code, team = team, a = a}); ev_n += 1
	if sons.size() < 64:
		sons.append(code)
func dire(texte: String, duree := 2.2) -> void:
	msg = texte; msg_t = duree
func porteur() -> Joueur:
	return p[b.porteur] if b.etat == B_TENU else null
## Celui qui tient ce poste en attaque ; personne si le poste est vide. À un de moins, le pivot a quitté le sien pour celui de l'exclu.
func coeq(team: int, r: int) -> Joueur:
	var pv := p[team * 7 + Terrain.PVT]
	var q := pv if pv.role == r else p[team * 7 + r]
	return null if q.off or q.role != r else q
func nom_equipe(team: int) -> String:
	return "Atlas" if team == 1 else "Hérons"

# ---------- mise en place
func creer_joueurs() -> void:
	if not p.is_empty():
		return
	var nums := [[1, 7, 9, 10, 13, 23, 18], [16, 4, 8, 5, 11, 21, 3]]
	# gabarits par poste, en mètres : ailiers plus petits et vifs, pivot plus lourd
	var hmin := [1.90, 1.70, 1.87, 1.85, 1.87, 1.70, 1.88]
	var hmax := [1.97, 1.85, 1.95, 1.92, 1.95, 1.85, 1.95]
	var bd := [1.06, 0.9, 1.04, 1.0, 1.04, 0.9, 1.26]
	if feminin:
		hmin = [1.73, 1.65, 1.73, 1.69, 1.72, 1.65, 1.74]; hmax = [1.84, 1.74, 1.84, 1.78, 1.83, 1.74, 1.82]; bd = [1.0, 0.9, 0.98, 0.95, 0.98, 0.9, 1.14]
	for te in 2:
		for r in 7:
			var id: int = te * 7 + r
			p.append(Joueur.new(id, te, r, nums[te][r], r == Terrain.ARD or r == Terrain.ALD, lerpf(hmin[r], hmax[r], hash1(id * 2.7 + 3.0)) / 1.88, bd[r] * (0.97 + 0.06 * hash1(id * 1.9))))
	for i in 2:
		var a := Joueur.new(14 + i, -1, 1, 0, false, 0.91 if feminin else 0.97, 1.0)
		a.vmax = 5.5; a.acc = 15.0
		p.append(a)
	for q in p if feminin else []:
		q.femme = true
		if not q.arbitre: q.vmax *= 0.94; q.acc *= 0.94

func placer_equipes() -> void:
	for i in 14:
		var q := p[i]
		var d: float = dir[q.team]
		var base: Vector2 = Terrain.BASE_ATT[q.role]
		q.x = -d * 19.2 if q.role == 0 else -d * (2.0 + (3.0 if base.x > 5.0 else 1.5) + (2.0 if q.role == Terrain.PVT else 0.0))
		q.z = 0.0 if q.role == 0 else d * (3.0 if q.role == Terrain.PVT else base.y * 0.9)
		q.y = 0.0; q.vx = 0.0; q.vy = 0.0; q.vz = 0.0
		q.yaw = 0.0 if d > 0.0 else PI
		q.act = Joueur.RIEN; q.tx = q.x; q.tz = q.z
		Chocs.oublier(q)
	p[14].x = 0.0; p[14].z = -7.0; p[15].x = 12.0; p[15].z = 8.0

## Exhibition : léger décalage des postes d'attaque, tiré à chaque possession.
func decaler_postes(e: Equipe) -> void:
	for r in range(1, 7):
		var ailier := r == Terrain.ALG or r == Terrain.ALD
		var a := 0.0 if r == Terrain.PVT else rnd_n() * (0.6 if ailier else 0.9)
		var c := 0.0 if r == Terrain.PVT else -signf(Terrain.BASE_ATT[r].y) * absf(rnd_n()) * 1.2 if ailier else rnd_n() * 1.1
		e.jit[r] = Vector2(a, c)

## Gestes rares déjà tentés dans le match : schwenkers (quatre au plus, en tout), roulettes par équipe.
var nb_schwenker := 0
var nb_roulettes := [0, 0]

func debuter(graine: int, duree_mt := 300.0) -> void:
	alea.seed = graine
	creer_joueurs()
	clock = 0.0; chrono_arrete = true; half = 0; half_len = duree_mt; passif_max = JeuPassif.temps(duree_mt); score = [0, 0]; dir = [1.0, -1.0]; ev.clear(); sons.clear(); t = 0.0
	nb_schwenker = 0; nb_roulettes = [0, 0]
	att = -1; fa = {}; dues.clear(); a_juger.clear(); proces = {}; jaunes = [0, 0]; tmo_total = [0, 0]; tmo_mt = [0, 0]; entr = {}; ferveur = 0.0; msg_t = 0.0; arret_t = 0.0
	tm = [Equipe.new(), Equipe.new()]
	fe_plan = {}; fe_sept = 0; fe_alea.seed = graine * 7 + 3
	if auto:
		decaler_postes(tm[0]); decaler_postes(tm[1])
	for c in commandes:
		c.vider(); c.choisi = -1; c.joueur = -1; c.arme = false; c.charge = 0.0; c.meneur = false; c.vu = -1
	for q in p:
		if not q.arbitre: q.role = q.id % 7
		Feintes.oublier(q); q.exclu = 0; q.attend = false; q.assis = false; q.dedans = false; q.retenu = 0.0; q.bute = 0.0; q.off = false; q.jaune = false; q.deux_min = 0; q.disq = false; q.act = 0; q.leurre_t = 0.0; q.saut_t = 0.0; q.drib = false; q.ctrl = -1; q.stance = 0; q.sig = 0; q.sig_puis = 0; q.foul_cd = 0.0; q.contact = 0.0; q.crie = 0.0; q.zero_t = 0.0; q.ai_cd = 0.0; q.pt = 0.0; q.pj = 0.0; q.lu = 0.0; q.gc = 1.0; q.bit = false
	placer_equipes(); poser_au_centre()
	poss = 1
	reprise("eng", 0, 0.0, 0.0)

func poser_au_centre() -> void:
	b.etat = B_LIBRE; b.porteur = -1; b.x = 0.0; b.y = br; b.z = 0.0; b.vx = 0.0; b.vy = 0.0; b.vz = 0.0; b.w = Vector3.ZERO

# ---------- possession
func donner(q: Joueur) -> void:
	b.etat = B_TENU; b.porteur = q.id; b.kind = K_RIEN; b.cible = -1; b.vx = 0.0; b.vy = 0.0; b.vz = 0.0
	b.last_team = q.team; b.last_p = q.id; b.effet = false; b.w = Vector3.ZERO; b.lache = Vector3.ZERO; b.pris = false; q.essai = false; q.du_sol = false; q.fe_fini = false
	q.steps = 0; q.ff_vu = q.ff; q.zero_step = q.vitesse() > 1.2 and q.zero_t <= 0.0 or q.y > 0.02; q.hold_t = 0.0; q.drib = false; q.dribbled = false; q.armed = false
	q.ai_t = 0.0; q.ai_mode = 0
	for i in 14:
		p[i].recv = false
	var reprise_en_jeu := att != q.team and phase == Phase.JEU
	if att != q.team:
		att = q.team; _nouvelle_attaque(); JeuPassif.effacer(self)
		for i in 14: p[i].dedans = false
		for x in tm: x.mvt = 0; x.mvt_vu = -1
	if poss != q.team:
		poss = q.team
		var e := tm[q.team]
		e.st = MONTEE; e.combo = {}; e.etape = -1; e.passes = 0; e.tempo = 0; e.fort_a = 3 + int(rnd() * 3.0)
		if auto:
			decaler_postes(e)
		tm[1 - q.team].combo = {}; tm[1 - q.team].etape = -1
		evt("possession", q.team)
	JeuPassif.recuperer(self)
	if reprise_en_jeu: _recuperation(q)
func _recuperation(_q: Joueur) -> void: pass

## Exclusion (règle 16.3), à l'échelle du jeu : au lieu de deux minutes, jusqu'à la fin de la prochaine attaque adverse complète.
## Une attaque de moins de trois secondes qui ne donne pas de but ne compte pas.
func _nouvelle_attaque() -> void:
	for i in 14:
		var q := p[i]
		if q.exclu == 0 or q.exclu == 3:
			continue
		if q.team != att:
			q.exclu = 2; q.exclu_t = clock; q.exclu_b = score[att]
		elif q.exclu == 2:
			if clock - q.exclu_t < 3.0 and score[1 - att] == q.exclu_b:
				q.exclu = 1
				continue
			q.exclu = 3; q.assis = false # il se lève et rentre par la zone de changement
			if q.disq: # un remplaçant entre à la place du joueur disqualifié
				q.disq = false; q.deux_min = 0; q.num += 30

func _executant(type: String, team: int, x: float, z: float) -> int:
	var o := team * 7
	if type == "renvoi":
		return o
	if type == "7m" or type == "eng":
		for r in [Terrain.DC, Terrain.ARG, Terrain.ARD, Terrain.PVT, Terrain.ALG, Terrain.ALD]:
			if not p[o + r].off:
				return o + r
	var best := -1
	var bd := 1e9
	for r in range(1, 7):
		var q := p[o + r]
		if q.off:
			continue
		var d := d2(q.x - x, q.z - z)
		if d < bd:
			bd = d; best = q.id
	return best

func reprise(type: String, team: int, x: float, z: float) -> void:
	var avant := poss
	var d: float = dir[team]
	if not fa.is_empty():
		_clore_avantage()
	for du in dues: # sanctions reportées pendant l'avantage
		cause = du[2]
		var s := sanction(p[du[0]], du[1]) if not p[du[0]].off else ""
		if s: dire((msg + " — " if msg_t > 1.5 else "") + s, 2.8)
	dues.clear(); cause = []
	proces = {}
	if not a_juger.is_empty() and entr.is_empty():
		_ouvrir_proces(type)
	a_juger.clear()
	phase = Phase.ARRET
	rs.type = type; rs.team = team; rs.t = 0.0; rs.tmo = false; coup_jete = false
	rs.etape = RET_AU_SOL; rs.qui = -1; rs.et = 0.0; rs.dehors = 0.0
	rs.wait = 3.4 if type == "eng" else 3.6 if type == "7m" else 1.6 if type == "renvoi" else 1.9
	if type == "eng":
		x = -d * 0.1; z = 0.0
	elif type == "7m":
		x = d * (DL - Terrain.D7 - 0.80); z = 0.0 # en fente, le pied avant est 46 cm devant le corps et la chaussure dépasse encore : il reste derrière la ligne
	elif type == "touche":
		z = -9.95 if z < 0.0 else 9.95; x = clampf(x, -19.85, 19.85)
	rs.x = x; rs.z = z; rs.exec = _executant(type, team, x, z)
	if b.etat == B_TENU:
		b.etat = B_LIBRE; b.porteur = -1
	b.kind = K_RIEN; b.cible = -1
	for i in 14:
		var q := p[i]
		q.drib = false; q.armed = false; q.recv = false; q.contact = 0.0; q.ctrl = -1
	for e in tm:
		e.combo = {}; e.etape = -1; e.tempo = 0
	for c in commandes:
		c.arme = false; c.charge = 0.0; c.joueur = -1
	if avant != team or type == "eng" or type == "7m": JeuPassif.effacer(self)
	else: JeuPassif.jet(self)
	poss = team
	if proces.is_empty(): _signaler_reprise()
	evt("reprise:" + type, team)
	if not entr.is_empty():
		if entr.hold:
			entr.hold = false
		else:
			entr.reset = 1.4

func jet_franc(team: int, x: float, z: float, texte: String) -> void:
	var d: float = dir[team]
	var u := u_de(x, d)
	var w := d * z
	if Terrain.zone_dist(DL + d * x, z) < Terrain.R6: # dans la surface du bénéficiaire : renvoi du gardien
		dire(texte + " — renvoi"); reprise("renvoi", team, x, z); return
	const HORS := 9.35 # les deux pieds derrière la ligne des 9 m
	if Terrain.zone_dist(u, w) < HORS:
		var a := Terrain.arc_point(Terrain.arc_t(u, w, HORS), HORS)
		if absf(a.y) > 9.7: # près de la touche
			a = Vector2(sqrt(HORS * HORS - 8.2 * 8.2), 9.7 * signf(a.y))
		x = d * (DL - a.x); z = d * a.y
	dire(texte + " — jet franc")
	reprise("jf", team, clampf(x, -19.7, 19.7), clampf(z, -9.7, 9.7))

## Temps mort d'équipe (règle 2.10) : trois par match, deux au plus par mi-temps, seulement en possession du ballon.
func temps_mort(team: int) -> bool:
	var h := porteur()
	if phase != Phase.JEU or not entr.is_empty() or h == null or h.team != team or poss != team or tmo_total[team] >= 3 or tmo_mt[team] >= 2:
		return false
	tmo_total[team] += 1; tmo_mt[team] += 1
	evt("temps-mort", team)
	jet_franc(team, h.x, h.z, "Temps mort " + nom_equipe(team))
	rs.wait = 8.5; rs.tmo = true; msg_t = 4.0
	return true

func faute_ballon(q: Joueur, code: String, texte: String) -> void:
	if not fa.is_empty() and fa.team == q.team: # gêné par une faute : c'est elle qui est sifflée
		_siffler_faute()
		return
	evt(code, q.team, q.id)
	jet_franc(1 - q.team, q.x, q.z, texte)

func _arbitre_proche(x: float, z: float) -> int:
	return 14 if d2(p[14].x - x, p[14].z - z) < d2(p[15].x - x, p[15].z - z) else 15

func _signaler_reprise() -> void:
	var d: float = dir[rs.team]
	if rs.type == "eng": # règle 9.1 : l'arbitre de but confirme le but, geste n° 12. Aucun geste pour l'engagement d'une période.
		if b.etat == B_FILET:
			var a := p[14] if p[14].x * b.x > p[15].x * b.x else p[15]
			a.sig = BUT; a.sig_t = 1.3; a.face = atan2(-a.z, -a.x)
		return
	var a := p[_arbitre_proche(b.x, b.z)]
	a.sig_t = 1.3
	if rs.type == "7m": a.sig = SEPT; a.face = atan2(rs.z - a.z, rs.x - a.x)
	else: # gestes n° 7 et 9 : tourné vers le terrain, le bras tendu de côté montre le sens du jeu
		var c := 1.0 if a.z >= 0.0 else -1.0
		a.sig = DIRECTION if d * c > 0.0 else DIRECTION_G; a.face = -PI * 0.5 * c

# ---------- sanctions montrées par l'arbitre
## Règles 2.9 et 16.4 : trois coups de sifflet brefs et le geste n° 15 arrêtent le temps ; puis bras levé, deux doigts écartés (geste n° 14),
## face au joueur, puis vers la table de marque. Le joueur sort s'asseoir sur son banc et le jeu ne reprend qu'ensuite.
## Un avertissement ne demande qu'un carton jaune, sans arrêter le temps.
enum { AUCUN, PASSIF, DIRECTION, SEPT, TEMPS, BUT, DIRECTION_G, DEUX_JOUEUR, DEUX_TABLE, JAUNE, ROUGE_JOUEUR, ROUGE_TABLE, PASSIF_SIFFLE } ## gestes, dans Joueur.sig
const PR_JOUEUR := 1.45 ## fin du geste n° 15 : il se tourne vers le joueur
const PR_SORT := 2.75   ## le joueur a compris, il s'en va
const PR_TABLE := 3.15
const PR_FIN := 4.55
const PR_JAUNE := 1.7
var a_juger: Array = []  ## [fautif, "2min" | "rouge" | "jaune", puis cause], depuis le dernier coup de sifflet
var cause := []          ## faute qui vaut la sanction en cours : [joueur touché, instant] ; la vue la remontre au ralenti
var proces := {}         ## sanction que l'arbitre est en train de montrer ; vide : aucune

func _ouvrir_proces(type: String) -> void:
	var l := a_juger.duplicate()
	l.sort_custom(func(a: Array, c: Array) -> bool: return a[1] != "jaune" and c[1] == "jaune")
	var o := p[l[0][0]]
	var arb := _arbitre_proche(o.x, o.z)
	proces = {liste = l, i = 0, arb = arb, cote = 1.0 if p[arb].x > o.x else -1.0, t = -1.3 if type == "eng" else minf(-0.65, t - l[0][3] - Chocs.APRES) if l[0].size() > 3 else -0.65} # d'abord le coup de sifflet de la faute, ou ceux du but ; une exclusion attend que le joueur touché soit retombé

## La sanction en train d'être montrée : [fautif, type], vide s'il n'y en a pas.
func sanction_vue() -> Array:
	return [] if proces.is_empty() or proces.t < 0.0 else proces.liste[proces.i]
func abreger_sanction() -> void:
	if not proces.is_empty() and proces.t > 0.4: proces.t = maxf(proces.t, PR_FIN)

## Repère de la scène : place de l'arbitre, sens de la table de marque, côté du fautif (1 ou -1 sur la perpendiculaire).
static func vers_table(x: float, z: float) -> Vector2:
	return Vector2(-x, -12.4 - z).normalized()

func _suivre_proces() -> void:
	var avant: float = proces.t
	proces.t += DT
	var ici: float = proces.t
	var o := p[proces.liste[proces.i][0]]
	var type: String = proces.liste[proces.i][1]
	var a := p[proces.arb]
	var fin := PR_FIN
	a.sig = AUCUN
	if type == "jaune":
		fin = PR_JAUNE
		if ici > 0.0: a.sig = JAUNE
	else:
		if avant < 0.0 and ici >= 0.0:
			evt("arret-temps", o.team, o.id); dire("Temps arrêté", 1.4)
		if ici >= PR_JOUEUR and avant < PR_JOUEUR:
			evt("sanction-montree", o.team, o.id)
			dire(("Carton rouge : n° %d, %s" if type == "rouge" else "2 minutes : n° %d, %s") % [o.num, nom_equipe(o.team)], 3.4)
		if ici > 0.12: a.sig = TEMPS
		if ici > PR_JOUEUR: a.sig = ROUGE_JOUEUR if type == "rouge" else DEUX_JOUEUR
		if ici > PR_TABLE: a.sig = ROUGE_TABLE if type == "rouge" else DEUX_TABLE
		if ici > PR_SORT: o.attend = false
	a.sig_t = 0.2
	if ici >= fin:
		o.attend = false; a.sig = AUCUN
		proces.i += 1; proces.t = 0.0 if proces.i < proces.liste.size() and proces.liste[proces.i][1] == "jaune" else PR_JOUEUR - DT
		if proces.i >= proces.liste.size():
			proces = {}; rs.t = maxf(rs.t, rs.wait - 1.9); _signaler_reprise()
			if rs.etape == RET_RENDU: rs.et = -1.0 # le délai pour se placer ne court qu'à partir de maintenant

## Place d'un exclu : au bout du banc de son équipe, à côté des remplaçants.
static func place_banc(team: int, rang: int) -> Vector2:
	return Vector2((-1.0 if team == 0 else 1.0) * (13.0 + 0.72 * rang), -11.84)

## Va-t'en, reste assis, puis reviens par la zone de changement.
func _exclu(q: Joueur) -> void:
	q.stance = 0; q.recv = false
	if q.exclu == 0: # mis de côté pour un exercice : debout derrière la touche
		q.tx = (-1.0 if q.team == 0 else 1.0) * (3.5 + q.role * 0.9); q.tz = -10.9; q.tsp = 4.0; q.face_on = true; q.face = PI / 2.0
		return
	if proces.is_empty(): q.attend = false
	if q.attend: # il fait face à l'arbitre
		q.tx = q.x; q.tz = q.z; q.face_on = true
		if not proces.is_empty(): q.face = atan2(p[proces.arb].z - q.z, p[proces.arb].x - q.x)
		return
	if q.exclu == 3:
		var s := -1.0 if q.team == 0 else 1.0
		q.tx = s * 3.6; q.tz = -10.1; q.tsp = 6.4; q.face_on = false
		if d2(q.tx - q.x, q.tz - q.z) < 0.6:
			q.exclu = 0; q.off = false; evt("retour", q.team, q.id)
		return
	var pl := place_banc(q.team, q.place)
	q.tsp = 3.6; q.tx = pl.x; q.tz = pl.y
	var l := d2(pl.x - q.x, pl.y - q.z)
	if absf(q.x - pl.x) > 0.5: q.tz = -10.9 # il longe la touche avant de s'asseoir
	q.face_on = l < 0.7; q.face = PI / 2.0
	q.assis = l < 0.07 or q.assis and l < 0.3
	if q.assis: q.x = lerpf(q.x, pl.x, 0.2); q.z = lerpf(q.z, pl.y, 0.2); q.tx = q.x; q.tz = q.z

func sanction(o: Joueur, niveau: int) -> String:
	if o.role == 0:
		niveau = 1
	if niveau == 1 and not o.jaune and jaunes[o.team] < 3:
		o.jaune = true; jaunes[o.team] += 1; evt("avertissement", o.team, o.id); a_juger.append([o.id, "jaune"])
		if o.team != att: JeuPassif.effacer(self)
		return "avertissement n° %d" % o.num
	if o.role == 0:
		return ""
	var dehors := 0 # convention du jeu : jamais plus de trois exclus à la fois, pour qu'il reste toujours de quoi jouer
	for r in range(1, 7):
		dehors += int(p[o.team * 7 + r].off)
	if dehors >= 3:
		return ""
	chrono_arrete = true
	if o.team != att: JeuPassif.effacer(self)
	o.deux_min += 1; o.exclu = 1; o.off = true; o.act = 0; o.dedans = false; o.assis = false; o.attend = entr.is_empty()
	var prises := []
	for r in range(1, 7):
		var x := p[o.team * 7 + r]
		if x != o and x.off: prises.append(x.place)
	o.place = 0
	while o.place in prises: o.place += 1
	a_juger.append([o.id, "rouge" if o.deux_min >= 3 else "2min"] + cause)
	if o.deux_min >= 3:
		o.disq = true; evt("disqualification", o.team, o.id)
		return "disqualification n° %d" % o.num
	evt("2min", o.team, o.id)
	return "exclusion n° %d" % o.num

# ---------- regards
## Point que regarde un joueur : l'adversaire en face, le porteur ou le partenaire, à hauteur de visage ;
## le ballon seulement quand il est en l'air ou à ramasser.
func regard_de(q: Joueur) -> Vector3:
	var h := porteur()
	var bal := Vector3(b.x, b.y, b.z)
	if q.arbitre or q.off:
		if q.attend and not proces.is_empty(): return _visage(p[proces.arb])
		if not proces.is_empty() and q.id == proces.arb and proces.t > -0.3:
			return Vector3(0.0, 1.3, -12.4) if q.sig == DEUX_TABLE or q.sig == ROUGE_TABLE else _visage(p[proces.liste[proces.i][0]])
		return Vector3(b.x, maxf(b.y, 1.4), b.z)
	if q.act == Joueur.RAMASSE and q.at < q.ad * 0.6 or q.act == Joueur.PARADE and b.etat != B_TENU:
		return bal
	if q == h:
		if q.act == Joueur.PASSE:
			return _visage(p[q.pass_to])
		var d: float = dir[q.team]
		if phase == Phase.ARRET or q.role == 0:
			return Vector3(q.x + d * 12.0, 1.6, q.z * 0.5)
		var o := _en_face(q)
		if o != null and q.act == 0:
			return _visage(o)
		return Vector3(d * DL, 1.4, 0.0)
	if h == null and b.y > 0.6 and (q.recv or b.kind == K_TIR or q.role == 0) or h == null and d2(b.x - q.x, b.z - q.z) < 3.0:
		return bal
	if q.role == 0:
		return _visage(h) if h != null else Vector3(b.x, maxf(b.y, 1.2), b.z)
	# les autres partagent leur attention entre le porteur et leur vis-à-vis
	if fposmod(t * 0.55 + hash1(q.id * 3.3), 1.0) < 0.42:
		var o := _en_face(q)
		if o != null:
			return _visage(o)
	return _visage(h) if h != null else Vector3(b.x, maxf(b.y, 1.5), b.z)

func _visage(q: Joueur) -> Vector3:
	return Vector3(q.x, q.y + 1.66 * q.h, q.z)

## Adversaire de champ le plus proche dans le champ de vision, à moins de 6 m.
func _en_face(q: Joueur) -> Joueur:
	var best: Joueur = null
	var bd := 6.0
	for r in range(1, 7):
		var o := p[(1 - q.team) * 7 + r]
		var d := d2(o.x - q.x, o.z - q.z)
		if not o.off and d < bd and absf(angle_difference(q.yaw, atan2(o.z - q.z, o.x - q.x))) < 1.1:
			bd = d; best = o
	return best

# ---------- mains et ballon tenu
func en_salle(q: Joueur, l: Vector3) -> Vector3:
	var fx := cos(q.yaw)
	var fz := sin(q.yaw)
	return Vector3(q.x + fx * l.x - fz * l.z, l.y * q.h + q.y, q.z + fz * l.x + fx * l.z)

## Cycle du dribble, en fractions : la main accompagne le ballon (monte puis pousse), il descend en ligne droite, il remonte en ligne droite.
const DRIB_LACHE := 0.27
const DRIB_SOL := 0.56
static func phase_dribble(hold: float) -> float:
	return fposmod(hold * DRIB_HZ, 1.0)
## Hauteur de la main : elle amortit, pousse de plus en plus vite, puis revient attendre le ballon.
static func main_dribble(u: float) -> float:
	if u < 0.11:
		return lerpf(1.00, 1.09, liss(u / 0.11))
	if u < DRIB_LACHE:
		var a := (u - 0.11) / (DRIB_LACHE - 0.11)
		return lerpf(1.09, 0.90, a * a)
	return lerpf(0.90, 1.00, liss((u - DRIB_LACHE) / (1.0 - DRIB_LACHE)))
## Part du trajet main-sol parcourue par le ballon : 0 dans la main, 1 au sol.
static func trajet_dribble(u: float) -> float:
	if u < DRIB_LACHE:
		return 0.0
	if u < DRIB_SOL:
		var a := (u - DRIB_LACHE) / (DRIB_SOL - DRIB_LACHE)
		return a * (0.94 + 0.06 * a)
	var c := (u - DRIB_SOL) / (1.0 - DRIB_SOL)
	return 1.0 - c * (1.35 - 0.35 * c)

## Le gardien lève les bras quand l'adversaire peut tirer. But encaissé, ballon à son équipe ou jeu arrêté : il les laisse retomber.
## Avant un jet adverse, il se remet en garde juste avant le coup de sifflet.
func _garde_voulue(k: Joueur) -> float:
	var pres := smoothstep(20.0, 14.0, d2(b.x - k.x, b.z - k.z))
	match phase:
		Phase.JEU: return 0.0 if b.kind != K_TIR and (poss == k.team or b.etat == B_TENU and p[b.porteur].team == k.team) else pres
		Phase.ARRET: return 0.0 if rs.team == k.team or rs.type == "eng" or not proces.is_empty() else pres * smoothstep(rs.wait - 1.5, rs.wait - 0.9, rs.t)
	return 0.0

## Cibles des mains selon l'action ; la vue y amène les mains du personnage.
func poser_mains(q: Joueur, tenu: bool) -> void:
	var gauche := Vector3(0.12, 0.95, -0.26)
	var droite := Vector3(0.12, 0.95, 0.26)
	var sg := -1.0 if q.lefty else 1.0
	var forte := droite
	var autre := gauche
	var taux := 14.0
	var libre := true
	if q.role == 0 and not q.arbitre:
		var o := clampf((DL - absf(q.x) - 1.6) / 0.8, 0.0, 1.0)
		# garde : coudes à hauteur de poitrine, avant-bras levés, mains à hauteur de tête, un peu devant ; sorti, il se grandit
		var voulue := _garde_voulue(q)
		q.veille += (voulue - q.veille) * (1.0 - exp(-DT * (8.0 if voulue > q.veille else 3.5))) # il se met vite en garde, et la quitte sans hâte
		var vif := 0.025 * sin(t * 2.3 + q.id)
		var m := Vector3(0.12, 0.95, 0.26).lerp(Vector3(0.28, 1.70 + 0.22 * o + vif, 0.50 + 0.12 * o), q.veille)
		gauche = Vector3(m.x, m.y, -m.z); droite = Vector3(m.x, m.y - 2.0 * vif * q.veille, m.z); taux = 9.0
	elif q.stance > 0:
		var od := 1.0 if q.id & 1 else -1.0
		if q.stance == 3: # bloc : le dos fait barrage (règle 8.1c) ; les mains restent devant lui, prêtes à recevoir
			gauche = Vector3(0.34, 1.14, -0.13); droite = Vector3(0.34, 1.14, 0.13)
		elif q.stance > 1:
			gauche = Vector3(0.40 + 0.04 * od, 1.16 + 0.14 * od, -0.24); droite = Vector3(0.40 - 0.04 * od, 1.16 - 0.14 * od, 0.24)
			var e := tm[1 - q.team] if not q.arbitre else null
			if e != null and e.dos_j >= 0 and e.dos_o == q.id: # un dos contre lui : le bras de ce côté se replie devant la poitrine
				if (p[e.dos_j].z - q.z) * cos(q.yaw) - (p[e.dos_j].x - q.x) * sin(q.yaw) > 0.0: droite = Vector3(0.25, 1.30, 0.06)
				else: gauche = Vector3(0.25, 1.30, -0.06)
		else:
			var o1 := sin(t * (1.1 + 0.5 * hash1(q.id * 2.3)) + q.id * 1.7)
			var o2 := sin(t * (0.9 + 0.5 * hash1(q.id * 4.1)) + q.id * 2.9)
			var bas := 0.16 * hash1(q.id * 7.7) # certains gardent les mains plus basses
			gauche = Vector3(0.34 + 0.05 * o2, 1.38 - bas + 0.10 * o1 + 0.06 * od, -0.40 - 0.05 * o2); droite = Vector3(0.34 - 0.05 * o1, 1.38 - bas + 0.10 * o2 - 0.06 * od, 0.40 + 0.05 * o1)
	if q.recv and b.etat != B_TENU:
		var dx := b.x - q.x
		var dz := b.z - q.z
		if dx * dx + dz * dz < 6.8:
			var fx := cos(q.yaw)
			var fz := sin(q.yaw)
			var c := Vector3(clampf(dx * fx + dz * fz, -0.2, 0.62), clampf((b.y - q.y) / q.h, 0.5, 2.3), clampf(-dx * fz + dz * fx, -0.6, 0.6))
			gauche = c + Vector3(0, 0, -0.1); droite = c + Vector3(0, 0, 0.1); taux = 22.0
		else:
			gauche = Vector3(0.36, 1.36, -0.17); droite = Vector3(0.36, 1.36, 0.17)
	if q.act == Joueur.RAMASSE and q.at < q.ad * 0.5: # les deux mains descendent vers le ballon
		var fx := cos(q.yaw)
		var fz := sin(q.yaw)
		var dx := b.x - q.x
		var dz := b.z - q.z
		var c := Vector3(clampf(dx * fx + dz * fz, 0.2, 0.75), clampf((b.y - q.y) / q.h, 0.12, 1.6), clampf(-dx * fz + dz * fx, -0.5, 0.5))
		gauche = c + Vector3(0, 0, -0.11); droite = c + Vector3(0, 0, 0.11); taux = 16.0
	elif q.act == Joueur.CONTRE:
		# les bras tendus se placent devant le ballon armé
		var fx := cos(q.yaw)
		var fz := sin(q.yaw)
		var lz := clampf(-(b.x - q.x) * fz + (b.z - q.z) * fx, -REGLAGE.contre, REGLAGE.contre)
		var my := clampf((b.y + 0.05 - q.y) / q.h, 1.95, 2.3)
		gauche = Vector3(0.24, my, lz - 0.17); droite = Vector3(0.24, my, lz + 0.17); taux = 26.0
	elif q.act == Joueur.PARADE and q.sv_on:
		if tenu: gauche = Vector3(0.36, 1.18, -0.10); droite = Vector3(0.36, 1.18, 0.10) # ballon bloqué, ramené contre lui
		var m := Parades.poser(self, q, gauche, droite)
		gauche = m[0]; droite = m[1]; taux = 1e3
	elif q.act == Joueur.DUEL:
		var m := Duels.mains(q.duel, q.at)
		libre = false; taux = 70.0
		gauche = Vector3(m[0].x, m[0].y, -m[0].z) if q.lefty else m[1]
		droite = Vector3(m[1].x, m[1].y, -m[1].z) if q.lefty else m[0]
	elif q.act == Joueur.RELEVE or q.act == Joueur.TIR and q.shot == Gestes.PLONGEANT:
		var m := Gestes.corps_relever(q.at / q.ad) if q.act == Joueur.RELEVE else Gestes.corps_plongeon(q.at)
		var fo: Vector3 = m[2] - Vector3(0, q.y / q.h, 0)
		var au: Vector3 = m[3] - Vector3(0, q.y / q.h, 0)
		libre = false; taux = 70.0
		gauche = Vector3(fo.x, fo.y, -fo.z) if q.lefty else au
		droite = Vector3(au.x, au.y, -au.z) if q.lefty else fo
	elif q.act == Joueur.PASSE or q.act == Joueur.TIR or tenu:
		libre = false
		var avance := clampf(q.vitesse() * 0.02, 0.0, 0.12)
		if q.act == Joueur.TIR:
			var g := Gestes.TIRS[q.shot]
			var k := q.at / q.ad
			if Gestes.classique(g): # l'autre bras vise le but, puis revient contre le corps et entraîne l'épaule
				var tc := Gestes.temps_chaine(g, k)
				forte = Gestes.main_tir(g, maxf(k, g.rel + Gestes.ARME / g.dur) if q.arme0 else k) if q.fe_k <= 0.0 else Gestes.main_boucle(q.fe_k)
				autre = Vector3(0.30, 1.30, -0.26).lerp(Vector3(0.50, 1.50, -0.20), smoothstep(-0.36, -0.16, tc)).lerp(Vector3(0.14, 1.10, -0.30), smoothstep(-0.13, 0.05, tc)); taux = 90.0
				if q.fe_k > 0.0: # feinte franche : elle rejoint le ballon en bas, le quitte quand le bras se réarme
					autre = Vector3(0.50, 1.50, -0.20).lerp(Vector3(0.26, 1.18, -0.28), smoothstep(0.2, 1.0, q.fe_k)).lerp(forte + Vector3(0.03, -0.02, -0.17), smoothstep(1.0, 1.9, q.fe_k)).lerp(Vector3(0.50, 1.50, -0.20), smoothstep(3.25, 3.95, q.fe_k))
			else:
				forte = Gestes.main_tir(g, k) if not q.arme0 or k > g.rel * 0.36 else Gestes.main_tir(g, g.rel * 0.45); autre = Vector3(0.32, 1.42, -0.3); taux = 60.0
		elif q.act == Joueur.PASSE:
			var fx := cos(q.yaw)
			var fz := sin(q.yaw)
			var a := liss(q.at / q.ad / 0.6)
			forte = Vector3(lerpf(0.0, 0.52 * (q.pdx * fx + q.pdz * fz), a), lerpf(1.5, 1.52, a), lerpf(0.36, 0.5 * (-q.pdx * fz + q.pdz * fx) * sg + 0.12, a)); autre = Vector3(0.3, 1.25, -0.24); taux = 34.0
		elif q.drib:
			forte = Vector3(avance + 0.28, main_dribble(phase_dribble(q.hold_t)), 0.36); autre = Vector3(0.12, 1.05, -0.28); taux = 55.0
		elif q.armed:
			forte = Vector3(-0.25, 1.84, 0.44); autre = Vector3(0.3, 1.4, -0.3)
		else:
			forte = Vector3(0.26 + avance, 1.2, 0.17); autre = Vector3(0.28 + avance, 1.16, -0.05)
		if q.lefty:
			gauche = Vector3(forte.x, forte.y, -forte.z); droite = Vector3(autre.x, autre.y, -autre.z)
		else:
			droite = forte; gauche = autre
	if libre and q.lefty and q.act == Joueur.RIEN:
		pass
	if q.ge_t > 0.0 or q.ch_t > 0.0 or q.act == Joueur.CHUTE: # pousser, tirer, ceinturer ; se rattraper, tomber
		var m := Chocs.mains_geste(self, q, gauche, droite, taux)
		m = Chocs.mains(q, m[0], m[1], m[2], tenu); gauche = m[0]; droite = m[1]; taux = m[2]
	var kh := 1.0 - exp(-DT * taux)
	var vm := Parades.VITE_MAIN if q.act == Joueur.PARADE else INF if not tenu else (0.32 if q.at < 0.12 else 0.46) if q.act == Joueur.TIR else 0.33 if q.act == Joueur.PASSE else 0.22 # ballon en main : le bras a une vitesse d'homme, 13 m/s, 20 m/s dans la passe et à l'armé, 28 m/s au tir
	q.mg_l += ((gauche - q.mg_l) * kh).limit_length(vm)
	q.md_l += ((droite - q.md_l) * kh).limit_length(vm)
	q.mg = en_salle(q, q.mg_l)
	q.md = en_salle(q, q.md_l)

func main_ballon(q: Joueur) -> Vector3:
	var m := q.mg if q.lefty else q.md
	var s := en_salle(q, Vector3(0.02, 1.45, -0.2 if q.lefty else 0.2))
	return m + (m - s).normalized() * 0.09

# ---------- tirs et passes
var fe_sept := 0 ## feintes prévues sur le jet de 7 m qui vient, 0 : pas encore tiré au sort
var fe_plan := {} ## feintes prévues, par sorte et par tranche de quatre minutes (Feintes)
var fe_alea := RandomNumberGenerator.new()
## Le tireur laisse le jeu choisir son coin.
func vise_seul(q: Joueur) -> bool:
	return q.ctrl >= 0 and commandes[q.ctrl].aide and commandes[q.ctrl].vise_auto
## Règle 15.1 : sur un jet, le lanceur garde un pied au sol jusqu'au lâcher. Ni saut ni course d'élan : il tire en appui, ou à la hanche. Le renvoi fait exception (12.2).
func au_sol(q: Joueur) -> bool:
	return coup_jete and rs.type != "renvoi" and q.id == rs.exec
## Il tient le ballon d'un jet pas encore parti, sifflé ou non : un de ses pieds ne bouge plus. Le jet de 7 m a son propre appui, le pied avant.
func en_appui(q: Joueur) -> bool:
	if q.id != rs.exec or rs.type == "renvoi" or rs.type == "7m": return false
	return coup_jete or phase == Phase.ARRET and rs.etape == RET_RENDU and q.vitesse() < 0.05 and d2(q.x - rs.x, q.z - rs.z) < 0.2
func geste_permis(q: Joueur, type: int) -> int:
	if not au_sol(q) or type in [Gestes.APPUI, Gestes.HANCHE, Gestes.SEPT_M]: return type
	return Gestes.HANCHE if type == Gestes.DESAXE or type == Gestes.ROUCOULETTE else Gestes.APPUI
func lancer_tir(q: Joueur, type: int, ay: float, az: float, force: float) -> void:
	type = geste_permis(q, type)
	var g := Gestes.TIRS[type]
	var d: float = dir[q.team]
	q.act = Joueur.TIR; q.at = 0.0; q.ad = g.dur; q.shot = type; q.released = false; q.armed = false; q.drib = false; q.power = force
	q.arme0 = (q.mg_l if q.lefty else q.md_l).y > 1.45
	q.aim = Vector3(d * (DL + 0.25), ay, az); q.face = atan2(az - q.z, q.aim.x - q.x); q.face_on = true
	if g.jump > 0.0 and q.y <= 0.02:
		q.vy = g.jump * force_saut; q.y = 0.021
		var sp := q.vitesse()
		if type == Gestes.AILIER or (type == Gestes.ROUCOULETTE and absf(q.z) > 5.0):
			var ex := d * (DL - 4.2) - q.x
			var ez := (-2.0 if q.z < 0.0 else 2.0) - q.z
			var l := maxf(0.01, d2(ex, ez))
			q.vx = ex / l * 5.4; q.vz = ez / l * 5.4
		elif type == Gestes.CHABALA or type == Gestes.LOB or type == Gestes.PLONGEANT:
			var l := maxf(0.01, d2(q.aim.x - q.x, q.z))
			var v := 4.1 if type == Gestes.PLONGEANT else minf(3.2, maxf(sp, 2.6))
			q.vx = (q.aim.x - q.x) / l * v; q.vz = -q.z / l * v
		else: # face à un défenseur, impulsion surtout verticale : pas de passage en force ; voie ouverte, il saute vers le but
			var lim := 4.4 if _devant_libre(q) else 2.8
			if sp > lim:
				q.vx *= lim / sp; q.vz *= lim / sp
	Feintes.prevoir(self, q)
	evt("tir:" + g.cle, q.team, q.id)
	var mord: float = {Gestes.CHABALA: 0.9, Gestes.LOB: 0.12, Gestes.ROUCOULETTE: 0.78}.get(type, 0.0)
	if mord > 0.0: # la feinte de tir en force : le gardien s'engage avant le lâcher, en bas, ou vers le premier poteau face à l'ailier
		var k := p[(1 - q.team) * 7]
		k.bit = not k.off and (rnd() < mord or type == Gestes.CHABALA and not entr.is_empty())
		if k.bit:
			var cote := (1.0 if q.z >= 0.0 else -1.0) if type == Gestes.ROUCOULETTE else 1.0 if rnd() < 0.5 else -1.0
			var debut := g.dur * g.rel - 0.11
			if type == Gestes.ROUCOULETTE: Parades.engager(self, k, Parades.UNE_MAIN, Vector3(k.x - d * 0.3, 1.45, k.z + cote * 0.7), debut, debut + 0.30, 1.0)
			else: Parades.engager(self, k, Parades.PIED_MAIN, Vector3(k.x - d * 0.3, 0.45, k.z + cote * 0.6), debut, debut + 0.17, 1.0)

## Personne à moins de 1,8 m devant lui, dans sa course ; un défenseur bloqué par le pivot n'y compte que s'il est sur son chemin.
func _devant_libre(q: Joueur) -> bool:
	var v := Vector2(q.vx, q.vz)
	if v.length() < 0.5:
		return false
	v = v.normalized()
	for r in range(1, 7):
		var o := p[(1 - q.team) * 7 + r]
		var w := Vector2(o.x - q.x, o.z - q.z)
		if not o.off and w.length() < 1.8 and v.dot(w) > 0.2 and absf(v.cross(w)) < (0.45 if o.retenu > 0.0 else 0.8):
			return false
	return true

# ---------- duels
## Lance un duel : axe (cap vers l'avant du geste), m (sens : 1 comme décrit dans Duels, -1 en miroir). ok : le défenseur s'y laisse prendre.
func lancer_duel(q: Joueur, type: int, axe: float, m: float, ok: bool) -> void:
	var u := Duels.LISTE[type]
	if q.drib: # il reprend son dribble : l'appui au sol à cet instant est l'appui de réception
		q.drib = false; q.dribbled = true; q.steps = 0; q.hold_t = 0.0; q.zero_step = false
	q.act = Joueur.DUEL; q.at = 0.0; q.ad = u.dur; q.duel = type; q.armed = false; q.du_cap = axe; q.du_m = m; q.du_ok = ok; q.du_vise = Vector2.INF
	q.du_x = q.x; q.du_z = q.z; q.ff_vu = q.ff
	if not q.zero_step and u.t0 > 0.0: # déjà au sol : l'appui de réception est posé, le geste commence à cet appui
		var k := Duels.corps(type, u.t0)
		q.at = u.t0
		q.du_x -= cos(axe) * k[1] - sin(axe) * m * k[2]; q.du_z -= sin(axe) * k[1] + cos(axe) * m * k[2]
	q.du_yaw = angle_difference(axe, q.yaw); q.du_t = q.at
	if type != Duels.PIVOT: # écart avec la première pose du geste, comblé sans à-coup, du côté qui déroule le demi-tour précédent
		q.du_yaw = angle_difference(axe + m * deg_to_rad(Duels.corps(type, q.at)[3]), q.yaw)
		if absf(q.du_yaw) > 1.9 and absf(q.tour - q.du_yaw) > 4.0:
			q.du_yaw -= TAU * signf(q.du_yaw)
	evt("duel:" + u.cle, q.team, q.id)

func _avancer_duel(q: Joueur) -> void:
	var u := Duels.LISTE[q.duel]
	if porteur() != q or phase != Phase.JEU or q.contact > 0.0 and not q.du_ok and q.at > 0.25: # sifflé, ou arrêté par le défenseur
		q.act = 0; q.at = 0.0
		return
	var t0 := q.at
	q.at += DT
	var k0 := Duels.corps(q.duel, t0)
	var k := Duels.corps(q.duel, q.at)
	var ca := cos(q.du_cap)
	var sa := sin(q.du_cap)
	var m := q.du_m
	var ici := Vector2(q.du_x + ca * k0[1] - sa * m * k0[2], q.du_z + sa * k0[1] + ca * m * k0[2])
	var la := Vector2(q.du_x + ca * k[1] - sa * m * k[2], q.du_z + sa * k[1] + ca * m * k[2])
	var v := ((la - ici) / DT + (ici - Vector2(q.x, q.z)) * 9.0).limit_length(7.8)
	var dv := (v - Vector2(q.vx, q.vz)).limit_length(55.0 * DT)
	q.vx += dv.x; q.vz += dv.y; q.x += q.vx * DT; q.z += q.vz * DT
	var cap: float = k[3]
	var cap0 := q.yaw
	if q.duel == Duels.PIVOT:
		cap = k[3] / 180.0 * rad_to_deg(fposmod(q.du_yaw * m, TAU))
		q.yaw = wrapf(q.du_cap + m * deg_to_rad(cap), -PI, PI)
	else:
		q.yaw = wrapf(q.du_cap + m * deg_to_rad(cap) + q.du_yaw * (1.0 - smoothstep(q.du_t, q.du_t + maxf(0.22, absf(q.du_yaw) * 0.12), q.at)), -PI, PI)
		q.tour = q.tour * 0.99 + angle_difference(cap0, q.yaw)
	if not u.saut.is_empty() and q.at > u.saut[0]:
		var s: float = q.at - u.saut[0]
		q.y = maxf(0.0, u.saut[1] * s - 0.5 * G * s * s); q.vy = u.saut[1] - G * s if q.y > 0.0 else 0.0
	for x in u.pas: # appuis comptés par l'arbitre
		if x[6] == 1 and x[0] > t0 and x[0] <= q.at:
			q.ff += 1
	if not u.ballon.is_empty() and t0 < u.ballon[2] and q.at >= u.ballon[2]: # ballon repris au rebond : c'était son dribble
		q.dribbled = true; q.steps = 0; q.hold_t = 0.0; q.zero_step = false; q.ff_vu = q.ff
	if q.at >= q.ad:
		q.act = 0; q.at = 0.0
		if q.duel == Duels.PIVOT: q.tour = 0.0
		q.ph = 0.02 if m > 0.0 else 0.52
		_fin_duel(q)

func _fin_duel(_q: Joueur) -> void: pass

## Ballon du schwenker : de la main au sol, puis du sol à la main, en ligne droite.
func _ballon_duel(q: Joueur, h: Vector3) -> bool:
	var l: Array = Duels.LISTE[q.duel].ballon
	if l.is_empty() or q.at < l[0] or q.at >= l[2]:
		return false
	if b.lache == Vector3.ZERO:
		b.lache = Vector3(b.x, b.y, b.z)
		var ca := cos(q.du_cap)
		var sa := sin(q.du_cap)
		b.sol = Vector3(q.du_x + ca * l[3] - sa * q.du_m * l[4], br, q.du_z + sa * l[3] + ca * q.du_m * l[4])
	var c: Vector3
	if q.at < l[1]:
		b.trajet = (q.at - l[0]) / (l[1] - l[0]); b.sens = 1
		c = b.lache.lerp(b.sol, b.trajet)
	else:
		var a: float = (q.at - l[1]) / (l[2] - l[1])
		if b.sens == 1 and sons.size() < 64:
			sons.append("rebond-dribble")
		b.trajet = 1.0 - a * (1.35 - 0.35 * a); b.sens = -1
		c = (h + Vector3(q.vx, 0, q.vz) * (l[2] - q.at) * 0.6).lerp(b.sol, b.trajet)
		var av := Vector3(b.x, b.y, b.z)
		c = av + (c - av).limit_length(0.22)
	b.x = c.x; b.y = c.y; b.z = c.z; b.pris = false
	return true

func _lacher_tir(q: Joueur) -> void:
	var g := Gestes.TIRS[q.shot]
	var d: float = dir[q.team]
	q.released = true
	if b.etat != B_TENU or b.porteur != q.id:
		return
	var m := main_ballon(q)
	b.x = m.x; b.y = m.y; b.z = m.z
	if q.ctrl < 0 and q.shot == Gestes.AILIER: # l'ailier choisit son coin en l'air, quand il voit où est le gardien
		var v := viser(q, q.shot)
		q.aim.y = v.x; q.aim.z = v.y if q.fe_cote == 0.0 else coin(q, q.fe_cote)
	var gene := Chocs.gene(q)
	var arrete := au_sol(q) and q.shot != Gestes.SEPT_M # tir direct sur un jet : sans élan, et le gardien en place voit tout
	if gene <= 0.0: gene = REGLAGE.disp_seul if tireur_seul(q) and not arrete else 1.0
	var sg: float = (REGLAGE.disp + REGLAGE.disp_d * maxf(0.0, d2(q.aim.x - b.x, q.aim.z - b.z) - 6.0) + 0.6 * maxf(0.0, q.power - 0.85)) * gene * (0.7 if q.shot == Gestes.ROUCOULETTE or q.shot == Gestes.CHABALA else 1.0) * _precision(q)
	var ay := maxf(0.12, q.aim.y + rnd_n() * sg)
	var rasant := absf(q.aim.x - b.x) / maxf(0.01, d2(q.aim.x - b.x, q.aim.z - b.z)) # 1 de face, 0 le long de la ligne de but
	var az := q.aim.z + rnd_n() * sg * 1.2 * lerpf(1.0 / maxf(0.05, rasant), 1.0, smoothstep(0.12, 0.35, rasant)) # depuis le corner, la même imprécision du bras s'étale bien plus loin dans le but
	var dx := q.aim.x - b.x
	var dz := az - b.z
	var dd := d2(dx, dz)
	var tv: float
	var gb := p[(1 - q.team) * 7]
	b.effet = false
	if q.shot == Gestes.LOB:
		tv = dd / 9.2; ay = minf(ay, 1.72)
	elif q.shot == Gestes.CHABALA:
		tv = maxf(0.62, dd / 5.6); ay = clampf(ay, 0.9, 1.35)
	elif q.shot == Gestes.ROUCOULETTE: # contourne le gardien, rebondit au-delà du second poteau, l'effet le ramène dans le but
		var ss := 1.0 if q.z >= 0.0 else -1.0
		b.effet = true; b.cx = q.aim.x; b.cz = clampf(gb.z - ss * 0.75, -1.2, 1.2)
		dx = gb.x + d * 0.1 - b.x; dz = gb.z - ss * 1.45 - b.z; dd = d2(dx, dz); tv = maxf(0.42, dd / 11.0); ay = br
	else:
		tv = dd / (g.v * force_tir * lerpf(0.8, 1.04, clampf(q.power, 0.0, 1.0)))
	b.vx = dx / tv; b.vz = dz / tv; b.vy = (ay - b.y + 0.5 * G * tv * tv) / tv
	if q.shot == Gestes.CHABALA: # parabole au-dessus du gardien
		var dg := clampf(d2(gb.x - b.x, gb.z - b.z), 0.8, dd - 0.5)
		var c := ((0.95 - b.y) / dd - (2.3 - b.y) / dg) / (dd - dg)
		var a := (2.3 - b.y) / dg - c * dg
		if c < -0.01:
			var vh := sqrt(G / (-2.0 * c))
			b.vx = dx / dd * vh; b.vz = dz / dd * vh; b.vy = a * vh
	var av := Vector3(b.vx, 0.0, b.vz).normalized()
	# effet : arrière en général ; axial et dans le sens anti-horaire vu du tireur droitier pour la roucoulette
	b.w = av.cross(Vector3.UP) * -14.0
	if q.shot == Gestes.ROUCOULETTE:
		b.w = av * (45.0 if q.lefty else -45.0)
	b.etat = B_VOL; b.kind = K_TIR; b.porteur = -1; b.tireur = q.id; b.last_team = q.team; b.last_p = q.id; b.vol = 0.0; b.vu = 0; b.rebonds = 0; b.tir = q.shot; b.hit_cd = 0.0
	coup_jete = false
	_gardien_reagit(gb, q, g, arrete)

## Hauteur à partir de laquelle le gardien pare de la main ; en dessous, du pied et de la main.
const MI_HAUT := 0.72
## Réglages du tir et du gardien, calés sur les taux de réussite de l'EHF EURO 2024 (voir ECHANGES.md, section 7).
static var REGLAGE := {
	ca = 0.28, ca_gardien = 0.55, ca_pivot = 0.6, ca_repli_min = 0.4, ca_repli_max = 1.1, # contre-attaque : part des récupérations où l'adversaire tarde à se replier (joueur de champ, gardien), part des départs par le pivot, retard du repli (s)
	rythme = 0.36, rythme_min = 0.30, rythme_max = 0.65, # changement de rythme du porteur : envie à chaque prise de balle possible, retard du défenseur endormi (s)
	engouffre = 0.9, duel = 0.26, duel_fort = 0.45, duel_aile = 0.35, gene = 1.5, aide = 0.7, bloc = 0.30, bloc_perso = 0.75, induction = 0.065, rentree = 0.033, mordu = 0.7, bloc_duel = 0.6, bloc_lu = 0.65, ceinture = 0.42, grosse = 4.4, zero = 0.25, # envie d'attaquer un intervalle ouvert, de jouer un contre un (jeu posé, temps fort, ailier isolé) ; gêné de plus près que « gene » (m), il décale ; aide : part des actions que le défenseur suivant lit à temps
	mord_passe = 0.7, mord_aile = 0.35, mord_7m = 0.17, lu_feinte = 0.22, attente = 0.05, attente_7m = 0.16, # feintes : part des défenseurs, puis des gardiens, qui s'y laissent prendre ; temps pour comprendre (s) ; avance de celui qui n'a pas bougé (s)
	disp = 0.30, disp_d = 0.075,     # dispersion du tir (m) : à 6 m, puis par mètre au-delà
	disp_gene = 1.5,                 # facteur quand le tireur est au contact
	disp_seul = 0.6,                 # facteur quand personne ne le gêne
	reac = 0.175, reac_a = 0.05,      # temps de réaction du gardien (s) : minimum, part aléatoire
	reac_seul = 0.20,                # retard face à un tireur seul, qui a le temps de cacher son tir
	reac_aile = 0.03, reac_7m = 0.27, # le même retard, face à un ailier (angle fermé) et sur un jet de 7 m
	reac_hanche = 0.02,              # le ballon part bas, caché par les défenseurs
	juge = 0.35, juge_aile = 0.38, juge_7m = 0.25, # part des fois où il devine juste, quand le ballon arrive avant qu'il ait pu réagir
	lect = 0.41, lect_t = 0.54, lect_min = 0.05, lect_max = 0.30, # erreur de lecture (m) selon le temps de vol
	bras = 8.6,                      # vitesse de la main ou du pied (m/s)
	fuite = 0.08, fuite_doigts = 0.25, # part des ballons touchés qui finissent quand même dans le but, et de ceux qu'il ne touche que du bout des doigts
	lu_chabala = 0.24, lu_lob = 0.18, lu_rouc = 0.36, lu_a = 0.12, # gardien trompé, ou lobé : temps qu'il met à comprendre après le lâcher (s), puis part aléatoire
	leve = 0.18, releve = 0.20,      # temps pour tendre le bras vers un ballon qui le lobe (s), et en plus s'il s'était baissé
	detente = 2.6,                   # vitesse de son saut vers ce ballon, au plus (m/s)
	manque = 0.45, manque_bas = 0.50, # erreur de sa main sur ce ballon (m), en garde puis trompé ; à 0,25, seul face à un gardien avancé, le lob devenait le pire des tirs
	choix = 1.2,                     # part de hasard dans le choix du coin par un tireur gêné (seul : 0,45)
	vs_juste = 0.50, vs_faux = 0.30,  # duel au tir : le gardien part du côté visé, ou de l'autre ; sinon il attend
	vs_fin = 0.6, # parti du bon côté, part des fois où il finit son geste sur le ballon
	contre = 0.35,                   # de combien les bras du contreur suivent le ballon (m)
	encl_dc = 0.85, encl_ar = 0.20, encl_al = 0.95, encl_attend = 0.60, encl_perso = 0.42, encl_perso_al = 0.9, # le ballon a assez tourné : part des fois où part un enclenchement, selon le poste ; où un arrière laisse le demi-centre le faire ; puis quand une personne a le ballon
}

## Aucun défenseur à moins de 2,2 m entre le tireur et le but, ou ailier en l'air dans la surface : il a le temps d'ajuster et de cacher son tir.
func tireur_seul(q: Joueur) -> bool:
	if q.act == Joueur.TIR and q.shot in [Gestes.AILIER, Gestes.ROUCOULETTE, Gestes.KUNGFU]:
		return true
	var d: float = dir[q.team]
	for r in range(1, 7):
		var o := p[(1 - q.team) * 7 + r]
		if not o.off and d2(o.x - q.x, o.z - q.z) < 2.2 and d * (o.x - q.x) > -0.6:
			return false
	return true

## Le gardien lit la trajectoire avec un temps de réaction et une erreur, puis choisit son geste. Trompé ou lobé, il comprend plus tard et se rattrape (Parades.reprendre).
func _gardien_reagit(k: Joueur, q: Joueur, g: Gestes.Geste, arrete := false) -> void:
	k.lu = 0.0
	if k.off or _plongeon_choisi(k, q):
		return
	var rouc := q.shot == Gestes.ROUCOULETTE
	if q.shot == Gestes.LOB or q.shot == Gestes.CHABALA or rouc and k.bit and k.act == Joueur.PARADE:
		k.lu = (REGLAGE.lu_rouc if rouc else REGLAGE.lu_chabala if q.shot == Gestes.CHABALA else REGLAGE.lu_lob) + REGLAGE.lu_a * rnd()
		if not rouc: k.lu = minf(k.lu, maxf(0.05, 0.6 * d2(b.x - k.x, b.z - k.z) / maxf(1.0, d2(b.vx, b.vz)))) # de près, il voit le poignet se casser avant que le ballon ne soit passé
		return
	if k.bit and k.act == Joueur.PARADE and q.fe_nb > 0: # parti sur la feinte : il revient comme il peut
		k.lu = REGLAGE.lu_feinte + REGLAGE.lu_a * rnd()
		return
	k.bit = false
	# point le plus proche de lui sur la trajectoire, 30 cm devant : écart latéral lat le long de n, hauteur y, dans tv secondes
	var x := b.x
	var y := b.y
	var z := b.z
	var vx := b.vx
	var vy := b.vy
	var vz := b.vz
	var tv := 0.0
	var eff := b.effet
	for i in 120:
		vy -= G * DT; x += vx * DT; y += vy * DT; z += vz * DT; tv += DT
		if y < br:
			y = br; vy = -vy * 0.72
			if eff:
				eff = false
				var l := maxf(0.01, d2(b.cx - x, b.cz - z))
				var s := maxf(5.5, d2(vx, vz) * 0.95)
				vx = (b.cx - x) / l * s; vz = (b.cz - z) / l * s; vy = maxf(vy, 2.6)
			else:
				vx *= 0.86; vz *= 0.86
		if (x - k.x) * vx + (z - k.z) * vz >= -0.3 * d2(vx, vz):
			break
	var ax := Vector2(vx, vz).normalized()
	var n := Vector2(-ax.y, ax.x)
	var tr: float = REGLAGE.reac + REGLAGE.reac_a * rnd() + ((REGLAGE.reac_7m if q.shot == Gestes.SEPT_M else REGLAGE.reac_aile if q.shot == Gestes.AILIER else REGLAGE.reac_seul) if tireur_seul(q) and not arrete else 0.0) + (REGLAGE.reac_hanche if q.shot == Gestes.HANCHE else 0.0)
	if q.fe_nb > 0: tr = maxf(0.08, tr - (REGLAGE.attente_7m if q.shot == Gestes.SEPT_M else REGLAGE.attente)) # il n'a pas bougé sur la feinte : il est prêt
	var sig: float = clampf(REGLAGE.lect - REGLAGE.lect_t * tv, REGLAGE.lect_min, REGLAGE.lect_max) * (1.5 if rouc else 1.0)
	var ty := maxf(0.1, y + rnd_n() * sig * 2.0)
	var lat := clampf(n.dot(Vector2(x - k.x, z - k.z)) + rnd_n() * sig * 2.0, -1.7, 1.7)
	var pres := d2(q.x - k.x, q.z - k.z) < 4.2 and q.shot in [Gestes.AILIER, Gestes.PLONGEANT, Gestes.SUSPENSION, Gestes.KUNGFU]
	if tr > tv - 0.05: # trop près pour réagir : il s'engage au jugé, souvent du mauvais côté ou à la mauvaise hauteur
		tr = 0.03 + 0.06 * rnd()
		if rnd() > (REGLAGE.juge_7m if q.shot == Gestes.SEPT_M else REGLAGE.juge_aile if q.shot == Gestes.AILIER else REGLAGE.juge):
			if rnd() < 0.65: lat = clampf(-lat, -1.3, 1.3)
			else: ty = 0.35 if ty > 0.95 else 1.65
	_parer(k, Vector3(k.x - ax.x * 0.3 + n.x * lat, ty, k.z - ax.y * 0.3 + n.y * lat), tr, tv, pres)
	# il s'ouvre du côté du ballon, pour l'arrêter devant lui et jamais derrière l'épaule
	var ecart := angle_difference(k.yaw, atan2(k.sv.z - k.z, k.sv.x - k.x))
	if absf(ecart) > 1.15 and absf(lat) > 0.35:
		k.cap = k.yaw + signf(ecart) * minf(absf(ecart) - 1.15, 0.8)

## Parade vers ce point, atteint par le ballon dans tv secondes ; tr : temps de réaction.
func _parer(k: Joueur, ou: Vector3, tr: float, tv: float, pres: bool) -> void:
	var haut := ou.y > MI_HAUT
	var v := Vector2(ou.x - k.x, ou.z - k.z)
	var u := sqrt(maxf(0.0, v.length_squared() - 0.09))
	var dd := d2(u - (0.5 if haut else 0.3), ou.y - (1.5 if haut else 0.1))
	var fin := maxf(tv * 0.98, tr + maxf(dd / REGLAGE.bras, 0.07))
	var geste := Parades.choisir(self, ou.y, u, tv - tr, pres)
	Parades.engager(self, k, geste, ou, minf(tr, 0.05) if geste == Parades.ETOILE else tr, fin)
	k.lit = tr
	var va := Vector2(k.x, k.z) + v.normalized() * maxf(0.12 * u, u - Parades.ALLONGE[geste]) # le corps s'arrête à portée de bras : la main s'étend jusqu'au ballon
	k.but = Vector2(clampf(va.x, -DL + 0.35, DL - 0.35), clampf(va.y, -1.7, 1.7)); k.tsp = 4.2
	match geste:
		Parades.ETOILE: Parades.sauter(k, 1.9, 0.02)
		Parades.EXTENSION: Parades.sauter(k, 1.5, tr)
		Parades.UNE_MAIN, Parades.DEUX_MAINS: if ou.y > 1.9 or u > 0.75: Parades.sauter(k, 2.4 if ou.y > 1.9 else 1.6, tr)

## Un long jet se prépare : le bras part de plus loin.
static func duree_passe(d: float) -> float:
	return clampf(0.24 + 0.016 * (d - 9.0), 0.24, 0.44)

func lancer_passe(q: Joueur, r: Joueur) -> bool:
	if r == null or r.off or q.act != 0 or r == q or r.act == Joueur.CHUTE:
		return false
	var dx := r.x - q.x
	var dz := r.z - q.z
	var d := maxf(0.01, d2(dx, dz))
	q.act = Joueur.PASSE; q.at = 0.0; q.ad = duree_passe(d); q.pass_to = r.id; q.pdx = dx / d; q.pdz = dz / d; q.released = false; q.armed = false; q.drib = false; Feintes.oublier(q)
	q.face = atan2(dz, dx) - (-0.5 if q.lefty else 0.5); q.face_on = true
	return true

## Un défenseur sur la ligne de passe, loin du receveur : le ballon passe par-dessus ses bras. Renvoie la durée du vol.
func _passe_lobee(team: int, cx: float, cz: float, cy: float, tendue: float) -> float:
	var l := Vector2(cx - b.x, cz - b.z)
	var l2 := maxf(0.01, l.length_squared())
	var tv := tendue
	for r in range(1, 7):
		var o := p[(1 - team) * 7 + r]
		if o.off:
			continue
		var v := Vector2(o.x - b.x, o.z - b.z)
		var k := v.dot(l) / l2
		if k < 0.08 or k > 0.85 or v.distance_to(l * k) > 0.68 or v.distance_to(l) < 1.6:
			continue
		var y := b.y + (cy - b.y) * k + 0.5 * G * tendue * tendue * k * (1.0 - k)
		var haut := o.y + 2.25 * o.h + 0.2
		if y < haut:
			tv = maxf(tv, sqrt(2.0 * (haut - b.y - (cy - b.y) * k) / (G * k * (1.0 - k))))
	return tv if tv < 1.15 else tendue

## Passe à rebond sur l mètres : vitesse au sol et vitesse verticale qui amènent le ballon à hauteur de hanche. ZERO si elle est impossible.
func _passe_rebond(l: float, taille: float) -> Vector2:
	for v: float in [10.0, 9.0, 11.0, 8.0, 12.0, 7.0]:
		for k: float in [0.6, 0.55, 0.65, 0.5, 0.7]:
			var t1 := k * l / v
			var vy := (br - b.y + 0.5 * G * t1 * t1) / t1
			var choc := G * t1 - vy
			var t2 := (1.0 - k) * l / (v * 0.86)
			if choc > 1.0 and absf(br + choc * 0.72 * t2 - 0.5 * G * t2 * t2 - 0.98 * taille) < 0.12:
				return Vector2(v, vy)
	return Vector2.ZERO

func _lacher_passe(q: Joueur) -> void:
	var r := p[q.pass_to]
	q.released = true
	if b.etat != B_TENU or b.porteur != q.id:
		return
	var m := main_ballon(q)
	b.x = m.x; b.y = m.y; b.z = m.z; b.kf = false; b.rebond = false
	var tv: float
	var cx: float
	var cz: float
	var cy: float
	if q.kf and r.y <= 0.02 and r.act == 0: # kung-fu : le receveur saute dans la zone, reçoit en l'air et tire avant de retomber
		var d: float = dir[r.team]
		var ex := d * (DL - 3.8) - r.x
		var ez := (-2.6 if r.z < 0.0 else 2.6) - r.z
		var l := maxf(0.01, d2(ex, ez))
		tv = 0.45
		r.vx = ex / l * 5.0; r.vz = ez / l * 5.0; r.vy = 3.9; r.y = 0.021; r.face_on = true; r.face = atan2(-r.z, d * DL - r.x)
		cx = r.x + r.vx * tv; cz = r.z + r.vz * tv; cy = 3.9 * tv - 0.5 * G * tv * tv + 1.5 * r.h
		b.kf = true
	else:
		var d := d2(r.x - b.x, r.z - b.z)
		var v := 21.0 if d > 14.0 else 18.0 if d > 7.0 else 15.0
		tv = d / v
		var lx := r.vx * tv * 0.85
		var lz := r.vz * tv * 0.85
		var dt := d2(r.tx - r.x, r.tz - r.z)
		var ll := d2(lx, lz)
		if ll > dt and ll > 0.001: # ne pas devancer le receveur au-delà de l'endroit où il s'arrête
			lx *= dt / ll; lz *= dt / ll
		cx = clampf(r.x + lx, -19.4, 19.4); cz = clampf(r.z + lz, -9.6, 9.6); cy = 1.42 * r.h + r.y * 0.5
		var longue := _passe_lancee(q, r) # vers un coureur : (x, z) du point de chute, durée du vol
		if longue != Vector3.INF: cx = longue.x; cz = longue.y
		var devie := Chocs.ecart_passe(self, q); cx += devie.x; cz += devie.y # bousculé, il passe moins juste
		tv = maxf(0.08, d2(cx - b.x, cz - b.z) / v)
		var tendue := tv
		var v2 := _passe_rebond(d2(cx - b.x, cz - b.z), r.h) if q.rebond else Vector2.ZERO
		if v2 != Vector2.ZERO: # vitesse au sol, vitesse verticale : le ballon touche terre entre les deux joueurs
			tv = d2(cx - b.x, cz - b.z) / v2.x; b.rebond = true
			cy = b.y + v2.y * tv - 0.5 * G * tv * tv
			evt("passe-rebond", q.team, q.id)
		else:
			tv = _passe_lobee(q.team, cx, cz, cy, tendue) if longue == Vector3.INF else longue.z
			if tv > tendue * 1.02 and longue == Vector3.INF: evt("passe-lobee", q.team, q.id)
	q.rebond = false
	q.kf = false
	b.vx = (cx - b.x) / tv; b.vz = (cz - b.z) / tv; b.vy = (cy - b.y + 0.5 * G * tv * tv) / tv; b.tx = cx; b.tz = cz
	b.w = Vector3(b.vx, 0, b.vz).normalized().cross(Vector3.UP) * -9.0
	b.etat = B_VOL; b.kind = K_PASSE; b.porteur = -1; b.cible = r.id; b.last_team = q.team; b.last_p = q.id; b.vol = 0.0; b.vu = 0; b.rebonds = 0; b.effet = false
	r.recv = true; coup_jete = false
	if b.kf:
		evt("passe-kung-fu", q.team, r.id); return
	var ci: int = Terrain.RANG[q.role]
	var cj: int = Terrain.RANG[r.role]
	if ci >= 0 and cj >= 0 and absi(ci - cj) > 1:
		var e := tm[q.team]
		evt("saut:" + ("contre" if e.ca.etape == ContreAttaque.LANCE and r.id == e.ca.ailier else "combinaison" if not e.combo.is_empty() else "montee" if e.st == MONTEE else "place"), q.team, r.id)
	evt("passe", q.team, r.id)

# ---------- ballon
func _choc(cx: float, cy: float, cz: float, r: float, rest: float) -> bool:
	var dx := b.x - cx
	var dy := b.y - cy
	var dz := b.z - cz
	var rr := r + br
	var dd := dx * dx + dy * dy + dz * dz
	if dd >= rr * rr or dd < 1e-8:
		return false
	var d := sqrt(dd)
	var nx := dx / d
	var ny := dy / d
	var nz := dz / d
	var vn := b.vx * nx + b.vy * ny + b.vz * nz
	b.x = cx + nx * rr; b.y = cy + ny * rr; b.z = cz + nz * rr
	if vn < 0.0:
		var k := (1.0 + rest) * vn
		b.vx = (b.vx - k * nx) * 0.55; b.vy = (b.vy - k * ny) * 0.55; b.vz = (b.vz - k * nz) * 0.55
	return true

## Ballon touché par le gardien : bloqué à deux mains, claqué au-dessus de la barre, détourné à côté du but ou repoussé devant ; rarement dans le but.
## Tout dépend du geste, de l'endroit du choc et de la vitesse v du ballon. Vrai s'il le garde en mains.
func _devier(o: Joueur, v: float) -> bool:
	var g := o.geste if o.act == Joueur.PARADE else Parades.AUCUN
	if g in [Parades.DEUX_MAINS, Parades.CORPS] and o.at > o.sv_r + 0.05 and rnd() < clampf(1.15 - v / 30.0, 0.15, 0.8):
		return true
	if rnd() < (REGLAGE.fuite_doigts if g in [Parades.REPLI, Parades.DETENTE] else REGLAGE.fuite):
		return false
	var s := 1.0 if o.x > 0.0 else -1.0
	var cote := 1.0 if b.z >= o.z else -1.0
	var fond := maxf(0.3, DL + 0.1 - absf(b.x))
	var r := rnd()
	var dessus: float = Parades.DESSUS[g] if b.y > 1.4 else 0.0
	var dehors: float = Parades.DEHORS[g] if b.z * cote > 0.35 else 0.0
	if r < dessus: # du bout des doigts, par-dessus la barre
		var tv := maxf(fond / clampf(v * 0.4, 3.0, 9.0), (2.4 - b.y) / 6.5)
		b.vx = s * fond / tv; b.vy = (2.4 - b.y) / tv + 0.5 * G * tv + 0.8 * rnd(); b.vz = cote * 1.5 * rnd()
	elif r < dessus + dehors: # à côté du poteau
		var ecart := 1.80 - b.z * cote
		var tv := maxf(fond / clampf(v * 0.35, 2.5, 8.0), ecart / 9.0)
		b.vx = s * fond / tv; b.vz = cote * ecart / tv * (1.0 + 0.3 * rnd()); b.vy = 0.5 + 2.0 * rnd()
	else:
		b.vx = -s * v * (0.10 + 0.22 * rnd()); b.vz = cote * v * (0.10 + (0.25 if rnd() < 0.6 else 0.5) * rnd()); b.vy = 0.8 + 3.0 * rnd()
	return false

func _choc_corps(o: Joueur) -> bool:
	if o.role == 0:
		for v in Parades.volumes(o):
			if _choc(v[0].x, v[0].y, v[0].z, v[1], 0.22): return true
		return false
	var s := o.h
	var fx := cos(o.yaw)
	var fz := sin(o.yaw)
	if _choc(o.mg.x, o.mg.y, o.mg.z, 0.15, 0.22) or _choc(o.md.x, o.md.y, o.md.z, 0.15, 0.22):
		return true
	if _choc(o.x + fx * 0.06, o.y + 1.32 * s, o.z + fz * 0.06, 0.2, 0.22) or _choc(o.x, o.y + 0.98 * s, o.z, 0.2, 0.22) or _choc(o.x, o.y + 1.72 * s, o.z, 0.13, 0.22):
		return true
	for i in 2:
		var c := -1.0 if i == 0 else 1.0
		var m := o.mg if i == 0 else o.md
		# coude
		if _choc((m.x + o.x - fz * c * 0.2) * 0.5, (m.y + o.y + 1.45 * s) * 0.5, (m.z + o.z + fx * c * 0.2) * 0.5, 0.1, 0.22):
			return true
		var px := o.x - fz * c * 0.17
		var pz := o.z + fx * c * 0.17
		if _choc(px, o.y + 0.1, pz, 0.125, 0.22) or _choc((px + o.x) * 0.5, o.y + (0.1 + 0.93 * s) * 0.5, (pz + o.z) * 0.5, 0.12, 0.22):
			return true
	return false

func _but(cote: float) -> void:
	var team := 0 if dir[0] == cote else 1
	score[team] += 1; ferveur = 1.0; arret_t = 0.0
	evt("but", team, b.tireur)
	b.etat = B_FILET; b.kind = K_RIEN; filet_t = t; filet = Vector3(cote, b.y, b.z)
	dire("BUT !", 2.6); reprise("eng", 1 - team, 0.0, 0.0)
	rs.wait = 4.2

func _sortie(ligne_but: bool, cote: float) -> void:
	if not fa.is_empty() and (fa.sept or not fa.tir):
		_siffler_faute(); return
	if not ligne_but:
		dire("Remise en jeu"); reprise("touche", 1 - b.last_team, b.x, b.z); return
	var df := 0 if dir[0] == -cote else 1
	var dern: Joueur = p[b.last_p] if b.last_p >= 0 else null
	if b.last_team == df and dern != null and dern.role != 0:
		dire("Remise en jeu"); reprise("touche", 1 - df, cote * 19.85, b.z) # règle 11.3 : à l'angle des deux lignes
	else:
		dire("Renvoi"); reprise("renvoi", df, b.x, b.z)

func _ballon(vivant: bool) -> void:
	if b.etat == B_TENU:
		var q := p[b.porteur]
		var h := main_ballon(q)
		var av := Vector3(b.x, b.y, b.z)
		if q.act == Joueur.DUEL and _ballon_duel(q, h):
			return
		if q.drib and b.lache != Vector3.ZERO or q.drib and phase_dribble(q.hold_t) >= DRIB_LACHE and phase_dribble(q.hold_t) < DRIB_SOL:
			_dribbler(q, h)
			return
		if b.lache != Vector3.ZERO:
			b.lache = Vector3.ZERO; b.pris = false
		var c := h if b.pris else av + (h - av).limit_length(0.24) # rejoint la main à 14 m/s au plus : pas de saut quand un dribble s'arrête
		b.pris = c.distance_to(h) < 0.02; b.trajet = 0.0; b.sens = 0
		b.x = c.x; b.y = c.y; b.z = c.z
		return
	b.pris = false
	var sp := sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz)
	var n := 3 if sp > 9.0 else 1
	var dt := DT / n
	b.vol += DT
	if b.hit_cd > 0.0:
		b.hit_cd -= DT
	for k in n:
		var avant := b.x
		b.vy -= G * dt; b.x += b.vx * dt; b.y += b.vy * dt; b.z += b.vz * dt
		if b.y < br:
			b.y = br; b.rebonds += 1
			if b.vy < -0.8:
				if sons.size() < 64:
					sons.append("rebond")
				b.vy = -b.vy * 0.72
				if b.effet:
					b.effet = false
					var l := maxf(0.01, d2(b.cx - b.x, b.cz - b.z))
					var s := maxf(5.5, d2(b.vx, b.vz) * 0.95)
					b.vx = (b.cx - b.x) / l * s; b.vz = (b.cz - b.z) / l * s; b.vy = maxf(b.vy, 2.6)
				else:
					b.vx *= 0.86; b.vz *= 0.86
			else:
				b.vy = 0.0
				var f := exp(-dt * 1.4)
				b.vx *= f; b.vz *= f
			b.w = Vector3(b.vz, 0.0, -b.vx) / br * 0.8
		if b.etat == B_FILET: # prisonnier du filet : fond incliné, côtés, dessus, et pas de retour vers le terrain
			var f := exp(-dt * 9.0)
			var fond := 20.86 - 0.11 * minf(b.y, 2.0) - br
			var c := filet.x
			b.vx *= f; b.vz *= f
			if c * b.x > fond:
				b.x = c * fond; b.vx = 0.0
			if c * b.x < DL + 0.12:
				b.x = c * (DL + 0.12); b.vx = 0.0
			b.z = clampf(b.z, -1.42, 1.42)
			if b.y > 1.9:
				b.y = 1.9; b.vy = minf(b.vy, 0.0)
			continue
		if not vivant:
			_abords(avant, dt)
			continue
		if b.kind == K_TIR and b.hit_cd <= 0.0:
			var o0 := (1 - p[b.tireur].team) * 7
			for r in 7:
				var o := p[o0 + r]
				if o.off or absf(o.x - b.x) > 2.2 or absf(o.z - b.z) > 2.2:
					continue
				if r != 0:
					if b.vol < 0.12 and (o.x - b.x) * b.vx + (o.z - b.z) * b.vz < 0.25 * d2(b.vx, b.vz):
						continue # un défenseur dans le dos du tireur ne contre pas
					if b.tir == Gestes.PLONGEANT and b.vol < 0.2:
						continue # le pivot lâche le ballon au-delà de la ligne des défenseurs
				var vb := d2(b.vx, b.vz)
				if _choc_corps(o):
					if r == 0 and _devier(o, vb):
						evt("arret", o.team, o.id); arret_t = 0.5
						donner(o); evt("bloque", o.team, o.id)
						return
					b.hit_cd = 0.2; b.last_team = o.team; b.last_p = o.id; b.kind = K_RIEN; b.etat = B_LIBRE; b.libre_t = 0.0; b.effet = false
					if r == 0:
						evt("arret", o.team, o.id); arret_t = 0.5; JeuPassif.effacer(self)
					else:
						evt("contre", o.team, o.id); dire("Contre !", 1.4); JeuPassif.contre(self)
					break
		var cote := 1.0 if b.x > 0.0 else -1.0
		if absf(avant) <= DL and absf(b.x) > DL:
			var f := (DL - absf(avant)) / maxf(1e-6, absf(b.x) - absf(avant))
			var yc := b.y - b.vy * dt * (1.0 - f)
			var z1 := b.z - b.vz * dt * (1.0 - f)
			var zc := absf(z1)
			var v0 := Vector3(b.vx, b.vy, b.vz).length()
			var m := _montant(cote, yc, z1)
			if m != RIEN_TOUCHE:
				var barre := absf(yc - Terrain.BUT_H - Terrain.POTEAU * 0.5) < Terrain.POTEAU * 0.5 + br
				if m == RENTRE:
					evt("poteau-rentrant", b.last_team, v0); _but(cote); dire("Barre rentrante : BUT !" if barre else "Poteau rentrant : BUT !", 2.6); return
				b.kind = K_RIEN; b.etat = B_LIBRE; b.libre_t = 0.0
				evt("poteau", b.last_team, v0); dire("Barre !" if barre else "Poteau !", 1.4); JeuPassif.effacer(self)
				if m == SORT:
					_sortie(true, cote); return
				b.x = cote * (DL - 0.02); b.y = yc; b.z = z1
				continue
			if zc < 1.5 and yc < Terrain.BUT_H:
				_but(cote); return
			_sortie(true, cote); return
		if absf(b.z) > Terrain.DEMI_W + br:
			_sortie(false, 0.0); return
	if not vivant or b.etat == B_FILET:
		return
	_reception(sp)

## Choc du ballon sur un montant ou sur la barre, quand il franchit la ligne. Tout dépend du point touché : de face il revient en jeu,
## sur l'arête intérieure il rentre, sur l'arête extérieure il sort. La vitesse du ballon est changée en conséquence.
enum { RIEN_TOUCHE, REVIENT, RENTRE, SORT }
func _montant(cote: float, yc: float, zc: float) -> int:
	var r := Terrain.POTEAU * 0.5 + br
	var bord := 1.0 if zc > 0.0 else -1.0
	var ez := absf(zc) - 1.5 - Terrain.POTEAU * 0.5  # écart au centre du montant, positif vers l'extérieur
	var ey := yc - Terrain.BUT_H - Terrain.POTEAU * 0.5 # écart au centre de la barre, positif vers le haut
	var barre := absf(ey) < r and ez < Terrain.POTEAU * 0.5
	if not barre and (absf(ez) >= r or ey >= r):
		return RIEN_TOUCHE
	var k := (ey if barre else ez) / r
	var c := sqrt(1.0 - k * k)
	var vb := b.vx * cote                          # vers le but
	var vl := b.vy if barre else b.vz * bord       # vers l'extérieur du but
	var vn := -vb * c + vl * k
	if vn < 0.0:
		vb += 1.55 * vn * c; vl -= 1.55 * vn * k     # ballon sur acier : il rend un peu plus de la moitié de sa vitesse
	b.vx = vb * 0.94 * cote
	if barre:
		b.vy = vl * 0.94
	else:
		b.vz = vl * 0.94 * bord
	if vb <= 0.2:
		b.vx = -cote * maxf(1.2, absf(b.vx))
		return REVIENT
	return RENTRE if k < 0.0 else SORT

## Hauteur du sol sous un point : 0 autour du terrain, puis les rangs des tribunes (mêmes cotes que vue/salle.gd).
static func sol_tribune(x: float, z: float) -> float:
	var rang := -1.0
	if absf(x) > 24.98 and absf(z) < 14.0:
		rang = floorf((absf(x) - 24.98) / 0.85)
	elif absf(z) > 14.18 and absf(x) < 26.0:
		rang = floorf((absf(z) - 14.18) / 0.85)
	return 1.0 + 0.42 * minf(rang, 11.0) if rang >= 0.0 else 0.0

## Ballon sorti : il rebondit sur les panneaux et les bancs, ou finit dans les gradins.
func _abords(avant: float, dt: float) -> void:
	var sx := signf(b.x)
	if b.y < 0.92 + br:
		var z0 := b.z - b.vz * dt # position précédente : le ballon rebondit sur la face qu'il touche, il ne traverse pas
		if absf(b.x) > 23.3 and absf(b.x) < 23.9:
			var face := 23.3 if absf(avant) < 23.6 else 23.9
			b.x = sx * face; b.vx = absf(b.vx) * 0.35 * sx * (-1.0 if face < 23.6 else 1.0)
		if b.z < -12.9 and b.z > -13.5:
			b.z = -12.9 if z0 > -13.2 else -13.5; b.vz = absf(b.vz) * (0.35 if z0 > -13.2 else -0.35)
		elif b.z < -11.6 and b.z > -12.2 and (absf(b.x) < 2.2 or absf(absf(b.x) - 8.4) < 4.1):
			if z0 < -11.6 and z0 > -12.2: # arrivé par le bout du banc
				b.x = avant; b.vx *= -0.35
			else:
				b.z = -11.6 if z0 > -11.9 else -12.2; b.vz = absf(b.vz) * (0.35 if z0 > -11.9 else -0.35)
	var y0 := sol_tribune(b.x, b.z)
	if y0 > 0.0 and b.y < y0 + br:
		if y0 + br - b.y > 0.45 and sol_tribune(avant, b.z - b.vz * dt) < y0: # contre la marche
			b.x = avant; b.z -= b.vz * dt; b.vx *= -0.3; b.vz *= -0.3
		else:
			b.y = y0 + br; b.vy = -b.vy * 0.35 if b.vy < -0.8 else 0.0; b.vx *= 0.5; b.vz *= 0.5; b.w *= 0.5
	b.x = clampf(b.x, -34.0, 34.0); b.z = clampf(b.z, -27.0, 27.0)

## Le ballon est-il là où un joueur peut aller le chercher ?
func hors_portee() -> bool:
	return absf(b.x) > 23.35 or b.z < -12.95 or b.z > 13.0 or sol_tribune(b.x, b.z) > 0.0

## Le ballon va de la main au sol en ligne droite. Le point de rebond est choisi au lâcher, dans la course du joueur :
## là où sa main sera, un peu en avant. Il remonte ensuite en ligne droite vers la main.
func _dribbler(q: Joueur, h: Vector3) -> void:
	var u := phase_dribble(q.hold_t)
	b.trajet = trajet_dribble(u); b.sens = 0 if u < DRIB_LACHE else 1 if u < DRIB_SOL else -1
	if b.lache == Vector3.ZERO:
		b.lache = Vector3(b.x, b.y, b.z)
		var v := Vector3(q.vx, 0, q.vz)
		var avant := v.normalized() if v.length() > 0.8 else Vector3(cos(q.yaw), 0, sin(q.yaw))
		b.sol = b.lache + v * (DRIB_SOL - DRIB_LACHE) / DRIB_HZ + avant * (0.06 + 0.024 * v.length())
		b.sol.y = br
	if u < DRIB_LACHE: # de retour dans la main
		var r := Vector3(b.x, b.y, b.z)
		r += (h - r).limit_length(0.24)
		b.lache = Vector3.ZERO; b.pris = r.distance_to(h) < 0.02
		b.x = r.x; b.y = r.y; b.z = r.z
		return
	var c: Vector3
	if u < DRIB_SOL:
		c = b.lache.lerp(b.sol, trajet_dribble(u))
	else: # vers l'endroit où sera la main au moment du contact
		var reste := (1.0 - u) / DRIB_HZ
		c = (h + Vector3(q.vx, 0, q.vz) * reste).lerp(b.sol, trajet_dribble(u))
		var av := Vector3(b.x, b.y, b.z)
		c = av + (c - av).limit_length(0.22) # joueur stoppé net par un contact : le ballon ne saute pas
		if phase_dribble(q.hold_t - DT) < DRIB_SOL and sons.size() < 64:
			sons.append("rebond-dribble")
	b.x = c.x; b.y = c.y; b.z = c.z

func _reception(sp: float) -> void:
	if b.kind == K_PASSE:
		var q := p[b.cible]
		if not q.off:
			var dx := b.x - q.x
			var dy := b.y - q.y - 1.36 * q.h
			var dz := b.z - q.z
			var r := 0.8 if b.kf else 0.66
			if dx * dx + dy * dy + dz * dz < r * r:
				var kf := b.kf
				b.kf = false
				donner(q); evt("reception", q.team, q.id)
				if JeuPassif.passe(self, q): return
				if kf and q.y > 0.1:
					var v := viser(q, Gestes.SUSPENSION)
					lancer_tir(q, Gestes.KUNGFU, v.x, v.y, 0.9)
					return
				tm[q.team].passes += 1
				return
		if b.vol >= 0.1:
			var ot := 1 - b.last_team
			for r in 7:
				var o := p[ot * 7 + r]
				if o.off or (b.vu >> o.id) & 1 or b.y > o.y + 2.25 * o.h:
					continue
				if d2(b.x - o.x, b.z - o.z) > 0.62:
					continue
				if r == 0 and Terrain.zone_dist(DL + dir[ot] * o.x, o.z) > Terrain.R6:
					continue
				b.vu |= 1 << o.id
				if rnd() < (0.8 if o.ctrl >= 0 else 0.34) * (0.5 if b.rebond else 1.0): # à terre, le ballon est plus difficile à couper
					donner(o); evt("interception", o.team, o.id); dire("Interception !", 1.4)
					return
				b.vx *= 0.35; b.vz *= 0.35; b.kind = K_RIEN; b.etat = B_LIBRE; b.libre_t = 0.0; b.last_team = o.team; b.last_p = o.id; JeuPassif.contre(self)
				return
		if b.vol > 2.2 or b.rebonds > 1:
			b.kind = K_RIEN; b.etat = B_LIBRE; b.libre_t = 0.0; q.recv = false
	elif b.etat == B_VOL and b.kind == K_TIR and (b.vol > 2.5 or (b.rebonds > 2 and sp < 4.0)):
		b.kind = K_RIEN; b.etat = B_LIBRE; b.libre_t = 0.0
	if b.etat == B_LIBRE:
		b.libre_t += DT
		var z0 := Terrain.zone_dist(DL + b.x, b.z) < Terrain.R6
		var z1 := Terrain.zone_dist(DL - b.x, b.z) < Terrain.R6
		for i in 14:
			var q := p[i]
			if absf(q.x - b.x) > 0.75 or absf(q.z - b.z) > 0.75 or q.off or (q.act == Joueur.PARADE and q.at < q.sv_d + 0.25):
				continue
			var dans_sienne: bool = z0 if dir[q.team] > 0.0 else z1
			if (not dans_sienne) if q.role == 0 else (z0 or z1):
				continue # règle 6.5 : le ballon au sol dans la surface appartient au gardien
			var dos := cos(q.yaw) * (b.x - q.x) + sin(q.yaw) * (b.z - q.z) < -0.15 and b.libre_t < 1.2 and q.role != 0 # ballon dans son dos : il se tourne d'abord
			if not dos and d2(q.x - b.x, q.z - b.z) < 0.75 and b.y < q.y + 1.9 and (b.libre_t > 0.22 or sp < 7.0):
				var bas := b.y < 0.5; var passe := b.last_team == q.team and b.last_p != q.id # mal reçue puis ramassée, c'est quand même une passe
				donner(q); evt("ramasse", q.team, q.id); q.du_sol = true
				if passe and JeuPassif.passe(self, q): return
				if q.role == 0 and bas and q.act == 0:
					q.act = Joueur.RAMASSE; q.at = 0.0; q.ad = 0.45
				return
		if b.libre_t > 7.0:
			jet_franc(1 - b.last_team, b.x, b.z, "Ballon immobilisé")

func _passe_lancee(_q: Joueur, _r: Joueur) -> Vector3: return Vector3.INF
func coin(_q: Joueur, _cote: float) -> float:
	return 0.0
func viser(_q: Joueur, _type: int) -> Vector2:
	return Vector2(1.0, 0.0)

# ---------- déplacements
## Longueur d'un cycle de foulée (deux appuis), en mètres, mesurée sur les captures de mouvement utilisées par la vue :
## (vitesse en m/s, foulée en m). L'affichage est calé dessus, les pieds ne glissent pas.
const FOULEES := [Vector2(0.0, 0.9), Vector2(0.82, 1.20), Vector2(1.40, 1.50), Vector2(2.41, 1.85), Vector2(3.07, 2.36), Vector2(5.84, 3.50), Vector2(9.0, 3.8)]
static func foulee(sp: float, avant: float, h: float) -> float:
	var v := sp / h
	var l: float = FOULEES[-1].y
	for i in range(1, FOULEES.size()):
		if v < FOULEES[i].x:
			l = lerpf(FOULEES[i - 1].y, FOULEES[i].y, (v - FOULEES[i - 1].x) / (FOULEES[i].x - FOULEES[i - 1].x))
			break
	if avant < 0.99: # pas chassés et course arrière : appuis plus courts et plus fréquents
		var court := minf(l, lerpf(0.80, 1.40, clampf((v - 1.49) / 1.69, 0.0, 1.0)) if avant > -0.7 else lerpf(0.92, 1.61, clampf((v - 1.08) / 1.55, 0.0, 1.0)))
		l = lerpf(court, l, clampf(avant, 0.0, 1.0))
	return l * h

const PAS_PIVOT := 0.28 ## arbitre : chemin des pieds (m) par radian quand il se tourne
## Rotation à faire pour s'orienter vers un cap. Un demi-tour passe toujours face au jeu : un attaquant ne montre pas son dos au but,
## un défenseur et le pivot ne tournent pas le dos au ballon. À égalité, le demi-tour déroule le précédent : jamais de tour complet.
func _rotation(q: Joueur, cap: float) -> float:
	var dy := angle_difference(q.yaw, cap)
	if absf(dy) < 1.4 or q.arbitre:
		return dy
	var autre := dy - TAU * signf(dy)
	if absf(q.vire + autre) > 4.4 and absf(q.vire + dy) < absf(q.vire + autre): # il vient de faire un demi-tour : il revient, il ne finit pas le tour
		return dy
	var lim := 4.4 if absf(dy) > 1.6 else 5.4
	if absf(q.tour + dy) > lim and absf(q.tour + autre) < absf(q.tour + dy): # il a déjà beaucoup tourné dans ce sens
		return autre
	if absf(dy) < 1.9 or absf(q.tour + autre) > 4.4 and absf(q.tour + dy) < absf(q.tour + autre): # un quart de tour ne se fait pas en trois quarts
		return dy
	var au_ballon := atan2(b.z - q.z, b.x - q.x)
	if b.etat == B_TENU and b.porteur == q.id or poss == q.team and (q.role != Terrain.PVT or tm[q.team].st == MONTEE):
		au_ballon = atan2(-q.z * 0.6, dir[q.team] * DL - q.x)
	var dos := angle_difference(q.yaw, au_ballon + PI)
	if absf(angle_difference(cap, au_ballon + PI)) > 0.7 and absf(dos) > 0.5:
		return autre if dos * dy > 0.0 and absf(dos) < absf(dy) else dy
	return autre if absf(q.tour + autre) < absf(q.tour + dy) - 0.5 and absf(dy) > 2.0 else dy

func _deplacer(q: Joueur) -> void:
	if q.act == Joueur.DUEL:
		_avancer_duel(q); _compteurs(q)
		return
	if q.act == Joueur.CHUTE:
		Chocs.avancer_chute(self, q); _compteurs(q)
		return
	if q.role == 0 and not q.arbitre:
		Parades.comprendre(self, q)
		if q.act == Joueur.PARADE: Parades.suivre(self, q)
		else: Parades.relacher(q)
	var couche := q.act == Joueur.RELEVE or q.act == Joueur.TIR and q.shot == Gestes.PLONGEANT and q.at > 0.3
	if couche: # en extension puis glissade sur la poitrine, freinée par le sol
		if q.y > 0.0:
			q.vy -= G * DT; q.y = maxf(0.0, q.y + q.vy * DT)
			if q.y <= 0.0: q.vy = 0.0
		if q.act == Joueur.RELEVE or q.at > 0.72:
			var sp := q.vitesse()
			var f := maxf(0.0, sp - 6.5 * DT) / maxf(sp, 0.001)
			q.vx *= f; q.vz *= f
		q.x += q.vx * DT; q.z += q.vz * DT
	elif q.y > 0.0 or q.vy > 0.0: # en l'air : trajectoire balistique
		q.vy -= G * DT; q.y += q.vy * DT; q.x += q.vx * DT; q.z += q.vz * DT
		if q.y <= 0.0:
			q.y = 0.0; q.vy = 0.0
			if q.zero_t > 0.0: # les deux pieds ensemble : un seul appui, celui de réception, puis trois pas
				q.vx *= 0.72; q.vz *= 0.72; q.ff += 1; q.ph = 0.02 if q.lefty else 0.52
				if b.etat == B_TENU and b.porteur == q.id: evt("appui-zero", q.team, q.id)
			else:
				q.vx *= 0.55; q.vz *= 0.55
	else:
		var dx := q.tx - q.x
		var dz := q.tz - q.z
		var d := d2(dx, dz)
		var vm := minf(q.tsp, q.vmax) if q.tsp > 0.0 else q.vmax
		if q.bute > 0.0:
			q.bute -= DT; vm = minf(vm, 1.3)
		vm *= Chocs.allure(q)
		if q.drib:
			vm = minf(vm, q.vmax * 0.9)
		if (q.act == Joueur.TIR and Gestes.TIRS[q.shot].jump == 0.0) or (q.act == Joueur.PASSE and coup_jete):
			vm = 0.0 if q.shot == Gestes.SEPT_M else 0.6
		var des := minf(vm, d * 5.5) if d > 0.06 else 0.0
		if des > 2.0:
			var a := absf(angle_difference(q.yaw, atan2(dz, dx)))
			if a > 1.25:
				des *= 0.62 if a > 2.4 else 0.76
		var vx := 0.0
		var vz := 0.0
		if d > 0.06:
			vx = dx / d * des; vz = dz / d * des
		var ax := vx - q.vx
		var az := vz - q.vz
		var al := d2(ax, az)
		var am := (q.acc + 7.0 if des < q.vitesse() else q.acc) * DT * Chocs.appui(q)
		if al <= am:
			q.vx = vx; q.vz = vz
		else:
			q.vx += ax / al * am; q.vz += az / al * am
		if phase == Phase.JEU and q.ctrl < 0 and q.id < 14 and not q.off: # dirigé par l'ordinateur, il freine avant la ligne de touche
			var reste := Terrain.DEMI_W - PIED_FACE * q.h - JEU_PIED - absf(q.z)
			q.vz = clampf(q.vz, -INF if q.z > 0.0 else -sqrt(16.0 * maxf(0.0, reste)), INF if q.z < 0.0 else sqrt(16.0 * maxf(0.0, reste)))
		q.x += q.vx * DT; q.z += q.vz * DT
	var sp := q.vitesse()
	var ty := q.face if q.face_on else atan2(q.vz, q.vx) if sp > 0.7 else q.yaw
	if q.du_sol and q.hold_t < 0.7 and not q.drib and not q.face_on and b.porteur == q.id and sp < 3.0 and q.act == 0 and d2(q.tx - q.x, q.tz - q.z) > 1.5: # il vient de ramasser le ballon et repart : il se tourne vers là où il va, sans suivre l'arc de sa course
		ty = atan2(q.tz - q.z, q.tx - q.x)
	if q.face_on and sp > 3.4 and q.act == 0: # à pleine allure on ne court pas de dos : le buste s'ouvre, sans dépasser un certain angle
		var course := atan2(q.vz, q.vx)
		var lim := lerpf(PI, 1.25, clampf((sp - 3.4) / 2.0, 0.0, 1.0))
		if absf(angle_difference(course, ty)) > lim:
			var ouvert := angle_difference(course, q.yaw)
			if absf(ouvert) < 0.4: # encore dans l'axe de sa course : il s'ouvre du côté qui déroule le demi-tour précédent
				ouvert = _rotation(q, ty)
			ty = course + lim * (1.0 if ouvert >= 0.0 else -1.0)
	var m := (10.0 if q.act != 0 else 7.5 if phase == Phase.JEU else 4.5) * DT
	if q.arbitre: m = 4.2 * DT
	var rot := clampf(_rotation(q, ty), -m, m) if not couche else 0.0
	q.yaw = wrapf(q.yaw + rot, -PI, PI); q.tour = q.tour * (0.996 if q.role == Terrain.PVT else 0.991) + rot; q.vire = q.vire * 0.97 + rot
	if q.y <= 0.02 and sp > 0.05 and not couche: # foulée et compte des appuis
		var av := (q.vx * cos(q.yaw) + q.vz * sin(q.yaw)) / sp
		var ph0 := q.ph
		q.ph += sp * DT / foulee(sp, av, q.h)
		if q.ph >= 1.0:
			q.ph -= 1.0; q.ff += 1
		elif ph0 < 0.5 and q.ph >= 0.5:
			q.ff += 1
		if q.arbitre: q.ph = fposmod(q.ph + absf(rot) * PAS_PIVOT / foulee(sp, av, q.h), 1.0)
	elif q.arbitre: q.ph = fposmod(q.ph + absf(rot) * PAS_PIVOT / 0.9, 1.0) # il se tourne sur place à petits pas
	_compteurs(q)
	if q.act != 0:
		Feintes.avancer(self, q)
		match q.act:
			Joueur.TIR:
				if not q.released and q.at >= Gestes.TIRS[q.shot].rel * q.ad:
					_lacher_tir(q)
				if q.at >= q.ad and q.y <= 0.02:
					q.act = 0; q.face_on = false
					if q.shot == Gestes.PLONGEANT:
						q.act = Joueur.RELEVE; q.at = 0.0; q.ad = 0.95
			Joueur.PASSE:
				if not q.released and q.at >= 0.6 * q.ad:
					_lacher_passe(q)
				if q.at >= q.ad:
					q.act = 0; q.face_on = false
			Joueur.PARADE:
				if q.at >= q.ad:
					q.act = 0; q.sv_on = false
			_:
				if q.at >= q.ad and q.y <= 0.02:
					q.act = 0

func _compteurs(q: Joueur) -> void:
	if q.contact > 0.0:
		q.contact -= DT
	Chocs.suivre(self, q)
	if q.foul_cd > 0.0:
		q.foul_cd -= DT
	q.crie = maxf(0.0, q.crie - DT)
	if q.zero_t > 0.0:
		q.zero_t = q.zero_t + DT if q.zero_t < 0.6 and q.act == 0 else 0.0
	if q.sig_t > 0.0:
		q.sig_t -= DT
		if q.sig_t <= 0.0:
			q.sig = q.sig_puis; q.sig_t = 1.2 if q.sig_puis != AUCUN else 0.0; q.sig_puis = AUCUN
	q.x = clampf(q.x, -22.5, 22.5); q.z = clampf(q.z, -12.5, 12.5)

## Le défenseur bute dans le dos du bloqueur : il ne le traverse pas et doit le contourner, à petits pas.
func _buter(e: Equipe, pv: Joueur, o: Joueur) -> void:
	var n := Vector2(o.x - pv.x, o.z - pv.z).normalized()
	var vn := n.dot(Vector2(o.vx, o.vz))
	if vn > -0.25: # il est contre lui, mais ne pousse pas
		return
	if vn < -0.8 and not e.mvt_choc:
		e.mvt_choc = true; evt("bloc-choc", pv.team, pv.id)
	o.vx -= n.x * vn; o.vz -= n.y * vn; o.bute = 0.22

## Contacts : les corps ne se traversent pas ; un tireur de loin est arrêté par le contreur.
func _separer() -> void:
	for q in p:
		q.touch = -1
	for e in tm:
		if e.mvt == Appels.BLOC and e.mvt_e < 2 and (e.mvt_pas or e.mvt_e == 1):
			e.dos_j = e.mvt_j; e.dos_o = e.mvt_o; e.dos_r = DOS
		elif e.dos_j >= 0:
			e.dos_r += 0.9 * DT
			if e.dos_r >= CORPS: e.dos_j = -1
	var h := porteur()
	var hx := absf(h.x) if h != null else 0.0
	var hz := absf(h.z) if h != null else 0.0
	for it in 3:
		for i in 16:
			var a := p[i]
			if a.off and (phase == Phase.JEU or a.z < -9.4):
				continue
			for j in range(i + 1, 16):
				var c := p[j]
				var dx := c.x - a.x
				if dx > 1.15 or dx < -1.15:
					continue
				var dz := c.z - a.z
				var dd := dx * dx + dz * dz
				if dd >= 1.3 or c.off and (phase == Phase.JEU or c.z < -9.4):
					continue
				var adv := a.team != c.team
				if it == 0 and adv and not a.arbitre and not c.arbitre:
					if a.touch < 0:
						a.touch = j
					if c.touch < 0:
						c.touch = i
				var r := CORPS if adv else 0.72
				if adv:
					for e in tm:
						if e.dos_j == i and e.dos_o == j or e.dos_j == j and e.dos_o == i:
							r = e.dos_r
							if it == 0 and p[e.dos_j].stance == 3 and dd < (r + 0.04) * (r + 0.04): _buter(e, p[e.dos_j], p[e.dos_o])
				if adv: r = Chocs.ecart(a, c, r)
				if dd < r * r and dd > 1e-6 and absf(a.y - c.y) < 1.2:
					var d := sqrt(dd)
					var k := (r - d) / d * 0.5
					var sa := a.act == Joueur.TIR and a.y > 0.02
					var sc := c.act == Joueur.TIR and c.y > 0.02
					var fa := 0.2 if a.stance == 3 else 1.8 if c.stance == 3 else 1.0 # planté dans son bloc, il ne recule presque pas
					if sa and Gestes.TIRS[a.shot].libre:
						fa = 0.0
					elif sc and Gestes.TIRS[c.shot].libre:
						fa = 2.0
					if sa and fa > 0.0:
						a.vx = 0.0; a.vz = 0.0
					if sc and fa < 2.0:
						c.vx = 0.0; c.vz = 0.0
					a.x -= dx * k * fa; a.z -= dz * k * fa; c.x += dx * k * (2.0 - fa); c.z += dz * k * (2.0 - fa)
	Chocs.degager(self)
	if h != null and h.role != 0: # serré contre une ligne, le porteur tient sa place et l'autre s'écarte : il ne sort que de lui-même
		var pied := PIED_FACE * h.h + JEU_PIED
		var trop := Vector2(h.x - clampf(h.x, -maxf(hx, DL - pied), maxf(hx, DL - pied)), h.z - clampf(h.z, -maxf(hz, Terrain.DEMI_W - pied), maxf(hz, Terrain.DEMI_W - pied)))
		h.x -= trop.x; h.z -= trop.y
		if h.touch >= 0: p[h.touch].x -= trop.x; p[h.touch].z -= trop.y
	# Surface de but : aucun joueur n'y pose le pied, sauf le gardien. Le porteur dirigé sans aide peut le faire : il est sifflé.
	for i in 14: # les arbitres la traversent librement
		var a := p[i]
		a.tenu_dehors = false
		if a.off or a.y > 0.02 and (a.act != 0 or a.kf) or a.act == Joueur.RELEVE or a.act == Joueur.CHUTE:
			a.retombe = true
			continue
		if a.role == 0:
			if phase == Phase.JEU:
				var c: float = -dir[a.team]
				if Terrain.zone_dist(DL - c * a.x, a.z) > Terrain.R6 - 0.3:
					a.tx = c * 19.0; a.tz = 0.0
			continue
		if a.ctrl >= 0 and b.etat == B_TENU and b.porteur == i and not commandes[a.ctrl].aide:
			continue
		var s := 1.0 if a.x > 0.0 else -1.0
		var u := DL - s * a.x
		if u < -0.05 or u > 7.5: # revenu de derrière la ligne de but, il peut avoir à traverser l'angle de la surface : il en ressort en marchant
			a.retombe = u < 0.0
			continue
		var ez := a.z - clampf(a.z, -1.5, 1.5)
		var zd := d2(u, ez)
		var bord := Terrain.R6 + JEU_PIED + portee_pied(a)
		if zd >= bord: a.retombe = false
		a.tenu_dehors = not a.retombe
		if a.act == Joueur.TIR and a.shot == Gestes.PLONGEANT: # il se laisse tomber vers le but : seuls ses appuis comptent
			continue
		if zd < bord:
			var l := maxf(0.01, zd)
			var nx := -s * u / l
			var nz := ez / l
			var vn := a.vx * nx + a.vz * nz
			var k := minf(bord - zd, maxf(0.035, -vn * DT)) # arrêté net s'il arrive lancé ; retombé dans la surface, il en ressort en marchant
			a.x += nx * k; a.z += nz * k
			if vn < 0.0:
				a.vx -= nx * vn; a.vz -= nz * vn

## Avancée de ses pieds vers le but le plus proche, devant l'aplomb de son corps.
static func portee_pied(q: Joueur) -> float:
	var s := 1.0 if q.x > 0.0 else -1.0
	var gx := DL - s * q.x
	var gz := q.z - clampf(q.z, -1.5, 1.5)
	var c := (cos(q.yaw) * s * gx - sin(q.yaw) * gz) / maxf(0.01, d2(gx, gz)) # 1 : face au but, -1 : dos au but
	return _avancee(q, c)
## c : 1 face à la ligne, -1 dos à elle.
static func _avancee(q: Joueur, c: float) -> float:
	return lerpf(PIED_DOS, PIED_FACE, smoothstep(-0.9, 0.0, c)) * q.h

## Porteur dans la surface : sans aide, ou retombé avec le ballon, dès que son pied touche la ligne.
func _dans_zone(q: Joueur, zd: float) -> bool:
	var pied := q.retombe or q.ctrl >= 0 and not commandes[q.ctrl].aide
	return zd < (Terrain.R6 + portee_pied(q) - 0.05 if pied else LIMITE_ZONE)

## Un pied posé au-delà d'une ligne qui borde le terrain ; la ligne en fait partie. Le gardien peut reculer dans son but.
func _pied_dehors(q: Joueur) -> bool:
	if q.y > 0.02: return false
	return absf(q.z) + _avancee(q, sin(q.yaw) * signf(q.z)) > Terrain.DEMI_W + 0.03 or q.role != 0 and absf(q.x) + _avancee(q, cos(q.yaw) * signf(q.x)) > DL + 0.03

# ---------- règles, ballon en jeu
func _regles() -> void:
	var h := porteur()
	if _avantage(h):
		return
	for du in dues: # l'action est terminée, l'équipe fautive a récupéré le ballon : il arrête le jeu pour la sanctionner (13.2 et 13.4a)
		if du[1] > 1 and h != null and h.team == p[du[0]].team and h.act == 0 and h.y <= 0.02 and fa.is_empty():
			jet_franc(h.team, h.x, h.z, "Faute sanctionnée"); return
	if h != null:
		h.hold_t += DT
		var n := h.ff - h.ff_vu
		h.ff_vu = h.ff
		if n > 0 and not h.drib and h.act != Joueur.TIR:
			for i in n:
				if h.zero_step:
					h.zero_step = false
				else:
					h.steps += 1
			if h.steps > 3:
				faute_ballon(h, "marcher", "Marcher"); return
		if not h.drib and h.hold_t > 3.0 and h.act == 0:
			faute_ballon(h, "3-secondes", "3 secondes"); return
		if h.role != 0 and h.y <= 0.02:
			var d: float = dir[h.team]
			if _dans_zone(h, Terrain.zone_dist(u_de(h.x, d), h.z)): # règle 6.2a : renvoi, à chaque fois
				if not fa.is_empty(): # poussé dans la surface par une faute
					_siffler_faute(); return
				evt("zone", h.team, h.id); dire("Zone — renvoi"); reprise("renvoi", 1 - h.team, h.x, h.z); return
			if _dans_zone(h, Terrain.zone_dist(DL + d * h.x, h.z)):
				evt("zone-propre", h.team, h.id); jet_franc(1 - h.team, h.x, h.z, "Zone"); return
		if not coup_jete and _pied_dehors(h): # règle 7.10
			faute_ballon(h, "sortie", "Pied dehors"); return
		if h.role != 0 and not coup_jete and _contacts(h):
			return
		if h.role != 0 and not coup_jete and _defense_en_zone(h):
			return
	JeuPassif.suivre(self, h)

# ---------- avantage (règles 13.2 et 14.2)
## Faute relevée, pas encore sifflée : le jeu continue tant que l'équipe attaquante peut poursuivre son action.
## La sanction, elle, attend la fin de l'action. Vide : aucune faute en cours.
var fa := {}
var dues: Array = [] ## sanctions reportées : [fautif, niveau]

func _relever_faute(h: Joueur, o: Joueur, sept: bool, niveau: int) -> void:
	Chocs.faute(self, h, o, niveau)
	if fa.is_empty():
		fa = {o = o.id, h = h.id, team = h.team, t = 0.0, tenu = 0.0, libre = 0.0, sept = sept, niv = niveau, x = h.x, z = h.z, tir = false, cause = [h.id, t]}
		evt("faute-relevee", o.team, o.id)
	else: # deuxième faute sur la même action : la plus grave l'emporte
		fa.sept = fa.sept or sept; fa.t = 0.0
		if niveau > fa.niv:
			fa.niv = niveau; fa.o = o.id; fa.cause = [h.id, t]

## Suit la faute relevée. Vrai si l'arbitre vient de siffler.
func _avantage(h: Joueur) -> bool:
	if fa.is_empty():
		return false
	fa.t += DT
	var q := p[fa.h]
	if b.etat == B_FILET:
		return false
	if fa.niv > 1 and not fa.sept and not fa.tir and fa.t > 0.15 and h != null and h.act != Joueur.TIR and not (h.team == fa.team and occasion_manifeste(h)):
		_siffler_faute() # règle 13.2 : sanction personnelle, sans occasion à laisser jouer : il interrompt tout de suite
		return true
	if h == q:
		if q.act == Joueur.TIR:
			fa.tir = true
			return false
		fa.tenu = fa.tenu + DT if q.contact > 0.0 and q.vitesse() < 1.9 and q.act == 0 else maxf(0.0, fa.tenu - DT * 0.5)
		if fa.tenu > REGLAGE.ceinture: # il est ceinturé et ne peut plus jouer
			_siffler_faute()
			return true
		if fa.t > 1.5: # il s'est dégagé
			_clore_avantage()
	elif h != null:
		if h.team == fa.team or fa.tir and not fa.sept: # le ballon a circulé, ou le tir est parti
			_clore_avantage()
		else: # ballon perdu à cause de la faute, ou tireur déséquilibré qui manque son occasion
			_siffler_faute()
			return true
	elif b.kind == K_TIR:
		fa.tir = true
		if not fa.sept:
			_clore_avantage()
	elif b.etat == B_LIBRE:
		fa.libre += DT
		if fa.libre > (0.05 if fa.tir else 0.35):
			_siffler_faute()
			return true
	return false

func _siffler_faute() -> void:
	var f := fa
	fa = {}
	var o := p[f.o]
	evt("faute", o.team, o.id)
	cause = f.cause
	var s := sanction(o, f.niv) if f.niv > 0 else ""
	if f.sept:
		dire("Jet de 7 m" + (" — " + s if s else ""), 2.6); reprise("7m", f.team, 0.0, 0.0)
	else:
		jet_franc(f.team, f.x, f.z, ("Grosse faute" if f.niv > 1 else "Faute") + (" (" + s + ")" if s else ""))

## L'équipe a joué son avantage : pas de jet, mais la sanction reste due au prochain arrêt.
func _clore_avantage() -> void:
	evt("avantage", fa.team, fa.h)
	if fa.niv > 0:
		dues.append([fa.o, fa.niv, fa.cause]); dire("Avantage", 1.0)
		if fa.team == att: JeuPassif.effacer(self) # le carton viendra : l'avertissement tombe déjà
	fa = {}

func _contacts(h: Joueur) -> bool:
	var d: float = dir[h.team]
	var gx := d * DL - h.x
	var gz := -h.z
	var gl := maxf(0.01, d2(gx, gz))
	for r in range(1, 7):
		var o := p[(1 - h.team) * 7 + r]
		if o.off:
			continue
		var rx := o.x - h.x
		var rz := o.z - h.z
		var dd := d2(rx, rz)
		if dd > 0.98 or not (commandes[o.ctrl].tir if o.ctrl >= 0 else o.ai_mode == 1):
			continue
		var devant := (rx * gx + rz * gz) / (dd * gl + 1e-6) > 0.2
		var zd := Terrain.zone_dist(u_de(h.x, d), h.z)
		h.contact = 0.25
		if h.act == Joueur.TIR and h.y > 0.05:
			if not devant and o.foul_cd <= 0.0 and (o.ctrl >= 0 or rnd() < 0.05):
				o.foul_cd = 1.7; evt("faute-tireur", o.team, o.id)
				_relever_faute(h, o, true, 2)
			continue
		if o.foul_cd > 0.0 or not entr.is_empty():
			continue
		o.foul_cd = 1.7
		if rnd() < (0.15 if devant else 0.4):
			var grosse: bool = not devant and h.vitesse() > REGLAGE.grosse # règle 8.4 : par derrière ou de côté, sur un joueur lancé
			if grosse: evt("grosse-faute", o.team, o.id)
			_relever_faute(h, o, not devant and zd < 8.6, 2 if grosse else 1 if not devant and zd < 8.6 or rnd() < 0.2 else 0)
			continue
		if h.drib and devant and rnd() < 0.25:
			b.etat = B_LIBRE; b.porteur = -1; b.kind = K_RIEN; b.libre_t = 0.0; b.vx = rx / dd * 3.0; b.vz = rz / dd * 3.0; b.vy = 1.0
			b.last_team = o.team; b.last_p = o.id; h.drib = false; evt("ballon-vole", o.team, o.id)
			return true
		Chocs.frapper(self, h, o, Chocs.LEGER)
	return false

## Règle 6.2 b et c : un défenseur qui défend depuis sa surface donne un jet franc, ou un jet de 7 m s'il empêche une occasion manifeste.
func _defense_en_zone(h: Joueur) -> bool:
	var d: float = dir[h.team]
	for r in range(1, 7):
		var o := p[(1 - h.team) * 7 + r]
		if o.off or o.y > 0.02 or Terrain.zone_dist(u_de(o.x, d), o.z) > Terrain.R6 - 0.1 or d2(h.x - o.x, h.z - o.z) > 1.6:
			o.zone_t = 0.0
			continue
		o.zone_t += DT
		if o.zone_t < 0.25:
			continue
		o.zone_t = 0.0; evt("defense-en-zone", o.team, o.id)
		if occasion_manifeste(h):
			dire("Défense en zone — jet de 7 m", 2.6); reprise("7m", h.team, 0.0, 0.0)
		else:
			jet_franc(h.team, h.x, h.z, "Défense en zone")
		return true
	return false

## Occasion manifeste de but : à moins de 8 m, sans autre défenseur hors de la surface entre le porteur et le but.
func occasion_manifeste(h: Joueur) -> bool:
	var d: float = dir[h.team]
	if Terrain.zone_dist(u_de(h.x, d), h.z) > 8.0:
		return false
	var gx := d * DL - h.x
	var gz := -h.z
	var gl := maxf(0.01, d2(gx, gz))
	for r in range(1, 7):
		var o := p[(1 - h.team) * 7 + r]
		if o.off or Terrain.zone_dist(u_de(o.x, d), o.z) < Terrain.R6:
			continue
		var rx := o.x - h.x
		var rz := o.z - h.z
		var av := (rx * gx + rz * gz) / gl
		if av > 0.0 and absf(rx * gz - rz * gx) / gl < 1.0:
			return false
	return true

# ---------- pas de simulation
func _ia_arret() -> void: pass
func _precision(_q: Joueur) -> float: return 1.0
func _plongeon_choisi(_k: Joueur, _q: Joueur) -> bool: return false
func _ia_jeu() -> void: pass
func _ia_arbitres() -> void: pass
func preparer_entrainement() -> void: pass

func pas() -> void:
	if phase != Phase.JEU:
		for c in commandes: c.oublier_gestes()
	t += DT
	if arret_t > 0.0:
		arret_t -= DT
		if arret_t <= 0.0 and b.etat != B_FILET and phase == Phase.JEU:
			dire("Arrêt du gardien !", 1.6); ferveur = maxf(ferveur, 0.5)
	msg_t = maxf(0.0, msg_t - DT); ferveur = maxf(0.0, ferveur - DT * 0.25)
	if entr.is_empty() and (phase == Phase.JEU or phase == Phase.ARRET and not chrono_arrete and not rs.tmo):
		clock += DT
		# règles 2.4 et 2.5 : un jet franc ou un jet de 7 m accordé avant le signal de fin est exécuté
		var du := coup_jete or phase == Phase.ARRET and (rs.type == "jf" or rs.type == "7m") or p[maxi(b.porteur, 0)].act == Joueur.TIR and b.etat == B_TENU
		if clock >= half_len * (half + 1) and du:
			clock = half_len * (half + 1)
		elif clock >= half_len * (half + 1) and b.kind != K_TIR:
			if half == 0:
				half = 1; att = -1; chrono_arrete = true; tmo_mt = [0, 0]; dir = [-1.0, 1.0]; evt("mi-temps", -1)
				placer_equipes(); poser_au_centre(); poss = 0; reprise("eng", 1, 0.0, 0.0); dire("Mi-temps", 3.0)
			else:
				phase = Phase.FIN; dire("Fin du match", 5.0); evt("fin", -1)
				return
	if phase == Phase.ARRET:
		if proces.is_empty(): rs.t += DT
		else: _suivre_proces()
		_ia_arret()
		_aller_au_ballon()
		_contourner_joueurs()
		if proces.is_empty() and rs.t >= rs.wait and (rs.etape == RET_RENDU and rs.et > (3.0 if d2(p[rs.exec].x - rs.x, p[rs.exec].z - rs.z) < 0.2 else 6.0) and rs.type != "renvoi" and _gardien_au_but() or rs.t > rs.wait + 16.0 or _positions_regulieres()):
			_siffler_reprise()
	elif phase == Phase.JEU:
		_ia_jeu()
	_ia_arbitres()
	for q in p:
		if q.off: _exclu(q)
		_deplacer(q)
	_separer()
	for i in 16:
		var q := p[i]
		var tenu := b.etat == B_TENU and b.porteur == i or phase == Phase.ARRET and rs.etape == RET_RAMASSE and rs.qui == i
		if tenu or q.act != 0 or q.recv or q.stance > 0 or q.ch_t > 0.0 or q.ge_t > 0.0 or (q.role == 0 and i < 14):
			poser_mains(q, tenu)
	_ballon(phase == Phase.JEU)
	if phase == Phase.ARRET:
		_rendre_ballon()
	if phase == Phase.JEU:
		_regles()
	if b.etat != B_TENU:
		var a := b.w.length()
		if a > 0.01:
			b.q = (Quaternion(b.w / a, a * DT) * b.q).normalized()
	if not entr.is_empty() and entr.reset > 0.0:
		entr.reset -= DT
		if entr.reset <= 0.0:
			preparer_entrainement()

# ---------- ballon arrêté : le ballon revient à l'exécutant de main en main, sans jamais sauter d'un endroit à l'autre
## Après un but, et pour un renvoi, c'est le gardien qui va chercher le ballon et qui relance.
func _aller_au_ballon() -> void:
	var k := p[rs.team * 7]
	if rs.etape == RET_EN_MAIN and rs.qui == k.id and rs.type == "eng": # ressort du but avant de relancer
		_marcher_vers(k, -dir[rs.team] * 18.5, clampf(k.z, -1.2, 1.2), 4.6)
		return
	if rs.etape != RET_AU_SOL and rs.etape != RET_RAMASSE:
		return
	if rs.tmo and rs.t < rs.wait - 3.6 or b.etat == B_FILET and rs.t < 0.7: # temps mort, ou ballon encore au fond du filet
		return
	if hors_portee():
		rs.qui = -1
		if rs.type == "renvoi": # le gardien s'approche pour recevoir le ballon rendu par la tribune
			_marcher_vers(k, signf(k.x) * 21.4, clampf(b.z, 2.6, 8.0) if b.z >= 0.0 else clampf(b.z, -8.0, -2.6), 4.0)
			k.face = atan2(b.z - k.z, b.x - k.x); k.face_on = d2(k.tx - k.x, k.tz - k.z) < 1.5
		return
	if rs.etape == RET_AU_SOL and rs.qui >= 0 and (p[rs.qui].role != 0 and Terrain.zone_dist(DL - absf(b.x), b.z) < Terrain.R6 + 0.3 or p[rs.qui].off):
		rs.qui = -1 # le ballon a roulé dans une surface : c'est l'affaire du gardien
	elif rs.etape == RET_AU_SOL and rs.qui >= 0 and rs.qui != k.id and p[rs.qui].role == 0 and b.etat != B_FILET and Terrain.zone_dist(DL - absf(b.x), b.z) > Terrain.R6 + 1.5:
		rs.qui = -1 # il en est ressorti : le gardien ne quitte pas son but pour le suivre
	if rs.qui < 0:
		rs.qui = _qui_ramasse()
	if rs.etape == RET_AU_SOL:
		var q := p[rs.qui]
		var x := b.x
		var z := b.z
		if b.etat == B_FILET: # devant le filet, sans traverser les montants
			x = signf(b.x) * minf(absf(b.x), DL + 0.15); z = clampf(b.z, -1.2, 1.2)
		_marcher_vers(q, x, z, 5.0 if q.role == 0 else 4.2)
		var l := d2(b.x - q.x, b.z - q.z)
		q.face_on = l < 2.0; q.face = atan2(b.z - q.z, b.x - q.x) if l > 0.5 else q.yaw

## Un joueur arrêté par un autre sur son chemin passe à côté, au lieu de pousser.
func _contourner_joueurs() -> void:
	for i in 14:
		var q := p[i]
		if q.off or q.touch < 0 or q.act != 0:
			continue
		var o := p[q.touch]
		var v := Vector2(q.tx - q.x, q.tz - q.z)
		var c := Vector2(o.x - q.x, o.z - q.z)
		if v.length() > 0.35 and c.length() < 1.15 and v.normalized().dot(c.normalized()) > 0.25:
			var cote := Vector2(-c.y, c.x).normalized()
			if cote.dot(v) < 0.0 or absf(cote.dot(v)) < 0.15 and i & 1:
				cote = -cote
			q.tx = q.x + cote.x * 1.4 + v.x * 0.1; q.tz = q.z + cote.y * 1.4 + v.y * 0.1; q.tsp = maxf(q.tsp, 3.0)

func _qui_ramasse() -> int:
	var k := p[rs.team * 7]
	if d2(p[rs.exec].x - b.x, p[rs.exec].z - b.z) < 2.0:
		return rs.exec
	if b.etat == B_FILET or rs.type == "renvoi" and (Terrain.zone_dist(DL - absf(b.x), b.z) < 9.0 or absf(b.x) > DL) and b.x * k.x > 0.0:
		return k.id
	if Terrain.zone_dist(DL - absf(b.x), b.z) < Terrain.R6 + 0.3 and absf(b.x) < DL + 0.5: # dans une surface : seul son gardien y entre
		return k.id if b.x * k.x > 0.0 else (1 - rs.team) * 7
	var bd := 1e9
	var best := rs.exec
	for i in 14: # le plus proche, de préférence dans l'équipe qui va jouer le ballon
		var q := p[i]
		var d := d2(q.x - b.x, q.z - b.z) * (1.0 if q.team == rs.team else 1.5) + (12.0 if q.role == 0 else 0.0)
		if not q.off and d < bd:
			bd = d; best = i
	return best

## Marche vers un point en contournant la cage.
func _marcher_vers(q: Joueur, x: float, z: float, v: float) -> void:
	var c := contourner_but(Vector2(q.x, q.z), Vector2(x, z))
	q.tx = c.x; q.tz = c.y; q.tsp = v; q.stance = 0; q.face_on = false

static func contourner_but(de: Vector2, vers: Vector2) -> Vector2:
	var s := signf(de.x if absf(de.x) > absf(vers.x) else vers.x)
	var a := Vector2(de.x * s, de.y)
	var c := Vector2(vers.x * s, vers.y)
	if maxf(a.x, c.x) < 19.9:
		return vers
	var dans := a.x > 19.9 and a.x < 20.5 and absf(a.y) < 1.5
	if c.x < 20.3 and absf(c.y) < 1.4: # vers l'entrée du but
		return vers if dans or absf(a.y) < 1.4 or a.x < 19.0 else Vector2(s * 19.5, c.y)
	if dans:
		return Vector2(s * 19.5, clampf(a.y, -1.2, 1.2))
	var coupe := false
	for i in 13:
		var m := a.lerp(c, i / 12.0)
		coupe = coupe or m.x > 19.9 and m.x < 21.2 and absf(m.y) < 1.85
	if not coupe:
		return vers
	var cote := signf(c.y) if absf(c.y) > 0.3 else signf(a.y) if absf(a.y) > 0.3 else 1.0
	var devant := Vector2(19.6, 2.2 * cote)
	var derriere := Vector2(21.4, 2.2 * cote)
	var but := devant if (a.x < 20.5) == (absf(a.y) < 2.05) else derriere
	if a.distance_to(but) < 0.3:
		but = derriere if but == devant else devant
	return Vector2(but.x * s, but.y)

func _rendre_ballon() -> void:
	var ex := p[rs.exec]
	rs.et += DT
	match rs.etape:
		RET_AU_SOL:
			if hors_portee():
				rs.dehors += DT
				# rendu par la tribune une fois immobile, quand celui qui le reçoit est prêt
				if rs.dehors > 1.1 and b.vx * b.vx + b.vz * b.vz < 1.0 and (rs.type != "renvoi" or absf(ex.x) > 20.6) or rs.dehors > 6.0:
					evt("rendu-tribune", rs.team, rs.type); _etape(RET_LANCE, 0.0)
			elif rs.qui >= 0 and p[rs.qui].act == 0 and p[rs.qui].ch_t <= 0.0 and p[rs.qui].y <= 0.02 and d2(p[rs.qui].x - b.x, p[rs.qui].z - b.z) < 0.95 and b.y < 2.0:
				var q := p[rs.qui]
				q.act = Joueur.RAMASSE; q.at = 0.0; q.ad = 0.62 if b.y < 0.7 else 0.3
				evt("ramasse-arret", q.team, q.id); _etape(RET_RAMASSE, q.ad)
		RET_RAMASSE: # les mains descendent, puis le ballon remonte avec elles
			var q := p[rs.qui]
			q.tx = q.x; q.tz = q.z
			_porter_vers(main_ballon(q), 0.0, 0.5)
			if rs.et >= rs.duree:
				b.etat = B_TENU; b.porteur = rs.qui; b.kind = K_RIEN; q.drib = false
				_etape(RET_RENDU if rs.qui == rs.exec else RET_EN_MAIN, 0.3)
		RET_EN_MAIN:
			var q := p[rs.qui]
			var l := maxf(0.01, d2(ex.x - q.x, ex.z - q.z))
			var pret := absf(q.x) < 19.3 and (l < 24.0 or rs.type != "eng" and rs.et > 0.5) if q.role == 0 else true # touche ou jet franc loin de lui : longue relance
			if pret and rs.et >= rs.duree and q.act == 0 and ex.act != Joueur.CHUTE: # pas de passe à un joueur encore à terre
				q.act = Joueur.PASSE; q.at = 0.0; q.ad = duree_passe(l); q.pass_to = ex.id; q.pdx = (ex.x - q.x) / l; q.pdz = (ex.z - q.z) / l; q.released = true
			elif q.act == Joueur.PASSE and q.at >= 0.6 * q.ad:
				if q.role == 0:
					evt("relance-gardien", q.team, rs.type)
				_etape(RET_LANCE, 0.0)
		RET_LANCE:
			_porter_vers(main_ballon(ex), G * rs.duree * rs.duree / 8.0)
			if rs.et >= rs.duree:
				b.etat = B_TENU; b.porteur = rs.exec; b.kind = K_RIEN; ex.drib = false; ex.recv = false; b.w = Vector3.ZERO
				_etape(RET_RENDU, 0.0)

func _etape(n: int, duree: float) -> void:
	rs.etape = n; rs.et = 0.0; rs.duree = duree; rs.de = Vector3(b.x, b.y, b.z)
	if n == RET_LANCE:
		var ex := p[rs.exec]
		rs.duree = clampf(d2(ex.x - b.x, ex.z - b.z) / 16.0, 0.3, 2.4); ex.recv = true
		b.w = Vector3(ex.x - b.x, 0, ex.z - b.z).normalized().cross(Vector3.UP) * -7.0
	if n == RET_LANCE or n == RET_RAMASSE:
		b.etat = B_LIBRE; b.porteur = -1; b.kind = K_RIEN

## Mène le ballon jusqu'à une main, même si elle bouge ; fleche : hauteur de la cloche ; debut : fraction du temps avant le départ.
func _porter_vers(m: Vector3, fleche: float, debut := 0.0) -> void:
	var a := clampf((rs.et / maxf(0.01, rs.duree) - debut) / (1.0 - debut), 0.0, 1.0)
	var c := rs.de.lerp(m, a) + Vector3.UP * 4.0 * fleche * a * (1.0 - a)
	b.x = c.x; b.y = maxf(br, c.y); b.z = c.z; b.vx = 0.0; b.vy = 0.0; b.vz = 0.0

## Règle 15.5 : l'arbitre ne siffle pas tant que les joueurs n'ont pas pris leur place.
func _positions_regulieres() -> bool:
	if rs.etape != RET_RENDU:
		return false
	var d: float = dir[rs.team]
	if rs.type == "renvoi": # règle 12.2 : depuis la surface de but
		return absf(p[rs.exec].x) < 18.3 and Terrain.zone_dist(DL - absf(p[rs.exec].x), p[rs.exec].z) < 5.4
	if d2(p[rs.exec].x - rs.x, p[rs.exec].z - rs.z) > 0.2 or not _gardien_au_but():
		return false
	for r in range(1, 7):
		var q := p[rs.team * 7 + r]
		if not q.off and q.id != rs.exec:
			if rs.type == "eng" and d * q.x > -0.15: # 10.3
				return false
			if (rs.type == "jf" or rs.type == "7m") and Terrain.zone_dist(u_de(q.x, d), q.z) < 9.05: # 13.7 et 14.7
				return false
		var o := p[(1 - rs.team) * 7 + r]
		if o.off:
			continue
		var ex := p[rs.exec]
		var a_but := Terrain.zone_dist(u_de(o.x, d), o.z)
		if rs.type == "7m":
			if a_but < 9.05 or d2(u_de(o.x, d) - 7.0, maxf(0.0, absf(o.z) - 0.5)) < 3.05: # 14.8
				return false
		elif a_but > 6.9 and d2(o.x - ex.x, o.z - ex.z) < 3.0: # 10.4, 11.5 et 13.8
			return false
	return true

## Jet de 7 m : le gardien d'en face est revenu dans son but.
func _gardien_au_but() -> bool:
	var k := p[(1 - rs.team) * 7]
	return rs.type != "7m" or k.off or d2(dir[rs.team] * DL - k.x, k.z) < 3.6

func _siffler_reprise() -> void:
	var e := p[rs.exec]
	if rs.etape != RET_RENDU:
		evt("ballon-en-retard", rs.team, rs.type)
	var ex := e.x if rs.type == "renvoi" else rs.x
	var ez := e.z if rs.type == "renvoi" else rs.z
	if d2(e.x - ex, e.z - ez) > 1.0:
		e.x = ex; e.z = ez; e.vx = 0.0; e.vz = 0.0
	if rs.type == "eng": # derrière la ligne médiane, quoi qu'il arrive
		var d: float = dir[rs.team]
		for r in range(1, 7):
			var q := p[rs.team * 7 + r]
			if q.id != rs.exec and d * q.x > -0.15:
				q.x = -d * 0.15
	e.y = 0.0; e.vy = 0.0; e.act = 0
	poss = -1; donner(e); e.zero_step = false; phase = Phase.JEU; coup_jete = true; chrono_arrete = false
	tm[e.team].st = PLACE if u_de(e.x, dir[e.team]) < 16.0 else MONTEE
	evt("renvoi-joue" if rs.type == "renvoi" else "sifflet", e.team, rs.type) # règle 12.2 : le renvoi se joue sans coup de sifflet
