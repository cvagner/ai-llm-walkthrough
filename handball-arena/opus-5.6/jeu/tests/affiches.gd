extends Node
## Images de l'écran de chargement (jeu/export/*.webp) : un match est rejoué jusqu'à l'instant voulu, sans interface, et photographié de près.
## godot --path jeu --windowed --resolution 320x180 res://tests/affiches.tscn -- <dossier> [nom=…] [code=… graine=… rang=… avance=… angles=… dist=… haut=… vers=… cote=… champ=…]
##   sans autre argument : toutes les images de PRISES, en WebP ; avec nom seul : celle-là ; avec code : essais, un PNG par angle (en degrés, séparés par des virgules)
##   code : événement cherché dans Simulation.ev, ou son début s'il finit par « : » ; rang : quantième ; avance : secondes avant lui ; v : système de défense
##   angles : 0 face au regard du joueur ; haut, vers : hauteur de la caméra et du point visé ; cote : décalage du point visé ; px…bz : caméra posée dans la salle
##   femmes : 1 pour un match féminin ; entree : secondes depuis le début de l'entrée des équipes, au lieu de code ; foule : secondes d'avance du public, pour choisir où en sont les drapeaux
const PRISES := [
	{nom = "check", entree = 12.0, femmes = 1.0, graine = 2, px = 4.7, py = 1.5, pz = 1.2, bx = 0.0, by = 1.32, bz = 1.15, champ = 33.0},
	{nom = "tir", code = "tir:kungfu", graine = 4, v = 1, rang = 0, avance = -0.1, angles = "-45", dist = 3.5, haut = 0.8, vers = 1.25, cote = 0.15, champ = 40.0},
	{nom = "arret", code = "arret", femmes = 1.0, graine = 2, v = 2, rang = 0, avance = 0.0, angles = "-22", dist = 3.0, haut = 0.75, vers = 0.92, cote = -0.15, champ = 37.0},
	{nom = "deux-minutes", code = "sanction-montree", graine = 2, v = 2, rang = 2, avance = -2.4, arbitre = 1.0, angles = "24", dist = 3.2, haut = 0.9, vers = 1.5, cote = -0.45, champ = 38.0},
	{nom = "public", code = "but", equipe = 0, graine = 1, v = 1, rang = 1, avance = -2.0, foule = 1.7, px = -22.3, py = 2.7, pz = -3.6, bx = -28.0, by = 4.05, bz = -1.5, champ = 42.0},
]
const DT := 1.0 / 60.0
var jeu: Node3D
var vue := SubViewport.new() ## la fenêtre n'a pas toujours la taille demandée ; cette vue, si, et elle est calculée au double
var dossier := ""

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	dossier = a[0]
	var r := get_tree().root
	vue.size = Vector2i(1600, 900); vue.own_world_3d = true; vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vue.positional_shadow_atlas_size = maxi(4096, r.positional_shadow_atlas_size); vue.use_debanding = r.use_debanding; vue.screen_space_aa = r.screen_space_aa
	add_child(vue)
	var o := {}
	for x in a.slice(1): var c := x.split("="); o[c[0]] = c[1] if c[0] in ["code", "angles", "nom"] else float(c[1])
	var l: Array = [o] if o.has("code") or o.has("entree") else PRISES.filter(func(p: Dictionary) -> bool: return not o.has("nom") or p.nom == o.nom)
	for p: Dictionary in l: await _prendre(p)
	get_tree().quit()

func _neuve(o: Dictionary) -> void:
	if jeu != null: jeu.queue_free(); await get_tree().process_frame
	jeu = load("res://jeu.tscn").instantiate()
	vue.add_child(jeu); jeu.set_process(false); jeu.ui.visible = false; jeu.prechauffe = 0; jeu._regler_qualite(jeu.ELEVEE); vue.scaling_3d_scale = 2.0
	jeu.arrivee.permise = o.has("entree"); jeu.arrivee.imposee = o.has("entree")
	var d := int(o.get("v", 0)); jeu.s.def_sys = [d, d]; jeu.jouer(true, 300.0, int(o.get("graine", 7)), o.get("femmes", 0.0) > 0.0)

