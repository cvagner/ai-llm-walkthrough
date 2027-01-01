extends SceneTree
## Tests des règles : godot --headless --script tests/regles.gd [-- groupe]
## Groupes, indépendants les uns des autres : dribble surface jets engagement ballon sanctions montrer avantage jeu relance corps rythme arbitres duels appels reussite0 reussite1 reussite2 (tests/lancer.sh les lance en parallèle).
## Une situation par règle ; les numéros renvoient au livret de l'arbitrage FFHandball.

const ARG := Terrain.ARG
const DC := Terrain.DC
var s: Simulation
var c: Commande
var lignes: Array[Array] = []

func noter(nom: String, regle: String, ok: bool, detail := "") -> void:
	lignes.append([nom, regle, ok, detail])
func a_eu(code: String) -> bool:
	return s.ev.any(func(e): return e.c == code)
func premier(code: String) -> Dictionary:
	for e in s.ev:
		if e.c == code:
			return e
	return {}
func courir(n: int, f := Callable()) -> void:
	for k in n:
		if f.is_valid() and f.call() == false:
			return
		s.pas()
func neuf(graine := 7) -> void:
	s = Simulation.new(); s.alea.seed = graine
	c = Commande.new(); s.commandes = [c]
## Attaque placée des Hérons, ballon au demi-centre, sans combinaison.
func place(personne: bool, graine := 7) -> void:
	neuf(graine)
	s.entrainer("combo", 0)
	s.entr = {}; s.auto = not personne; s.tm[0].combo = {}; s.tm[0].etape = -1; s.tm[0].passes = 0; s.ev.clear()
func match_auto(graine: int, mt: float) -> void:
	neuf(graine); s.auto = true; s.def_sys = [2, 2]; s.debuter(graine, mt)
func rep(type: String) -> int:
	return premier("reprise:" + type).get("team", -1)

func _vis_a_vis(q: Joueur) -> Joueur:
	s.adversaire_proche(q)
	return s._proche

func _init() -> void:
	var groupes := {dribble = _pas_et_dribble, surface = _surface, jets = _jets, engagement = _engagement, ballon = _ballon, sanctions = _sanctions, montrer = _montrer_sanction, avantage = _avantage, jeu = _jeu, relance = _relance, arbitres = _arbitres, corps = _corps, rythme = _rythme, duels = _duels, appels = _appels,
		reussite0 = _reussite.bind(0), reussite1 = _reussite.bind(1), reussite2 = _reussite.bind(2)}
	var a := OS.get_cmdline_user_args()
	for g in groupes:
		if a.is_empty() or a.has(g):
			groupes[g].call()
	var ko := 0
	for l in lignes:
		if not l[2]:
			ko += 1
		print("| %s | %s | %s | %s |" % [l[0], l[1], "réussi" if l[2] else "**ÉCHEC**", l[3]])
	quit(1 if ko else 0)

## Arbitres : l'un confirme le but sur place, puis les deux rejoignent leur place sans tournoyer ni courir de travers.
func _arbitres() -> void:
	var buts := 0; var gestes := 0; var bouge := 0.0; var travers := 0.0; var tour := 0.0; var duree := 0.0
	for g in [1, 2]:
		match_auto(g, 300.0)
		var total := 0; var yaw := [s.p[14].yaw, s.p[15].yaw]; var sous := -1.0; var vu := false
		while s.t < 200.0:
			s.pas()
			if s.score[0] + s.score[1] > total and s.phase == Regles.Phase.ARRET:
				total = s.score[0] + s.score[1]; sous = s.t; vu = false
				buts += int(s.t < 185.0) # avec une sanction, il la montre d'abord
			for i in 2:
				var a := s.p[14 + i]; var v := Vector2(a.vx, a.vz)
				if a.sig == Regles.BUT:
					if not vu and a.x * s.filet.x > 0.0: gestes += int(sous < 185.0); vu = true; sous = maxf(sous, s.t - 0.01)
					if s.t - sous > 0.5: bouge = maxf(bouge, v.length())
				tour += absf(angle_difference(yaw[i], a.yaw)); yaw[i] = a.yaw; duree += Regles.DT
				if v.length() > 1.8 and s.proces.is_empty() and absf(angle_difference(a.yaw, v.angle())) > 0.9: travers += Regles.DT
	noter("Arbitre : il confirme le but sur place, bras levé", "9.1, geste n° 12", buts >= 10 and gestes == buts and bouge < 0.1, "%d gestes pour %d buts" % [gestes, buts])
	noter("Arbitres : ils ne tournoient pas et ne courent pas de travers", "demande", rad_to_deg(tour / duree) < 45.0 and travers * 60.0 / duree < 0.3, "%.0f°/s en moyenne, %.2f s de travers par minute" % [rad_to_deg(tour / duree), travers * 60.0 / duree])

func _pas_et_dribble() -> void:
	place(true); c.mx = -1.0
	courir(240, func(): return not a_eu("marcher"))
	noter("Quatrième pas sans dribble", "7.3", a_eu("marcher") and rep("jf") == 1, "jet franc pour l'adversaire")
	place(true); c.mx = -1.0; c.dribble = true
	courir(150)
	noter("Course en dribble", "7.4", not a_eu("marcher") and not a_eu("3-secondes"), "ni marcher ni 3 secondes en 2,5 s")
	c.dribble = false; courir(8); c.dribble = true; courir(6)
	noter("Reprise de dribble", "7.7", a_eu("reprise-dribble") and rep("jf") == 1, "jet franc pour l'adversaire")
	place(true); var t0 := s.t
	courir(260, func(): return not a_eu("3-secondes"))
	var e := premier("3-secondes")
	noter("Ballon gardé plus de 3 secondes", "7.2", not e.is_empty() and absf(e.t - t0 - 3.0) < 0.1, "sifflé après %.2f s" % (e.get("t", 0.0) - t0))

func _surface() -> void:
	place(true); var h := s.porteur()
	h.x = 14.3; h.z = 0.2; courir(10)
	noter("Attaquant avec le ballon dans la surface", "6.2a", a_eu("zone") and rep("renvoi") == 1, "renvoi du gardien adverse")
	# à pied, jusqu'à la ligne
	place(true); h = s.porteur(); h.x = 12.6; h.z = 0.0; c.mx = 1.0; c.dribble = true
	for r in range(1, 7): s.p[7 + r].off = true
	courir(120, func(): return not a_eu("zone"))
	var u := 20.0 - h.x - Regles.portee_pied(h)
	noter("Pied sur la ligne des 6 m", "6.1", a_eu("zone") and u > 5.82 and u < 6.0, "sifflé quand la pointe du pied est à %.2f m du but" % u)
	# défaut constaté dans la version précédente : plus aucun coup de sifflet après un premier tir en suspension
	place(true); h = s.porteur()
	for r in range(1, 7): s.p[7 + r].off = true
	h.x = 11.0; h.z = 0.0
	s.lancer_tir(h, Gestes.SUSPENSION, 1.0, 0.0, 0.9); courir(120, func(): return h.act != 0)
	s.phase = Regles.Phase.JEU; s.poss = -1; s.donner(h); h.x = 12.6; h.z = 0.0; s.ev.clear(); c.mx = 1.0; c.dribble = true
	courir(120, func(): return not a_eu("zone"))
	noter("Entrée dans la surface après un tir en suspension", "6.2a", a_eu("zone") and rep("renvoi") == 1, "sifflé à %.2f m du but" % (20.0 - h.x))
	# retombée après un tir : pas de faute, et le joueur ressort
	place(false); h = s.porteur(); h.x = 13.2; h.z = 0.0; s.entr = {kind = "tir", shot = -1, reset = 0.0, t = 0.0, hold = false}
	s.lancer_tir(h, Gestes.LOB, 1.7, 0.0, 0.9); courir(50, func(): return h.y > 0.0 or h.at < 0.3)
	var chute := 20.0 - h.x
	noter("Retombée dans la surface après le tir", "6.3a", chute < 6.0 and not a_eu("zone"), "retombe à %.2f m du but, pas de faute" % chute)
	# aucun joueur sans ballon dans la surface pendant un match
	match_auto(11, 200.0)
	var vus := [0, 0]
	courir(60 * 500, func():
		for i in 14:
			var q := s.p[i]
			if q.role == 0 or q.off or q.y > 0.02 or s.phase != Regles.Phase.JEU: continue
			var zd := minf(Terrain.zone_dist(20.0 - q.x, q.z), Terrain.zone_dist(20.0 + q.x, q.z))
			vus[1] += 1
			if zd < 5.95 and absf(q.x) < 20.0 and q.ai_mode != 9: vus[0] += 1
		return s.phase != Regles.Phase.FIN)
	noter("Joueurs de champ au sol dans la surface", "6.1", vus[0] < vus[1] * 0.01, "%.2f %% des positions, toutes après une retombée" % (100.0 * vus[0] / vus[1]))
	for cas in [["sans occasion manifeste", 9.6, "jf", "6.2b"], ["occasion manifeste", 7.6, "7m", "6.2c"]]:
		neuf(3); s.entrainer("combo", 0); s.entr = {}; s.auto = false; s.tm[0].combo = {}; c.team = 1; s.ev.clear()
		h = s.porteur()
		var o := s.p[7 + DC]
		var u0: float = 6.9 if cas[2] == "7m" else 6.9
		if cas[2] == "7m":
			for r in range(1, 7):
				if r != DC: s.p[7 + r].x = 0.0; s.p[7 + r].z = 9.0
		c.choisi = o.id
		courir(40, func():
			h.x = 20.0 - u0; h.z = 0.0; h.vx = 0.0; h.vz = 0.0; h.hold_t = 0.0; h.ai_t = -5.0; h.ai_mode = 3
			o.x = 14.6; o.z = 0.0; o.vx = 0.0; o.vz = 0.0; c.choisi = o.id
			if cas[2] != "7m": s.p[7 + Terrain.PVT].x = 13.8; s.p[7 + Terrain.PVT].z = 0.6
			else:
				for r in range(1, 7):
					if r != DC: s.p[7 + r].x = 0.0
			return not a_eu("defense-en-zone"))
		noter("Défense depuis la surface, " + cas[0], cas[3], a_eu("defense-en-zone") and rep(cas[2]) == 0, "jet de 7 m" if cas[2] == "7m" else "jet franc")

