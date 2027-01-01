extends Node
## Passages de la caméra sur le public (vue/realisation.gd). godot --headless tests/travelling.tscn
## Pour en filmer un, sans tests : … res://tests/travelling.tscn -- film <lancement | but | temps-mort | mi-temps> [graine=7] [prise=kop 0 | kop 1 | tribune]
const DT := 1.0 / 60.0
const Autre = preload("res://tests/ligne.gd")
const I = preload("res://vue/instantane.gd")
var jeu: Node3D
var ko := 0
var _reste := -1
var _vues := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Travelling : %s | affichage | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	set_process(false)
	if a.size() >= 2 and a[0] == "film":
		_filmer(a[1], a.slice(2)); return
	Engine.max_fps = 0
	await _lancements()
	await _abreger()
	await _frequence()
	await _camera()
	_entrainement()
	for hasard in range(1, 5): # le camp tiré décide si le retour tient dans l'arrêt : on rejoue le match tant que seul le lancement a donné un passage
		if await _en_ligne(hasard, hasard == 4): break
	await get_tree().create_timer(0.3).timeout # le mixeur rend ses flux un peu après l'arrêt
	get_tree().quit(1 if ko else 0)

func ouvrir() -> void:
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false)
	for i in 10: jeu._image(DT) # préchauffage
func fermer() -> void:
	jeu.queue_free(); await images(2)
func images(n: int) -> void:
	for i in n: await get_tree().process_frame
func forcer(chance: float) -> void:
	for k in jeu.real.chances: jeu.real.chances[k] = chance
## Comme jeu._image, sans poser les joueurs : la simulation, le ralenti et la caméra suffisent ici.
func image_vite() -> void:
	if jeu.rejeu.is_empty():
		if not jeu.real.retient(): jeu._avancer(DT)
	else: jeu._rejouer(DT)
	jeu.real.suivre(DT)
	var g: PackedFloat32Array = jeu.apres if jeu.rejeu.is_empty() else jeu.film[int(jeu.rejeu.i)]
	jeu.ballon.position = Vector3(g[I.BALLON], g[I.BALLON + 1], g[I.BALLON + 2]); jeu._camera(DT, false)

## Trois cents matchs lancés depuis le menu.
func _lancements() -> void:
	ouvrir(); jeu.real.alea.seed = 4
	var n := 0; var suite := 0; var avant := false; var noms := {}
	for i in 300:
		jeu.jouer(false, 300.0); var oui: bool = jeu.real.tourne()
		if oui: n += 1; noms[jeu.real.prise.nom] = noms.get(jeu.real.prise.nom, 0) + 1
		if oui and avant: suite += 1
		avant = oui
	noter("au lancement, parfois, jamais à deux matchs de suite", n > 75 and n < 150 and suite == 0 and noms.size() == 3, "%d lancements sur 300 ; %s" % [n, noms])
	# ce que la personne attend en plus, et qui attend : le match reste au premier pas tant que la caméra est loin
	var attente := []
	for c in [0.0, 1.0]:
		forcer(c); jeu.real._au_lancement = false; jeu.jouer(false, 300.0, 5); var k := 0
		while jeu.s.phase != Regles.Phase.JEU and k < 2000: jeu._image(DT); k += 1
		attente.append(k * DT)
	noter("au lancement, le match attend quelques secondes au plus", attente[1] - attente[0] > 1.0 and attente[1] - attente[0] < 4.0, "%.1f s avant le coup de sifflet au lieu de %.1f s" % [attente[1], attente[0]])

