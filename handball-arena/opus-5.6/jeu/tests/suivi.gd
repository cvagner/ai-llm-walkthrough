extends Node
## Vue rapprochée, derrière le joueur (vue/suivi.gd). godot --headless res://tests/suivi.tscn -- <hommes | femmes | auto | cadences | retournement | vues>
## Tout se lit sur la caméra affichée, image par image : les contrôles ne savent pas comment elle est conduite.
const I = preload("res://vue/instantane.gd")
const PERSONNE := preload("res://tests/personne.gd")
const Salles := preload("res://tests/travelling.gd")
const DT := 1.0 / 60.0
## La personne simulée agit à chaque pas, comme dans les autres contrôles : le match ne dépend alors ni de la caméra, ni de la cadence.
class Jouee extends Simulation:
	var per = null
	func pas() -> void:
		if per != null: per.jouer(self, commandes[0])
		super()
var jeu: Node3D
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Vue rapprochée : %s | affichage | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); Engine.max_fps = 0; get_window().size = Vector2i(1920, 1080)
	match a[0] if a.size() > 0 else "hommes":
		"hommes": await _match("une personne, hommes", 4, false, false)
		"femmes": await _match("une personne, femmes", 3, true, false)
		"auto": await _match("l'ordinateur seul", 2, false, true)
		"cadences": await _cadences()
		"retournement": await _retournement()
		"vues": await _vues()
	await get_tree().create_timer(0.3).timeout
	get_tree().quit(1 if ko else 0)

func ouvrir(graine: int, femmes: bool, auto: bool, jouee := true) -> void:
	jeu = load("res://jeu.tscn").instantiate(); add_child(jeu); jeu.set_process(false)
	for i in 10: jeu._image(DT)
	jeu.duels = false; jeu.arrivee.permise = false
	for o in jeu.real.chances: jeu.real.chances[o] = 0.0
	var s := Jouee.new(); s.commandes.assign([jeu.cmd]); s.feminin = femmes; s.creer_joueurs(); s.placer_equipes(); s.def_sys = [graine % 3, graine % 3]; jeu.s = s
	if not auto and jouee: s.per = PERSONNE.new(graine)
	jeu.jouer(auto, 60.0, graine, femmes); jeu.cmd.aide = true; jeu.vue = 1; jeu._camera(0.0, true)
func fermer() -> void:
	jeu.queue_free(); await get_tree().process_frame
## La vue rapprochée a-t-elle l'image ? Sinon : ralenti, gros plan sur l'arbitre.
func a_l_image() -> bool:
	return jeu.rejeu.is_empty() and not jeu.gros_plan and not jeu.immersif
func visible(ou: Vector3) -> bool:
	return jeu.cam.is_position_in_frustum(ou)
func places() -> PackedVector2Array:
	var l := PackedVector2Array()
	for g in jeu.gens: l.append(Vector2(g.position.x, g.position.z))
	return l
## À la mi-temps, les joueurs sont replacés d'un coup : la vue a le droit de sauter avec eux.
func replaces(l: PackedVector2Array) -> bool:
	var n := 0
	for i in l.size(): n += int(l[i].distance_to(Vector2(jeu.gens[i].position.x, jeu.gens[i].position.z)) > 2.0)
	return n > 4