func dedans() -> bool:
	for i in 14:
		if not s.p[i].off and (absf(s.p[i].x) > 20.3 or absf(s.p[i].z) > 10.0): return false
	return true

func _jets() -> void:
	place(false); s.reprise("7m", 0, 0.0, 0.0)
	courir(500, func(): return not a_eu("sifflet"))
	var h := s.porteur()
	var mini := 99.0
	for i in 14:
		var q := s.p[i]
		if q.off or q == h or q.role == 0: continue
		mini = minf(mini, Terrain.zone_dist(20.0 - q.x, q.z))
	noter("Jet de 7 m : tous sur le terrain", "1.1", dedans(), "")
	noter("Jet de 7 m : placements", "14.3 à 14.9", absf(20.0 - h.x - 7.8) < 0.2 and 20.0 - s.p[7].x <= 4.0 and mini >= 9.0, "tireur à %.2f m, gardien à %.2f m, autres joueurs à %.2f m au moins" % [20.0 - h.x, 20.0 - s.p[7].x, mini])
	place(false); s.jet_franc(0, 15.5, 2.0, "Essai")
	var zs := Terrain.zone_dist(20.0 - s.rs.x, s.rs.z)
	courir(500, func(): return not a_eu("sifflet"))
	var dmin := 99.0
	for r in range(1, 7):
		var q := s.p[7 + r]
		if Terrain.zone_dist(20.0 - q.x, q.z) > 6.9: dmin = minf(dmin, Regles.d2(q.x - s.rs.x, q.z - s.rs.z))
	noter("Jet franc : tous sur le terrain", "1.1", dedans(), "")
	noter("Jet franc : lieu et distance", "13.6 à 13.8", zs >= 9.0 and zs < 9.5 and dmin >= 2.95, "à %.2f m du but, défenseur avancé à %s" % [zs, "plus de 3 m" if dmin > 90.0 else "%.2f m" % dmin])
	place(false); var b := s.b; b.etat = Regles.B_LIBRE; b.porteur = -1; b.x = 5.0; b.z = 9.5; b.vz = 9.0; b.last_team = 0
	courir(30)
	noter("Ballon sorti en touche", "11.1", rep("touche") == 1, "remise en jeu pour l'adversaire")
	_sortie_de_cote()

## Le porteur qui pose un pied hors du terrain rend le ballon ; longer la ligne est permis.
func _sortie_de_cote() -> void:
	for cas in [["en dribble", 1.0, true], ["en dribble, de l'autre côté", -1.0, true], ["sans aide au jeu", 1.0, false]]:
		place(true); c.aide = cas[2]; c.dribble = true; c.mz = cas[1]
		var h := s.porteur(); h.x = 4.0; h.z = 6.5 * cas[1]
		courir(240, func(): return not a_eu("sortie"))
		noter("Porteur qui sort sur le côté, " + cas[0], "7.10", a_eu("sortie") and rep("jf") == 1 and absf(h.z) > 9.6 and absf(h.z) < 9.95 and signf(s.rs.z) == cas[1] and absf(s.rs.x - h.x) < 0.3, "sifflé à %.2f m de l'axe, jet franc pour l'adversaire" % absf(h.z))
		courir(600, func(): return s.phase != Regles.Phase.JEU or s.coup_jete)
		noter("Jet franc joué au bord du terrain, " + cas[0], "13.6", s.phase == Regles.Phase.JEU and s.poss == 1 and not a_eu("3-secondes"), "")
	for cas in [["avec l'aide", 1.0, true], ["sans aide", -1.0, false]]:
		place(true); c.aide = cas[2]; c.dribble = true; c.mx = 1.0
		var h := s.porteur(); h.x = 15.0; h.z = 8.9 * cas[1]
		for r in range(1, 7): s.p[7 + r].x = 2.0; s.p[7 + r].z = 2.0 * r - 7.0 # aucun défenseur sur son chemin
		courir(240, func(): return not a_eu("sortie"))
		noter("Porteur qui sort derrière la ligne de but, " + cas[0], "7.10", a_eu("sortie") and rep("jf") == 1 and h.x > 19.6 and h.x < 19.95 and s.rs.x > 19.0, "sifflé à %.2f m du milieu, jet franc pour l'adversaire" % h.x)
		courir(600, func(): return s.phase != Regles.Phase.JEU or s.coup_jete)
		noter("Jet franc joué dans le coin, " + cas[0], "13.6", s.phase == Regles.Phase.JEU and s.poss == 1 and not a_eu("3-secondes"), "")
	place(true); c.aide = true; c.dribble = true; c.mx = -1.0
	var h := s.porteur(); h.x = 12.0; h.z = 9.55
	courir(150)
	noter("Course le long de la ligne", "7.10", not a_eu("sortie") and h.x < 4.0, "%.1f m parcourus, à %.2f m de l'axe" % [12.0 - h.x, absf(h.z)])
	place(true); c.aide = true; h = s.porteur(); h.x = 4.0; h.z = 9.6
	var o := s.p[9]; var zmax := 0.0
	for k in 40: # un défenseur le pousse vers l'extérieur
		o.x = h.x; o.z = h.z - 0.75; s.pas(); zmax = maxf(zmax, absf(h.z))
		if s.phase != Regles.Phase.JEU: break
	noter("Porteur serré contre la ligne", "8.2", not a_eu("sortie") and zmax < 9.7, "poussé par un défenseur, il reste à %.2f m de l'axe au plus" % zmax)
	place(true); c.aide = true; c.dribble = true; c.mz = 1.0; h = s.porteur(); h.x = 4.0; h.z = 9.2
	s._relever_faute(h, s.p[9], false, 0)
	courir(60, func(): return s.phase == Regles.Phase.JEU)
	noter("Sorti sur une faute du défenseur", "13.2", a_eu("faute") and not a_eu("sortie") and rep("jf") == 0, "la faute est sifflée, son équipe garde le ballon")
	place(true); h = s.porteur(); h.x = 4.0; h.z = 9.4; h.vz = 3.0; h.y = 0.3; h.vy = 2.0
	courir(12); var vole := not a_eu("sortie") and absf(h.z) > 9.8
	courir(60, func(): return not a_eu("sortie"))
	noter("En l'air au-dessus de la ligne, puis retombé dehors", "7.10", vole and a_eu("sortie"), "sifflé à la réception seulement")

