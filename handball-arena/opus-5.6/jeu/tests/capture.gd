extends Node
## Captures et mesures de contrôle. Arguments : -- <dossier> <mode> [clé=valeur…]
##   mode : menu (a : 0 seul, 1 face à face, 2 même équipe, 3 entraînement), deux (a : idem), contre, lobe, decal, percee et aile (a : quantième), match, combo, tir, mesure, arret (a : quantième parade, ou quantième « code » : geste du gardien comme repli ou etoile, type de tir comme lob ou chabala), relance (a : 0 but, 1 ballon derrière la cage, 2 ballon dans les gradins ; images comptées depuis la sortie du ballon)
##   graine, debut (s de simulation avant la première image), pas (s entre images), n (nombre d'images), a, v, cam (0 à 2), suivi (indice du joueur filmé de près), avec (seul autre joueur montré), px py pz (caméra fixe) bx by bz (point visé) champ (degrés), devant (1 : angle compté depuis la face du joueur)
var jeu: Node3D
var o := {graine = 7, debut = 5.0, pas = 0.5, n = 6, a = 0, v = 0, cam = 0, suivi = -1, nom = "", code = "", avance = 0.4, seul = 0, libre = 0, dist = 4.0, haut = 1.5, angle = 0.6, avec = -1, vers = 1.0, devant = 0, px = 0.0, py = 0.0, pz = 0.0, bx = 0.0, by = 0.0, bz = 0.0, champ = 40.0, sans = 0, lod = 0.0}
var mode := ""
var dossier := ""
var k := 0
var im := 0
var t_gpu: Array[float] = []
var t_cpu: Array[float] = []
var t_img: Array[float] = []

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	dossier = a[0]; mode = a[1]
	for x in a.slice(2):
		var c := x.split("=")
		o[c[0]] = c[1] if c[0] in ["nom", "code"] else float(c[1])
	if o.nom == "":
		o.nom = mode
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu)
	jeu.set_process(false)
	match mode:
		"match", "mesure", "relance": jeu.s.def_sys = [int(o.a) % 3, int(o.a) % 3]; jeu.jouer(true, 300.0, int(o.graine))
		"combo": jeu.s.alea.seed = int(o.graine); jeu.entrainer("combo", int(o.a), int(o.v))
		"duel": jeu.s.alea.seed = int(o.graine); jeu.entrainer("duel", int(o.a))
		"tir": jeu.s.alea.seed = int(o.graine); jeu.entrainer("tir", int(o.a))
		"face": jeu.s.alea.seed = int(o.graine); jeu.entrainer("face", int(o.a))
		"appel": jeu.s.alea.seed = int(o.graine); jeu.entrainer("appel", int(o.a))
	if mode == "arret": # a : quantième parade du match ; la première image est 0,1 s avant l'engagement du gardien
		jeu.s.def_sys = [0, 0]; jeu.jouer(true, 300.0, int(o.graine))
		var vu := -1; var act := [0, 0]
		while vu < int(o.a) and jeu.s.t < 900.0:
			var k0: int = jeu.s.ev_n
			jeu.s.pas()
			for j in 2:
				var g: Joueur = jeu.s.p[j * 7]
				if o.code == "" and g.act == Joueur.PARADE and act[j] != Joueur.PARADE: vu += 1; o.suivi = j * 7
				act[j] = g.act
			for e in jeu.s.ev.slice(maxi(0, jeu.s.ev.size() - (jeu.s.ev_n - k0))): # code : geste du gardien (repli, etoile…) ou type de tir (lob, chabala…)
				if o.code != "" and e.c in ["parade:" + o.code, "tir:" + o.code] and vu < int(o.a): vu += 1; o.suivi = e.a if e.c.begins_with("parade") else 7 - 7 * jeu.s.p[e.a].team
		if vu < int(o.a): print("introuvable avec cette graine")
		jeu.s.sons.clear(); jeu.apres = Instantane.prendre(jeu.s); jeu.avant = jeu.apres
	if mode == "menu" and o.a > 0:
		Entrees.manettes.assign([0]); jeu.a_deux = int(o.a) % 3; jeu.ui.menu("accueil" if o.a < 3 else "entrainement")
	if mode == "deux":
		Entrees.manettes.assign([0]); jeu.a_deux = int(o.a); jeu.jouer(false, 300.0, int(o.graine))
	if mode in ["contre", "lobe", "decal", "percee", "aile"]: # la première image est 0,5 s avant le contre, 0,25 s avant le lâcher, 0,3 s avant le duel, 0,5 s avant la réception de l'ailier
		var e := Simulation.new() # éclaireur : même match, joué d'abord à part pour trouver l'instant
		e.creer_joueurs(); e.placer_equipes(); e.auto = true; e.def_sys = [int(o.v), int(o.v)]; e.debuter(int(o.graine), 300.0)
		var t0 := instant(e, mode, int(o.a)); var qui: Array = trouve
		jeu.s.def_sys = [int(o.v), int(o.v)]; jeu.jouer(true, 300.0, int(o.graine))
		while jeu.s.t < t0 - ({contre = 0.5, lobe = 0.25, decal = 0.3, percee = 0.3, aile = 0.5}[mode] as float): jeu.s.pas()
		if mode in ["contre", "lobe"]: o.suivi = qui[0]; o.avec = qui[1]
		jeu.s.sons.clear(); jeu.apres = Instantane.prendre(jeu.s); jeu.avant = jeu.apres
	if mode == "instant": # code : événement cherché, a : quantième, v : défense ; la première image est « avance » secondes avant, le joueur concerné est suivi
		var e := Simulation.new()
		e.creer_joueurs(); e.placer_equipes(); e.auto = true; e.def_sys = [int(o.v), int(o.v)]; e.debuter(int(o.graine), 300.0)
		var n := int(o.a)
		while n >= 0 and e.t < 900.0:
			var k0 := e.ev.size(); e.pas()
			for i in range(k0, e.ev.size()):
				if e.ev[i].c == o.code and n >= 0:
					n -= 1; o.suivi = e.ev[i].a
		if o.seul > 0: o.avec = o.suivi
		jeu.s.def_sys = [int(o.v), int(o.v)]; jeu.jouer(true, 300.0, int(o.graine))
		while jeu.s.t < e.t - o.avance: jeu.s.pas()
		print("instant %.2f, joueur %d" % [e.t, o.suivi])
		jeu.s.sons.clear(); jeu.apres = Instantane.prendre(jeu.s); jeu.avant = jeu.apres
	if mode == "relance":
		while jeu.s.phase != Regles.Phase.JEU or jeu.s.poss != 0 or jeu.s.coup_jete or jeu.s.porteur() == null or jeu.s.porteur().x < 8.0:
			jeu.s.pas()
		jeu.s.sons.clear()
		envoyer(jeu.s, int(o.a))
		jeu.apres = Instantane.prendre(jeu.s); jeu.avant = jeu.apres
	if mode != "menu":
		jeu.vue = int(o.cam)
	if o.sans == 1: jeu.salle.public.visible = false # mesure : ce que coûte le public (2 : spectateurs seuls, 3 : tout le reste, bancs et drapeaux)
	if o.sans > 1:
		for n in jeu.salle.public.get_children():
			if n is GeometryInstance3D and (n.material_override == jeu.salle.public._planche) == (o.sans == 2): n.visible = false
	if o.lod > 0: # mesure : autre niveau de détail du public
		for n in jeu.salle.public.find_children("*", "MultiMeshInstance3D", true, false): n.lod_bias = o.lod
	if mode == "mesure":
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