## Un match entier, sur un appareil dont la cadence varie sans cesse entre 30 et 120 images par seconde.
func _match(nom: String, graine: int, femmes: bool, auto: bool) -> void:
	ouvrir(graine, femmes, auto); var s: Simulation = jeu.s; var h := RandomNumberGenerator.new(); h.seed = 5
	var salles := Salles.new(); salles.jeu = jeu; var solides: Array[AABB] = salles._obstacles(); salles.free()
	var p0 := Vector3.ZERO; var d0 := Vector3.ZERO; var v0 := Vector3.INF; var w0 := Vector3.ZERO; var dt0 := DT; var suite := false
	var acc := 0.0; var tour := 0.0; var acc_t := 0.0; var n := 0; var bas := 99.0; var pres := 99.0; var dedans := []; var t := 0.0; var pire := ""
	var vus := {}; var q0 := -1; var d_q := 0.0; var poss0 := -1; var d_poss := 0.0; var fini := 0 # depuis combien de temps elle suit ce joueur, depuis combien de temps cette équipe attaque
	while fini < 60 and t < 400.0: # une seconde de plus après le coup de sifflet final : elle ne s'arrête pas net
		var dt := h.randf_range(1.0 / 120.0, 1.0 / 30.0); var l := places(); fini += int(s.phase == Regles.Phase.FIN)
		jeu._image(dt); t += dt; n += 1
		if n % 300 == 0: await get_tree().process_frame
		if not a_l_image(): suite = false; continue
		var p: Vector3 = jeu.cam.position; var d: Vector3 = -jeu.cam.global_transform.basis.z
		if not suite or replaces(l): v0 = Vector3.INF; suite = true; p0 = p; d0 = d; continue
		var v := (p - p0) / dt; var w := d0.cross(d).normalized() * rad_to_deg(d0.angle_to(d)) / dt; tour = maxf(tour, w.length())
		if v0 != Vector3.INF:
			var x := (v - v0).length() * 2.0 / (dt + dt0)
			if x > acc: acc = x; pire = "à %.1f s" % t
			acc_t = maxf(acc_t, (w - w0).length() * 2.0 / (dt + dt0))
		p0 = p; d0 = d; v0 = v; w0 = w; dt0 = dt; bas = minf(bas, p.y)
		for g: Personnage in jeu.gens:
			if g.position.distance_to(p) < 5.0:
				for o in ["Head", "L Hand", "R Hand"]: pres = minf(pres, p.distance_to(g.sk.global_transform * g.sk.get_bone_global_pose(g.b[o]).origin))
		if n % 4 == 0: for b in solides: if b.has_point(p): dedans.append(p); break
		if s.phase != Regles.Phase.JEU: q0 = -1; continue
		var q: int = jeu.cmd.joueur if jeu.cmd.joueur >= 0 else s.porteur().id if auto and s.porteur() != null else -1
		d_poss = d_poss + dt if s.poss == poss0 else 0.0; poss0 = s.poss
		var but := visible(Vector3(s.dir[maxi(s.poss, 0)] * 20.0, 1.0, 0.0)); _compter(vus, "but en tout", but)
		if d_poss > 0.9: _compter(vus, "but", but)
		if q < 0: continue
		d_q = d_q + dt if q == q0 else 0.0; q0 = q
		var g: Vector3 = jeu.gens[q].position; var b: Vector3 = jeu.ballon.position; var la := visible(g + Vector3.UP); _compter(vus, "joueur en tout", la)
		if d_q > 0.9: _compter(vus, "joueur", la); if Vector2(b.x - g.x, b.z - g.z).length() < (12.0 if s.p[q].team == s.poss else 8.0): _compter(vus, "attaque" if s.p[q].team == s.poss else "défense", visible(b))
	await fermer()
	noter("%s, ni à-coup, ni rotation brusque" % nom, acc < 700.0 and tour < 480.0 and acc_t < 4000.0, "%d images de 8 à 33 ms ; accélération au pire %.0f m/s² %s ; rotation au plus %.0f °/s, prise et perdue en douceur (%.0f °/s²)" % [n, acc, pire, tour, acc_t])
	# hors du temps qu'il lui faut pour venir ou se retourner (mesuré à part, dans « retournement ») : sur tout le match, les parts dépendent surtout du nombre de ballons perdus
	noter("%s, une fois en place, le joueur, le but attaqué et le ballon proche sont à l'image" % nom, _part(vus, "joueur") > 99.9 and _part(vus, "but") > 99.0 and _part(vus, "attaque") > 99.5 and _part(vus, "défense") > 78.0,
		"joueur %.2f %%, but %.2f %%, ballon %.1f %% en attaque et %.1f %% en défense ; sur tout le jeu, joueur %.1f %%, but %.1f %%" % ["joueur", "but", "attaque", "défense", "joueur en tout", "but en tout"].map(func(c): return _part(vus, c)))
	noter("%s, la caméra ne traverse ni joueur, ni but, ni public" % nom, dedans.is_empty() and bas > 3.0 and pres > 0.4, "%d obstacles ; jamais sous %.1f m ; tête ou main la plus proche à %.2f m" % [solides.size(), bas, pres] if dedans.is_empty() else str(dedans.slice(0, 3)))

func _compter(vus: Dictionary, quoi: String, oui: bool) -> void:
	var c: Vector2 = vus.get(quoi, Vector2.ZERO); vus[quoi] = c + Vector2(float(oui), 1.0)
func _part(vus: Dictionary, quoi: String) -> float: # sans objet quand l'ordinateur joue seul : il n'y a personne en défense
	return 100.0 * vus[quoi].x / vus[quoi].y if vus.has(quoi) else 100.0

