extends Node3D
## Boucle de jeu : fait avancer la simulation à pas fixe, affiche une image interpolée entre deux pas, gère caméras, ralentis et menus.

const I = preload("res://vue/instantane.gd")
const TETES := [0, 1, 2, 3, 4, 5, 6, 7, 8, 2, 0, 5, 4, 1, 9, 3]
const MEMOIRE := 1200 ## instantanés gardés pour le ralenti (20 s) : une faute n'est parfois sanctionnée qu'à la fin d'une longue action

var s := Simulation.new()
var cmd := Commande.new()       ## première personne
var cmd2 := Commande.new()      ## seconde personne
enum { SEUL, FACE_A_FACE, ENSEMBLE }
var a_deux := SEUL              ## une personne, deux adversaires ou deux coéquipiers
var deux_manettes := false      ## à deux : deux manettes, sinon clavier et manette
const TEINTES := [Color("59ffed"), Color("ffa53d")] ## anneau et tableau de bord de chaque personne
var gens: Array[Personnage] = []
var salle: Salle
var cam := Camera3D.new()
var ballon: MeshInstance3D
var anneaux: Array[MeshInstance3D] = []
var cible: MeshInstance3D    ## anneau jaune sous le coéquipier que désigne le pouce posé sur PASSE, ou que l'enclenchement attend
var repere: MeshInstance3D   ## anneau blanc sous le porteur, quand ce n'est pas le joueur dirigé
var ombres := MultiMeshInstance3D.new() ## ombre de contact sous chaque pied
var ui: Affichage
var tactile := Tactile.new()
var ambiance := Ambiance.new()
var son := Son.new()
var real := Realisation.new() ## passages de la caméra sur le public
var arrivee := EntreeEquipes.new() ## entrée des équipes avant le premier match
var partage := Partage.new() ## vidéo des dix dernières secondes
var traces := Traces.new() ## courses prévues d'un enclenchement annoncé, au sol
var avant: PackedFloat32Array
var apres: PackedFloat32Array
var acc := 0.0
var pause := true
var vue := 0               ## caméra : 0 retransmission, 1 rapprochée, 2 tactique
var camera_libre := false  ## placée par un script de contrôle
var geste: int:            ## geste de tir choisi par la première personne
	get: return entree().geste
	set(v): entree().geste = v
var ligne: PartieEnLigne   ## match à deux machines ; nul : tout se passe ici
var salon := Salon.new()
var _fige := 0.0           ## temps passé à attendre l'autre machine
var _pause_voulue := false ## la pause précédait la perte de l'autre joueur
var ralenti := false
var prechauffe := 8        ## images pendant lesquelles tout est dessiné, pour compiler les matériaux
var film: Array[PackedFloat32Array] = []
var but_a := -1            ## indice du but dans le film
var rejeu := {}
var faute_vue := -1.0     ## instant de la dernière faute revue au ralenti (RalentiFaute)
enum { TRES_LEGERE, LEGERE, NORMALE, ELEVEE }
const QUALITES := ["Très légère", "Légère", "Normale", "Élevée"]
var qualite := LEGERE
static var reglages := "user://reglages.cfg" ## choix gardés d'un lancement à l'autre ; dans un navigateur, sur l'appareil
enum { AU_HASARD, MASCULIN, FEMININ }
const MODES := ["Au hasard", "Masculin", "Féminin"]
var mode := AU_HASARD      ## réglage : au hasard, hommes ou femmes sont tirés au sort à chaque match
var _tirage := -1          ## tirage fait dès le chargement, pour le premier match ; -1 : aucun
var allege := Allege.new() ## matériaux de l'image très légère
var _baisse := 0           ## 0 : l'image n'a pas encore baissé d'elle-même, 1 : elle a baissé, 2 : baisse refusée dans les réglages, elle ne se répète plus
var _descente := 0.0       ## secondes laissées au jeu pour s'arrêter avant de passer à l'image très légère
var _tour := 0
var _qt := 0.0
var _qn := 0
var _lentes := 0
var ecart := Vector3.ZERO  ## écart entre le ballon affiché et celui de la simulation, résorbé après le lâcher
var ecart_main := Vector3.ZERO ## écart entre la main affichée et la main calculée
var c_pos := Vector3(0, 10.6, 23)
var c_but := Vector3(0, 1.1, -0.2)
var c_fov := 28.6
var duels := true          ## réglage : duels au tir pendant le match
var duel_t := 0.0          ## temps réel écoulé depuis le début du duel en cours
var allure := 1.0          ## vitesse de jeu affichée, lissée
var viseur: MeshInstance3D ## anneau dans le but, là où le tir est visé au doigt ; celui du duel au tir est une mire (Mire)
var immersif := false
var _retard := PackedFloat32Array() ## temps écoulé depuis la dernière pose calculée de chaque joueur
var gros_plan := false     ## la caméra montre l'arbitre qui sanctionne

var tenues := []             ## palettes du match (voir Tenues)
var _maillots := PackedColorArray() ## pour les reflets dans le sol
var _shorts := PackedColorArray()

# ---------- construction, étape par étape : dans un navigateur, la page de chargement annonce chacune
## [ce que lit la personne qui attend, part du temps de démarrage, travail]. Parts mesurées dans Chrome, sur ordinateur et téléphone simulé.
func _etapes() -> Array:
	return [["Montage de la salle", 0.21, _monter_salle], ["Arrivée du public", 0.18, func() -> void: salle.garnir()], ["Installation des bancs", 0.24, func() -> void: salle.abords()],
		["Entrée des équipes et des arbitres", 0.15, _entrer], ["Sons, ballon et menus", 0.22, _finir]]