## Première irrégularité de placement au coup de sifflet, ou une chaîne vide.
func placement(team: int) -> String:
	var d: float = s.dir[team]; var ex := s.p[s.rs.exec]; var type: String = s.rs.type
	for i in range(1, 7):
		var q := s.p[team * 7 + i]; var o := s.p[(1 - team) * 7 + i]
		var uq := 20.0 - d * q.x; var uo := 20.0 - d * o.x
		if not q.off and q != ex and type in ["jf", "7m"] and Terrain.zone_dist(uq, q.z) < 9.0: return type + " : coéquipier dans les 9 m"
		if o.off or type == "renvoi": continue
		if type == "7m":
			if Terrain.zone_dist(uo, o.z) < 9.0: return "7m : défenseur dans les 9 m"
			if Vector2(uo - 7.0, maxf(0.0, absf(o.z) - 0.5)).length() < 3.0: return "7m : défenseur à moins de 3 m de la ligne"
		elif Terrain.zone_dist(uo, o.z) > 6.95 and Regles.d2(o.x - ex.x, o.z - ex.z) < 2.9: return type + " : adversaire à moins de 3 m"
	if type == "jf" and Terrain.zone_dist(20.0 - d * ex.x, ex.z) < 9.0: return "jf : exécutant trop près"
	return ""

func _engagement() -> void:
	var n := 0; var traverse := 0; var centre := 0.0; var delai := 0.0; var retard := 0; var par_encaisseur := true; var dist := 99.0
	var irreg := {}; var chrono := 0.0; var fige := 0.0
	var saut := 0.0; var quand := ""; var coups := 0; var tard := 0
	for graine in [20261118, 5, 12, 4]: # assez de buts pour plus de 20 engagements
		match_auto(graine, 240.0)
		var etat := {but = -1, sifflet = -1.0}
		var av := Vector3(s.b.x, s.b.y, s.b.z); var mt := s.half
		while s.phase != Regles.Phase.FIN and s.t < 700.0:
			var k0 := s.ev.size()
			var jete := s.coup_jete
			var c0 := s.clock; var arr := s.phase == Regles.Phase.ARRET; var stop := s.chrono_arrete or s.rs.tmo
			s.pas()
			var ap := Vector3(s.b.x, s.b.y, s.b.z)
			if s.half == mt and ap.distance_to(av) > saut: saut = ap.distance_to(av); quand = "%s, étape %d, t = %.1f s" % [s.rs.type, s.rs.etape, s.t]
			if s.half != mt: etat.but = -1 # but juste avant la mi-temps : l'engagement suivant est celui de la seconde période
			av = ap; mt = s.half
			if arr and s.phase == Regles.Phase.ARRET:
				if stop: fige = maxf(fige, s.clock - c0)
				elif s.clock < s.half_len * (s.half + 1): chrono += 1.0 if s.clock - c0 < Regles.DT * 0.5 else 0.0
			for i in range(k0, s.ev.size()):
				var e := s.ev[i]
				if e.c == "but": etat.but = e.team
				if e.c == "sifflet":
					coups += 1
					var faute := placement(e.team)
					if faute != "": irreg[faute] = irreg.get(faute, 0) + 1
				if e.c == "ballon-en-retard": tard += 1
				if e.c == "sifflet" and e.a == "eng":
					n += 1; etat.sifflet = s.t
					if etat.but >= 0 and e.team != 1 - etat.but: par_encaisseur = false
					etat.but = -1
					var ex := s.p[s.rs.exec]; centre = maxf(centre, Regles.d2(ex.x, ex.z))
					for r in range(1, 7):
						var q := s.p[e.team * 7 + r]
						if not q.off and q.id != s.rs.exec and s.dir[e.team] * q.x > 0.0: traverse += 1
						var o := s.p[(1 - e.team) * 7 + r]
						if not o.off: dist = minf(dist, Regles.d2(o.x - ex.x, o.z - ex.z))
			if jete and not s.coup_jete and etat.sifflet >= 0.0:
				var dl: float = s.t - etat.sifflet
				delai = maxf(delai, dl); etat.sifflet = -1.0
				if dl > 3.0: retard += 1
	noter("Engagement : par l'équipe qui a encaissé, au centre", "10.1 et 10.3", n > 20 and par_encaisseur and centre < 1.5, "%d engagements, exécutant à %.2f m du centre au plus" % [n, centre])
	noter("Engagement : personne ne franchit la ligne avant le sifflet", "10.3a", traverse == 0, "%d franchissement sur %d engagements" % [traverse, n])
	noter("Ballon arrêté : l'exécutant a le ballon en main avant le sifflet", "15.1", tard == 0 and coups > 60, "%d reprises, %d en retard" % [coups, tard])
	noter("Placements au coup de sifflet, tous jets", "10.3 à 14.8", irreg.is_empty() and coups > 60, "%d jets%s" % [coups, "" if irreg.is_empty() else " : " + str(irreg)])
	noter("Le chronomètre continue pendant les arrêts ordinaires, pas pendant les autres", "2.8", chrono == 0.0 and fige == 0.0, "")
	noter("Le ballon ne se téléporte jamais", "technique", saut < 0.75, "%.2f m au plus en 1/60 s (%s)" % [saut, quand])
	noter("Engagement : adversaires à 3 m", "10.4", dist >= 3.0, "le plus proche à %.2f m" % dist)
	noter("Engagement : ballon lâché aussitôt", "10.3 et demande", retard == 0 and delai < 0.6, "%.2f s au plus après le sifflet" % delai)

func _ballon() -> void:
	for cas in [["But : ballon entièrement derrière la ligne", "9.1", 1.9, 1.2, "but"], ["Montant", "1.2", 1.0, 1.55, "poteau"], ["Barre", "1.2", 2.07, 0.4, "poteau"]]:
		place(false); s.p[7].x = 5.0; s.p[7].off = true
		var b := s.b; b.etat = Regles.B_VOL; b.porteur = -1; b.kind = Regles.K_RIEN; b.x = 19.0; b.y = cas[2]; b.z = cas[3]; b.vx = 20.0; b.last_team = 0
		courir(8)
		noter(cas[0], cas[1], a_eu(cas[4]) and s.score[0] == (1 if cas[4] == "but" else 0), "but accordé" if cas[4] == "but" else "le ballon rebondit")
	# point touché sur le montant ou la barre : de face le ballon revient, sur l'arête intérieure il rentre, sur l'arête extérieure il sort
	for cas in [["Poteau rentrant", 1.0, 1.43, "poteau-rentrant", 1], ["Barre rentrante", 1.93, 0.4, "poteau-rentrant", 1], ["Poteau sortant", 1.0, 1.655, "poteau", 0]]:
		place(false); s.p[7].x = 5.0; s.p[7].off = true
		var b := s.b; b.etat = Regles.B_VOL; b.porteur = -1; b.kind = Regles.K_RIEN; b.x = 19.0; b.y = cas[1]; b.z = cas[2]; b.vx = 24.0; b.last_team = 0
		courir(8)
		var v: Variant = premier(cas[3]).get("a", 0.0)
		noter(cas[0], "9.1 et demande", a_eu(cas[3]) and s.score[0] == cas[4] and v is float and v > 15.0 and a_eu("but") == (cas[4] == 1), "touché à %.0f m/s, %s" % [v if v is float else 0.0, "but accordé" if cas[4] == 1 else "pas de but"])
	place(true); s.def_sys[1] = 0; s.passif_t = 25.9
	var ordre := [2, 3, 4, 3]
	var k := [0]
	courir(1500, func():
		if a_eu("jeu-passif") or s.poss != 0: return false
		var h := s.porteur()
		if h != null and h.team == 0:
			h.hold_t = minf(h.hold_t, 1.0)
			if h.act == 0 and h.hold_t > 0.25 and s.passif:
				var i: int = ordre[k[0] % 4]
				if i == h.id: k[0] += 1; i = ordre[k[0] % 4]
				s.lancer_passe(h, s.p[i]); k[0] += 1
		return true)
	var w := premier("avertissement-passif")
	var rec := s.ev.filter(func(e): return e.c == "reception" and e.t >= w.get("t", 0.0)).size()
	noter("Jeu passif", "7.11 et 7.12", a_eu("jeu-passif") and rec == 5 and rep("jf") == 1, "geste d'avertissement, puis sifflé à la passe %d" % rec)