func _abreger() -> void:
	forcer(1.0); var r: Realisation = jeu.real; var mal := []
	for cas in ["touche", "doigt"]:
		r._au_lancement = false; jeu.set_process(false); jeu.jouer(false, 300.0); jeu.set_process(true)
		if cas == "doigt": jeu.tactile.actif = true
		for i in 20000: # une seconde réelle, quelle que soit la cadence
			if r.t > 1.0: break
			await images(1)
		if not r.tourne(): mal.append(cas + " : pas de passage"); continue
		if jeu.tactile._dirige() and cas == "doigt": mal.append("boutons tactiles affichés sur le public")
		for bas in [true, false]:
			var e: InputEvent
			if cas == "touche": e = InputEventKey.new(); e.physical_keycode = KEY_SPACE; e.keycode = KEY_SPACE
			else: e = InputEventScreenTouch.new(); e.position = Vector2(400, 300)
			e.pressed = bas; Input.parse_input_event(e); await images(2)
		if r.tourne() or jeu.cam.position.distance_to(jeu.c_pos) > 0.01: mal.append(cas + " : sans effet")
		if jeu.pause: mal.append(cas + " : le jeu s'est mis en pause")
	jeu.passer_au_tactile(false)
	noter("il s'abrège d'une touche ou d'un doigt, la vue revient aussitôt", mal.is_empty(), "clavier et écran" if mal.is_empty() else str(mal))
	# pause et retour au menu en plein passage
	r._au_lancement = false; jeu.set_process(false); jeu.jouer(false, 300.0)
	for i in 60: jeu._image(DT)
	var ou: Vector3 = jeu.cam.position; var t: float = r.t; jeu.basculer_pause()
	for i in 30: jeu._image(DT)
	var fige: bool = r.tourne() and r.t == t and jeu.cam.position == ou
	jeu.basculer_pause(); jeu._image(DT); fige = fige and r.t > t
	jeu.basculer_pause(); jeu.quitter(); jeu._image(DT)
	noter("la pause le fige, le menu l'arrête", fige and not r.tourne() and jeu.ui.page == "accueil")
	await fermer()

## Deux matchs de 2 × 2 minutes aux chances du jeu.
func _frequence() -> void:
	ouvrir(); var suites := []; var ecart := 1e9; var buts := 0
	for g in [3, 8]:
		jeu.jouer(true, 120.0, g); var n := 0; var dernier := -1e9; var t := 0.0; var avant := false
		while jeu.s.phase != Regles.Phase.FIN and t < 900.0:
			if int(t / DT) % 600 == 0: await images(1)
			image_vite(); t += DT
			if jeu.real.tourne() and not avant: n += 1; ecart = minf(ecart, t - dernier); dernier = t
			avant = jeu.real.tourne()
		suites.append(n); buts += jeu.s.score[0] + jeu.s.score[1]
		if g == 3: # le même match, sans affichage ni caméra
			var e := Simulation.new(); e.creer_joueurs(); e.placer_equipes(); e.auto = true; e.def_sys = jeu.s.def_sys.duplicate(); e.debuter(g, 120.0)
			while e.phase != Regles.Phase.FIN: e.pas()
			noter("même graine, même match, avec ou sans", n > 0 and bilan(e) == bilan(jeu.s), "%d événements, %d-%d" % [e.ev.size(), e.score[0], e.score[1]])
	var total: int = suites[0] + suites[1]
	noter("en match, de temps en temps, jamais coup sur coup", total >= 1 and total <= 8 and total < buts and ecart >= Realisation.ESPACE, "%s passages par match de 4 min pour %d buts en tout, %.0f s au moins entre deux" % [suites, buts, ecart])
	await fermer()

func bilan(s: Simulation) -> int:
	return hash([var_to_bytes(I.prendre(s)), s.ev, s.alea.state, s.t, s.clock, s.score])

## Tout ce qui est solide dans la salle, élargi de 25 cm ; un spectateur debout bras levés, un drapeau agité.
func _obstacles() -> Array[AABB]:
	var l: Array[AABB] = []
	for m: MeshInstance3D in jeu.salle.find_children("*", "MeshInstance3D", true, false):
		if m.mesh != null: l.append((m.global_transform * m.mesh.get_aabb()).grow(0.25))
	for m: MultiMeshInstance3D in jeu.salle.find_children("*", "MultiMeshInstance3D", true, false):
		var b := m.multimesh.mesh.get_aabb()
		if m.multimesh in jeu.salle.public.groupes: b = b.merge(AABB(Vector3(-0.45, 0, -0.45), Vector3(0.9, 2.4, 0.9)))
		elif m.material_override is ShaderMaterial and m.material_override.shader.resource_path.contains("drapeau"): b = b.merge(AABB(Vector3(-2.7, 0, -1.0), Vector3(5.4, 2.8, 2.0)))
		for i in m.multimesh.instance_count: l.append((m.global_transform * m.multimesh.get_instance_transform(i) * b).grow(0.25))
	return l

