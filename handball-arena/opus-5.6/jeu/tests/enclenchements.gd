extends SceneTree
## Enclenchements annoncés : chaque variante va à son terme, des deux côtés ; en match ils sont fréquents, variés et annoncés ;
## une personne aux commandes y a droit aussi, avec un à trois duels au tir par match de 4 minutes. Groupes : -- banc | match | personne
const PERSONNE := preload("res://tests/personne.gd")
var lignes: Array[String] = []

func noter(nom: String, ok: bool, detail: String) -> void:
	print("| %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])

func _initialize() -> void:
	var g := OS.get_cmdline_user_args()
	match g[0] if g.size() > 0 else "banc":
		"banc": _banc()
		"match": _match()
		"personne": _personne()
		"passe": _passe()
	quit()

## À l'entraînement : 6 essais par variante et par côté, contre les trois défenses.
func _banc() -> void:
	for ci in Combinaisons.LISTE.size():
		var c: Dictionary = Combinaisons.LISTE[ci]
		if not c.has("cri"): continue
		var n := 0; var bout := 0; var tirs := 0; var pire := 1.0; var ou := ""; var fautes := 0
		for vi in c.v.size():
			for inv in ([false] if c.has("fixe") else [false, true]):
				var der: int = Combinaisons.prendre(ci, inv).v[vi].s.size() - 1; var ici := 0
				for i in 6:
					var s := Simulation.new(); s.alea.seed = 1000 + i; s.def_sys = [0, i % 3]; s.creer_joueurs()
					s.entrainer("combo", ci, vi); s.entr.inverse = inv; s.preparer_entrainement()
					var k := s.ev_n; var et := -1; var tir := false
					for pas in 540:
						s.pas()
						if not s.tm[0].combo.is_empty(): et = maxi(et, s.tm[0].etape)
						for e in s.ev.slice(maxi(0, s.ev.size() - (s.ev_n - k))):
							if e.c.begins_with("tir:") and e.team == 0: tir = true
							if e.c in ["marcher", "3-secondes", "zone", "reprise-dribble", "faute-attaquant"] and e.team == 0 and not tir: fautes += 1
						k = s.ev_n
						if tir or s.entr.reset > 0.0: break
					n += 1; ici += int(et == der); tirs += int(tir)
				bout += ici
				if ici / 6.0 < pire: pire = ici / 6.0; ou = "%s%s" % [c.v[vi].n, ", à droite" if inv else ""]
		noter("Enclenchement « %s » joué jusqu'au bout" % c.cri, bout >= n * 0.70 and tirs >= n * 0.75 and fautes <= n * 0.06, "%d sur %d, %d tirs, %d fautes ; le moins sûr %.0f %% (%s)" % [bout, n, tirs, fautes, 100.0 * pire, ou])

func _match() -> void:
	var vus := {}; var total := 0; var peu := 99; var suite := 0; var muets := 0; var bras := 0; var att := 0; var inverses := 0
	for g in 4:
		var s := Simulation.new(); s.auto = true; s.creer_joueurs(); s.def_sys = [g % 3, (g + 1) % 3]; s.debuter(40 + g, 240.0)
		var k := s.ev_n; var n := 0; var der := ["", ""]; var cri := 0; var pos := -1
		while s.phase != Regles.Phase.FIN and s.t < 1500.0:
			s.pas()
			if s.poss != pos: pos = s.poss; att += 1
			for e in s.ev.slice(maxi(0, s.ev.size() - (s.ev_n - k))):
				if not e.c.begins_with("combinaison:"): continue
				n += 1; vus[e.c] = vus.get(e.c, 0) + 1
				if der[e.team] == e.c: suite += 1
				der[e.team] = e.c
				if s.cri_n == cri or s.cri.n == "" or not s.cri.has("j"): muets += 1
				elif s.p[s.cri.j].crie > 1.0 and s.p[s.cri.j].team == e.team and s.p[s.cri.j].role == Terrain.DC: bras += 1
				if s.tm[e.team].combo.has("inverse"): inverses += 1
				cri = s.cri_n
			k = s.ev_n
		total += n; peu = mini(peu, n)
	var fam := Combinaisons.LISTE.filter(func(c): return c.has("cri")).size()
	noter("Enclenchements fréquents en match", peu >= 8, "%.1f par match de 2 x 4 min, %d au moins, pour %.0f attaques" % [total / 4.0, peu, att / 4.0])
	noter("Enclenchements variés : toutes les familles, des deux côtés", vus.size() == fam and inverses >= total * 0.2, "%s ; %d partis de l'autre côté" % [vus, inverses])
	noter("Jamais deux fois de suite le même pour une équipe", suite <= total * 0.05, "%d fois sur %d" % [suite, total])
	noter("Chaque enclenchement est annoncé, bras levé par le demi-centre", muets == 0 and bras >= total * 0.9, "%d sans annonce, bras levé par le demi-centre %d fois sur %d" % [muets, bras, total])

func _personne() -> void:
	var duels: Array[int] = []; var encl := 0; var vus := {}; var att := 0
	for g in 12:
		var s := Simulation.new(); var c := Commande.new(); c.aide = true; s.commandes = [c]
		s.creer_joueurs(); s.def_sys = [g % 3, (g / 3) % 3]; s.debuter(60 + g, 120.0); s.preparer_duels(true, 60 + g)
		var qui = PERSONNE.new(g); var en := false; var n := 0; var k := s.ev_n; var pos := -1
		while s.phase != Regles.Phase.FIN and s.t < 720.0:
			qui.jouer(s, c); s.pas()
			if s.poss != pos:
				pos = s.poss
				if pos == 0: att += 1
			if not s.vs.is_empty() and not en: n += 1
			en = not s.vs.is_empty()
			for e in s.ev.slice(maxi(0, s.ev.size() - (s.ev_n - k))):
				if e.c.begins_with("combinaison:") and e.team == 0: encl += 1; vus[e.c.substr(12)] = vus.get(e.c.substr(12), 0) + 1
			k = s.ev_n
		duels.append(n)
	var tot := 0
	for n in duels: tot += n
	noter("Duel au tir : un à trois par match de 4 minutes", duels.max() <= 3 and duels.count(0) == 0 and tot >= 18, "%s sur %d matchs, soit %.1f en moyenne" % [duels, duels.size(), tot / float(duels.size())])
	noter("Les coéquipiers d'une personne enclenchent aussi", encl >= att * 0.2 and vus.size() == Combinaisons.LISTE.filter(func(c): return c.has("cri")).size(), "%d enclenchements pour %d attaques : %s" % [encl, att, vus])

## Une personne fait une passe pendant un enclenchement.
func _passe() -> void:
	# sa passe : au partenaire prévu sans direction ou en courant au but, à un autre en poussant franchement du côté opposé
	var bonnes := 0; var autres := 0; var essais := 0
	for ci in Combinaisons.LISTE.size():
		if not Combinaisons.LISTE[ci].has("cri"): continue
		for cas in 3:
			var s := Simulation.new(); var c := Commande.new(); s.commandes = [c]; s.alea.seed = 5; s.creer_joueurs(); s.entrainer("combo", ci, 0); s.entr = {}; s.auto = false
			for i in 6: s.pas()
			var h := s.porteur(); var pr := s.tm[0].suivant
			if h == null or h.team != 0 or pr < 0: continue
			c.mx = s.dir[0] if cas == 1 else 0.0
			c.mz = -signf(s.p[pr].z - h.z) if cas == 2 else 0.0
			c.passe = true; var cible := -1
			for i in 40:
				s.pas(); c.passe = false
				if s.b.etat == Regles.B_VOL: cible = s.b.cible; break
			if cas < 2: essais += 1; bonnes += int(cible == pr)
			else: autres += int(cible >= 0 and cible != pr)
	noter("Pendant un enclenchement, sa passe va au partenaire prévu, ou à celui qu'elle désigne", essais >= 12 and bonnes == essais and autres >= 4, "%d sur %d au partenaire prévu, %d à un autre en poussant à l'opposé" % [bonnes, essais, autres])