## Le gardien va chercher le ballon et relance : après un but, derrière la cage, et quand le ballon revient des gradins.
func _relance() -> void:
	var Capture := load("res://tests/capture.gd")
	for cas in [[0, "but encaissé", "10.1 et demande"], [1, "ballon derrière la cage", "12.1 et 12.2"], [2, "ballon dans les gradins", "12.1 et 12.2"]]:
		match_auto(7, 300.0)
		courir(3000, func(): return s.phase != Regles.Phase.JEU or s.poss != 0 or s.coup_jete or s.porteur() == null or s.porteur().x < 8.0)
		s.ev.clear(); Capture.envoyer(s, cas[0])
		var g := s.p[7]; var filet := [0]; var zone := [99.0]; var loin := [0.0]
		courir(60 * 14, func():
			loin[0] = maxf(loin[0], absf(g.x))
			if absf(g.x) > 20.3 and absf(g.x) < 20.95 and absf(g.z) < 1.5: filet[0] += 1
			if a_eu("relance-gardien") and zone[0] > 90.0: zone[0] = Terrain.zone_dist(20.0 - absf(g.x), g.z) if absf(g.x) < 20.0 else 50.0
			return not a_eu("relance-gardien") or (cas[0] == 0 and not a_eu("sifflet")))
		var ram := premier("ramasse-arret"); var rel := premier("relance-gardien")
		var ok: bool = not rel.is_empty() and rel.team == 1 and filet[0] == 0 and zone[0] < 6.0
		if cas[0] == 0: ok = ok and ram.get("a", -1) == 7 and rep("eng") == 1
		if cas[0] == 1: ok = ok and ram.get("a", -1) == 7 and loin[0] > 21.0 and not a_eu("rendu-tribune") and not a_eu("sifflet")
		if cas[0] == 2: ok = ok and a_eu("rendu-tribune") and loin[0] > 20.6 and not a_eu("sifflet")
		noter("Relance par le gardien : " + cas[1], cas[2], ok, "relance à %.1f m de son but, %.1f s après la sortie du ballon%s" % [zone[0], rel.get("t", 0.0) - s.ev[0].t, "" if cas[0] == 0 else ", sans coup de sifflet"])
	var buts := 0; var relances := 0; var renvois := 0; var joues := 0
	for graine in [20261118, 5]:
		match_auto(graine, 240.0)
		courir(60 * 700, func(): return s.phase != Regles.Phase.FIN)
		for i in s.ev.size():
			var e := s.ev[i]
			if e.c == "but": # le dernier but d'une mi-temps n'est pas suivi d'un engagement
				var suite := s.ev.slice(i + 1).filter(func(x): return x.c in ["relance-gardien", "sifflet", "mi-temps", "fin", "temps-mort"])
				if suite.is_empty() or suite[0].c in ["mi-temps", "fin"]: continue
				buts += 1; relances += 1 if suite[0].c == "relance-gardien" and suite[0].team == 1 - e.team else 0
			if e.c == "reprise:renvoi": renvois += 1
			if e.c == "renvoi-joue": joues += 1
	noter("Après chaque but, le gardien relance vers le centre", "demande", buts > 15 and relances == buts, "%d buts, %d relances ; %d renvois sur %d joués par le gardien" % [buts, relances, joues, renvois])

## Tenue du corps : pas de tour sur soi-même hors roulette, appuis, regards, allure en attaque placée.
func _corps() -> void:
	var tours := {porteur = 0, autres = 0}; var appuis := 0; var bas := 0; var vus := 0; var vit := 0.0; var nv := 0
	for graine in [7, 20261118]:
		match_auto(graine, 240.0); s.def_sys = [0, 0]
		var hist: Array[PackedFloat32Array] = []; var cap := PackedFloat32Array(); var dep := 0; var pt := -1; var drib := false
		for i in 14: hist.append(PackedFloat32Array()); cap.append(s.p[i].yaw)
		var mt := s.half
		while s.phase != Regles.Phase.FIN and s.t < 700.0:
			s.pas()
			if s.half != mt: # changement de côté : les joueurs sont replacés
				mt = s.half
				for i in 14: hist[i] = PackedFloat32Array(); cap[i] = s.p[i].yaw
			for i in 14: # rotation cumulée sur 1,5 s, arrêts de jeu compris
				var q := s.p[i]
				var h := hist[i]
				h.append(angle_difference(cap[i], q.yaw) if not q.off else 0.0); cap[i] = q.yaw
				if q.act == Joueur.DUEL and q.duel == Duels.ROULETTE: h.clear() # seul geste qui fait un tour
				if h.size() > 90: h.remove_at(0)
				var som := 0.0
				for v in h: som += v
				if absf(som) > 5.76:
					tours["porteur" if s.b.etat == Regles.B_TENU and s.b.porteur == i else "autres"] += 1; h.clear()
				hist[i] = h
			var p := s.porteur() # appuis entre la prise du ballon (ou l'arrêt du dribble) et le lâcher, tir compris
			if p == null or s.phase != Regles.Phase.JEU or p.role == 0: pt = -1
			elif p.id != pt or p.drib: pt = p.id; dep = p.ff
			else: appuis = maxi(appuis, p.ff - dep)
			if s.phase == Regles.Phase.JEU and int(s.t * 60.0) % 6 == 0:
				for i in 14:
					var q := s.p[i]
					if q.off or q.act == Joueur.RAMASSE: continue
					var r := s.regard_de(q)
					vus += 1
					if atan2(r.y - q.y - 1.68 * q.h, maxf(0.4, Regles.d2(r.x - q.x, r.z - q.z))) < -0.35: bas += 1
				if s.poss >= 0 and s.tm[s.poss].st == Regles.PLACE and s.tm[s.poss].tempo == 0 and s.tm[s.poss].combo.is_empty() and not s.coup_jete:
					for r in range(1, 6): vit += s.p[s.poss * 7 + r].vitesse(); nv += 1
	noter("Aucun tour complet sur soi-même ballon en main, hors roulette", "demande", tours.porteur == 0, "%d porteur, %d autres joueurs, arrêts de jeu compris" % [tours.porteur, tours.autres])
	noter("Quatre appuis au plus ballon en main (réception, puis trois pas), tir compris", "7.3 et demande", appuis <= 4, "%d au plus" % appuis)
	noter("Regards vers les adversaires et les partenaires, pas vers le sol", "demande", bas < vus * 0.06, "%.1f %% de regards vers le bas, ballons à ramasser compris" % (100.0 * bas / vus))
	noter("Temps faible : l'attaque reste en mouvement", "demande", vit / nv > 1.8, "%.2f m/s en moyenne pour les arrières et les ailiers" % (vit / nv))

## Taux de réussite par zone, comparés à l'EHF EURO 2024 (6 m 68 %, 9 m 43 %, ensemble 62 %), et passes par-dessus un poste, contre une défense.
## De loin, l'écart admis est de 2,5 écarts-types d'un taux mesuré sur ce nombre de tirs.
## Jeu sans ballon, appui zéro, ailier isolé, retour du buteur.
func _mesures_bloc() -> Dictionary:
	return {vu = [{}, {}], n = 0, dos = 0, derriere = 0, chocs = 0, angles = [], ecarts = [], bouge = []}

## Un bloc suivi de sa pose à sa fin : où est le dos du pivot, et ce que le défenseur arrive encore à faire.
func _suivre_bloc(m: Dictionary, team: int) -> void:
	var e := s.tm[team]; var v: Dictionary = m.vu[team]
	if e.mvt != Appels.BLOC or e.mvt_e != 1:
		if v.get("t", 0.0) > 0.2: # moins de 0,2 s : bloc abandonné, rien à mesurer
			m.n += 1; m.dos += v.dos; m.derriere += v.derriere; m.chocs += v.choc; m.angles.append(v.angle); m.ecarts.append(v.ecart); m.bouge.append(v.bouge / v.t)
		m.vu[team] = {}
		return
	var pv := s.p[e.mvt_j]; var o := s.p[e.mvt_o]; var l := Vector2(pv.x - o.x, pv.z - o.z)
	if v.is_empty(): m.vu[team] = {t = 0.0, ou = Vector2(o.x, o.z), ecart = 9.0, dos = 0, derriere = 0, choc = 0, angle = 0.0, bouge = 0.0}; v = m.vu[team]
	v.t += Regles.DT; v.ecart = minf(v.ecart, l.length()); v.bouge = v.ou.distance_to(Vector2(o.x, o.z)); v.choc = maxi(v.choc, int(o.bute > 0.0)) # sa course vient d'être arrêtée par ce dos
	if v.t > 0.15 and v.angle == 0.0:
		var r := Appels._reperes(o, s.dir[team], e.mvt_s); var f := Vector2(cos(pv.yaw), sin(pv.yaw))
		v.angle = 90.0 - rad_to_deg(asin(clampf(absf(f.dot(r[1])), 0.0, 1.0))); v.dos = int(f.dot(l) > 0.0); v.derriere = int(l.dot(r[1]) < 0.0)