func _ready() -> void:
	var page := Attente.suivie()
	set_process(not page)
	for e: Array in _etapes():
		if page:
			Attente.annoncer(e[0], e[1])
			await get_tree().process_frame # le navigateur a affiché l'annonce
		e[2].call()
		if qualite == TRES_LEGERE: allege.appliquer(salle, gens, true) # ce que l'étape vient d'ajouter, avant sa première image
		if page: await get_tree().process_frame # les nouveaux matériaux viennent d'être dessinés, donc compilés
	set_process(true)
	if page: # l'écran de chargement couvre encore les images de préchauffe et la première vue du menu
		for i in prechauffe + 4: await get_tree().process_frame
		Attente.finir()

func _monter_salle() -> void:
	Entrees.declarer()
	cmd.aide = true; cmd2.aide = true
	s.commandes = [cmd]
	if get_tree().current_scene == self: # le jeu lui-même, et non un script de contrôle : ceux du premier match entrent tout de suite
		mode = mode_de_depart(); s.feminin = tirer(); _tirage = int(s.feminin)
	s.creer_joueurs(); s.placer_equipes()
	add_child(cam)
	cam.near = 0.15; cam.far = 120.0; cam.position = Vector3(0, 9, 13); cam.fov = 100.0; cam.look_at(Vector3(0, 1, -4), Vector3.UP) # pendant le chargement, tout est dans le champ
	tenues = Tenues.premieres(s.feminin)
	salle = Salle.new(); salle.feminin = s.feminin; salle.tenues = tenues
	add_child(salle)
	_regler_qualite(qualite_de_depart(Tactile.telephone())) # avant la première image : elle change les ombres, donc les matériaux à compiler

func _entrer() -> void:
	for q in s.p:
		var g := Personnage.new()
		add_child(g)
		g.construire(q, tenues, TETES[q.id])
		g.autres = gens; gens.append(g)
	_refleter_tenues()
func _refleter_tenues() -> void:
	_maillots.clear(); _shorts.clear()
	for q in s.p: var c := Tenues.palette(tenues, Tenues.rang(q), s.feminin); _maillots.append(c[Tenues.BASE]); _shorts.append(c[Tenues.SHORT])
## Couleurs du match : rien n'est reconstruit, les matériaux reçoivent une autre palette.
func teindre(noms: Array) -> void:
	if noms == tenues: return
	tenues = noms; salle.public.teindre(noms, s.feminin); _refleter_tenues()
	for i in gens.size(): gens[i].corps.set_shader_parameter("couleurs", Tenues.palette(noms, Tenues.rang(s.p[i]), s.feminin))

func _finir() -> void:
	ballon = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = s.br; sm.height = s.br * 2.0; sm.radial_segments = 32; sm.rings = 16
	var bm := ShaderMaterial.new()
	bm.shader = load("res://vue/ballon.gdshader")
	ballon.mesh = sm; ballon.material_override = bm
	add_child(ballon)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.40; tm.outer_radius = 0.47; tm.rings = 40; tm.ring_segments = 6
	for c in [TEINTES[0], TEINTES[1], Color(1, 1, 1, 0.75), Tactile.JAUNE]:
		var am := StandardMaterial3D.new()
		am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; am.albedo_color = c
		if c.a < 1.0:
			am.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var an := MeshInstance3D.new()
		an.mesh = tm
		if c.a == 1.0: # sous les joueurs dirigés : large, pour se repérer d'un coup d'œil
			an.mesh = tm.duplicate(); an.mesh.inner_radius = 0.42; an.mesh.outer_radius = 0.66
		an.material_override = am; an.scale = Vector3(1, 0.12, 1); an.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; an.visible = false
		add_child(an)
		anneaux.append(an)
	cible = anneaux.pop_back(); repere = anneaux.pop_back()
	viseur = MeshInstance3D.new()
	var vm := TorusMesh.new()
	vm.inner_radius = 0.135; vm.outer_radius = 0.175; vm.rings = 40; vm.ring_segments = 8
	var va := StandardMaterial3D.new()
	va.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; va.albedo_color = TEINTES[0]; va.no_depth_test = true; va.render_priority = 10
	viseur.mesh = vm; viseur.material_override = va; viseur.rotation.z = PI * 0.5; viseur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; viseur.visible = false
	add_child(viseur)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
	var qm := PlaneMesh.new()
	qm.size = Vector2(1, 1); mm.mesh = qm; mm.instance_count = I.JOUEURS * 3 # les pieds, puis les corps, montrés par la seule image très légère
	var om := ShaderMaterial.new()
	om.shader = load("res://vue/contact.gdshader")
	ombres.multimesh = mm; ombres.material_override = om; ombres.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; ombres.custom_aabb = AABB(Vector3(-25, -1, -15), Vector3(50, 3, 30))
	add_child(ombres)
	add_child(traces); traces.brancher(self)
	son.femmes = s.feminin; add_child(son)
	ui = Affichage.new()
	add_child(ui)
	ui.brancher(self); real.brancher(self)
	add_child(partage); partage.brancher(self)
	add_child(arrivee); arrivee.brancher(self)
	_retard.resize(I.JOUEURS)
	avant = I.prendre(s); apres = avant
	_regler_qualite(qualite) # le public est arrivé depuis
	if Tactile.telephone(): passer_au_tactile(true)
	_camera(0.0, true)
	ui.menu("accueil")
	add_child(salon); salon.brancher(self)
	Input.joy_connection_changed.connect(_manette_changee)

# ---------- lancement, appelé par les menus et les scripts de contrôle
## Une graine imposée rejoue un match connu : il est masculin et dans les premières couleurs, sauf demande contraire.
func jouer(auto: bool, duree: float, graine := -1, femmes := false, noms := []) -> void:
	equiper(tirer() if graine < 0 else femmes)
	s.auto = auto; _asseoir(auto)
	if auto: # exhibition : même défense des deux côtés
		s.def_sys = [s.def_sys[1], s.def_sys[1]]
	var g := graine if graine >= 0 else int(Time.get_ticks_usec()) & 0xffffff
	teindre(noms if not noms.is_empty() else Tenues.tirer(g, s.feminin) if graine < 0 else Tenues.premieres(s.feminin))
	s.debuter(g, duree); s.preparer_duels(duels and not auto, g)
	_lancer(0)
	if not arrivee.lancer(graine, g, arrivee.premier): real.lancer(graine)