## Un match où chaque occasion donne un passage.
func _camera() -> void:
	var vus := {}; var sauts := []; var dedans := []; var tard := []; var solides := []; var bas := 99.0; var v_max := 0.0; var r_max := 0.0; var retours := []; var coupes := 0
	ouvrir(); forcer(1.0); var r: Realisation = jeu.real; var s: Simulation = jeu.s; solides = _obstacles()
	jeu.jouer(true, 60.0, 1); jeu._camera(0.0, false)
	if r.tourne(): vus.lancement = 1
	var p0: Vector3 = jeu.cam.position; var d0: Vector3 = -jeu.cam.global_transform.basis.z; var f0: float = jeu.cam.fov; var v0 := 0.0; var avant := false; var vif := false; var k := 0; var tmo := false
	while s.phase != Regles.Phase.FIN and k < 60 * 400:
		k += 1
		if k % 300 == 0: await images(1)
		if not tmo and s.half == 1 and s.clock > 85.0 and s.phase == Regles.Phase.JEU and s.porteur() != null: tmo = s.temps_mort(s.poss)
		r.depuis = 1e3 # chaque occasion, même rapprochée
		var ph := s.phase; avant = r.tourne(); var fini: bool = avant and r._retour >= 0.0 and r.t + DT >= r._retour + r.prise.retour
		image_vite()
		var c: Camera3D = jeu.cam; var d := -c.global_transform.basis.z; var v := c.position.distance_to(p0) / DT; var w := rad_to_deg(d.angle_to(d0)) / DT
		if avant and not r.tourne():
			if fini: retours.append(r._reste())
			else: coupes += 1
		if avant and ph == Regles.Phase.ARRET and s.phase == Regles.Phase.JEU: tard.append(s.t)
		if r.tourne() and not avant: vus[r.prise.quoi] = vus.get(r.prise.quoi, 0) + 1
		elif r.tourne() or avant:
			v_max = maxf(v_max, v); r_max = maxf(r_max, w); bas = minf(bas, c.position.y)
			if v > 22.0 or w > 60.0 or absf(c.fov - f0) > 0.3 or vif and absf(v - v0) > 1.5: sauts.append("%s à %.2f s : %.1f m/s, %.0f °/s" % [r.prise.get("nom", "retour"), r.t, v, w])
			if k % 5 == 0:
				for b in solides: if b.has_point(c.position): dedans.append(c.position); break
		vif = r.tourne() and avant; p0 = c.position; d0 = d; f0 = c.fov; v0 = v
	await fermer()
	noter("lancement, but, temps mort et mi-temps en donnent", ["lancement", "but", "temps-mort", "mi-temps"].all(func(q): return vus.has(q)), str(vus))
	noter("la caméra est revenue avant le coup de sifflet", tard.is_empty() and coupes == 0 and retours.size() >= 4 and retours.min() > 0.25, "%d retours, %.2f s d'avance au moins" % [retours.size(), retours.min() if not retours.is_empty() else -1.0])
	noter("ni saut de place, ni de visée, ni de focale", sauts.is_empty(), "au plus %.0f m/s et %.0f °/s" % [v_max, r_max] if sauts.is_empty() else str(sauts.slice(0, 3)))
	noter("la caméra ne traverse rien et passe au-dessus des joueurs", dedans.is_empty() and bas > 4.5 and solides.size() > 3000, "%d obstacles, jamais sous %.1f m" % [solides.size(), bas] if dedans.is_empty() else str(dedans.slice(0, 3)))

func _entrainement() -> void:
	ouvrir(); forcer(1.0); var vus := []
	for e in [["combo", 0], ["tir", 0], ["duel", 0], ["face", 0], ["appel", 1]]:
		jeu.entrainer(e[0], e[1]); jeu.real.depuis = 1e3
		for i in 60 * 12:
			image_vite()
			if jeu.real.tourne(): vus.append(e); break
	noter("rien à l'entraînement", vus.is_empty(), "cinq exercices de 12 s" if vus.is_empty() else str(vus))