func _noter_bloc(m: Dictionary, ou: String, mini: int) -> void:
	for c in ["angles", "ecarts", "bouge"]: m[c].sort()
	var assez: bool = m.n >= mini
	var k: int = m.n / 2
	noter("Bloc %s : dos au défenseur, derrière lui, épaules entre 45 et 90 degrés de la ligne des 6 m" % ou, "demande", assez and m.dos >= m.n * 0.9 and m.derriere >= m.n * 0.75 and m.angles[m.n / 10] >= 45.0, "%d blocs : dos au défenseur %d, derrière lui %d, angle de %.0f à %.0f°" % [m.n, m.dos, m.derriere, m.angles[0], m.angles[-1]] if m.n > 0 else "aucun bloc")
	noter("Bloc %s : le dos contre le défenseur, qui bute dedans et n'avance presque plus" % ou, "demande", assez and m.ecarts[k] < 0.60 and m.ecarts[m.n * 9 / 10] < 0.80 and m.chocs >= m.n * 0.25 and m.bouge[k] < 1.2, "de centre à centre %.0f cm en général, moins de %.0f neuf fois sur dix ; le défenseur part vers l'intervalle et bute dans %d blocs sur %d ; il se déplace à %.1f m/s en moyenne (il court jusqu'à 6)" % [m.ecarts[k] * 100, m.ecarts[m.n * 9 / 10] * 100, m.chocs, m.n, m.bouge[k]] if m.n > 0 else "aucun bloc")

func _appels() -> void:
	var noms := ["Bloc du pivot", "Rentrée de l'ailier", "Induction"]; var codes := ["bloc", "rentree", "induction"]
	for k in 3: # à l'entraînement, chaque mouvement se rejoue tout seul
		neuf(4); s.entrainer("appel", k + 1); s.auto = true
		var m := _mesures_bloc()
		var vus := 0; var essais := 0; var bouge := 0.0; var ecart := 0.0; var plante := 0; var pose := 0
		for i in 60 * 40:
			var n := s.ev.size(); s.pas()
			for j in range(n, s.ev.size()):
				if s.ev[j].c == codes[k]: vus += 1
				if s.ev[j].c == codes[k] or s.ev[j].c == codes[k] + "-lue": essais += 1
			var pv := s.p[Terrain.PVT]
			pose = pose + 1 if pv.stance == 3 and s.phase == Regles.Phase.JEU else 0
			if pose > 0: plante += 1; bouge = maxf(bouge, pv.vitesse())
			if k == 0: _suivre_bloc(m, 0)
			if pose > 15: ecart = maxf(ecart, maxf(absf(pv.mg_l.z), absf(pv.md_l.z))) # le temps de croiser les bras
		noter("Entraînement : %s" % noms[k].to_lower(), "demande", vus >= 3, "%d fois en 40 s" % vus)
		if k == 0:
			_noter_bloc(m, "à l'entraînement", 4)
			noter("Bloc : le pivot est servi d'une passe à rebond ou l'intervalle est pris", "demande", a_eu("passe-rebond") and (a_eu("bloc-joue") or a_eu("bloc-duel")), "passes à rebond %d, intervalles pris %d" % [s.ev.filter(func(e): return e.c == "passe-rebond").size(), s.ev.filter(func(e): return e.c in ["bloc-joue", "bloc-duel"]).size()])
		if k == 0: noter("Bloc : pivot immobile, mains devant lui", "8.1c et 8.2b", plante > 30 and bouge < 0.75 and ecart < 0.30, "%.1f s planté, %.2f m/s au plus, mains à %.0f cm de l'axe du corps" % [plante / 60.0, bouge, ecart * 100])
	var n := {}; var hauts := 0.0; var pas := 0; var mal := 0; var retours := 0; var pres := 99.0; var lobes := 0; var ailes := 0; var eng := 0; var coupees := 0; var te := -9.0
	var mm := _mesures_bloc()
	for sys in 9:
		neuf(50 + sys); s.auto = true; s.def_sys = [sys % 3, sys % 3]; s.debuter(50 + sys, 300.0)
		for i in 2: mm.vu[i] = {}
		var zero := -1; var but := -1; var tb := 0.0; var d0 := 99.0
		while s.phase != Regles.Phase.FIN and s.t < 900.0:
			var k := s.ev.size(); s.pas()
			for i in 2: _suivre_bloc(mm, i)
			for q in s.p: if q.zero_t > 0.0: hauts = maxf(hauts, q.y)
			for i in range(k, s.ev.size()):
				var c: String = s.ev[i].c; n[c] = n.get(c, 0) + 1
				if c == "appui-zero": zero = s.ev[i].a
				if c == "sifflet": te = s.t if s.ev[i].a == "eng" else -9.0
				if c == "sifflet" and s.ev[i].a == "eng": eng += 1
				if c in ["interception", "ramasse"] and s.t - te < 0.7: coupees += 1
				if c == "but": but = s.ev[i].a; tb = s.t; d0 = 99.0
				if c in ["passe", "passe-lobee"] and Simulation.est_ailier(s.p[s.b.last_p].role) and s.tm[s.p[s.b.last_p].team].st != Regles.MONTEE:
					if c == "passe": ailes += 1
					else: lobes += 1
			if zero >= 0:
				if s.b.porteur != zero or s.p[zero].act != 0 or s.p[zero].drib: zero = -1
				else:
					pas = maxi(pas, s.p[zero].steps)
					if s.p[zero].steps > 3: mal += 1
			if but >= 0:
				var q := s.p[but]; d0 = minf(d0, Vector2(q.x, q.z).length())
				if s.t - tb > 9.0 or q.x * s.dir[q.team] < -3.0:
					retours += 1; pres = minf(pres, d0) if q.role != 0 else pres; but = -1
	_noter_bloc(mm, "en match", 12)
	var par := func(c: String) -> float: return n.get(c, 0) / 9.0
	noter("Blocs, rentrées et inductions pendant le match", "demande", par.call("bloc") >= 4.0 and par.call("rentree") >= 2.0 and par.call("rentree") <= 9.0 and par.call("induction") + par.call("induction-lue") >= 3.0, "%.1f blocs, %.1f rentrées, %.1f inductions par match" % [par.call("bloc"), par.call("rentree"), par.call("induction") + par.call("induction-lue")])
	noter("Appui zéro : quelques centimètres, puis trois pas au plus", "7.3 et demande", hauts > 0.02 and hauts < 0.08 and mal == 0 and par.call("appui-zero") >= 6.0, "%.1f par match, saut de %.0f cm, %d pas au plus ensuite" % [par.call("appui-zero"), hauts * 100, pas])
	noter("Ailier isolé : il revient en dribblant au lieu de lober", "demande", lobes <= 0.09 * ailes and par.call("ailier-revient") >= 5.0, "%d passes lobées sur %d, %.1f retours en dribble par match" % [lobes, ailes, par.call("ailier-revient")])
	noter("Le buteur revient sans gêner l'engagement", "demande", retours > 20 and pres > 3.5 and coupees <= 0.03 * eng, "%d retours, jamais à moins de %.1f m du centre ; %d passe d'engagement coupée sur %d" % [retours, pres, coupees, eng])
	noter("Exclusions : rares mais présentes", "16.3", par.call("2min") >= 1.5 and par.call("2min") <= 8.0, "%.1f par match" % par.call("2min"))

