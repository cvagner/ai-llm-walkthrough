class_name MenuTactile
## Menus pour les doigts : peu de choix par page, boutons d'au moins 7 mm. Les réglages propres au clavier et aux manettes n'y figurent pas.

const AIDE := [["Pouce gauche", "Se déplacer. Le stick apparaît là où le pouce se pose."],
	["TIR", "Garder appuyé pour armer, relâcher pour tirer. Glisser vers un coin pour viser ; sinon, le coin le plus ouvert est choisi."],
	["PASSE", "Appuyer, glisser vers un coéquipier, relâcher : l'anneau jaune montre qui recevra. Sans glisser, la passe suit le stick. Glisser puis revenir avant de relâcher : passe feintée."],
	["Feinte de tir", "Jet de 7 m : garder TIR appuyé, le tireur feinte ; relâcher, il tire. À l'aile : toucher TIR de nouveau pendant le saut."],
	["DUEL", "Appuyer et glisser du côté où passer. Vers l'arrière, ou sans direction : roulette."],
	["COMBI", "Lance une combinaison choisie selon le porteur du ballon."],
	["En défense", "CONTACT : garder appuyé pour monter au contact. CONTRE : sauter au contre. JOUEUR : changer de défenseur. SYSTÈME : changer de défense."],
	["Duel au tir", "L'écran entier sert à viser : glisser un pouce vers le coin, en surveillant le gardien."]]

static func _gros(ui: Affichage, t: String, f: Callable, fort := false, choisi := false) -> Button:
	var b := ui._bouton(t, func(): _plein_ecran(); f.call(), fort, choisi)
	b.add_theme_font_size_override("font_size", 34 if fort else 28)
	b.custom_minimum_size = Vector2(120, 92 if fort else 74); b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS # le doigt peut faire défiler la page en partant d'un bouton
	return b

## Rangée de boutons qui se partagent la largeur, pour les pages d'où l'on part.
static func _large(boutons: Array, haut: float) -> Control:
	for b: Button in boutons:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.custom_minimum_size.y = haut
	return _rangee(boutons)

## Sur un téléphone, le navigateur ne laisse passer en plein écran qu'après un appui.
static func _plein_ecran() -> void:
	if OS.has_feature("web") and Tactile.telephone():
		JavaScriptBridge.eval("(function(){var d=document.documentElement;if(document.fullscreenElement||!d.requestFullscreen)return;d.requestFullscreen({navigationUI:'hide'}).then(function(){return screen.orientation.lock('landscape')}).catch(function(){})})()", true)

static func _rangee(boutons: Array, titre := "", ui: Affichage = null) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	if titre != "":
		var l := ui._texte(titre, 26, ui.demi, Affichage.CLAIR)
		l.custom_minimum_size.x = 230; h.add_child(l)
	for b in boutons: h.add_child(b)
	return h

static func _choix(ui: Affichage, noms: Array, actuel: int, f: Callable) -> Array:
	var l := []
	for i in noms.size(): l.append(_gros(ui, noms[i], func(): f.call(i); ui.menu("reglages"), false, i == actuel))
	return l

static func _video(ui: Affichage) -> Array:
	return [_gros(ui, "Vidéo des 10\ndernières secondes", ui.jeu.partage.demander)] if ui.jeu.partage.prete() else []