## L'autre machine est simulée, en temps virtuel, avec 40 ms de retard.
func _en_ligne(hasard: int, dernier: bool) -> bool:
	forcer(1.0); jeu.real._au_lancement = false; jeu.real.alea.seed = hasard
	var a := Autre.Bout.new(); var b := Autre.Bout.new(); a.autre = b; b.autre = a
	var r := {ensemble = false, duree = 40.0, duels = true, defense = 2, graine = 11}
	var m := Autre.Machine.new(); m.lent = FilLent.new(b, 40.0, 5.0, 0.0); m.bot.seed = 4
	m.p = PartieEnLigne.new(null, m.lent, 1, r); m.p.horloge = 0.0; m.lent.horloge = 0.0; m.p.commencer(m.neuve())
	var p := PartieEnLigne.new(null, a, 0, r); p.horloge = 0.0
	jeu.commencer_ligne(p); jeu._camera(0.0, false)
	var t := 0.0; var vus := {"lancement": 1} if jeu.real.tourne() else {}; var retenus := 0; var avant := false; var tard := 0; var v_max := 0.0; var ou: Vector3 = jeu.cam.position; var avance := 0
	while jeu.s.phase != Regles.Phase.FIN and t < 200000.0:
		t += DT * 1000.0; p.horloge = t; m.jouer(t); var ph: int = jeu.s.phase
		jeu.real.depuis = 1e3
		if int(t / 16.7) % 300 == 0: await images(1)
		avant = jeu.real.tourne()
		p.recevoir(); jeu._suivre_ligne(); image_vite(); p.envoyer()
		if jeu.real.retient(): retenus += 1
		if jeu.real.tourne() and not avant: vus[jeu.real.prise.quoi] = vus.get(jeu.real.prise.quoi, 0) + 1
		elif avant: v_max = maxf(v_max, jeu.cam.position.distance_to(ou) / DT)
		if avant and ph == Regles.Phase.ARRET and jeu.s.phase == Regles.Phase.JEU: tard += 1
		avance = maxi(avance, absi(p.k - m.p.k)); ou = jeu.cam.position
	if vus.size() < 2 and retenus == 0 and tard == 0 and not dernier: jeu.ligne = null; return false
	noter("en ligne : pendant l'arrêt que vivent les deux machines, sans le prolonger", vus.size() >= 2 and retenus == 0 and tard == 0 and v_max < 22.0, "%s, au plus %.0f m/s" % [vus, v_max])
	noter("en ligne : les deux matchs restent les mêmes", p.ecart < 0 and m.p.ecart < 0 and p.k > 4000 and p._empreintes.keys().any(func(x): return m.p._empreintes.get(x, 0) == p._empreintes[x]), "%d pas, écart de cadence %d pas au plus" % [p.k, avance])
	jeu.ligne = null; await fermer()
	return true

# ---------- film
func _process(_dt: float) -> void:
	jeu._image(DT)
	if jeu.real.tourne(): _reste = 150 # deux secondes et demie de jeu après le retour
	elif _reste > 0: _reste -= 1
	_vues += 1
	if _reste < 0 and _vues > 60 * 25: print("Aucun passage avec cette graine et cette prise : en essayer d'autres."); _reste = 0
	if _reste == 0: get_tree().quit()

## Amène le match, sans l'afficher, deux secondes avant l'occasion voulue, qui est alors sûre de donner un passage.
func _filmer(quoi: String, opts: Array) -> void:
	var o := {graine = "7", prise = ""}
	for x: String in opts: o[x.get_slice("=", 0)] = x.get_slice("=", 1)
	if OS.has_feature("movie"): # la fenêtre s'ouvre agrandie, à la forme de l'écran : sans cela le film en perd les bords, score compris
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT; get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false)
	for i in jeu.prechauffe + 2: jeu._image(DT); await get_tree().process_frame
	var r: Realisation = jeu.real
	for k in r.chances: r.chances[k] = 1.0 if k == quoi else 0.0
	r.imposee = o.prise
	jeu.jouer(true, 60.0 if quoi == "mi-temps" else 300.0, int(o.graine))
	if quoi != "lancement":
		var s: Simulation = jeu.s; var e := Simulation.new() # éclaireur : le même match, joué d'abord à part pour trouver l'instant
		e.creer_joueurs(); e.placer_equipes(); e.auto = true; e.def_sys = s.def_sys.duplicate(); e.debuter(int(o.graine), s.half_len)
		while e.t < 900.0:
			e.pas()
			if quoi == "but" and e.b.etat == Regles.B_FILET and e.t > 20.0 and e.proces.is_empty() and e.rs.team == 1 - int(o.prise) or quoi == "mi-temps" and e.half == 1 or quoi == "temps-mort" and e.t > 20.0 and e.phase == Regles.Phase.JEU and e.tm[0].st == Regles.PLACE and e.porteur() != null: break
		while s.t < e.t - 2.0: jeu._avancer(DT); jeu.rejeu = {}; jeu.but_a = -1
		s.sons.clear(); jeu.film.clear(); jeu._camera(0.0, true); r.depuis = Realisation.ESPACE
		for i in 90: jeu._afficher(DT)
		if quoi == "temps-mort": get_tree().create_timer(2.0).timeout.connect(func(): s.temps_mort(s.poss))
	set_process(true)