## Date du n-ième contre (ou de la n-ième passe lobée) d'un match ; trouve : [contreur ou passeur, tireur ou receveur].
var trouve := []
func instant(s: Simulation, quoi: String, n: int) -> float:
	var tireur := -1; var haut := false; var td := -9.0; var dq := -1; var tc := -9.0; var dc := -1; var ph := -1
	while s.t < 900.0:
		var k := s.ev.size(); s.pas()
		for i in range(k, s.ev.size()):
			if s.ev[i].c.begins_with("tir:"): tireur = s.ev[i].a
			var c: String = s.ev[i].c
			if c.begins_with("duel:deb") and s.p[s.ev[i].a].du_ok: td = s.t; dq = s.ev[i].a
			if c == "decalage": tc = s.t; dc = s.ev[i].a
			if c.begins_with("tir:") and (quoi == "decal" and dc == tireur and s.t - tc < 2.6 and tc > td and tc - td < 1.6 or quoi == "percee" and dq == tireur and s.t - td < 2.2):
				n -= 1
				if n < 0: return td
			if s.ev[i].c == "contre" and quoi == "contre":
				trouve = [s.ev[i].a, tireur]; n -= 1
				if n < 0: return s.t
			if s.ev[i].c == "passe" and quoi == "lobe" and s.b.vy > 3.4:
				trouve = [s.b.last_p, s.b.cible]; n -= 1
				if n < 0: return s.t
		var h := s.porteur()
		if h != null and h.id != ph:
			ph = h.id
			if quoi == "aile" and Simulation.est_ailier(h.role) and s.tm[h.team].st == Regles.PLACE and s.phase == Regles.Phase.JEU and not s.coup_jete:
				n -= 1
				if n < 0: return s.t
	return s.t