func _reussite(sys: int) -> void:
	var tirs := {pres = 0, loin = 0, autre = 0}; var buts := {pres = 0, loin = 0, autre = 0}; var n := {passe = 0, place = 0, saut = 0, encl = 0, contre = 0}; var lointains := 0
	for graine in [31, 32, 33, 34]:
		neuf(graine); s.auto = true; s.creer_joueurs(); s.def_sys = [sys, sys]; s.debuter(graine, 300.0)
		var der := ""
		while s.phase != Regles.Phase.FIN and s.t < 900.0:
			var k := s.ev.size(); s.pas()
			for i in range(k, s.ev.size()):
				var x: String = s.ev[i].c
				if x.begins_with("tir:"):
					var q := s.p[s.ev[i].a]; var zd := Terrain.zone_dist(20.0 - s.dir[q.team] * q.x, q.z)
					der = "autre" if x == "tir:7m" or absf(q.z) > 5.2 else "pres" if zd < 8.0 else "loin"
					tirs[der] += 1
					if zd > 10.5: lointains += 1
				elif x == "but": buts[der] += 1
				elif x == "saut:combinaison": n.encl += 1 # écrite dans l'enclenchement annoncé : un renversement
				elif x.begins_with("saut:") and x != "saut:contre": n.saut += 1; n.place += 1 if x == "saut:place" else 0
				elif n.has(x): n[x] += 1
	var nom: String = Terrain.NOMS_DEF[sys]
	var a: float = 100.0 * buts.pres / maxi(1, tirs.pres); var b: float = 100.0 * buts.loin / maxi(1, tirs.loin)
	var t: float = 100.0 * (buts.pres + buts.loin + buts.autre) / maxi(1, tirs.pres + tirs.loin + tirs.autre)
	noter("Contre une %s : on marque plus à 6 m qu'à 9 m" % nom, "demande", a > b + 5.0 and absf(b - 43.0) < 125.0 / sqrt(maxf(1.0, tirs.loin)), "%.0f %% de %d tirs de près, %.0f %% de %d tirs de loin, %d contrés" % [a, tirs.pres, b, tirs.loin, n.contre])
	noter("Contre une %s : pas de tir de très loin" % nom, "demande", lointains <= 3, "%d tirs au-delà de 10,5 m en 4 matchs" % lointains)
	noter("Contre une %s : réussite d'ensemble" % nom, "demande", t > 43.0 and t < 74.0, "%.0f %% (62 %% à l'EURO 2024) ; à 4 points près, sur quatre matchs" % t) # la 0-6 est à 51 % sur 18 matchs
	noter("Contre une %s : passes par-dessus un poste rares" % nom, "demande", n.saut < 0.035 * n.passe and n.place < 0.01 * n.passe, "%.1f %% des %d passes, dont %.1f %% en attaque placée ; en plus, %.1f %% de renversements prévus par un enclenchement" % [100.0 * n.saut / n.passe, n.passe, 100.0 * n.place / n.passe, 100.0 * n.encl / n.passe])

## Duels : appuis, issue et fréquence ; tir du pivot ; commandes.
func _duels() -> void:
	for type in Duels.PIVOT:
		var max_ff := 0; var fautes := {}; var tirs := 0; var saut := 0.0
		for gaucher in [false, true]:
			for graine in 4:
				neuf(graine + 1); s.entrainer("duel", type)
				var q := s.p[DC]; q.lefty = gaucher
				var ff := q.ff; var av := Vector2(q.x, q.z)
				for k in 150:
					var tenu := s.b.etat == Regles.B_TENU and s.b.porteur == q.id
					s.pas()
					saut = maxf(saut, av.distance_to(Vector2(q.x, q.z))); av = Vector2(q.x, q.z)
					if q.act == Joueur.DUEL and type == Duels.SCHWENKER and q.steps == 0: ff = q.ff # ballon repris après son rebond : le compte repart
					if tenu: max_ff = maxi(max_ff, q.ff - ff)
					if q.act == Joueur.TIR and q.released: break
				for e in s.ev:
					if e.c.begins_with("tir:"): tirs += 1
					if e.c in ["marcher", "reprise-dribble", "3-secondes", "zone", "faute-attaquant"]: fautes[e.c] = fautes.get(e.c, 0) + 1
		var nom: String = Duels.LISTE[type].nom
		noter("%s : sans marcher, jusqu'au tir" % nom, "7.3 et demande", max_ff <= 4 and fautes.is_empty() and tirs == 8 and saut < 0.16, "%d appuis au plus, %d tirs sur 8 essais (droitier et gaucher), fautes %s" % [max_ff, tirs, fautes])
	var n := {}; var pire := 0; var marcher := 0; var roul := 0; var matchs := 3; var peu := 999; var ap := {ailier = -1, loin = 9.0}; var soutien := []
	for graine in matchs:
		match_auto(graine + 1, 300.0); s.def_sys = [graine, graine]
		courir(60 * 900, func():
			var h := s.porteur()
			if h != null and Simulation.est_ailier(h.role) and s.phase == Regles.Phase.JEU and not s.coup_jete and s.tm[h.team].st == Regles.PLACE and 20.0 - s.dir[h.team] * h.x < 9.0:
				if ap.ailier != h.id: ap.ailier = h.id; ap.loin = 9.0
				for r in range(1, 7):
					var q := s.p[h.team * 7 + r]
					if q != h and not q.off: ap.loin = minf(ap.loin, Vector2(q.x - h.x, q.z - h.z).length())
			elif ap.ailier >= 0: ap.ailier = -1; soutien.append(ap.loin)
			return s.phase != Regles.Phase.FIN)
		var m := {}; var quand := -9.0
		for e in s.ev:
			if e.c.begins_with("duel:"): m[e.c] = m.get(e.c, 0) + 1; n[e.c] = n.get(e.c, 0) + 1; quand = e.t
			if e.c == "marcher" and e.t - quand < 2.0: marcher += 1
			if e.c in ["engouffre", "decalage", "aide"]: n[e.c] = n.get(e.c, 0) + 1
		peu = mini(peu, m.get("duel:debordement", 0) + m.get("duel:debordement-bras", 0))
		pire = maxi(pire, m.get("duel:schwenker", 0)); roul = maxi(roul, m.get("duel:roulette", 0))
	var deb: int = n.get("duel:debordement", 0) + n.get("duel:debordement-bras", 0)
	noter("Schwenker : quatre par match au plus", "demande", pire <= 4, "%d au plus sur %d matchs" % [pire, matchs])
	noter("Un contre un présents, roulette plus rare", "demande", deb >= matchs * 4 and n.get("duel:roulette", 0) * 2 <= deb and roul <= 4 and marcher == 0, "sur %d matchs : %d débordements, %d roulettes, %d marcher sifflé" % [matchs, deb, n.get("duel:roulette", 0), marcher])
	noter("Un contre un fréquents contre chaque défense", "demande", peu >= 15, "%d débordements au moins par match de 2 x 5 min" % peu)
	noter("Intervalle ouvert : le porteur s'y engouffre", "demande", n.get("engouffre", 0) >= matchs * 10, "%.0f fois par match" % (n.get("engouffre", 0) / float(matchs)))
	noter("Le défenseur suivant vient aider, le porteur décale", "demande", n.get("aide", 0) >= matchs * 10 and n.get("decalage", 0) >= matchs * 20, "par match : %.0f aides, %.0f décalages" % [n.get("aide", 0) / float(matchs), n.get("decalage", 0) / float(matchs)])
	var moy := 0.0
	for x in soutien: moy += x / soutien.size()
	noter("L'ailier qui reçoit a un partenaire en soutien", "demande", soutien.size() > 60 and moy < 5.4, "à %.1f m en moyenne sur %d prises de balle" % [moy, soutien.size()])
	# tir du pivot : dos au but, il tourne, lâche en l'air, se reçoit dans la surface et se relève
	neuf(3); s.entrainer("tir", Gestes.PLONGEANT)
	var pv := s.p[Terrain.PVT]; var lache := -1.0; var tourne := false; var releve := false; var appel := 0.0; var debout := false
	for k in 260:
		var av := pv.released; var a0 := pv.act; s.pas()
		tourne = tourne or pv.act == Joueur.DUEL and pv.duel == Duels.PIVOT
		if a0 != Joueur.TIR and pv.act == Joueur.TIR: appel = Terrain.zone_dist(20.0 - pv.x, pv.z)
		if pv.released and not av and lache < 0.0: lache = pv.y
		releve = releve or pv.act == Joueur.RELEVE
		if releve and pv.act == 0: debout = true; break
	noter("Tir du pivot : rotation, lâcher avant de retomber dans la surface, puis relevé", "6.1 et demande", tourne and lache > 0.15 and appel >= 6.0 and releve and debout and not a_eu("zone"), "appel à %.2f m, ballon lâché à %.2f m du sol" % [appel, lache])
	# commandes : la direction choisit le duel
	var voulu := {"duel:debordement-bras": [0.6, 1.0, false], "duel:debordement": [0.6, -1.0, false], "duel:roulette": [0.0, 0.0, false], "duel:schwenker": [0.0, 0.0, true]}
	for code in voulu:
		place(true)
		var x: Array = voulu[code]
		s.porteur().lefty = false
		if x[2]: c.tir = true; courir(8)
		c.mx = x[0]; c.mz = x[1]; c.feinte = true; courir(3)
		noter("Commande : " + Duels.LISTE.filter(func(u): return "duel:" + u.cle == code)[0].nom, "commande", a_eu(code), "")