static func construire(ui: Affichage, type: String) -> Control:
	var jeu: Node3D = ui.jeu
	var s: Simulation = jeu.s
	var accueil := s.phase == Regles.Phase.MENU
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9 if type == "reglages" else 18); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tete := HBoxContainer.new()
	var titre := ui._texte({accueil = "HANDBALL ARENA", entrainement = "ENTRAÎNEMENT", pause = "PAUSE", fin = "FIN DU MATCH", fin_seul = "FIN DU MATCH", ligne = "JOUER EN LIGNE", perdue = ui.titre_perdue(), reglages = "RÉGLAGES", aide = "COMMENT JOUER"}[type], 46, ui.gras)
	titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tete.add_child(titre)
	if type in ["entrainement", "reglages", "aide", "ligne"]: tete.add_child(_gros(ui, "Retour", func(): ui.menu("accueil" if accueil else "pause")))
	var suite := [_gros(ui, "Réglages", func(): ui.menu("reglages")), _gros(ui, "Comment jouer", func(): ui.menu("aide"))]
	var principal: Callable = jeu.quitter
	match type:
		"accueil":
			v.add_child(ui._texte("Hérons (vous) contre Atlas", 28, ui.moyen, Color("c7d0dd")))
			v.add_child(_large([_gros(ui, "Jouer", func(): jeu.jouer(false, ui.duree), true), _gros(ui, "Match d'exhibition", func(): jeu.jouer(true, ui.duree), true), _gros(ui, "Entraînement", func(): ui.menu("entrainement"), true)], 190.0))
			v.add_child(_large(([_gros(ui, "Jouer en ligne", func(): ui.menu("ligne"))] if Salon.possible() else []) + suite, 110.0))
			v.add_child(ui._texte("Match de 2 × %d min  ·  %s  ·  défense adverse %s  ·  duels au tir : %s" % [roundi(ui.duree / 60.0), ui.equipes(), Terrain.NOMS_DEF[s.def_sys[1]], "avec" if jeu.duels else "sans"], 24, ui.moyen, Color("c7d0dd")))
		"pause":
			v.add_child(_large([_gros(ui, "Reprendre", func(): jeu.basculer_pause(), true), _gros(ui, "Menu principal", principal)], 190.0))
			var plus := [_gros(ui, "Ralenti : %s" % ("oui" if jeu.ralenti else "non"), func(): jeu.ralenti = not jeu.ralenti; ui.menu("pause"))] if not s.entr.is_empty() else [] if s.auto else [_gros(ui, "Temps mort", func(): jeu.entree().temps_mort = true; jeu.basculer_pause())]
			v.add_child(_large(plus + _video(ui) + suite, 110.0))
		"ligne":
			var l := ui._texte(Affichage.AIDE_LIGNE, 26, ui.moyen)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
			v.add_child(_large([_gros(ui, "Face à face", func(): ui.creer_ligne(false), true), _gros(ui, "Même équipe,\ncontre l'ordinateur", func(): ui.creer_ligne(true), true)], 170.0))
			v.add_child(_large([_gros(ui, "J'ai reçu une invitation", func(): jeu.salon.coller())], 90.0))
			v.add_child(ui._texte(ui.reglages_ligne(), 24, ui.moyen, Color("c7d0dd")))
		"perdue":
			var l := ui._texte(ui.detail_perdue(), 24, ui.moyen)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
			v.add_child(_large([_gros(ui, "Finir contre l'ordinateur", jeu.finir_seul, true), _gros(ui, "Menu principal", principal)], 190.0))
		"fin", "fin_seul":
			v.add_child(ui._texte("HÉRONS %d – %d ATLAS" % [s.score[0], s.score[1]], 44, ui.gras, Affichage.CLAIR))
			v.add_child(_large([_gros(ui, ui.texte_rejouer(), jeu.rejouer, true), _gros(ui, "Menu principal", principal)], 190.0))
			if not _video(ui).is_empty(): v.add_child(_large(_video(ui), 110.0))
		"reglages":
			if accueil:
				var durees := [120.0, 300.0, 600.0, 1800.0]
				v.add_child(_rangee(_choix(ui, ["2 × 2 min", "2 × 5 min", "2 × 10 min", "2 × 30 min"], durees.find(ui.duree), func(i): ui.duree = durees[i]), "Durée", ui))
				v.add_child(_rangee(_choix(ui, Array(Terrain.NOMS_DEF), s.def_sys[1], func(i): s.def_sys[1] = i), "Défense adverse", ui))
				v.add_child(_rangee(_choix(ui, jeu.MODES, jeu.mode, func(i): jeu.choisir_mode(i)) + [_gros(ui, "Duels au tir : %s" % ("avec" if jeu.duels else "sans"), func(): jeu.duels = not jeu.duels; ui.menu("reglages"), false, jeu.duels)], "Équipes", ui))
			v.add_child(_rangee(_choix(ui, ["Match", "Rapprochée", "Tactique"], jeu.vue, func(i): jeu.vue = i) + [_gros(ui, "Courses annoncées : %s" % ("oui" if jeu.traces.actif else "non"), func(): jeu.traces.actif = not jeu.traces.actif; ui.menu("reglages"), false, jeu.traces.actif)], "Caméra", ui))
			v.add_child(_rangee(_choix(ui, jeu.QUALITES, jeu.qualite, func(i): jeu.choisir_qualite(i)) + [_gros(ui, "Mesures", func(): ui.l_mesures.visible = not ui.l_mesures.visible; ui.menu("reglages"), false, ui.l_mesures.visible)], "Image", ui))
			v.add_child(_rangee(_choix(ui, Array(Son.NIVEAUX), jeu.son.niveau, func(i): jeu.son.niveau = i), "Son", ui))
		"aide":
			for a in AIDE + [["Sources", Affichage.CREDITS]]:
				var h := _rangee([], a[0], ui)
				var l := ui._texte(a[1], 24 if a[0] != "Sources" else 19, ui.moyen, Color.WHITE)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				h.add_child(l); v.add_child(h)
		"entrainement":
			var combis := []
			for i in Combinaisons.LISTE.size():
				for j in Combinaisons.LISTE[i].v.size(): combis.append(["%s : %s" % [Combinaisons.LISTE[i].n, Combinaisons.LISTE[i].v[j].n], "combo", i, j])
			for g in [["Tirs", range(Gestes.TIRS.size()).map(func(i): return [Gestes.TIRS[i].nom, "tir", i, 0])], ["Duels", range(Duels.PIVOT).map(func(i): return [Duels.LISTE[i].nom, "duel", i, 0])],
				["Feintes", [["De passe", "feinte", 0, 0], ["De tir, à l'aile", "tir", Gestes.AILIER, 0], ["De tir, sur un jet de 7 m", "tir", Gestes.SEPT_M, 0]]],
				["Duel au tir", [["Choisir son coin pendant l'envol", "face", 0, 0]]], ["Combinaisons", combis], ["Sans ballon", range(1, Appels.NOMS.size()).map(func(i): return [Appels.NOMS[i], "appel", i, 0])]]:
				v.add_child(ui._texte(g[0], 26, ui.demi, Affichage.CLAIR))
				var f := HFlowContainer.new()
				f.add_theme_constant_override("h_separation", 12); f.add_theme_constant_override("v_separation", 12)
				for x in g[1]: f.add_child(_gros(ui, x[0], func(): jeu.entrainer(x[1], x[2], x[3])))
				v.add_child(f)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var tout := VBoxContainer.new()
	tout.add_theme_constant_override("separation", 14)
	tout.add_child(tete); tout.add_child(sc)
	return tout