## Hommes ou femmes au prochain match. Le tirage a son propre hasard : celui de la simulation n'y perd rien.
func tirer() -> bool:
	var f := mode == FEMININ or mode == AU_HASARD and (_tirage == 1 if _tirage >= 0 else randf() < 0.5)
	_tirage = -1
	return f
## Simulation, personnages, remplaçants et ballon changent ensemble ; rien n'est refait si les bonnes équipes sont déjà là.
func equiper(femmes: bool) -> void:
	if s.feminin != femmes or s.p.is_empty(): s.feminin = femmes; s.creer_joueurs(); s.placer_equipes()
	if gens[0].femme == femmes: return
	for g in gens: g.free()
	gens.clear(); tenues = Tenues.premieres(femmes); _entrer(); _retard.fill(0.0)
	salle.feminin = femmes; salle.public.remplacants(-8.4, 0, tenues, femmes); salle.public.remplacants(8.4, 1, tenues, femmes)
	son.annonceurs(femmes)
	ballon.mesh.radius = s.br; ballon.mesh.height = s.br * 2.0
	if qualite == TRES_LEGERE: allege.appliquer(salle, gens, true)
func mode_de_depart() -> int:
	var f := ConfigFile.new(); f.load(reglages)
	return maxi(AU_HASARD, MODES.find(str(f.get_value("match", "equipes", MODES[AU_HASARD]))))
func choisir_mode(n: int) -> void:
	mode = n; _tirage = -1
	if n != AU_HASARD and s.phase == Regles.Phase.MENU: equiper(n == FEMININ) # on les voit arriver derrière le menu
	var f := ConfigFile.new(); f.load(reglages); f.set_value("match", "equipes", MODES[n]); f.save(reglages)
## Répartit les appareils et les équipes entre les personnes.
func _asseoir(seul: bool) -> void:
	var deux := a_deux != SEUL and not seul
	cmd.source = ("a_" if deux_manettes else "c_") if deux else ""
	cmd2.source = "b_" if deux_manettes else "a_"
	cmd.team = 0; cmd2.team = 1 if a_deux == FACE_A_FACE else 0
	s.commandes.assign([cmd, cmd2] if deux else [cmd])
## Combien de manettes manquent pour le mode choisi.
func manettes_manquantes() -> int:
	return 0 if a_deux == SEUL else maxi(0, (2 if deux_manettes else 1) - Entrees.manettes.size())
func _manette_changee(_appareil: int, branchee: bool) -> void:
	Entrees.recenser()
	if s.phase == Regles.Phase.MENU:
		ui.menu("accueil")
	elif not branchee and s.commandes.size() > 1 and manettes_manquantes() > 0 and s.phase != Regles.Phase.FIN:
		pause = true; ui.menu("pause")

# ---------- match à deux machines
## Ce que remplissent les appareils : en ligne, une saisie qui part aussi vers l'autre machine ; sinon, directement la commande lue par la simulation.
func entree() -> Commande:
	return ligne.saisie if ligne != null else cmd
## Simulation et commandes neuves : rien d'un match précédent ne doit rendre les deux machines différentes.
func commencer_ligne(p: PartieEnLigne) -> void:
	var aide := cmd.aide
	ligne = p; a_deux = SEUL; _fige = 0.0
	s = Simulation.new(); cmd = Commande.new(); cmd2 = Commande.new()
	equiper(p.reglages.get("feminin", false)); teindre(Tenues.tirer(p.graine(), s.feminin)) # même graine, donc mêmes couleurs sur les deux appareils
	s.commandes.assign([cmd, cmd2] if p.moi == 0 else [cmd2, cmd])
	s.commandes[1].team = 0 if p.reglages.ensemble else 1
	s.def_sys = [0, p.reglages.defense]
	s.debuter(p.graine(), p.reglages.duree); s.preparer_duels(p.reglages.duels, p.graine())
	p.commencer(s); p.saisie.aide = aide; cmd.aide = aide
	_lancer(0)
	if not arrivee.lancer(-1, p.graine(), p.manche == 0 and p.reglages.get("entree", false)): real.lancer(-1)
func _suivre_ligne() -> void:
	var fini := s.phase == Regles.Phase.FIN
	if ligne.perdue() or ligne.ecart >= 0:
		if fini and ui.page != "fin_seul": ui.menu("fin_seul")
		elif not fini and ui.page != "perdue": _pause_voulue = pause; pause = true; ui.menu("perdue")
	elif ui.page == "perdue": # l'autre est revenu
		pause = _pause_voulue; ui.fermer_menu(); ui.page = ""
		if pause: ui.menu("pause")
	elif fini and ligne.revanche and ligne.sa_revanche:
		ligne.manche += 1; commencer_ligne(ligne)
	ligne.en_pause = pause and s.phase != Regles.Phase.FIN
	ui.attendre("" if pause else "L'autre joueur a quitté l'écran du jeu" if ligne.son_absence and _fige > 0.6 else "L'autre joueur a mis le match en pause" if ligne.sa_pause else "En attente de l'autre joueur…" if _fige > 0.6 else "")
## L'autre personne est partie : l'ordinateur joue à sa place.
func finir_seul() -> void:
	ligne = null; salon.raccrocher(); ui.attendre("")
	for c in s.commandes: c.arme = false; c.vider()
	s.commandes.assign([cmd]); s.vs = {}
	pause = false; ui.fermer_menu()
func rejouer() -> void:
	if ligne == null: jouer(s.auto, ui.duree)
	else: ligne.revanche = true; ui.menu("fin")
## Retour au menu principal, d'où que l'on vienne.
func quitter() -> void:
	if ligne != null:
		ligne.quitter(); ligne = null; salon.raccrocher(); ui.attendre("")
		s.commandes.assign([cmd]); s.vs = {}
	s.phase = Regles.Phase.MENU; s.entr = {}; rejeu = {}
	ui.menu("accueil")