## Rythme : personne ne se fige pendant le jeu, et un porteur seul face au but va tirer.
func _rythme() -> void:
	var fige := {}; var vus := {}; var tous := 0.0; var passes := 0; var occasions := 0; var tirs := 0; var figes := 0
	for graine in [7, 12]:
		match_auto(graine, 240.0); s.def_sys = [graine % 2 * 2, 0]
		var im := PackedFloat32Array(); im.resize(14)
		while s.phase != Regles.Phase.FIN and s.t < 700.0:
			var h := s.porteur(); var k := s.ev.size()
			var seul: bool = h != null and h.role != 0 and h.act == 0 and s.phase == Regles.Phase.JEU and not s.coup_jete and Terrain.zone_dist(20.0 - s.dir[h.team] * h.x, h.z) < 11.0 and s.voie_libre(h)
			s.pas()
			for i in range(k, s.ev.size()):
				if s.ev[i].c == "tir-voie-libre": tirs += 1
				if s.ev[i].c == "passe" and seul: passes += 1
			var lents := 0
			for i in 14:
				var q := s.p[i]
				if q.off or q.role == 0 or s.phase != Regles.Phase.JEU or s.coup_jete: im[i] = 0.0; continue
				var cle := "porteurs" if s.b.etat == Regles.B_TENU and s.b.porteur == i else "attaque" if s.poss == q.team else "défense"
				vus[cle] = vus.get(cle, 0.0) + Regles.DT
				im[i] = im[i] + Regles.DT if q.vitesse() < 0.35 and q.y < 0.02 else 0.0
				if im[i] > 0.0: lents += 1
				if im[i] >= 0.4: fige[cle] = fige.get(cle, 0.0) + (Regles.DT if im[i] - Regles.DT >= 0.4 else 0.4)
			if lents >= 9: tous += Regles.DT
	var t: Array[String] = []; var pire := 0.0
	for cle in vus:
		var x: float = 100.0 * fige.get(cle, 0.0) / vus[cle]
		pire = maxf(pire, x); t.append("%s %.1f %%" % [cle, x])
	noter("Aucun joueur figé pendant le jeu (arrêts de 0,4 s ou plus)", "demande", pire < 5.0 and tous == 0.0, "part du temps : " + ", ".join(t))
	noter("Porteur seul face au but : il va tirer", "demande", passes <= tirs * 0.05 and tirs > 10, "%d tirs voie libre, %d passes alors que la voie était libre" % [tirs, passes])

## Exclusion montrée par l'arbitre : temps arrêté, deux doigts au joueur puis à la table de marque, sortie jusqu'au banc, retour par la zone de changement.
func _montrer_sanction() -> void:
	match_auto(12, 600.0); courir(1200, func(): return not (s.porteur() != null and s.phase == Regles.Phase.JEU and not s.coup_jete and absf(s.porteur().x) > 9.0))
	var h := s.porteur(); var o := s.p[(1 - h.team) * 7 + 3]
	s.ev.clear(); s._relever_faute(h, o, false, 2); courir(30, func(): return s.phase == Regles.Phase.JEU)
	var t0 := s.clock; var suite := []; var vers := {}; var reste := true; var n := 0
	while s.phase == Regles.Phase.ARRET and n < 900:
		if not s.proces.is_empty():
			var a: Joueur = s.p[s.proces.arb]
			if a.sig > 0 and (suite.is_empty() or suite[-1] != a.sig): suite.append(a.sig)
			if a.sig in [Regles.DEUX_JOUEUR, Regles.DEUX_TABLE]: # écart entre son corps et celui à qui il s'adresse, à la fin du geste
				var but := Vector2(o.x, o.z) if a.sig == Regles.DEUX_JOUEUR else Vector2(0.0, -12.4)
				if o.attend or a.sig == Regles.DEUX_TABLE: vers[a.sig] = rad_to_deg(absf(angle_difference(a.yaw, atan2(but.y - a.z, but.x - a.x))))
			if a.sig == Regles.TEMPS: reste = reste and Vector2(o.vx, o.vz).length() < 0.6 or s.proces.t < 0.6
		s.pas(); n += 1
	var fini: float = premier("sanction-montree").get("t", 99.0)
	noter("Exclusion : temps arrêté, puis deux doigts vers le joueur et vers la table", "2.9, 16.4, gestes 14 et 15", suite == [Regles.TEMPS, Regles.DEUX_JOUEUR, Regles.DEUX_TABLE] and vers[Regles.DEUX_JOUEUR] < 12.0 and vers[Regles.DEUX_TABLE] < 12.0 and a_eu("arret-temps") and reste, "à %.0f° du joueur, puis à %.0f° de la table ; le jeu reprend %.1f s après le geste" % [vers.get(Regles.DEUX_JOUEUR, 99), vers.get(Regles.DEUX_TABLE, 99), s.t - fini])
	noter("Exclusion : chronomètre arrêté jusqu'à la reprise", "2.8", s.clock - t0 < 0.03, "%.2f s écoulées" % (s.clock - t0))
	courir(60 * 25, func(): return not o.assis)
	var cote := -1.0 if o.team == 0 else 1.0
	noter("Exclu : il sort s'asseoir sur le banc de son équipe", "demande", o.assis and o.x * cote > 4.0 and o.x * cote < 15.5 and o.z < -11.5, "assis à x = %.1f m, z = %.1f m, %.0f s après la faute" % [o.x, o.z, s.t - premier("faute").get("t", 0.0)])
	courir(60 * 200, func(): return o.off)
	noter("Exclu : il rentre par la zone de changement", "4.4", not o.off and o.x * cote > 0.0 and o.x * cote < 4.5 and o.z < -9.0, "à %.1f m de la ligne médiane" % absf(o.x))
	match_auto(12, 600.0); courir(900); s.sanction(s.p[2], 1); s.ev.clear(); s.jet_franc(1, 8.0, 0.0, "Faute")
	var jaunes := 0; n = 0; t0 = s.clock
	while s.phase == Regles.Phase.ARRET and n < 600:
		jaunes += int(s.p[14].sig == Regles.JAUNE or s.p[15].sig == Regles.JAUNE); s.pas(); n += 1
	noter("Avertissement : carton jaune levé, sans arrêt du temps", "16.1 et 16.2", jaunes > 60 and not a_eu("arret-temps") and s.clock > t0 + 1.0, "carton visible %.1f s" % (jaunes / 60.0))

