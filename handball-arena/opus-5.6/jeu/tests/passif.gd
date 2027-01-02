extends Node
## Refus de jeu (sim/jeu_passif.gd) : temps d'attaque, bras levés, décompte des passes, coup de sifflet. godot --headless tests/passif.tscn -- [groupe]
## Groupes : regle (simulation seule), image (bandeau et bras affichés), match (une personne simulée joue de vrais matchs).
## Règles 7:11 et 7:12, interprétation n° 4 : livret de l'IHF, édition du 1er juillet 2025.
const PERSONNE := preload("res://tests/personne.gd")
const ARRIERES := [2, 3, 4, 3] ## le ballon va et vient entre les trois arrières
var s: Simulation
var c: Commande
var ko := 0
var tour := 0

func noter(nom: String, regle: String, ok: bool, detail := "") -> void:
	print("| Jeu passif : %s | %s | %s | %s |" % [nom, regle, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.is_empty() or a.has("regle"): _temps(); _bras(); _decompte(); _apres_la_quatrieme(); _contres(); _remises_a_zero(); _avantage(); _attente(); _entrainement()
	if a.is_empty() or a.has("image"): _bandeau(); _bras_affiche(false); _bras_affiche(true)
	if a.is_empty() or a.has("match"): _matchs()
	get_tree().quit(1 if ko else 0)

# ---------- mise en place
## Attaque placée des Hérons, dirigée par une personne qui ne fait que passer : elle ne tire jamais.
func attaque(mi_temps := 300.0) -> void:
	s = Simulation.new(); s.alea.seed = 7; c = Commande.new(); s.commandes = [c]; s.def_sys = [0, 0]
	s.debuter(7, mi_temps); s.entrainer("combo", 0)
	s.entr = {}; s.auto = false; s.tm[0].combo = {}; s.tm[0].etape = -1; s.ev.clear(); tour = 0
	for r in range(1, 7): s.p[7 + r].ai_cd = 1e6 # la défense reste chez elle : rien ne coupe l'attaque
func a_eu(code: String) -> bool:
	return s.ev.any(func(e: Dictionary) -> bool: return e.c == code)
func pas(n := 1) -> void:
	for i in n: s.pas()
## Passe au suivant dès que possible, sans jamais être pris par les trois secondes.
func passer() -> void:
	var h := s.porteur()
	if h == null or h.team != 0 or s.phase != Regles.Phase.JEU: return
	h.hold_t = minf(h.hold_t, 1.0)
	if h.act != 0 or h.hold_t < 0.25: return
	while ARRIERES[tour % 4] == h.id: tour += 1
	s.lancer_passe(h, s.p[ARRIERES[tour % 4]]); tour += 1
## Fait tourner le ballon jusqu'à cet évènement ; renvoie le temps de jeu effectif écoulé, -1 s'il ne vient pas.
func tourner_jusqu_a(code: String, delai := 90.0) -> float:
	var jeu := 0.0; var t0 := s.t
	while s.t - t0 < delai:
		passer(); s.pas(); jeu += Regles.DT if s.phase == Regles.Phase.JEU else 0.0
		if a_eu(code): return jeu
	return -1.0
## Averti, avec ce nombre de passes déjà comptées et le ballon en main.
func averti(passes := 0) -> bool:
	attaque(); tourner_jusqu_a("avertissement-passif")
	return s.passif and compter(passes)
func compter(passes: int) -> bool:
	for i in 1200:
		if s.passif_n >= passes and s.porteur() != null and s.porteur().act == 0 and s.phase == Regles.Phase.JEU: return s.passif_n == passes and s.passif
		passer(); s.pas()
	return false
func bras(i: int) -> bool:
	return s.p[14 + i].sig == Regles.PASSIF
## Le ballon quitte le porteur et touche un défenseur de champ, puis revient : tir ou passe contrés.
func contrer(tir: bool) -> void:
	var h := s.porteur(); var o := s.p[10]; var r := s.p[1]
	for i in range(2, 6): # le plus loin : le ballon vole assez longtemps pour être touché
		if s.d2(s.p[i].x - h.x, s.p[i].z - h.z) > s.d2(r.x - h.x, r.z - h.z): r = s.p[i]
	s.lancer_tir(h, Gestes.APPUI, 1.0, 0.0, 0.9) if tir else s.lancer_passe(h, r)
	for i in 120:
		if s.b.etat == Regles.B_VOL: break
		s.pas()
	for i in 60:
		if s.b.etat == Regles.B_LIBRE or s.b.etat == Regles.B_TENU: break
		o.x = s.b.x; o.z = s.b.z; o.tx = o.x; o.tz = o.z # sur la trajectoire
		s.pas()
## Le ballon libre roule dans les pieds d'un attaquant, loin de tout défenseur.
func rendre(q: Joueur) -> void:
	for i in 180:
		if s.porteur() == q: return
		if s.b.etat == Regles.B_LIBRE: s.b.x = q.x + 0.3; s.b.z = q.z; s.b.y = s.br; s.b.vx = 0.0; s.b.vz = 0.0; s.b.vy = 0.0
		s.pas()

# ---------- règle
func _temps() -> void:
	var t := []
	for mt in [120.0, 300.0, 600.0, 1800.0]: attaque(mt); t.append(tourner_jusqu_a("avertissement-passif"))
	noter("temps d'attaque adapté à la durée du match", "7:11 et demande", t[0] >= 10.0 and t[0] <= 15.0 and t[1] > t[0] + 1.0 and t[2] > t[1] + 1.0 and t[3] > t[2] + 2.0 and t[3] >= 22.0 and t[3] <= 40.0, "avertissement après %.1f s en 2 × 2 min, %.1f s en 2 × 5, %.1f s en 2 × 10, %.1f s en 2 × 30" % t)
	# un jet franc ne fait pas repartir le temps de zéro : il laisse de quoi se réorganiser, pas davantage
	attaque(1800.0); var t0 := 0.0
	while t0 < t[3] - 1.5: passer(); s.pas(); t0 += Regles.DT if s.phase == Regles.Phase.JEU else 0.0
	s.jet_franc(0, s.b.x, s.b.z, "Faute"); var reste := tourner_jusqu_a("avertissement-passif", 60.0)
	noter("après un jet franc, une construction plus courte", "interprétation 4, tableau 1", reste >= 4.0 and reste < t[3] * 0.5, "avertissement %.1f s après la reprise, au lieu de %.1f s pour une nouvelle attaque" % [reste, t[3]])

## Les deux arbitres lèvent le bras, le gardent, font leurs autres gestes et se déplacent.
func _bras() -> void:
	averti(); var n := 0; var leves := [0, 0]; var bouge := 0.0; var x := s.p[14].x
	for i in 600: # dix secondes
		s.passif_n = 0; s.passif_t = minf(s.passif_t, 2.0)
		passer(); s.pas(); n += 1
		for k in 2: leves[k] += int(bras(k))
	noter("les deux arbitres gardent le bras levé", "interprétation 4 B, geste n° 17", s.passif and leves[0] >= n - 2 and leves[1] >= n - 30, "levé %.1f s et %.1f s sur %.1f s" % [leves[0] * Regles.DT, leves[1] * Regles.DT, n * Regles.DT])
	s.jet_franc(0, s.b.x, s.b.z, "Faute"); var sens := 0; var retour := false
	for i in 150: s.pas(); sens += int(s.p[14].sig in [Regles.DIRECTION, Regles.DIRECTION_G] or s.p[15].sig in [Regles.DIRECTION, Regles.DIRECTION_G])
	retour = bras(0) and bras(1)
	noter("pendant l'avertissement, il montre un jet franc puis relève le bras", "interprétation 4 B et D", sens > 60 and retour, "sens du jeu montré %.1f s" % (sens * Regles.DT))
	averti(); pas(2); s.p[14].x = -12.0; var tenu := true # loin de sa place : il court la rejoindre
	for i in 150: s.passif_n = 0; passer(); s.pas(); bouge = maxf(bouge, s.p[14].vitesse()); tenu = tenu and bras(0)
	noter("il court le bras levé", "demande", tenu and bouge > 2.5, "jusqu'à %.1f m/s" % bouge)

func _decompte() -> void:
	var suite := []; var textes := []; var ui: Node = null; var ok := averti(); var t0 := s.t; var leve := true
	var avant := s.ev.filter(func(e: Dictionary) -> bool: return e.c == "reception").size()
	while ok and not a_eu("jeu-passif") and s.t - t0 < 30.0:
		if suite.is_empty() or suite[-1] != s.passif_n: suite.append(s.passif_n)
		passer(); s.pas()
		if not a_eu("jeu-passif") and s.t - t0 > 0.5: leve = leve and bras(0) and bras(1)
	var recues := s.ev.filter(func(e: Dictionary) -> bool: return e.c == "reception").size() - avant
	var ou := Vector2(s.b.x, s.b.z); var point := Vector2(s.rs.x, s.rs.z)
	noter("quatre passes, sifflé quand la cinquième est reçue", "7:12", suite == [0, 1, 2, 3, 4] and recues == 5 and s.rs.type == "jf" and s.rs.team == 1, "passes comptées : %s ; jet franc pour %s" % [suite, s.nom_equipe(s.rs.team)])
	noter("le bras reste levé jusqu'au coup de sifflet", "interprétation 4 B", leve and not s.passif)
	noter("le jet franc se joue où était le ballon", "13:6 et 7:11", ou.distance_to(point) < 1.5, "à %.1f m" % ou.distance_to(point))
	var gestes := []
	for i in 180:
		s.pas()
		for k in 2:
			var g: int = s.p[14 + k].sig
			if g != 0 and (gestes.is_empty() or gestes[-1] != g): gestes.append(g)
	noter("sifflé : il montre le sens du jeu, puis les avant-bras croisés", "gestes n° 9 et 11", gestes.size() == 2 and gestes[0] in [Regles.DIRECTION, Regles.DIRECTION_G] and gestes[1] > Regles.ROUGE_TABLE, "gestes : %s" % [gestes])
	noter("sifflé : l'annonce le dit", "demande", "assif" in s.msg, s.msg)

## Jet franc ou touche après la quatrième passe : une passe de plus. Avant, le décompte continue.
func _apres_la_quatrieme() -> void:
	for cas in [["jf", 2, 2], ["jf", 4, 3], ["touche", 4, 3]]:
		var ok := averti(cas[1])
		if cas[0] == "jf": s.jet_franc(0, s.b.x, s.b.z, "Faute")
		else: s.reprise("touche", 0, s.b.x, 9.95)
		for i in 900:
			s.pas()
			if s.phase == Regles.Phase.JEU: break
		noter("%s après %d passes" % ["jet franc" if cas[0] == "jf" else "touche", cas[1]], "interprétation 4 D", ok and s.passif and s.passif_n == cas[2], "encore %d passe%s à la reprise" % [4 - s.passif_n, "s" if 4 - s.passif_n > 1 else ""] if s.passif else "l'avertissement a disparu")

func _contres() -> void:
	for cas in [[true, 1, 2, "tir contré qui revient à l'attaque : il compte pour une passe"], [false, 1, 2, "passe contrée qui revient à l'attaque : elle compte"], [true, 4, 3, "tir contré après la quatrième passe : une passe de plus"]]:
		var ok := false; var libre := false
		for g in 12: # le défenseur bloque le ballon ou ne fait que le toucher, au hasard : on rejoue jusqu'à ce qu'il le touche
			ok = averti(cas[1]); s.alea.seed = g; contrer(cas[0]); libre = s.b.etat == Regles.B_LIBRE and s.b.last_team == 1
			if libre: break
		rendre(s.p[3])
		noter(cas[3], "interprétation 4 D", ok and libre and s.passif and s.passif_n == cas[2], "%d comptée%s avant, %d après" % [cas[1], "s" if cas[1] > 1 else "", s.passif_n])
	var ok := averti(1); contrer(true); s.b.x = 5.0; s.b.z = 9.9; s.b.vz = 9.0; s.b.vx = 0.0; pas(20)
	noter("tir contré sorti en touche : il ne compte pas", "interprétation 4 D", ok and s.rs.type == "touche" and s.rs.team == 0 and s.passif and s.passif_n == 1, "%s, %d comptée" % [s.rs.type, s.passif_n])

## Ce qui annule l'avertissement, et seulement cela.
func _remises_a_zero() -> void:
	var mal := []; var bien := []
	for cas in ["arrêt du gardien", "montant", "sanction d'un défenseur", "but", "ballon perdu", "jet de 7 m"]:
		if not averti(2): mal.append(cas + " : pas averti"); continue
		match cas:
			"arrêt du gardien": s.b.etat = Regles.B_VOL; s.b.porteur = -1; s.b.kind = Regles.K_TIR; s.b.tireur = 3; s.b.last_team = 0; s.b.x = s.p[7].x - 1.0; s.b.y = 1.3; s.b.z = s.p[7].z; s.b.vx = 24.0; s.b.vy = 0.0; s.b.vz = 0.0; s.b.vol = 0.3; s.b.hit_cd = 0.0; pas(8)
			"montant": s.p[7].x = 5.0; s.b.etat = Regles.B_VOL; s.b.porteur = -1; s.b.kind = Regles.K_TIR; s.b.tireur = 3; s.b.last_team = 0; s.b.x = 19.0; s.b.y = 1.0; s.b.z = 1.55; s.b.vx = 20.0; s.b.vy = 0.0; s.b.vz = 0.0; pas(6)
			"sanction d'un défenseur": s.sanction(s.p[10], 2); s.jet_franc(0, s.b.x, s.b.z, "Faute")
			"but": s._but(1.0)
			"ballon perdu": s.donner(s.p[10])
			"jet de 7 m": s.reprise("7m", 0, 0.0, 0.0)
		pas(2)
		if s.passif or bras(0) or bras(1) or s.passif_n != 0: mal.append(cas)
		else: bien.append(cas)
	noter("ce qui annule l'avertissement : les bras redescendent", "interprétation 4 B", mal.is_empty(), "toujours averti après : " + ", ".join(mal) if not mal.is_empty() else ", ".join(bien))
	# ballon repoussé par le gardien et repris : une construction entière, pas ce qui restait
	attaque(120.0); var plein := tourner_jusqu_a("avertissement-passif"); averti(3); s._but(1.0)
	attaque(120.0); tourner_jusqu_a("rien", plein * 0.7); s.sanction(s.p[10], 1); var t := tourner_jusqu_a("avertissement-passif")
	noter("défenseur sanctionné : le temps d'attaque repart en entier", "interprétation 4 B, tableau 1", absf(t - plein) < 1.5, "%.1f s au lieu de %.1f s" % [t, plein])

## Faute de la défense pendant l'avertissement : l'arbitre laisse jouer, mais le décompte ne doit pas se retourner contre l'équipe qui l'a subie.
func _avantage() -> void:
	var ok := averti(2); var h := s.porteur(); s._relever_faute(h, s.p[10], false, 1) # le ballon circule : l'avantage est joué, le carton attend
	for i in 240:
		if not s.dues.is_empty() or s.phase != Regles.Phase.JEU: break
		passer(); s.pas()
	noter("avantage joué, carton à venir pour un défenseur : l'avertissement est annulé", "13:2 et interprétation 4 B", ok and not s.dues.is_empty() and not s.passif and s.phase == Regles.Phase.JEU, "sanction reportée : %s ; encore averti : %s" % ["oui" if not s.dues.is_empty() else "non", "oui" if s.passif else "non"])
	for niveau in [0, 1]:
		ok = averti(4)
		for i in 120:
			if s.b.etat == Regles.B_VOL: break
			passer(); s.pas()
		ok = ok and s.b.etat == Regles.B_VOL; s._relever_faute(s.p[s.b.last_p], s.p[10], false, niveau) # passeur bousculé au lâcher de la cinquième passe
		for i in 120:
			if s.phase != Regles.Phase.JEU: break
			s.pas()
		noter("faute %s sur la cinquième passe : jet franc pour l'attaque" % ("avec carton" if niveau else "simple"), "13:2", ok and s.rs.type == "jf" and s.rs.team == 0 and not a_eu("jeu-passif") and s.passif == (niveau == 0), "jet franc pour %s%s" % [s.nom_equipe(s.rs.team), ", encore %d passe" % JeuPassif.reste(s) if s.passif else ", avertissement annulé"])

## Averti, garder le ballon en dribblant ne permet pas d'attendre.
func _attente() -> void:
	var ok := averti(1); var t0 := s.t
	while ok and not a_eu("jeu-passif") and s.t - t0 < 40.0:
		var h := s.porteur()
		if h != null: h.hold_t = minf(h.hold_t, 1.0); h.steps = 0
		s.pas()
	noter("averti, il garde le ballon sans rien tenter : sifflé", "7:12", ok and a_eu("jeu-passif") and s.t - t0 > 6.0, "après %.1f s" % (s.t - t0))

func _entrainement() -> void:
	s = Simulation.new(); c = Commande.new(); s.commandes = [c]; s.debuter(7, 120.0); s.entrainer("combo", 0); var n := 0
	for i in 60 * 60: s.passif_t = maxf(s.passif_t, 60.0); s.pas(); n += int(s.passif or s.p[14].sig == Regles.PASSIF)
	noter("jamais à l'entraînement", "demande", n == 0, "une minute d'exercices")

# ---------- image
func _ouvrir(femmes: bool) -> Node3D:
	var jeu: Node3D = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false); jeu.duels = false
	for i in 10: jeu._image(Regles.DT)
	jeu.arrivee.permise = false
	for k in jeu.real.chances: jeu.real.chances[k] = 0.0
	jeu.jouer(false, 300.0, 7, femmes)
	s = jeu.s; c = s.commandes[0]
	s.entrainer("combo", 0); s.entr = {}; s.auto = false; s.tm[0].combo = {}; s.tm[0].etape = -1; tour = 0
	for r in range(1, 7): s.p[7 + r].ai_cd = 1e6
	return jeu
func _montrer(jeu: Node3D) -> void:
	jeu.avant = jeu.apres; s.pas(); jeu.apres = Instantane.prendre(s); s.sons.clear(); jeu.acc = Regles.DT; jeu._afficher(Regles.DT); jeu.acc = 0.0; jeu.ui.maj(Regles.DT)

func _bandeau() -> void:
	for femmes in [false, true]:
		var jeu := _ouvrir(femmes); var vus := []; var cache: bool = not jeu.ui.l_passif.visible; var t0 := s.t
		while not a_eu("jeu-passif") and s.t - t0 < 90.0:
			passer(); _montrer(jeu)
			var l: Label = jeu.ui.l_passif.get_child(0)
			if jeu.ui.l_passif.visible and (vus.is_empty() or vus[-1] != l.text): vus.append(l.text)
		_montrer(jeu)
		var voulus := ["JEU PASSIF — 4 passes", "JEU PASSIF — 3 passes", "JEU PASSIF — 2 passes", "JEU PASSIF — 1 passe", "JEU PASSIF — 0 passe, il faut tirer"]
		noter("le bandeau compte les passes (%s)" % ("femmes" if femmes else "hommes"), "demande", cache and vus == voulus and not jeu.ui.l_passif.visible, " ; ".join(vus))
		jeu.free()

## Le bras de l'arbitre tel qu'il s'affiche : il monte d'un trait, reste au-dessus de la tête en courant comme à l'arrêt, sans à-coup ; l'autre bras vit sa vie.
func _bras_affiche(femmes: bool) -> void:
	var jeu := _ouvrir(femmes); var g: Personnage = jeu.gens[14]; var t0 := s.t
	while not s.passif and s.t - t0 < 60.0: passer(); _montrer(jeu)
	var main := func(nom: String) -> Vector3: return g.sk.get_bone_global_pose(g.b[nom]).origin
	s.p[14].x = -14.0; _montrer(jeu)
	var bas := INF; var haut := -INF; var saut := 0.0; var av: Vector3 = main.call("R Hand"); var ava := Vector3.ZERO; var gmin := INF; var gmax := -INF; var course := 0.0; var monte := -1.0
	for i in 60 * 7:
		s.passif_n = 0; s.passif_t = minf(s.passif_t, 2.0); passer(); _montrer(jeu)
		var m: Vector3 = main.call("R Hand"); var tete: Vector3 = main.call("Head"); var gauche: Vector3 = main.call("L Hand")
		var v := (m - av) / Regles.DT; av = m
		if i > 1: saut = maxf(saut, (v - ava).length())
		ava = v
		if monte < 0.0 and m.y > tete.y: monte = i * Regles.DT
		if i > 60: bas = minf(bas, m.y - tete.y); haut = maxf(haut, m.y - tete.y)
		if s.p[14].vitesse() > 2.5: gmin = minf(gmin, gauche.z); gmax = maxf(gmax, gauche.z); course += Regles.DT
	var qui := "femmes" if femmes else "hommes"
	noter("bras levé affiché, main au-dessus de la tête (%s)" % qui, "geste n° 17", bas > 0.02 and haut < 0.60 and monte >= 0.2 and monte < 0.7, "levé en %.2f s, puis main de %.0f à %.0f cm au-dessus de la base du crâne" % [monte, bas * 100, haut * 100])
	noter("bras levé sans à-coup (%s)" % qui, "affichage", saut < 1.0, "la vitesse de la main change de %.2f m/s au plus d'une image à l'autre" % saut)
	noter("en courant, l'autre bras continue de balancer (%s)" % qui, "affichage", course > 1.0 and gmax - gmin > 0.15, "%.0f cm d'avant en arrière, pendant %.1f s de course" % [(gmax - gmin) * 100, course])
	jeu.free()

# ---------- match
## La règle se voit de temps en temps, sans devenir la fin normale d'une attaque.
func _matchs() -> void:
	for cas in [[120.0, 12], [300.0, 4]]:
		var avertis := 0; var siffles := 0; var attaques := 0; var vus := 0
		for g in cas[1]:
			s = Simulation.new(); c = Commande.new(); c.aide = true; s.commandes = [c]; s.def_sys = [[0, 2], [2, 2], [0, 0], [1, 2]][g % 4]; s.debuter(g + 1, cas[0]); var per = PERSONNE.new(g + 1); var att := -1; var ici := 0
			while s.phase != Regles.Phase.FIN:
				per.jouer(s, c); s.pas()
				if s.att != att: att = s.att; attaques += 1
			for e in s.ev: ici += int(e.c == "avertissement-passif"); siffles += int(e.c == "jeu-passif")
			avertis += ici; vus += int(ici > 0)
		noter("on le voit de temps en temps en 2 × %d min" % int(cas[0] / 60.0), "demande", avertis >= cas[1] * 0.3 and avertis < attaques * 0.12 and siffles < attaques * 0.05, "%d avertissements et %d coups de sifflet pour %d attaques ; au moins un dans %d matchs sur %d" % [avertis, siffles, attaques, vus, cas[1]])
