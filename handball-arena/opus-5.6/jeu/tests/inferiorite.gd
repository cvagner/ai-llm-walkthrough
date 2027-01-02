extends SceneTree
## À un de moins : pas de pivot, il tient le poste laissé vide ; en défense, une ligne à cinq sans trou.
## godot --headless --script tests/inferiorite.gd -- <groupe>      Groupes : postes | cycle | personne
const PERSONNE := preload("res://tests/personne.gd")

func noter(nom: String, ok: bool, detail: String) -> void:
	print("| %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])

func _initialize() -> void:
	var g := OS.get_cmdline_user_args()
	match g[0] if g.size() > 0 else "postes":
		"postes": _postes()
		"cycle": _cycle()
		"personne": _personne()
	quit()

func _neuf(graine: int, duree: float, c: Commande = null) -> Simulation:
	var s := Simulation.new(); s.alea.seed = graine
	if c != null: s.commandes = [c]
	s.creer_joueurs(); s.placer_equipes(); s.auto = c == null; s.def_sys = [graine % 3, graine % 3]; s.debuter(graine, duree)
	return s
## Ces joueurs des Hérons restent dehors tout le match ; personne d'autre ne sort.
func _dehors(s: Simulation, l: Array) -> void:
	for q: Joueur in s.p:
		if q.arbitre: continue
		if q.id in l: q.off = true; q.exclu = 1; q.attend = false
		elif q.exclu > 0: q.exclu = 0; q.off = false; q.deux_min = 0
func _nouveaux(s: Simulation, k: int) -> Array:
	return s.ev.slice(maxi(0, s.ev.size() - (s.ev_n - k)))
## Un partenaire sans ballon est-il installé devant la surface, dans l'axe ?
func _au_pivot(s: Simulation, team: int) -> bool:
	for i in range(1, 7):
		var q := s.p[team * 7 + i]
		if not q.off and q.act == 0 and absf(q.z) < 5.0 and Terrain.zone_dist(s.u_de(q.x, s.dir[team]), q.z) < 7.3 and not (s.b.etat == Regles.B_TENU and s.b.porteur == q.id): return true
	return false

func _postes() -> void:
	# sur le papier : qui tient quoi, selon les absents
	var s := _neuf(1, 120.0); var mal := []
	for l: Array in [[1], [2], [3], [4], [5], [6], [1, 3], [2, 5], [1, 5], [3, 6], [1, 2, 3]]:
		_dehors(s, l); s._tenir_postes(0)
		var attendu := Terrain.PVT
		if not 6 in l:
			for r in [3, 2, 4, 1, 5]: if r in l: attendu = r; break
		var tenus := range(1, 7).filter(func(r: int) -> bool: return s.coeq(0, r) != null)
		if s.p[6].role != attendu or tenus.size() != 6 - l.size() or (6 in tenus) != (not 6 in l and attendu == 6) or attendu != 6 and s.coeq(0, attendu) != s.p[6]: mal.append(l)
	noter("À un de moins, le pivot tient le poste laissé vide", mal.is_empty(), "onze cas d'absents, deux ou trois à la fois compris" if mal.is_empty() else str(mal))
	# la ligne de défense
	var trous := [0.0, 0.0, 0.0, 0.0, 0.0]
	for l: Array in [[1], [2], [3], [4], [5], [6], [2, 5], [3, 6], [1, 2, 3]]:
		_dehors(s, l); var ts := []
		for i in range(1, 7): if not i in l: ts.append(s.places_def(0)[i].x)
		ts.sort()
		for k in ts.size() - 1: trous[l.size()] = maxf(trous[l.size()], ts[k + 1] - ts[k])
		if absf(ts[0] + ts[-1]) > 0.001: mal.append(l)
	_dehors(s, []); var memes := range(1, 7).all(func(i: int) -> bool: return Vector2(s.places_def(0)[i].x, s.places_def(0)[i].y) == Terrain.SYS_DEF[s.def_sys[0]][Terrain.RANG_DEF[i]])
	noter("En défense, la ligne se resserre : aucun trou à la place de l'exclu", mal.is_empty() and trous[1] < 0.42 and trous[3] < 0.55 and memes, "au plus %.1f m entre deux voisins à cinq ; au complet, le système choisi" % (trous[1] * 11.7))
	# en match : un absent permanent, chacun son tour
	var place := 0; var pivot := 0; var prises := {}; var large := 0.0; var interdits := []; var encl := {}; var att := 0; var buts := 0
	for r: int in [1, 2, 3, 5]:
		s = _neuf(r, 120.0); var ev := s.ev_n; var h := -1; var pos := -1; prises[r] = 0
		while s.phase != Regles.Phase.FIN and s.t < 700.0:
			_dehors(s, [r]); s.pas()
			if s.att != pos: pos = s.att; att += int(pos == 0)
			for e: Dictionary in _nouveaux(s, ev):
				if e.get("team", -1) != 0: continue
				if e.c.begins_with("combinaison:"): encl[e.c] = encl.get(e.c, 0) + 1
				if e.c in ["combinaison:yago", "combinaison:rentree-arriere", "bloc", "rentree"]: interdits.append(e.c)
			ev = s.ev_n
			if s.phase != Regles.Phase.JEU or s.coup_jete or s.poss != 0 or s.tm[0].st != Simulation.PLACE: continue
			place += 1; pivot += int(_au_pivot(s, 0))
			var z := range(1, 7).filter(func(i: int) -> bool: return not s.p[i].off).map(func(i: int) -> float: return s.p[i].z); large += z.max() - z.min()
			if s.b.etat == Regles.B_TENU and s.b.porteur != h:
				h = s.b.porteur
				if h == 6: prises[r] += 1
		buts += s.score[0]
	noter("À cinq, personne n'attend le ballon au poste de pivot", pivot < place * 0.05, "%.1f %% du temps d'attaque placée" % (100.0 * pivot / place))
	noter("À cinq, toute la largeur est tenue et le pivot joue à son nouveau poste", large / place > 15.0 and prises.values().min() >= 5, "%.1f m d'une aile à l'autre ; prises de balle du pivot, selon l'absent : %s" % [large / place, prises.values()])
	noter("À cinq, des enclenchements, mais aucun qui passe par un pivot", interdits.is_empty() and encl.size() >= 3, str(encl) + (" ; en trop : %s" % str(interdits) if not interdits.is_empty() else ""))
	noter("À cinq, l'équipe marque encore", buts >= att * 0.25, "%d buts en %d attaques" % [buts, att])

## De vraies exclusions, en match : le pivot change de poste, puis reprend le sien. Deux matchs par système de défense : le nombre d'exclusions varie trop d'un match à l'autre pour en juger sur un seul.
func _cycle() -> void:
	var fautes := 0; var tard := 0; var parti := 0; var repris := 0; var sig := []; var pire := 0.0; var encours := 0
	for g: int in [3, 7, 8, 12, 13, 14, 12]:
		var s := _neuf(g, 200.0); var ecart := [0.0, 0.0]; var avant := [6, 6]; var ev := s.ev_n
		while s.phase != Regles.Phase.FIN and s.t < 1100.0:
			s.pas()
			for e: Dictionary in _nouveaux(s, ev): fautes += int(e.c == "2min")
			ev = s.ev_n
			for te in 2:
				var pv := s.p[te * 7 + 6]; var vides := range(1, 6).filter(func(i: int) -> bool: return s.p[te * 7 + i].exclu in [1, 2])
				var juste := pv.role == 6 if vides.is_empty() or pv.off else pv.role in vides
				ecart[te] = 0.0 if juste else ecart[te] + Regles.DT
				pire = maxf(pire, ecart[te])
				if pv.role != avant[te]:
					parti += int(avant[te] == 6); repris += int(pv.role == 6); avant[te] = pv.role
		for te in 2: encours += int(s.p[te * 7 + 6].role != 6) # fini à un de moins : le retour n'a pas eu lieu
		if g == 12: sig.append([s.score.duplicate(), s.ev.size(), snappedf(s.b.x, 0.0001), snappedf(s.p[3].x, 0.0001)])
	noter("Exclusion, puis retour : le pivot quitte son poste et le reprend", parti >= 7 and repris == parti - encours and encours <= 4 and pire < 6.0, "%d exclusions, %d départs, %d retours ; au plus %.1f s d'attente, le temps de finir son action" % [fautes, parti, repris, pire])
	noter("Même graine, même match, exclusions comprises", sig[0] == sig[1], "score %s, %d événements" % [sig[0][0], sig[0][1]])
	# l'entraînement repart toujours avec chacun à son poste
	var s := _neuf(1, 120.0); _dehors(s, [3]); s._tenir_postes(0); var joue: bool = s.p[6].role == 3
	s.entrainer("combo", 1, 2)
	noter("À l'entraînement, le pivot est à son poste", joue and s.p[6].role == 6 and s.coeq(0, 6) == s.p[6], "après un match quitté à un de moins")

## Une personne aux commandes des Hérons, son demi-centre exclu.
func _personne() -> void:
	var c := Commande.new(); c.aide = true
	var tenu := 0; var passes := 0; var pertes := 0; var pivot := 0; var place := 0; var lances := []; var refus := 0
	for g in 2:
		var s := _neuf(5 + g, 180.0, c); var qui = PERSONNE.new(g); var ev := s.ev_n; var h := -1; var yago := 0.0
		while s.phase != Regles.Phase.FIN and s.t < 1000.0:
			_dehors(s, [3]); qui.jouer(s, c)
			var q := s.porteur()
			c.combinaison = -1
			if q != null and q.ctrl >= 0 and s.t > yago and s.tm[0].st == Simulation.PLACE and not s.coup_jete: c.combinaison = 1; yago = s.t + 20.0 # elle demande un yago
			var demande := c.combinaison == 1 # remis à zéro pendant le pas
			s.pas(); refus += int(demande and "impossible" in s.msg and s.msg_t > 1.75)
			for e: Dictionary in _nouveaux(s, ev):
				if e.get("team", -1) == 0 and e.c in ["combinaison:yago", "combinaison:rentree-arriere", "bloc", "rentree"]: lances.append(e.c)
			ev = s.ev_n
			if s.phase != Regles.Phase.JEU or s.coup_jete or s.poss != 0 or s.tm[0].st != Simulation.PLACE: continue
			place += 1; pivot += int(_au_pivot(s, 0))
			if s.b.etat == Regles.B_TENU and s.b.porteur != h:
				if h >= 0 and h < 7: passes += 1
				h = s.b.porteur; tenu += int(h == 6)
	noter("Une personne joue à cinq : pas de pivot, le ballon passe par son remplaçant", pivot < place * 0.06 and tenu >= 6, "%d prises de balle du pivot devenu demi-centre ; %.1f %% du temps avec quelqu'un à 6 m" % [tenu, 100.0 * pivot / maxi(1, place)])
	noter("Un yago demandé à cinq est refusé, avec un message", lances.is_empty() and refus >= 3, "%d refus, aucun bloc ni deuxième pivot" % refus)