func entrainer(kind: String, a: int, vi := 0) -> void:
	_asseoir(true)
	if mode != AU_HASARD: equiper(mode == FEMININ) # sinon, ceux qui sont là
	s.preparer_duels(false, 0); s.entrainer(kind, a, vi)
	_lancer(2 if kind in ["combo", "appel", "feinte"] else 1)
func _lancer(v: int) -> void:
	partage.oublier(); film.clear(); but_a = -1; faute_vue = -1.0; rejeu = {}; acc = 0.0; vue = v; pause = false; real.oublier(); arrivee.oublier(); traces.effacer()
	avant = I.prendre(s); apres = avant
	_camera(0.0, true)
	ui.fermer_menu()

## Pendant un enclenchement, à qui la personne qui a le ballon doit le donner ; -1 : personne.
func _suite_enclenchement() -> int:
	var h := s.porteur()
	if h == null or h.ctrl < 0 or ligne != null and s.commandes[h.ctrl] != cmd: return -1
	var e := s.tm[h.team]
	var r: Joueur = s.coeq(h.team, e.suivant) if not e.combo.is_empty() and e.suivant >= 0 else null
	return r.id if r != null else -1

func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_image(minf(dt, 0.1))
	_mesurer(dt, (Time.get_ticks_usec() - t0) / 1000.0)

func _image(dt: float) -> void:
	if Input.is_action_just_pressed("plein_ecran"):
		var plein := DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if plein else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if Input.is_action_just_pressed("son"):
		son.niveau = 2 if son.niveau == 0 else 0
		ui.annoncer("Son coupé" if son.niveau == 0 else "Son rétabli")
	if Input.is_action_just_pressed("pause") and not arrivee.tourne(): basculer_pause()
	if Input.is_action_just_pressed("video") and not arrivee.tourne() and s.phase != Regles.Phase.MENU: partage.demander()
	if tactile.actif and not pause and get_window().size.x < get_window().size.y: basculer_pause() # tenu à la verticale
	if ligne != null:
		ligne.recevoir(); _suivre_ligne()
	if partage.tourne(): partage.avancer(dt)
	elif not pause and arrivee.tourne(): arrivee.avancer(dt)
	elif not pause:
		_commandes_generales()
		if gros_plan and _abrege():
			if ligne != null: ligne.abreger = true
			else: s.abreger_sanction()
		if rejeu.is_empty():
			if not real.retient(): _avancer(dt)
		else:
			_rejouer(dt)
		real.suivre(dt)
	if ligne != null: ligne.envoyer()
	tactile.touche = false; tactile.maj()
	_afficher(dt if not pause or partage.tourne() else 0.0)
	partage.maj(dt)
	_surveiller(dt)

func basculer_pause() -> void:
	if partage.tourne(): partage.interrompre(); return
	if s.phase == Regles.Phase.MENU or s.phase == Regles.Phase.FIN: return
	pause = not pause
	if not pause: AudioServer.set_bus_mute(0, false)
	if pause: ui.menu("pause")
	else: ui.fermer_menu()
## Une passe ou un tir, de n'importe quel appareil, ou l'écran touché : abrège un ralenti ou une sanction.
func _abrege() -> bool:
	return tactile.touche or Input.is_action_just_pressed("passe") or Input.is_action_just_pressed("tir")

## Affichage pour les doigts ou pour le clavier et les manettes. Un téléphone commence avec le premier ; toucher l'écran ou appuyer sur une touche fait changer.
func passer_au_tactile(oui: bool) -> void:
	tactile.actif = oui; tactile.oublier()
	if oui: a_deux = SEUL; entree().aide = true; entree().geste = -1
	ui.adapter()
	if ui.voile.visible: ui.menu(ui.page)
## Appel reçu, changement d'application : le jeu se met en pause et se tait, jusqu'au retour.
func _notification(quoi: int) -> void:
	if quoi in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and tactile.actif:
		AudioServer.set_bus_mute(0, true)
		if partage.tourne(): partage.interrompre(Partage.COUPE)
		if not pause: basculer_pause()
	elif quoi in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		AudioServer.set_bus_mute(0, false)

var mesures := {n = 0, img = 0.0, pire = 0.0, script = 0.0, script_pire = 0.0}
## F3 : temps par image et temps de script, en moyenne sur une seconde.
func _mesurer(dt: float, script: float) -> void:
	if Input.is_action_just_pressed("mesures"):
		ui.l_mesures.visible = not ui.l_mesures.visible
	var m := mesures
	m.n += 1; m.img += dt * 1000.0; m.pire = maxf(m.pire, dt * 1000.0); m.script += script; m.script_pire = maxf(m.script_pire, script)
	if m.img >= 1000.0:
		if tactile.actif and m.img / m.n < 9.2: Engine.max_fps = 60 # écran à 120 images par seconde : une sur deux, régulières
		if ui.l_mesures.visible:
			ui.l_mesures.text = "image %.1f ms (pire %.0f) · script %.1f ms (pire %.0f) · image %s" % [m.img / m.n, m.pire, m.script / m.n, m.script_pire, QUALITES[qualite].to_lower()] + (" · " + ligne.bilan() if ligne != null else "")
			print(ui.l_mesures.text)
		mesures = {n = 0, img = 0.0, pire = 0.0, script = 0.0, script_pire = 0.0}

func _commandes_generales() -> void:
	if Input.is_action_just_pressed("camera"):
		vue = (vue + 1) % 3
		if vue == 1 and s.commandes.size() > 1 and ligne == null: # la vue rapprochée ne suit qu'une personne
			vue = 2
	if Input.is_action_just_pressed("ralenti") and not s.entr.is_empty():
		ralenti = not ralenti

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.physical_keycode >= KEY_0 and e.physical_keycode <= KEY_9:
		if s.commandes[0].source in ["", "c_"]:
			geste = int(e.physical_keycode - KEY_0) - 1

