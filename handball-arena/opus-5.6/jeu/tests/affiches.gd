extends Node
## Images de l'écran de chargement (jeu/export/*.webp) : un match est rejoué jusqu'à l'instant voulu, sans interface, et photographié de près.
## godot --path jeu --resolution 1600x900 res://tests/affiches.tscn -- <dossier> [code=… graine=… v=… rang=… avance=… angles=… dist=… haut=… vers=… champ=…]
##   sans autre argument : toutes les images de PRISES, en WebP ; avec code : essais, un PNG par angle (en degrés, séparés par des virgules)
##   code : début de l'événement cherché dans Simulation.ev, rang : quantième, avance : secondes avant lui, v : système de défense
const PRISES := [
	{nom = "duel", code = "duel:", graine = 7, rang = 0, avance = -0.28, angles = "60", dist = 3.2, haut = 1.3, vers = 1.25},
	{nom = "tir", code = "tir:susp", graine = 7, rang = 0, avance = -0.25, angles = "-70", dist = 3.7, haut = 0.9, vers = 1.75, part = 0.4},
	{nom = "arret", code = "arret", graine = 7, rang = 2, avance = 0.0, angles = "-35", seul = 1.0, dist = 2.8, haut = 1.2, vers = 1.2},
	{nom = "deux-minutes", code = "sanction-montree", graine = 3, rang = 0, avance = -2.4, angles = "-20", arbitre = 1.0, dist = 2.4, haut = 1.45, vers = 1.62},
	{nom = "public", code = "but", equipe = 0, graine = 7, rang = 1, avance = -1.8, px = -19.0, py = 3.4, pz = -7.0, bx = -28.0, by = 3.8, bz = -1.0, champ = 42.0},
]
var jeu: Node3D
var dossier := ""

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	dossier = a[0]
	var l: Array = PRISES
	if a.size() > 1:
		var o := {}
		for x in a.slice(1): var c := x.split("="); o[c[0]] = c[1] if c[0] in ["code", "angles", "nom"] else float(c[1])
		l = [o]
	for o: Dictionary in l: await _prendre(o)
	get_tree().quit()

func _neuve(o: Dictionary) -> void:
	if jeu != null: jeu.queue_free(); await get_tree().process_frame
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false); jeu.ui.visible = false; jeu.prechauffe = 0; jeu._regler_qualite(jeu.ELEVEE)
	var d := int(o.get("v", 0)); jeu.s.def_sys = [d, d]; jeu.jouer(true, 300.0, int(o.get("graine", 7)))
func _prendre(o: Dictionary) -> void:
	# éclaireur : même match, joué d'abord à part pour trouver l'instant
	var e := Simulation.new(); var d := int(o.get("v", 0))
	e.creer_joueurs(); e.placer_equipes(); e.auto = true; e.def_sys = [d, d]; e.debuter(int(o.get("graine", 7)), 300.0)
	var n := int(o.get("rang", 0)); var trouve := {}
	while trouve.is_empty() and e.t < 900.0:
		var k0 := e.ev.size(); e.pas()
		for i in range(k0, e.ev.size()):
			if e.ev[i].c.begins_with(o.code) and (not o.has("equipe") or int(e.ev[i].team) == int(o.equipe)):
				n -= 1
				if n < 0 and trouve.is_empty(): trouve = {t = e.t, a = int(e.ev[i].a), c = e.ev[i].c}
	if trouve.is_empty(): print("introuvable : ", o); return
	await _neuve(o)
	var s: Simulation = jeu.s; var but: float = trouve.t - float(o.get("avance", 0.0))
	while s.t < but - 1.5: s.pas()
	s.sons.clear(); jeu.apres = Instantane.prendre(s); jeu.avant = jeu.apres
	while s.t < but:
		jeu._avancer(1.0 / 60.0); jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(1.0 / 60.0)
	var i: int = trouve.a; var q: Joueur = s.p[i]
	var autre := -1; var dm := 1e9 # adversaire le plus proche, ou l'arbitre qui sanctionne
	for x in s.p:
		if x.id != i and not x.arbitre and x.team != q.team and not x.off:
			var r := Vector2(x.x - q.x, x.z - q.z).length()
			if r < dm: dm = r; autre = x.id
	if not s.proces.is_empty() and o.code in ["sanction", "2min"]: autre = s.proces.arb
	print("%s à %.2f s : joueur %d (%s), autre %d à %.1f m, geste %d, acte %d" % [trouve.c, s.t, i, "gardien" if q.role == 0 else str(q.role), autre, dm, q.geste if "geste" in q else -1, q.act])
	var p: Vector3 = jeu.gens[i].position; var r: Vector3 = jeu.gens[autre].position
	var cote := (r - p) * Vector3(1, 0, 1); cote = cote.normalized() if cote.length() > 0.1 else Vector3.RIGHT
	var centre := p.lerp(r, float(o.get("part", 0.5)))
	if o.get("seul", 0.0) > 0.0: centre = p; cote = Vector3(signf(-p.x), 0, 0)
	if o.get("arbitre", 0.0) > 0.0: # de face quand il se tourne vers la table de marque
		centre = jeu.gens[s.proces.arb].position; cote = (Vector3(0, 0, -12.4) - centre * Vector3(1, 0, 1)).normalized()
	if o.get("ballon", 0.0) > 0.0: centre = centre.lerp(jeu.ballon.position, float(o.ballon))
	centre.y = float(o.get("vers", 1.2)) + float(o.get("saut", 0.0)) * p.y
	for an: String in str(o.get("angles", "90")).split(","):
		var fixe := o.has("px") # caméra posée dans la salle, visant (bx, by, bz)
		var dd := cote.rotated(Vector3.UP, deg_to_rad(float(an)))
		if fixe: jeu.cadrer(Vector3(o.px, o.py, o.pz), Vector3(o.bx, o.by, o.bz), float(o.get("champ", 38.0)))
		else: jeu.cadrer(centre + dd * float(o.get("dist", 4.0)) + Vector3(0, float(o.get("haut", 1.5)) - centre.y, 0), centre, float(o.get("champ", 38.0)))
		for k in 4:
			for x in jeu.anneaux + [jeu.repere, jeu.viseur, jeu.cible]: x.visible = false
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		var h := mini(im.get_height(), im.get_width() * 9 / 16); var l := h * 16 / 9 # la fenêtre obtenue n'a pas toujours la taille demandée
		im = im.get_region(Rect2i((im.get_width() - l) / 2, (im.get_height() - h) / 2, l, h)); im.resize(1600, 900, Image.INTERPOLATE_LANCZOS)
		if PRISES.has(o): im.save_webp("%s/%s.webp" % [dossier, o.nom], true, 0.75)
		else: im.save_png("%s/%s%s.png" % [dossier, o.get("nom", "essai"), "_" + an if str(o.get("angles", "")).contains(",") else ""])