## Le même match à 30, 60 et 120 images par seconde : la caméra passe aux mêmes endroits aux mêmes instants.
func _cadences() -> void:
	var l := []
	for c in [120, 60, 30]:
		ouvrir(4, false, false); var r := PackedVector3Array()
		for i in 40 * c:
			jeu._image(1.0 / c)
			if i % 300 == 0: await get_tree().process_frame
			r.append(jeu.cam.position if a_l_image() else Vector3.INF)
		l.append(r); await fermer()
	var milieux := []; var pire := 0.0; var n := 0
	for k in [1, 2]:
		var e := []
		for i in l[k].size():
			var a: Vector3 = l[k][i]; var b: Vector3 = l[0][(i + 1) * k * 2 - 1]
			if a != Vector3.INF and b != Vector3.INF: e.append(a.distance_to(b))
		e.sort(); n += e.size(); milieux.append(e[e.size() / 2]); pire = maxf(pire, e[-1])
	# une passe se voit jusqu'à une image plus tard à 30 par seconde : la vue part d'autant plus tard, et rattrape
	noter("même trajet quelle que soit la cadence", n > 2000 and milieux.max() < 0.02 and pire < 1.5, "%d instants à 30 et 60 images par seconde comparés à 120 ; écart de %.1f cm la moitié du temps, de %.0f cm au plus" % [n, milieux.max() * 100.0, pire * 100.0])