func _avancer(dt: float) -> void:
	if s.phase == Regles.Phase.MENU:
		return
	if ligne != null: ligne.suivre(cmd)
	for c in s.commandes if ligne == null else [ligne.saisie]:
		c.mire = _mire(c)
		if tactile.actif: tactile.lire(c, _lacet())
		else: Entrees.lire(c, _lacet(), dt)
		arrivee.taire(c)
	var apres_but: bool = s.phase == Regles.Phase.ARRET and s.rs.type == "eng" and s.rs.t < 1.6 and s.b.etat == Regles.B_FILET and (s.proces.is_empty() or s.proces.t < 0.0)
	duel_t = duel_t + dt if not s.vs.is_empty() and s.vs.e <= DuelTir.ARME else 0.0
	allure += (_allure_duel() - allure) * (1.0 - exp(-dt * 16.0))
	var train: float = allure if not s.vs.is_empty() or allure < 0.98 else 0.3 if ralenti and not s.entr.is_empty() else 0.45 if apres_but and not real.presse() else 1.0
	if ligne != null: ligne.allure = train; train *= ligne.vitesse; _fige += dt
	acc += dt * train
	var n := 0
	while acc >= Regles.DT and n < 6:
		if ligne != null: # la commande de l'autre personne n'est pas encore arrivée : l'image attend
			if not ligne.avancer(): acc = Regles.DT; break
			_fige = 0.0
		avant = apres
		s.pas()
		apres = I.prendre(s)
		acc -= Regles.DT; n += 1
		film.append(apres); Contact.annoncer(film); partage.noter()
		_evenements()
	if n == 6:
		acc = 0.0
	if film.size() > MEMOIRE:
		var trop := film.size() - MEMOIRE
		film = film.slice(trop); but_a -= trop; partage.rogner(trop)
	if but_a > 0 and film.size() - but_a > 54 and s.entr.is_empty() and s.phase == Regles.Phase.ARRET:
		rejeu = {i = float(maxi(0, but_a - 150)), fin = float(film.size() - 2), cote = film[but_a][I.BALLON] > 0.0}
		ui.annoncer("Ralenti — touchez l'écran pour l'abréger" if tactile.actif else "Ralenti — passe pour l'abréger")
	elif rejeu.is_empty() and not s.proces.is_empty(): _revoir_faute(false)
	if s.phase == Regles.Phase.FIN and not pause:
		pause = true; ui.menu("fin")

## Vitesse voulue pendant un duel au tir : de l'envol jusqu'à ce que le ballon soit dans le but, arrêté ou dehors.
func _allure_duel() -> float:
	if s.vs.is_empty() or s.vs.e == DuelTir.ELAN or s.vs.e == DuelTir.FINI:
		return 1.0
	var surprise := 1.0 if not s.entr.is_empty() else lerpf(0.12, 1.0, smoothstep(0.25, 0.8, duel_t)) # en match, la vue change d'un coup : presque arrêté, le temps de s'y retrouver
	return DuelTir.allure(s) * (1.0 if s.vs.valide else surprise) # très lent tant qu'il faut choisir ; la frappe et le vol du ballon à vitesse réelle
## Ce que les directions de cette personne font pendant un duel au tir (Commande.mire).
func _mire(c: Commande) -> int:
	if s.vs.is_empty() or s.vs.e > DuelTir.ARME or s.vs.valide or s.vs.com < 0 or viseur_de() != c: return 0
	return 3 if s.vs.com2 >= 0 and ligne == null else 1 if not s.entr.is_empty() else 2
## Commande que remplit la personne qui tire : en ligne, la saisie de cet appareil, si c'est elle.
func viseur_de() -> Commande:
	var c: Commande = s.commandes[s.vs.com]
	return ligne.saisie if ligne != null and c == cmd else c

func _evenements() -> void:
	for e in s.sons:
		if e == "but":
			but_a = film.size() - 1
			salle.secouer(s.filet.x, s.filet.y, s.filet.z); partage.marquer(s.filet.x, s.filet.y, s.filet.z)
		son.entendre(e, s)
	s.sons.clear()

## Ralenti d'une faute à deux minutes, s'il y en a une à revoir.
func _revoir_faute(enchaine: bool) -> void:
	var r := RalentiFaute.ouvrir(s, film, faute_vue, enchaine)
	if r.is_empty(): return
	faute_vue = r.vu
	if r.has("faute"):
		rejeu = r; ui.annoncer("Ralenti de la faute — " + ("touchez l'écran pour l'abréger" if tactile.actif else "passe pour l'abréger"))

func _rejouer(dt: float) -> void:
	var proche: float = 1.0 - clampf(absf(rejeu.i - (but_a - 30)) / 50.0, 0.0, 1.0)
	rejeu.i += dt * 60.0 * (RalentiFaute.vitesse(rejeu) if rejeu.has("faute") else lerpf(0.75, 0.32, proche))
	var k := int(rejeu.i)
	if k == but_a and not rejeu.has("filet"):
		rejeu.filet = true
		var f := film[but_a]
		salle.secouer(signf(f[I.BALLON]), f[I.BALLON + 1], f[I.BALLON + 2]); son.jouer("filet", 0.5, Vector3(f[I.BALLON], 1, 0), 0.6)
	if rejeu.has("faute"): # le choc puis la chute, graves et lents comme l'image
		var f := film[clampi(k, 0, film.size() - 1)]; var v: int = rejeu.v * I.N; var ou := Vector3(f[v + I.X], 1.0, f[v + I.Z])
		if k >= rejeu.faute and not rejeu.has("choc"): rejeu.choc = true; son.jouer("parade", 0.55, ou, 0.5)
		if f[v + I.ACTION] == Joueur.CHUTE and f[v + I.AT] >= Chocs.SOL[int(f[v + I.TIR])] and not rejeu.has("sol"): rejeu.sol = true; son.jouer("rebond", 0.5, ou, 0.42)
	var ailleurs := ligne != null and (ligne.ses_rejeux - ligne.rejeux) & 0xff in range(1, 128) # l'autre personne l'a abrégé
	if rejeu.i >= rejeu.fin or _abrege() or ailleurs:
		if ligne != null: ligne.rejeux += 1
		var but_revu := not rejeu.has("faute")
		rejeu = {}; but_a = -1; avant = apres
		if but_revu: _revoir_faute(true) # un but malgré la faute : elle se revoit aussitôt après
		_camera(0.0, true)