## Avantage : une faute ne coupe pas l'action ; le jeu ne s'arrête que si l'équipe ne peut plus la poursuivre.
func _avantage() -> void:
	var faute := func(vitesse: float, sept: bool, niveau: int) -> Array: # [porteur, fautif], ballon au demi-centre
		place(false, 5)
		courir(600, func(): return not (s.porteur() != null and s.porteur().role == DC and s.phase == Regles.Phase.JEU and not s.coup_jete and s.porteur().act == 0))
		var h := s.porteur(); var o := _vis_a_vis(h)
		h.vx = s.dir[h.team] * vitesse; s.ev.clear(); s._relever_faute(h, o, sept, niveau)
		return [h, o]
	var x: Array = faute.call(4.0, false, 0)
	courir(20)
	var suite := s.phase == Regles.Phase.JEU
	courir(160, func(): return not (a_eu("avantage") or a_eu("faute")))
	noter("Avantage : l'action continue après la faute", "13.2", suite and a_eu("avantage") and not a_eu("reprise:jf"), "pas de coup de sifflet, ballon joué par l'attaque")
	x = faute.call(0.0, false, 0)
	courir(60, func(): x[0].contact = 0.25; x[0].vx = 0.0; x[0].vz = 0.0; x[0].act = 0; x[0].zero_step = false; return s.phase == Regles.Phase.JEU)
	noter("Avantage : porteur ceinturé, jet franc", "13.1b", rep("jf") == x[0].team, "sifflé après %.2f s sans pouvoir jouer" % (premier("reprise:jf").get("t", 0.0) - premier("faute-relevee").get("t", 0.0)))
	x = faute.call(3.0, false, 0)
	s.donner(x[1]); courir(3)
	noter("Avantage : ballon perdu à cause de la faute, jet franc", "13.1b", rep("jf") == x[0].team, "retour à la faute")
	x = faute.call(3.0, false, 2)
	courir(60, func(): return s.phase == Regles.Phase.JEU)
	noter("Grosse faute : coup de sifflet immédiat", "13.2", rep("jf") == x[0].team and x[1].off and not a_eu("avantage"), "sifflée après %.2f s" % (premier("reprise:jf").get("t", 9.0) - premier("faute-relevee").get("t", 0.0)))
	x = faute.call(3.0, false, 2)
	x[0].act = Joueur.TIR; x[0].at = 0.0; x[0].ad = 9.0; courir(20); var dedans: bool = not x[1].off and s.phase == Regles.Phase.JEU # il est en train de tirer
	x[0].act = 0; s.b.porteur = -1; s.b.etat = Regles.B_LIBRE; s.b.kind = Regles.K_TIR; s.b.tireur = x[0].id; s.b.vol = 0.3; courir(2)
	s.b.kind = Regles.K_RIEN; s.donner(x[1]); courir(60, func(): return s.phase == Regles.Phase.JEU)
	noter("Sanction reportée à la fin de l'action, puis montrée aussitôt", "13.2 et 13.4a", a_eu("avantage") and dedans and x[1].off and rep("jf") == x[1].team, "tir laissé partir, jeu arrêté dès que l'équipe fautive a le ballon")
	x = faute.call(4.5, true, 2)
	s.lancer_tir(x[0], Gestes.SUSPENSION, 1.0, 0.0, 0.9); courir(120, func(): return s.b.kind != Regles.K_TIR)
	s.b.vy = 9.0; courir(120, func(): return s.phase == Regles.Phase.JEU)
	noter("Tireur déséquilibré : 7 m si le tir est manqué", "14.1a et 14.2", rep("7m") == x[0].team and x[1].off, "jet de 7 m après l'issue du tir, et exclusion")
	x = faute.call(4.5, true, 2)
	s.lancer_tir(x[0], Gestes.SUSPENSION, 1.0, 0.0, 0.9); courir(120, func(): return s.b.kind != Regles.K_TIR)
	s._but(s.dir[x[0].team])
	noter("Tireur déséquilibré : le but compte", "14.2", not a_eu("reprise:7m") and a_eu("reprise:eng") and x[1].off, "but, pas de 7 m, le fautif est exclu")
	# à l'échelle d'un match
	var n := {}; var jeu := 0.0
	for g in 4:
		match_auto(21 + g, 300.0)
		while s.phase != Regles.Phase.FIN and s.t < 900.0:
			s.pas(); jeu += Regles.DT if s.phase == Regles.Phase.JEU else 0.0
		for e in s.ev: n[e.c] = n.get(e.c, 0) + 1
	var arrets := 0
	for k in n: arrets += n[k] if k.begins_with("reprise:") else 0
	noter("Avantage : le match respire", "demande", n.get("faute", 0) <= 0.45 * n.get("faute-relevee", 1) and jeu / arrets > 8.5, "%d fautes sifflées sur %d relevées en 4 matchs, %.1f s de jeu entre deux arrêts" % [n.get("faute", 0), n.get("faute-relevee", 0), jeu / arrets])

func _sanctions() -> void:
	match_auto(9, 600.0); courir(300); s.ev.clear()
	var ex := s.p[9]
	s.sanction(ex, 2); var t0 := s.clock
	var m := [9, 0, -1, 0.0, 0] # joueurs restants, attaques adverses finies, équipe qui attaque, début de l'attaque, buts à ce moment
	courir(60 * 400, func():
		var n := 0
		for r in range(1, 7):
			if not s.p[7 + r].off: n += 1
		m[0] = mini(m[0], n)
		if s.att != m[2]: # une attaque de moins de 3 s sans but ne compte pas ; celle qui est en cours lors de la faute non plus
			if m[2] == 1 - ex.team and m[4] >= 0 and (s.clock - m[3] >= 3.0 or s.score[1 - ex.team] > m[4]): m[1] += 1
			m[4] = s.score[1 - ex.team] if m[2] >= 0 else -1; m[2] = s.att; m[3] = s.clock
		return ex.off)
	noter("Exclusion : jusqu'à la fin de la prochaine attaque adverse", "16.3, à l'échelle du jeu", m[0] <= 5 and m[1] == 1 and not ex.off, "équipe réduite pendant %.1f s, %d attaque adverse complète" % [s.clock - t0, m[1]])
	match_auto(9, 600.0)
	for r in range(1, 7):
		for k in 4: s.sanction(s.p[r], 2)
	var dehors := 0
	for r in range(1, 7): dehors += int(s.p[r].off)
	noter("Jamais plus de trois exclus à la fois", "convention du jeu", dehors == 3, "%d joueurs dehors après 24 fautes" % dehors)
	match_auto(4, 300.0)
	courir(4000, func(): return not (s.poss == 0 and s.porteur() != null and s.phase == Regles.Phase.JEU and not s.coup_jete))
	s.ev.clear()
	var refuse := not s.temps_mort(1)
	var ok := s.temps_mort(0)
	courir(900, func(): return not a_eu("sifflet"))
	var sf := premier("sifflet")
	s.temps_mort(0); s.tmo_mt[0] = 2
	var troisieme := s.temps_mort(0)
	noter("Temps mort d'équipe", "2.10", ok and refuse and sf.get("team", -1) == 0 and sf.get("a", "") == "jf" and not troisieme, "accordé au porteur seulement, reprise par jet franc, deux par mi-temps")

func _jeu() -> void:
	var sig: Array[String] = []
	for i in 2:
		match_auto(42, 60.0); courir(3000)
		var h := 0.0
		for q in s.p: h += q.x * 3.1 + q.z * 1.7 + q.y
		sig.append("%.9f %s" % [h + s.b.x, s.score])
	noter("Simulation reproductible", "technique", sig[0] == sig[1], "même graine, même match")
	var P := s.p
	var t := func(i: int) -> float: return P[i].h * 1.88
	noter("Gabarits par poste", "demande", maxf(t.call(1), t.call(5)) < minf(t.call(2), t.call(4)) and P[6].build > P[2].build + 0.12 and P[1].acc > P[2].acc and P[2].acc > P[6].acc, "ailier %.2f m, arrière %.2f m, pivot %.2f m (carrure %.2f)" % [t.call(1), t.call(2), t.call(6), P[6].build])
	# personne au clavier : le demi-centre qui presse vers la gauche ou la droite sert l'arrière, pas l'ailier
	place(true); var h := s.porteur(); var vus: Array[String] = []
	for dz in [-1.0, 1.0]:
		for dx in [0.0, 1.0]:
			vus.append(Terrain.ROLES[s.receveur_vise(h, dx, dz).role])
	noter("Passe dirigée : le voisin d'abord", "demande", not vus.has("ALG") and not vus.has("ALD"), ", ".join(vus))
	place(true); c.passe = true; courir(30)
	noter("Commande : passer", "commande", a_eu("passe"), "")
	place(true); c.tir = true; courir(25); var ch := c.charge; c.tir = false; courir(5)
	noter("Commande : armer et tirer", "commande", ch > 0.3 and s.ev.any(func(e): return e.c.begins_with("tir:")), "force %.2f" % ch)
	place(true); c.combinaison = 1; courir(3)
	noter("Commande : annoncer une combinaison", "commande", a_eu("combinaison:yago"), "")
	place(true); s.p[1].x = 17.8; s.p[1].z = -9.0; s.p[12].x = 5.0; c.mz = -1.0; c.kungfu = true; courir(70)
	noter("Commande : kung-fu", "commande", a_eu("passe-kung-fu") and a_eu("tir:kungfu"), "réception et tir avant de retomber")
	neuf(3); s.entrainer("combo", 0); s.entr = {}; s.auto = false; c.team = 1; courir(3)
	var j0 := c.joueur; c.changer = true; courir(2)
	noter("Commande : changer de défenseur", "commande", c.joueur != j0 and c.joueur >= 7, "%d puis %d" % [j0, c.joueur])
	c.contre = true; courir(4)
	noter("Commande : contrer", "commande", s.p[c.joueur].act == Joueur.CONTRE and s.p[c.joueur].y > 0.0, "saut bras levés")