func touche(k: Key, bas: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = bas
	Input.parse_input_event(e); await get_tree().process_frame
func doigt(ou: Vector2, bas: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.position = get_viewport().get_final_transform() * ou; e.pressed = bas
	Input.parse_input_event(e); await get_tree().process_frame
func glisser(ou: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = get_viewport().get_final_transform() * ou
	Input.parse_input_event(e); await get_tree().process_frame

## Le défenseur dirigé prend le ballon : la caméra tourne autour de lui, et la direction tenue garde son sens.
func _retournement() -> void:
	var tours := []; var loin := Vector2(99.0, 0.0); var perdu := 0; var n := 0; var vu := []; var devie := 0.0; var ensuite := []; var cas := 0
	for appareil in ["clavier", "doigt"]:
		for graine in [3, 4, 5, 6]:
			ouvrir(graine, graine % 2 == 1, false, false); var s: Simulation = jeu.s; var c: Commande = jeu.cmd
			if appareil == "doigt": jeu.passer_au_tactile(true); await get_tree().process_frame
			s.phase = Regles.Phase.JEU; s.rs.type = ""; s.coup_jete = false; s.chrono_arrete = false # l'adversaire attaque déjà, en place
			s.donner(s.p[10])
			for q in s.p:
				if q.arbitre or q.role == 0: continue
				q.x = s.dir[1] * (20.0 - (10.0 if q.team == 1 else 7.5)) ; q.z = (q.role - 3.5) * 2.6
			for i in 150: jeu._image(DT)
			if c.joueur < 0 or s.poss != 1: await fermer(); continue
			var ou := Vector2(300, 700)
			if appareil == "clavier": await touche(KEY_S, true) # vers le bas de l'image : vers la caméra, donc vers le but adverse
			else: await doigt(ou, true); await glisser(ou + Vector2(0, 90))
			for i in 6: jeu._image(DT)
			var q := s.p[c.joueur]; var sens := Vector2(c.mx, c.mz); var cap0 := _cap(); var total := 0.0; var t_vu := -1.0
			if sens.length() < 0.5: await fermer(); continue
			for o in s.p: if o.team == 1 and o.role != 0 and not o.arbitre: s._ecarter(o, o.role)
			s.donner(q); cas += 1
			for i in 90:
				jeu._image(DT); n += 1
				if i % 30 == 0: await get_tree().process_frame
				var g: Personnage = jeu.gens[q.id]; var r := Vector2(g.position.x - jeu.cam.position.x, g.position.z - jeu.cam.position.z).length()
				loin = Vector2(minf(loin.x, r), maxf(loin.y, r)); perdu += int(not visible(g.position + Vector3.UP)); total += rad_to_deg(angle_difference(cap0, _cap())); cap0 = _cap()
				if t_vu < 0.0 and visible(Vector3(s.dir[0] * 20.0, 1.0, 0.0)): t_vu = (i + 1) * DT
				if c.joueur == q.id: devie = maxf(devie, rad_to_deg(absf(sens.angle_to(Vector2(c.mx, c.mz)))))
			tours.append(absf(total)); vu.append(t_vu)
			if appareil == "clavier": await touche(KEY_S, false); jeu._image(DT); await touche(KEY_W, true)
			else: await doigt(ou, false); jeu._image(DT); await doigt(ou, true); await glisser(ou + Vector2(0, -90))
			jeu._image(DT); ensuite.append(c.mx * s.dir[0]) # vers le haut : vers le but
			if appareil == "clavier": await touche(KEY_W, false)
			else: await doigt(ou, false)
			await fermer()
	if cas == 0: noter("à la récupération, elle tourne autour du joueur", false, "aucun cas"); return
	noter("à la récupération, elle tourne autour du joueur sans le perdre", cas >= 6 and perdu == 0 and loin.x > 4.0 and loin.y < 11.0 and tours.min() > 120.0 and tours.max() < 230.0, "%d récupérations ; de %.1f à %.1f m de lui, hors de l'image %d fois sur %d ; demi-tour de %.0f à %.0f°" % [cas, loin.x, loin.y, perdu, n, tours.min(), tours.max()])
	noter("le but attaqué revient vite", vu.min() > 0.0 and vu.max() < 0.75, "au plus %.2f s après la récupération" % vu.max())
	noter("une direction tenue garde son sens pendant le demi-tour", devie < 20.0, "clavier et écran tactile : %.0f° de déviation au plus" % devie)
	noter("relâchée puis redemandée, elle suit la nouvelle image", ensuite.min() > 0.8, "vers le haut : vers le but attaqué")
func _cap() -> float:
	var d: Vector3 = -jeu.cam.global_transform.basis.z
	return atan2(d.z, d.x)

## Passer d'une vue à l'autre, mettre en pause, marquer, partager.
func _vues() -> void:
	ouvrir(4, false, false); var s: Simulation = jeu.s; jeu.vue = 0; jeu._camera(0.0, true)
	while s.phase != Regles.Phase.JEU or s.t < 6.0: jeu._image(DT)
	var p: Vector3 = jeu.cam.position; var vif := 0.0; var total := p
	await touche(KEY_C, true); jeu._image(DT); await touche(KEY_C, false)
	var premier := p.distance_to(jeu.cam.position)
	for i in 90: p = jeu.cam.position; jeu._image(DT); vif = maxf(vif, p.distance_to(jeu.cam.position) / DT)
	noter("elle vient de la vue du match sans partir d'un coup", jeu.vue == 1 and premier < 0.05 and total.distance_to(jeu.cam.position) > 8.0, "%.0f cm à la première image, %.0f m/s au plus" % [premier * 100.0, vif])
	jeu.basculer_pause(); p = jeu.cam.position; var d := _cap()
	for i in 30: jeu._image(DT)
	var fige: bool = p == jeu.cam.position and d == _cap(); jeu.basculer_pause(); jeu._image(DT); var suite := p.distance_to(jeu.cam.position)
	noter("la pause la fige, elle repart d'où elle était", fige and suite < 0.5, "%.0f cm à la première image" % (suite * 100.0))
	# vidéo à partager : la vue reprend où elle en était
	jeu.partage.essai = true
	while s.phase != Regles.Phase.JEU: jeu._image(DT)
	for i in 30: jeu._image(DT)
	jeu.basculer_pause(); jeu._image(DT); p = jeu.cam.position; jeu.partage.demander(); var montre: bool = jeu.partage.tourne()
	for i in 120: jeu._image(DT)
	var ailleurs := p.distance_to(jeu.cam.position); jeu.partage.interrompre(); jeu._image(DT); var retour := p.distance_to(jeu.cam.position)
	noter("après une vidéo à partager, elle reprend où elle en était", montre and ailleurs > 5.0 and retour < 0.01, "à %.0f m pendant la vidéo, %.0f cm d'écart ensuite" % [ailleurs, retour * 100.0])
	await fermer()
	# un but : face au but jusqu'au ralenti
	var buts := 0; var tourne := 0.0
	for graine in [4, 3, 2, 5]:
		if buts >= 3: break
		ouvrir(graine, graine % 2 == 1, false); s = jeu.s; var k := 0
		while buts < 3 and k < 60 * 170 and s.phase != Regles.Phase.FIN:
			jeu._image(DT); k += 1
			if k % 300 == 0: await get_tree().process_frame
			if jeu.but_a <= 0 or not jeu.rejeu.is_empty(): continue
			buts += 1; var c := _cap()
			while jeu.rejeu.is_empty() and jeu.but_a > 0: jeu._image(DT); tourne = maxf(tourne, rad_to_deg(absf(angle_difference(c, _cap()))) if jeu.rejeu.is_empty() and not jeu.gros_plan else 0.0)
			while not jeu.rejeu.is_empty(): jeu._image(DT)
		await fermer()
	noter("après un but, elle reste face au but jusqu'au ralenti", buts >= 3 and tourne < 25.0, "%d buts ; %.0f° au plus" % [buts, tourne])