func _afficher(dt: float) -> void:
	var f := avant
	var g := apres
	var a := clampf(acc / Regles.DT, 0.0, 1.0)
	if not rejeu.is_empty():
		var k := clampi(int(rejeu.i), 0, film.size() - 2)
		f = film[k]; g = film[k + 1]; a = fposmod(rejeu.i, 1.0)
	var o := I.BALLON
	var bal := Vector3(lerpf(f[o], g[o], a), lerpf(f[o + 1], g[o + 1], a), lerpf(f[o + 2], g[o + 2], a))
	var champ := cam.get_frustum()
	_tour += 1
	var ordre := Contact.ordre(g)
	for i in ordre:
		_retard[i] += dt
		if (not tactile.actif or i == int(g[o + 8]) or _dans_le_cadre(g, i * I.N, champ)) and not (qualite == TRES_LEGERE and _peut_attendre(g, i)): # sur un téléphone, seuls les joueurs du cadre sont animés
			gens[i].maj(f, g, i * I.N, a, _retard[i], bal); _retard[i] = 0.0
		else: gens[i].placer(f, g, i * I.N, a) # sa place reste juste : la caméra peut revenir sur lui
	var pt := int(g[o + 8])
	if pt >= 0 and int(g[o + 7]) == Regles.B_TENU:
		# le ballon suit la simulation, décalé de l'écart entre la main affichée et la main calculée ; cet écart s'annule au sol
		var m := I.MAIN
		var fm := f if int(f[o + 8]) == pt and int(f[o + 7]) == Regles.B_TENU else g
		var tenu := Vector3(lerpf(fm[m], g[m], a), lerpf(fm[m + 1], g[m + 1], a), lerpf(fm[m + 2], g[m + 2], a))
		var tr := lerpf(f[I.TRAJET], g[I.TRAJET], a)
		if not (g[I.TRAJET] > f[I.TRAJET] and f[I.TRAJET] > 0.0): # figé pendant la descente : le trajet reste une droite
			ecart_main = gens[pt].ballon_en_main() - tenu
		ecart = ecart_main * (1.0 - tr)
	else:
		ecart *= exp(-dt * 16.0)
	ballon.position = bal + ecart
	ballon.quaternion = Quaternion(f[o + 3], f[o + 4], f[o + 5], f[o + 6]).slerp(Quaternion(g[o + 3], g[o + 4], g[o + 5], g[o + 6]), a)
	var pj := s.porteur()
	var en_jeu := rejeu.is_empty() and s.phase == Regles.Phase.JEU
	repere.visible = en_jeu and pj != null and s.commandes.all(func(c): return c.joueur != pj.id)
	for i in 2:
		var qui := s.commandes[i].joueur if i < s.commandes.size() else -1
		anneaux[i].visible = en_jeu and qui >= 0
		if qui >= 0:
			anneaux[i].position = Vector3(gens[qui].au_sol.x, 0.012, gens[qui].au_sol.z)
	viseur.visible = false
	if en_jeu and tactile.actif and s.vs.is_empty() and cmd.arme and not cmd.vise_auto and cmd.joueur >= 0: # au doigt, le coin choisi se voit aussi dans le vrai but
		var w := tactile.point_vise()
		viseur.visible = true; viseur.position = Vector3(s.dir[cmd.team] * (Regles.DL - 0.06), w.x, w.y)
	var vers := tactile.receveur if tactile.actif and tactile.receveur >= 0 else _suite_enclenchement()
	cible.visible = en_jeu and vers >= 0
	if cible.visible: cible.position = Vector3(gens[vers].position.x, 0.012, gens[vers].position.z)
	if prechauffe > 0: # dessinés une fois derrière le menu : leur compilation ne fera pas d'à-coup en jeu
		prechauffe -= 1; repere.visible = true; viseur.visible = true; cible.visible = true
		for an in anneaux: an.visible = true
	if pj != null:
		repere.position = Vector3(gens[pj.id].position.x, 0.012, gens[pj.id].position.z)
	for i in I.JOUEURS:
		for c in 2:
			var m := gens[i].pied(c)
			var h := maxf(0.0, m.origin.y)
			ombres.multimesh.set_instance_transform(i * 2 + c, Transform3D(m.basis, Vector3(m.origin.x, 0.007, m.origin.z)))
			ombres.multimesh.set_instance_color(i * 2 + c, Color(0, 0, 0, 0.6 * clampf(1.0 - h / 0.30, 0.0, 1.0)))
	if qualite == TRES_LEGERE: _ombrer_corps()
	else: salle.refleter(gens, gens.map(func(g): return g.visible), _maillots, _shorts)
	if partage.tourne(): partage.sonner(dt)
	else: ambiance.maj(dt, s, rejeu.is_empty()); son.maj(dt, s, ambiance, rejeu.is_empty())
	salle.maj(dt if dt > 0.0 or s.phase != Regles.Phase.MENU else get_process_delta_time(), ambiance); salle.afficher_score(partage.tableau() if partage.tourne() else [s.score[0], s.score[1], s.clock, s.half], s.half_len)
	if _camera(dt, false): _rattraper(f, g, a, bal)
	traces.maj(dt); ui.mire.maj(dt)
	ui.maj(dt)

## Le joueur est-il dans le cadre, à deux mètres près ? Son ombre peut y entrer avant lui.
func _dans_le_cadre(g: PackedFloat32Array, k: int, champ: Array[Plane]) -> bool:
	var ou := Vector3(g[k + I.X], g[k + I.Y] + 1.0, g[k + I.Z])
	for plan in champ:
		if plan.distance_to(ou) > 2.0: return false
	return true