func _prendre(o: Dictionary) -> void:
	if o.has("entree"): # pas de match à chercher : l'entrée des équipes, à tant de secondes
		await _neuve(o)
		while jeu.arrivee.t < float(o.entree):
			jeu.arrivee.avancer(DT)
			if jeu.arrivee.t > float(o.entree) - 1.3: _cadrer(o, 0, 0.0); jeu._afficher(DT)
		await _photographier(o, 0, ["0"]); return
	# éclaireur : même match, joué d'abord à part pour trouver l'instant
	var e := Simulation.new(); var d := int(o.get("v", 0))
	e.feminin = o.get("femmes", 0.0) > 0.0; e.creer_joueurs(); e.placer_equipes(); e.auto = true; e.def_sys = [d, d]; e.debuter(int(o.get("graine", 7)), 300.0)
	var n := int(o.get("rang", 0)); var qui := -1; var quoi := ""
	while qui < 0 and e.t < 900.0:
		var k0 := e.ev_n; e.pas()
		for x: Dictionary in e.ev.slice(maxi(0, e.ev.size() - (e.ev_n - k0))):
			if (x.c == o.code or o.code.ends_with(":") and x.c.begins_with(o.code)) and (not o.has("equipe") or int(x.team) == int(o.equipe)):
				n -= 1
				if n < 0 and qui < 0: qui = int(x.a); quoi = x.c
	if qui < 0: print("introuvable : ", o); return
	await _neuve(o)
	var s: Simulation = jeu.s; var but: float = e.t - float(o.get("avance", 0.0)); var angles := str(o.get("angles", "0")).split(",")
	while s.t < but - 1.3: s.pas()
	s.sons.clear(); jeu.apres = Instantane.prendre(s); jeu.avant = jeu.apres
	var f := float(o.get("foule", 0.0)); jeu.salle.public.temps += f
	for k in 2: jeu.salle.public.vagues[k] += f * 1.5
	while s.t < but: # la caméra est déjà en place : les expressions des visages ne sont calculées que de près
		_cadrer(o, qui, float(angles[0])); jeu._avancer(DT); jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(DT)
	print("%s à %.2f s : joueur %d" % [quoi, s.t, qui])
	await _photographier(o, qui, angles)

func _photographier(o: Dictionary, qui: int, angles: Array) -> void:
	for an in angles:
		_cadrer(o, qui, float(an))
		for k in 3:
			for x in jeu.anneaux + [jeu.repere, jeu.viseur, jeu.cible]: x.visible = false
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := vue.get_texture().get_image()
		if PRISES.has(o): im.save_webp("%s/%s.webp" % [dossier, o.nom], true, 0.75)
		else: im.save_png("%s/%s%s.png" % [dossier, o.get("nom", "essai"), "_" + an if angles.size() > 1 else ""])

func _cadrer(o: Dictionary, qui: int, angle: float) -> void:
	if o.has("px"): jeu.cadrer(Vector3(o.px, o.py, o.pz), Vector3(o.bx, o.by, o.bz), float(o.get("champ", 38.0))); return
	var s: Simulation = jeu.s
	if o.has("arbitre") and not s.proces.is_empty(): qui = s.proces.arb
	var p: Vector3 = jeu.gens[qui].position; var sol := Vector3(p.x, 0, p.z)
	var w := s.p[qui].yaw + deg_to_rad(angle); var dd := Vector3(cos(w), 0, sin(w))
	var vise := sol + Vector3(-dd.z, 0, dd.x) * float(o.get("cote", 0.0)) + Vector3.UP * (float(o.get("vers", 1.2)) + p.y)
	jeu.cadrer(sol + dd * float(o.get("dist", 3.2)) + Vector3.UP * (float(o.get("haut", 1.1)) + p.y * 0.5), vise, float(o.get("champ", 38.0)))
