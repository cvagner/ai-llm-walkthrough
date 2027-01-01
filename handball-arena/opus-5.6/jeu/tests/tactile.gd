extends Node
## Commandes tactiles : lance le vrai jeu sur un écran de téléphone, pose des doigts et vérifie l'effet. godot --headless tests/tactile.tscn
var jeu: Node3D
var t: Tactile
var s: Simulation
var ko := 0
const I = preload("res://vue/instantane.gd")

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Tactile : %s | interface | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func _pixels(ou: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * ou
func doigt(i: int, ou: Vector2, bas: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i; e.position = _pixels(ou); e.pressed = bas
	Input.parse_input_event(e)
func glisser(i: int, ou: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i; e.position = _pixels(ou)
	Input.parse_input_event(e)
func images(n: int) -> void:
	for i in n: await get_tree().process_frame
func attendre(sec: float) -> void:
	var t0: float = s.t
	for i in 4000:
		if s.t - t0 >= sec: return
		await get_tree().process_frame
## Appuyer sur un bouton, glisser, relâcher.
func geste(b: String, v := Vector2.ZERO, garde := 0.1) -> void:
	var m := t.centre(b)
	doigt(1, m, true); await attendre(0.03)
	if v != Vector2.ZERO: glisser(1, m + v * 60.0)
	await attendre(garde)
	doigt(1, m + v * 60.0, false); await images(2)
func menu_presse(texte: String) -> bool:
	for b: Button in jeu.ui.voile.find_children("*", "Button", true, false):
		if b.text == texte and not b.is_queued_for_deletion():
			var m := b.get_global_rect().get_center()
			doigt(0, m, true); await images(2); doigt(0, m, false); await images(4)
			return true
	return false

## Attaque placée, ballon au demi-centre dirigé, sans défenseur au contact.
func attaque() -> Joueur:
	jeu.entrainer("combo", 0); jeu.vue = 0
	s.entr = {}; s.auto = false; s.tm[0].combo = {}; s.tm[0].etape = -1; s.tm[0].passes = 0
	for r in range(1, 7): s._ecarter(s.p[7 + r], r)
	await attendre(0.1); s.ev.clear()
	return s.p[jeu.cmd.joueur]

func _ready() -> void:
	Engine.max_fps = 0
	get_window().size = Vector2i(2400, 1080)
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); t = jeu.tactile; s = jeu.s
	await images(5)
	noter("au clavier, pas de boutons à l'écran", not t.actif and not t.visible)
	doigt(0, Vector2(5, 5), true); await images(2); doigt(0, Vector2(5, 5), false); await images(3)
	get_window().content_scale_factor = 1.6; await images(3)
	noter("un doigt posé fait passer au tactile", t.actif and jeu.ui.voile.visible, "affichage de %d × %d unités" % [t.size.x, t.size.y])
	var dedans := Rect2(Vector2.ZERO, t.size); var serres := []
	for b in Tactile.BOUTONS:
		var c0 := t.centre(b); var r0: float = Tactile.BOUTONS[b][2]
		if not dedans.encloses(Rect2(c0 - Vector2(r0, r0), Vector2(r0, r0) * 2.0)): serres.append(b + " hors de l'écran")
		for a in Tactile.BOUTONS:
			if a < b and c0.distance_to(t.centre(a)) < r0 + Tactile.BOUTONS[a][2] + 8.0: serres.append("%s et %s se touchent" % [a, b])
	noter("boutons dans l'écran et séparés", serres.is_empty(), ", ".join(serres))
	# menus : chaque page tient dans l'écran, boutons assez grands
	var mal := []; var n := 0
	for page in ["accueil", "reglages", "entrainement", "aide", "pause", "fin"]:
		jeu.ui.menu(page); await images(3)
		for b: Button in jeu.ui.voile.find_children("*", "Button", true, false):
			if b.is_queued_for_deletion(): continue
			var r := b.get_global_rect(); n += 1
			if r.size.y < 70.0 or r.size.x < 100.0 or r.position.x < 0.0 or r.end.x > t.size.x or page != "entrainement" and r.end.y > t.size.y: mal.append("%s/%s %s" % [page, b.text, r])
	noter("boutons des menus", mal.is_empty() and n > 40, "%d boutons, tous hauts d'au moins 7 mm et dans l'écran" % n if mal.is_empty() else str(mal.slice(0, 3)))
	jeu.ui.menu("accueil"); await images(3)
	var ok := await menu_presse("Réglages"); ok = ok and jeu.ui.page == "reglages" and await menu_presse("2 × 2 min") and jeu.ui.duree == 120.0 and await menu_presse("Retour")
	noter("réglages au doigt", ok and jeu.ui.page == "accueil", "durée passée à 2 × 2 min")
	ok = await menu_presse("Jouer")
	noter("« Jouer » lance le match", ok and not jeu.pause and s.phase != Regles.Phase.MENU and t.visible)
	# stick
	for d in [["droite", Vector2(1, 0)], ["haut", Vector2(0, -1)], ["gauche", Vector2(-1, 0)], ["bas", Vector2(0, 1)]]:
		var q := await attaque()
		var ou := Vector2(300, 420)
		doigt(0, ou, true); await images(2); glisser(0, ou + d[1] * 80.0); await attendre(0.5)
		var v := Vector2(q.vx, q.vz)
		doigt(0, ou, false); await images(2)
		noter("stick vers " + d[0], v.length() > 1.0 and v.normalized().dot(d[1]) > 0.8, "vitesse %.1f m/s" % v.length())
	# passes : vers le coéquipier montré, et sans glisser vers le stick
	var bon := 0; var dit := []
	for r in [Terrain.ARG, Terrain.ARD]:
		var q := await attaque()
		var m := s.p[r]
		var v := Vector2(m.x - q.x, m.z - q.z).normalized()
		doigt(1, t.centre("passe"), true); await images(2); glisser(1, t.centre("passe") + v * 60.0); await images(3)
		var montre := t.receveur
		var avant := s.ev.any(func(e): return e.c == "passe")
		doigt(1, t.centre("passe") + v * 60.0, false); await attendre(0.35)
		dit.append("montré n° %d, reçu n° %d" % [s.p[montre].num if montre >= 0 else -1, s.p[s.b.cible].num if s.b.cible >= 0 else -1])
		if montre == r and s.b.cible == r and not avant and jeu.cmd.vers_x == 0.0: bon += 1
	noter("glisser depuis PASSE choisit le receveur", bon == 2, " ; ".join(dit))
	await attaque(); await geste("passe"); await attendre(0.3)
	noter("PASSE sans glisser", s.ev.any(func(e): return e.c == "passe"))
	# passe feintée : le doigt glisse vers un partenaire, puis revient
	var gardes := 0; dit = []
	for r in [Terrain.ARG, Terrain.ARD]:
		var q := await attaque(); var m := t.centre("passe"); var v := Vector2(s.p[r].x - q.x, s.p[r].z - q.z).normalized()
		doigt(1, m, true); await images(2); glisser(1, m + v * 60.0); await images(3); glisser(1, m + v * 10.0); await images(2)
		doigt(1, m + v * 10.0, false); await attendre(0.3)
		var feinte := s.ev.any(func(e): return e.c == "feinte-passe"); await attendre(0.15)
		gardes += int(feinte and s.b.porteur == q.id and q.act != Joueur.DUEL and q.pass_to == r)
		dit.append("feinte %s vers n° %d, ballon %s" % ["oui" if feinte else "non", s.p[maxi(0, q.pass_to)].num, "gardé" if s.b.porteur == q.id else "parti"])
	noter("glisser depuis PASSE puis revenir : passe feintée", gardes == 2, " ; ".join(dit))
	# duels : côté choisi par le glissement, roulette vers l'arrière
	var vus := []
	for v in [Vector2(0.3, -1), Vector2(0.3, 1), Vector2(-1, 0), Vector2.ZERO]:
		var q := await attaque()
		await geste("feinte", v.normalized(), 0.05); await attendre(0.06)
		vus.append(q.duel if q.act == Joueur.DUEL else -1)
	noter("glisser depuis DUEL choisit le côté", vus[0] != vus[1] and vus[0] >= 0 and vus[1] >= 0 and vus[2] == Duels.ROULETTE and vus[3] == Duels.ROULETTE, str(vus))
	# tirs : quatre coins, vus par le tireur ; le coin montré est celui du tir
	var faux := []
	for v in [Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(-1, 1)]:
		var q := await attaque()
		doigt(1, t.centre("tir"), true); await attendre(0.1); glisser(1, t.centre("tir") + v * 45.0); await attendre(0.3)
		var w := t.point_vise(); var vu: bool = jeu.viseur.visible
		doigt(1, t.centre("tir") + v * 45.0, false); await images(2)
		var tire := false
		for i in 30: await attendre(0.02); tire = tire or q.act == Joueur.TIR
		if not (tire and vu and absf(w.x - (1.75 if v.y < 0.0 else 0.2)) < 0.02 and signf(w.y * s.dir[0]) == v.x and absf(q.aim.y - w.x) < 0.02 and absf(q.aim.z - w.y) < 0.05): faux.append([v, w, tire, vu, q.aim])
	noter("glisser depuis TIR choisit le coin", faux.is_empty(), "quatre coins" if faux.is_empty() else str(faux))
	var q0 := await attaque(); await geste("tir", Vector2.ZERO, 0.02)
	var parti := false
	for i in 30: await attendre(0.02); parti = parti or q0.act == Joueur.TIR
	noter("appui bref sur TIR", parti, "l'aide choisit le coin")
	# défense
	await attaque(); s.p[10].off = false; s.p[10].x = 0.0; s.p[10].z = 0.0; s.poss = 1; s.donner(s.p[10]); await attendre(0.1)
	var j0: int = jeu.cmd.joueur; await geste("feinte"); await attendre(0.05)
	var change: bool = jeu.cmd.joueur != j0
	var sys: int = s.def_sys[0]; await geste("combi"); await attendre(0.05)
	doigt(1, t.centre("tir"), true); await attendre(0.1)
	var monte: bool = jeu.cmd.tir and s.p[jeu.cmd.joueur].ai_mode == 1
	doigt(1, t.centre("tir"), false); await images(2)
	doigt(1, t.centre("passe"), true); await attendre(0.05)
	var saute := s.p[jeu.cmd.joueur].act != 0 or s.p[jeu.cmd.joueur].y > 0.0 # dès l'appui
	doigt(1, t.centre("passe"), false); await images(2)
	noter("en défense : joueur, système, contact, contre", change and s.def_sys[0] != sys and monte and saute, str([change, s.def_sys[0] != sys, monte, saute]))
	# duel au tir : l'écran entier vise
	jeu.entrainer("face", 0); await attendre(0.1)
	for i in 600:
		if jeu.immersif and s.vs.e >= 1: break
		await get_tree().process_frame
	var ou2 := Vector2(700, 300)
	doigt(2, ou2, true); await images(2); glisser(2, ou2 + Vector2(60, -60)); await attendre(0.12)
	noter("duel au tir : le viseur suit le pouce", not s.vs.is_empty() and s.vs.z * s.dir[s.p[s.vs.q].team] > 0.7 and s.vs.y > 1.4, "visé à %.2f m de large et %.2f m de haut" % [s.vs.get("z", 0.0), s.vs.get("y", 0.0)])
	doigt(2, ou2, false); await images(2)
	# joueurs hors du cadre : ils ne sont plus animés, mais aucun ne doit rester affiché là où il n'est plus
	jeu.jouer(false, 300.0, 11); jeu.duels = false; s.auto = true # le jeu mène les deux équipes : montées de balle et replis
	var fantomes := 0; var pire := 0.0; var figes := 0; var vues := 0
	jeu.set_process(false)
	for k in 60 * 100:
		jeu._image(1.0 / 60.0)
		if jeu.pause: break
		if k % 3: continue
		var champ: Array[Plane] = jeu.cam.get_frustum()
		for i in jeu.gens.size():
			var g: PackedFloat32Array = jeu.apres
			var ici: Vector3 = jeu.gens[i].position
			var ecart := Vector2(ici.x - g[i * I.N + I.X], ici.z - g[i * I.N + I.Z]).length() if jeu.rejeu.is_empty() else 0.0
			var affiche := champ.all(func(plan): return plan.distance_to(ici + Vector3.UP) < 0.5)
			vues += int(affiche)
			if jeu._retard[i] > 0.0: figes += 1
			if affiche and ecart > 0.5: fantomes += 1; pire = maxf(pire, ecart)
	jeu.set_process(true)
	noter("aucun joueur fantôme quand la caméra suit le jeu", fantomes == 0 and vues > 10000 and figes > 1000, "%d affichages sur %d à plus de 50 cm de leur place, écart maximal %.1f m ; %d poses épargnées hors du cadre" % [fantomes, vues, pire, figes])
	# pause, verticale, retour au clavier
	jeu.jouer(false, 120.0, 7); await attendre(0.5)
	doigt(0, t.centre_pause(), true); await images(2); doigt(0, t.centre_pause(), false); await images(4)
	ok = jeu.pause and jeu.ui.page == "pause" and not t.visible
	await menu_presse("Reprendre"); ok = ok and not jeu.pause
	noter("pause et reprise", ok)
	get_window().size = Vector2i(1080, 2400); await images(4)
	ok = jeu.pause and jeu.ui.tourner.visible
	get_window().size = Vector2i(2400, 1080); await images(4)
	noter("téléphone à la verticale : pause et consigne", ok and not jeu.ui.tourner.visible)
	jeu.basculer_pause(); await images(2)
	var e := InputEventKey.new()
	e.physical_keycode = KEY_D; e.pressed = true; Input.parse_input_event(e); await images(3)
	noter("une touche du clavier efface les boutons", not t.actif and not t.visible and get_window().content_scale_factor == 1.0)
	get_tree().quit(1 if ko else 0)