## Image très légère : à la caméra du match, un joueur sans ballon ni geste en cours ne prend sa pose qu'une image sur deux, mais au moins trente fois par seconde.
## Sa place, elle, reste juste. Au-delà de 4 m/s, on verrait ses pieds glisser.
func _peut_attendre(g: PackedFloat32Array, i: int) -> bool:
	if (i + _tour) & 1 == 0 or _retard[i] > 0.030 or i == int(g[I.BALLON + 8]) or not rejeu.is_empty() or immersif or gros_plan or vue == 1 or not gens[i].accueil.is_empty(): return false
	var k := i * I.N
	if g[k + I.ACTION] != 0.0 or g[k + I.SIGNE] != 0.0 or g[k + I.CH_T] > 0.0 or g[k + I.GE_V] > 0.0 or g[k + I.VX] * g[k + I.VX] + g[k + I.VZ] * g[k + I.VZ] > 16.0: return false
	for c in s.commandes: if c.joueur == i: return false
	return true
## Image très légère : une tache douce sous chaque corps, étirée à l'opposé de la rampe principale, remplace l'ombre projetée.
func _ombrer_corps() -> void:
	var loin := Vector3(-0.234, 0.0, -0.528) # déplacement de l'ombre au sol par mètre de hauteur
	for i in I.JOUEURS:
		var ou := gens[i].au_sol
		var t := Transform3D(Basis(Vector3(1.0, 0.0, -0.44) * 0.85, Vector3.UP, Vector3(0.44, 0.0, 1.0) * 1.3), Vector3(ou.x, 0.005, ou.z) + loin * (0.45 + ou.y))
		ombres.multimesh.set_instance_transform(I.JOUEURS * 2 + i, t); ombres.multimesh.set_instance_color(I.JOUEURS * 2 + i, Color(0, 0, 0, 0.30 * clampf(1.0 - ou.y / 1.6, 0.35, 1.0) if gens[i].visible else 0.0))
## La vue vient de sauter : ceux qui n'étaient pas dans le cadre prennent leur pose avant d'être vus.
func _rattraper(f: PackedFloat32Array, g: PackedFloat32Array, a: float, bal: Vector3) -> void:
	for i in Contact.ordre(g):
		if _retard[i] > 0.0: gens[i].maj(f, g, i * I.N, a, _retard[i], bal); _retard[i] = 0.0

func _lacet() -> float:
	if vue != 1:
		return 0.0
	var d := cam.global_transform.basis.z
	return atan2(d.x, d.z)

## Place la caméra. Vrai si la vue a changé d'un coup.
func _camera(dt: float, net: bool) -> bool:
	if camera_libre:
		return false
	if prechauffe > 0: # au chargement, montrer chaque but : ses matériaux sont compilés avant le match
		cam.position = Vector3(0, 6, 10); cam.fov = 60.0
		cam.look_at(Vector3(20.0 if prechauffe % 2 else -20.0, 1.0, 0.0), Vector3.UP)
		return true
	var b := ballon.position if ballon.is_inside_tree() else Vector3.ZERO
	var pos: Vector3
	var but: Vector3
	var fov := 28.6
	var clip := rejeu.has("clip") # vidéo à partager : la caméra du match, sans place à laisser aux pouces
	var dedans: bool = rejeu.is_empty() and not s.vs.is_empty() and s.vs.com >= 0
	net = net or dedans and (not immersif or s.vs.e == DuelTir.ELAN and s.vs.t < 0.05)
	net = net or immersif and not dedans
	immersif = dedans
	var vue_sanction := RalentiFaute.sanction(s, faute_vue) if rejeu.is_empty() else []
	var gros: bool = not vue_sanction.is_empty() and vue_sanction[1] != "jaune"
	net = net or gros != gros_plan
	gros_plan = gros
	if dedans: # par les yeux du tireur ; la caméra saute avec lui
		var q := s.p[s.vs.q]
		var d: float = s.dir[q.team]
		var yeux := gens[q.id].tete() + Vector3(0, 0.07, 0)
		var vers := (Vector3(d * Regles.DL, yeux.y, s.vs.z * 0.3) - yeux).normalized()
		pos = yeux + vers * 0.17
		but = Vector3(d * Regles.DL, lerpf(1.15, s.vs.y, 0.15), s.vs.z * 0.22); fov = 40.0
	elif gros: # l'arbitre de face quand il se tourne vers la table, le fautif dans le champ
		var a := gens[s.proces.arb].position
		var o := gens[vue_sanction[0]].position
		var vers := (Vector3(0, 0, -12.4) - Vector3(a.x, 0, a.z)).normalized()
		var cote := vers.cross(Vector3.UP)
		pos = a + vers * 4.8 - cote * 0.35 * (1.0 if (o - a).dot(cote) > 0.0 else -1.0)
		if pos.z < -11.0: # trop près des bancs : la caméra recule le long de la touche
			pos = Vector3(pos.x + (1.0 if a.x < pos.x else -1.0) * (-11.0 - pos.z), 0.0, -11.0)
		pos.y = 1.8; but = a.lerp(o, 0.25) * Vector3(1, 0, 1) + Vector3(0, 1.42, 0); fov = 40.0
	elif not rejeu.is_empty() and not clip: # ralenti : caméra basse, près de la surface, côté du but
		var c := 1.0 if rejeu.cote else -1.0
		pos = Vector3(c * 11.0, 2.3, 9.2); but = Vector3(lerpf(c * 15.0, b.x, 0.55), 1.15, b.z * 0.6); fov = 40.0
		if rejeu.has("faute"): # de près, les deux joueurs de profil
			var l := RalentiFaute.cadre(film, rejeu); pos = l[0]; but = l[1]; fov = l[2]
	elif vue == 0 or clip and vue == 1:
		var fx := clampf(b.x * 0.95, -15.2, 15.2)
		var pouces := tactile.actif and not clip
		if pouces: # plus près, décalée vers le but attaqué : le jeu reste au-dessus des pouces
			fx += 3.6 * clampf(b.x / 9.0, -1.0, 1.0); fov = 26.6
		pos = Vector3(fx * 0.8, 10.6, 23.0); but = Vector3(fx, 0.0, 2.3) if pouces else Vector3(fx, 1.1, lerpf(-0.2, 3.9, smoothstep(2.5, 8.0, b.z))) # ballon près de nous : elle s'incline pour montrer la ligne de touche
	elif vue == 2:
		var fx := clampf(b.x * 0.95, -13.0, 13.0)
		pos = Vector3(fx, 14.4, 3.2); but = Vector3(fx, 0.0, 0.3); fov = 74.0
	else:
		var q := s.p[cmd.joueur] if cmd.joueur >= 0 else s.porteur() if s.porteur() != null else s.p[3]
		var d: float = s.dir[maxi(s.poss, 0)]
		var v := Vector3(d * 20.0 - q.x, 0, -q.z * 0.5).normalized()
		pos = Vector3(q.x, 3.4, q.z) - v * 7.2; but = Vector3(q.x, 1.3, q.z) + v * 6.0; fov = 43.0
	var k := 1.0 if net or (not rejeu.is_empty() and not rejeu.has("cadre")) else 1.0 - exp(-dt * 3.2)
	if not rejeu.is_empty():
		rejeu.cadre = true
	if rejeu.has("faute") and k < 1.0: k = 0.999 # cadre déjà lissé sur le film
	if dedans and not net: k = 1.0 - exp(-dt * 26.0) # elle colle au tireur, sans les secousses de la course
	c_pos += (pos - c_pos) * k; c_but += (but - c_but) * k; c_fov += (fov - c_fov) * k
	cam.position = c_pos; cam.fov = c_fov
	cam.look_at(c_but, Vector3.UP)
	return k == 1.0 if clip else arrivee.filmer(cam, c_pos, c_but, c_fov) or real.filmer(cam, c_pos, c_but, c_fov) or k == 1.0