func _process(dt: float) -> void:
	k += 1
	if mode == "mesure":
		var t0 := Time.get_ticks_usec()
		jeu._avancer(1.0 / 60.0); jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(1.0 / 60.0)
		if k > 60:
			var v := get_viewport().get_viewport_rid()
			t_cpu.append((Time.get_ticks_usec() - t0) / 1000.0); t_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(v)); t_img.append(dt * 1000.0)
		if k >= 60 + int(o.n):
			for x in [["script", t_cpu], ["GPU", t_gpu], ["image", t_img]]:
				var l: Array = x[1]
				var som := 0.0
				for y in l: som += y
				l.sort()
				print("%s : moyenne %.2f ms, médiane %.2f, p99 %.2f, pire %.2f" % [x[0], som / l.size(), l[l.size() / 2], l[int(l.size() * 0.99)], l[-1]])
			print("rendu %s, objets %d, triangles %d" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
			get_tree().quit()
		return
	var cible := int((o.debut + im * o.pas) * 60.0)
	if mode != "menu":
		# avance sans attendre : l'affichage suit chaque pas pour que les lissages soient justes
		var n := 0
		while _pas_faits() < cible and n < 40:
			jeu._avancer(1.0 / 60.0); jeu.rejeu = {}; jeu.but_a = -1
			faits += 1; n += 1
			if cible - _pas_faits() < 90:
				jeu._afficher(1.0 / 60.0)
		if _pas_faits() < cible:
			return
		if o.suivi >= -2 and o.suivi != -1 and o.libre == 0:
			var i: int = int(o.suivi) if o.suivi >= 0 else (jeu.s.b.porteur if jeu.s.b.porteur >= 0 else maxi(jeu.s.b.last_p, 0))
			var g: Node3D = jeu.gens[i]
			if o.avec >= 0: # ne montrer que le joueur filmé et un autre
				for j in jeu.gens.size(): jeu.gens[j].visible = j == i or j == int(o.avec)
			var an: float = o.angle + (jeu.s.p[i].yaw if o.devant > 0 and i < 14 else 0.0)
			var d := Vector3(cos(an), 0, sin(an))
			jeu.cadrer(g.position * Vector3(1, 0.8, 1) + d * o.dist + Vector3(0, o.haut, 0), g.position * Vector3(1, 0.8, 1) + Vector3(0, float(o.vers), 0), 38.0)
	if o.py > 0.0: jeu.cadrer(Vector3(o.px, o.py, o.pz), Vector3(o.bx, o.by, o.bz), o.champ) # caméra fixe
	attente += 1
	if attente < 4: # laisse le rendu afficher la dernière pose
		return
	attente = 0
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [dossier, o.nom, im])
	im += 1
	if im >= int(o.n):
		get_tree().quit()

var faits := 0
var attente := 0
func _pas_faits() -> int:
	return faits

## Ballon tiré par les Hérons vers le but d'Atlas : 0 dedans, 1 à côté et bas, 2 au-dessus, dans la tribune.
static func envoyer(s: Regles, cas: int) -> void:
	var b := s.b
	s.p[7].x = 18.6; s.p[7].z = -0.6
	b.etat = Regles.B_VOL; b.porteur = -1; b.kind = Regles.K_TIR; b.tireur = 3; b.last_team = 0; b.last_p = 3; b.tir = Gestes.SUSPENSION; b.vol = 0.2
	b.x = 19.4; b.y = [1.2, 0.5, 2.6][cas]; b.z = [0.8, 3.0, 1.2][cas]; b.vx = [20.0, 11.0, 19.0][cas]; b.vy = [0.0, 1.0, 5.0][cas]; b.vz = [0.0, 0.8, 1.5][cas]