## Cadre la scène pour une capture de contrôle.
func cadrer(pos: Vector3, but: Vector3, fov: float) -> void:
	camera_libre = true
	cam.position = pos; cam.fov = fov
	cam.look_at(but, Vector3.UP)

# ---------- qualité : très légère, légère, normale, élevée ; baisse d'elle-même si l'image ralentit
## Le niveau choisi la dernière fois dans les réglages. Sinon, un téléphone commence par l'image la plus fluide, quelle que soit sa puissance.
static func qualite_de_depart(telephone: bool) -> int:
	var f := ConfigFile.new(); f.load(reglages)
	var n := QUALITES.find(f.get_value("image", "niveau", ""))
	return n if n >= 0 else TRES_LEGERE if telephone else NORMALE
func _regler_qualite(n: int) -> void:
	qualite = n
	var v := get_viewport(); var tres := n == TRES_LEGERE
	v.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][n]
	v.scaling_3d_scale = [0.6, 0.77, 1.0, 1.0][n]
	v.mesh_lod_threshold = 1.5 if tres else 1.0
	salle.public.alleger(n <= LEGERE)
	salle.lampes[0].shadow_enabled = not tres
	salle.lampes[1].shadow_enabled = n > LEGERE # une seule ombre par joueur en qualité légère
	salle.monde.glow_enabled = not tres
	RenderingServer.directional_shadow_atlas_set_size([256, 2048, 4096, 4096][n], true)
	allege.appliquer(salle, gens, tres)
	if ombres.multimesh != null: ombres.multimesh.visible_instance_count = I.JOUEURS * (3 if tres else 2)

## Choix fait dans les réglages. Qui remonte l'image après une baisse automatique préfère la beauté à la cadence : le jeu ne la baisse plus.
func choisir_qualite(n: int) -> void:
	if _baisse == 1 and n > qualite: _baisse = 2
	_descente = 0.0
	_regler_qualite(n)
	var f := ConfigFile.new(); f.load(reglages); f.set_value("image", "niveau", QUALITES[n]); f.save(reglages) # une baisse automatique, elle, ne se retient pas

## Mesure par tranches de 180 images de jeu, ou de 4 s sur un appareil très lent ; deux tranches lentes de suite, hors lancement, font baisser la qualité.
func _surveiller(dt: float) -> void:
	if pause:
		_qt = 0.0; _qn = -120; _lentes = 0
		return
	if _descente != 0.0:
		_descendre(dt); return
	_qn += 1
	if _qn <= 0:
		return
	_qt += dt
	if _qn >= 180 or _qt >= 4.0:
		_lentes = _lentes + 1 if _qt / _qn > 0.0195 else 0
		_qt = 0.0; _qn = 0
		if _lentes >= 2 and _baisse < 2:
			_lentes = 0
			if qualite > (TRES_LEGERE if tactile.actif else LEGERE): # sur ordinateur, aucun réglage ne permettrait de revenir de l'image très légère
				_baisse = 1
				if qualite == LEGERE: _descente = 12.0
				else: _regler_qualite(qualite - 1)
			elif tactile.actif: get_viewport().scaling_3d_scale = 0.5 # dernier recours

## Préparer les matériaux de l'image très légère fige l'écran une seconde ou deux : attendre un arrêt de jeu, et prévenir trois images avant.
func _descendre(dt: float) -> void:
	if _descente > 0.0:
		_descente -= dt
		if _descente > 0.0 and s.phase == Regles.Phase.JEU: return
		_descente = -3.0
		ui.annoncer((ui.l_info.text + "\n" if ui.info_t > 0.0 else "") + "Le jeu ralentit : image « Très légère »")
		return
	_descente += 1.0
	if _descente == 0.0: _regler_qualite(TRES_LEGERE); _qn = -120; _qt = 0.0
