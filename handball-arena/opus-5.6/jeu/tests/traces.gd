extends Node
## Courses d'un enclenchement montrées au sol (vue/traces.gd) : quand, pour qui, combien de temps, à quel point elles disent vrai, et sans rien changer au match.
## godot --headless tests/traces.tscn
const DT := 1.0 / 60.0
const I = preload("res://vue/instantane.gd")
const Autre = preload("res://tests/ligne.gd")
const PERSONNE := preload("res://tests/personne.gd")
var jeu: Node3D
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Courses au sol : %s | affichage | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func images(n: int) -> void:
	for i in n: await get_tree().process_frame

func _ready() -> void:
	Engine.max_fps = 0
	ouvrir()
	noter("rien au sol une fois le jeu prêt", not jeu.traces.visible and jeu.traces.equipe < 0)
	_apparition()
	_fidelite()
	_fins()
	_pour_qui()
	await _menus()
	await fermer()
	await _match_auto()
	await _match_personne()
	await get_tree().create_timer(0.3).timeout # le mixeur rend ses flux un peu après l'arrêt
	get_tree().quit(1 if ko else 0)

func ouvrir() -> void:
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false)
	for i in 10: jeu._image(DT) # préchauffe
func fermer() -> void:
	jeu.queue_free(); await images(2)
## Comme jeu._image, sans poser les joueurs.
func image_vite() -> void:
	if jeu.rejeu.is_empty():
		if not jeu.real.retient(): jeu._avancer(DT)
	else: jeu._rejouer(DT)
	jeu.real.suivre(DT)
	var g: PackedFloat32Array = jeu.apres if jeu.rejeu.is_empty() else jeu.film[int(jeu.rejeu.i)]
	jeu.ballon.position = Vector3(g[I.BALLON], g[I.BALLON + 1], g[I.BALLON + 2]); jeu._camera(DT, false); jeu.traces.maj(DT)
## Attaque placée d'une équipe en match, tout le monde à sa place, et un enclenchement annoncé.
func annoncer(team := 0, ci := 3, vi := 0) -> void:
	jeu.entrainer("combo", ci, vi); var s: Simulation = jeu.s
	s.entr = {}; s.auto = false
	if team == 1: # les mêmes places, de l'autre côté du terrain
		for r in 7:
			for k in ["x", "z", "vx", "vz"]: var v: float = s.p[r].get(k); s.p[r].set(k, -s.p[7 + r].get(k)); s.p[7 + r].set(k, -v)
		s.poss = -1; s.donner(s.p[7 + s.tm[0].combo.start]); s.tm[1].st = Regles.PLACE
	s.lancer_combinaison(team, ci, vi)
func avancer(n: int) -> void:
	for i in n: image_vite()
func opacite() -> float:
	return Array(jeu.traces.reste).slice(0, jeu.traces.courses.size()).max() if jeu.traces.visible else 0.0
func avance() -> float:
	return jeu.traces.material_override.get_shader_parameter("avance")

# ---------- quand l'enclenchement est annoncé
func _apparition() -> void:
	var t: Traces = jeu.traces; var mal := []; var n := 0; var nb := []; var dehors := 0
	for ci in Combinaisons.LISTE.size():
		for vi in Combinaisons.LISTE[ci].v.size():
			for inv in ([false] if Combinaisons.LISTE[ci].has("fixe") else [false, true]):
				jeu.entrainer("combo", ci, vi); jeu.s.entr.inverse = inv; jeu.s.preparer_entrainement(); image_vite(); n += 1
				var nom := "%s %d%s" % [Combinaisons.LISTE[ci].k, vi, " inversée" if inv else ""]; var tireur: int = jeu.s.tm[0].combo.v[vi].s[-1].by
				if not t.visible or t.mesh.get_surface_count() != 1 or avance() > 0.1: mal.append(nom); continue
				nb.append(t.courses.size())
				if not t.courses.any(func(c): return c.j == tireur) and not tireur in Simulation.AILES: mal.append(nom + " : sans le tireur")
				for c in t.courses:
					if c.pts[0].distance_to(Vector2(jeu.s.p[c.j].x, jeu.s.p[c.j].z)) > 0.25: mal.append(nom + " : ne part pas du joueur")
					for p: Vector2 in c.pts: dehors += int(absf(p.x) > 20.0 or absf(p.y) > 10.0 or Terrain.zone_dist(20.0 - p.x, p.y) < 5.9 and not jeu.s.p[c.j].role in Simulation.AILES)
	noter("chaque enclenchement se dessine dès l'annonce, des deux côtés", mal.is_empty() and n == 34, "%d annonces, de %d à %d courses" % [n, nb.min(), nb.max()] if mal.is_empty() else str(mal))
	noter("aucune course hors du terrain ni, pour un arrière, dans la surface", dehors == 0, "%d points" % dehors)
	annoncer(); image_vite(); var suite := []
	for i in 5: suite.append(snappedf(avance(), 0.01)); avancer(9)
	noter("le trait avance dans le sens de la course, en sept dixièmes de seconde", suite[0] < 0.1 and suite[4] > 0.8 and suite[4] < 1.05 and range(4).all(func(i): return suite[i] < suite[i + 1]), str(suite))
	annoncer(0, 3, 0); image_vite(); var g: Vector2 = t.courses[0].pts[-1] # même enclenchement des deux côtés : mêmes courses, retournées
	jeu.entrainer("combo", 3, 0); jeu.s.entr.inverse = true; jeu.s.preparer_entrainement(); image_vite(); var miroir := INF
	for c in t.courses: miroir = minf(miroir, c.pts[-1].distance_to(Vector2(g.x, -g.y)))
	annoncer(1, 3, 0); image_vite(); var autre := Traces.prevoir(jeu.s, 1); var demi_tour := INF
	for c in autre: demi_tour = minf(demi_tour, c.pts[-1].distance_to(-g))
	noter("miroir et sens du terrain respectés", miroir < 0.8 and demi_tour < 0.8, "à %.2f et %.2f m" % [miroir, demi_tour])

# ---------- dit vrai
func _fidelite() -> void:
	var moy := []; var bouts := []; var tirs := 0; var essais := 0
	for ci in Combinaisons.LISTE.size():
		for vi in Combinaisons.LISTE[ci].v.size():
			for inv in ([false] if Combinaisons.LISTE[ci].has("fixe") else [false, true]):
				for i in 3:
					var s := Simulation.new(); s.alea.seed = 1000 + i; s.def_sys = [0, i]; s.creer_joueurs()
					s.entrainer("combo", ci, vi); s.entr.inverse = inv; s.preparer_entrainement(); s.pas(); essais += 1
					var e := s.tm[0]; var l := Traces.prevoir(s, 0); var ecarts := {}; var der := {}; var etape := -1; var fin: int = e.combo.v[vi].s.size() - 1
					for c in l: ecarts[c.j] = []
					for k in 540:
						s.pas()
						if e.combo.is_empty() or s.entr.reset > 0.0: break
						etape = e.etape
						for c in l: if etape <= c.fin: der[c.j] = Vector2(s.p[c.j].x, s.p[c.j].z); ecarts[c.j].append(distance(der[c.j], c.pts))
					if etape < fin: continue # interrompu par la défense
					tirs += 1
					for c in l: moy.append(ecarts[c.j].reduce(func(a, b): return a + b, 0.0) / maxi(1, ecarts[c.j].size())); bouts.append(der[c.j].distance_to(c.pts[-1]))
	moy.sort(); bouts.sort()
	noter("les joueurs courent sur leur trait, à quelques centimètres près", moy.reduce(func(a, b): return a + b) / moy.size() < 0.20 and moy[int(moy.size() * 0.9)] < 0.35, "%d courses de %d enclenchements menés au tir sur %d : %.0f cm en moyenne, 9 sur 10 sous %.0f cm" % [moy.size(), tirs, essais, 100.0 * moy.reduce(func(a, b): return a + b) / moy.size(), 100.0 * moy[int(moy.size() * 0.9)]])
	noter("la flèche est là où la course finit", bouts[bouts.size() / 2] < 0.45 and bouts[int(bouts.size() * 0.9)] < 1.6, "une sur deux à moins de %.0f cm, 9 sur 10 à moins de %.1f m" % [100.0 * bouts[bouts.size() / 2], bouts[int(bouts.size() * 0.9)]])
func distance(x: Vector2, p: PackedVector2Array) -> float:
	var b := INF
	for i in p.size() - 1: b = minf(b, x.distance_to(Geometry2D.get_closest_point_to_segment(x, p[i], p[i + 1])))
	return b

# ---------- disparaît, dans tous les cas
func _fins() -> void:
	var t: Traces = jeu.traces; var s: Simulation = jeu.s; var mal := []
	# en fondu : [cas, ce qui arrive] ; jeu et courses encore là juste après, plus rien une demi-seconde plus tard
	for cas in [["enclenchement fini ou abandonné", func(): s.tm[0].combo = {}; s.tm[0].etape = -1], ["arrêt de jeu", func(): s.phase = Regles.Phase.ARRET], ["trop long", func(): t.t = Traces.MAXI]]:
		annoncer(); avancer(50); var avant := opacite(); cas[1].call(); var suite := []
		for i in 5: t.maj(0.1); suite.append(opacite())
		if avant != 1.0 or not (suite[0] < 1.0 and suite[0] > 0.5 and suite[1] < suite[0]) or suite[4] != 0.0 or t.equipe >= 0: mal.append("%s : %s" % [cas[0], suite])
	noter("s'efface en fondu quand l'enclenchement finit, quand le jeu s'arrête ou au bout de huit secondes", mal.is_empty(), str(mal) if not mal.is_empty() else "trois cas")
	# d'un coup, et pour de bon : le terrain n'est plus montré en direct
	mal.clear()
	for cas in [["ralenti", func(): jeu.rejeu = {i = 0.0, fin = 9.0}, func(): jeu.rejeu = {}], ["duel au tir", func(): jeu.immersif = true, func(): jeu.immersif = false], ["arbitre", func(): jeu.gros_plan = true, func(): jeu.gros_plan = false],
		["public", func(): jeu.real.prise = {nom = "essai"}, func(): jeu.real.prise = {}], ["menu", func(): s.phase = Regles.Phase.MENU, func(): s.phase = Regles.Phase.JEU], ["fin du match", func(): s.phase = Regles.Phase.FIN, func(): s.phase = Regles.Phase.JEU], ["réglage", func(): t.actif = false, func(): t.actif = true]]:
		annoncer(); avancer(20); var avant := t.visible; cas[1].call(); t.maj(DT); var pendant := t.visible; cas[2].call(); t.maj(DT)
		if not avant or pendant or t.visible: mal.append(cas[0])
	noter("disparaît aussitôt et ne revient pas : ralenti, duel au tir, arbitre, public, menu, fin, réglage coupé", mal.is_empty(), str(mal) if not mal.is_empty() else "sept cas")
	annoncer(); avancer(20); var ou := t.t
	jeu.pause = true; t.maj(0.0); var cache := not t.visible; t.maj(0.0); jeu.pause = false; t.maj(DT)
	noter("caché pendant la pause, puis reprend où il en était", cache and t.visible and absf(t.t - ou - DT) < 0.001)
	annoncer(); avancer(20); jeu.jouer(true, 120.0, 5); var net := not t.visible; avancer(5)
	noter("rien d'un match dans le suivant", net and not t.visible)
	# chaque course s'efface quand elle est finie, les autres restent
	jeu.entrainer("combo", 4, 0); avancer(2); var n := 0
	for i in 400:
		image_vite()
		if t.visible and Array(t.reste).slice(0, t.courses.size()).any(func(x): return x == 0.0) and opacite() == 1.0: n += 1
		if t.equipe < 0: break
	noter("une course finie s'efface avant les autres", n > 10 and not t.visible, "%.1f s" % (n * DT))

# ---------- pour qui
func _pour_qui() -> void:
	var t: Traces = jeu.traces; var vu := {}
	for cas in [["seul", jeu.SEUL], ["face à face", jeu.FACE_A_FACE], ["ensemble", jeu.ENSEMBLE]]:
		for team in 2:
			jeu.a_deux = cas[1]; annoncer(team); jeu._asseoir(false); t.maj(DT); vu["%s, équipe %d" % [cas[0], team]] = t.visible
	jeu.a_deux = jeu.SEUL; jeu._asseoir(false)
	for team in 2: annoncer(team); jeu.s.auto = true; t.maj(DT); vu["exhibition, équipe %d" % team] = t.visible
	var voulu := {"seul, équipe 0": true, "seul, équipe 1": false, "face à face, équipe 0": false, "face à face, équipe 1": false, "ensemble, équipe 0": true, "ensemble, équipe 1": false, "exhibition, équipe 0": true, "exhibition, équipe 1": true}
	noter("seulement son équipe ; face à face sur un même écran, aucune ; match automatique, les deux", vu == voulu, "huit cas" if vu == voulu else str(vu))
	vu.clear()
	for rang in 2:
		var a := Autre.Bout.new(); var b := Autre.Bout.new(); a.autre = b; b.autre = a
		jeu.commencer_ligne(PartieEnLigne.new(null, a, rang, {ensemble = false, duree = 120.0, duels = true, defense = 2, graine = 11})); jeu.real.oublier()
		for team in 2:
			jeu.s.phase = Regles.Phase.JEU; jeu.s.lancer_combinaison(team, 3, 0); t.maj(DT); vu["appareil %d, équipe %d" % [rang, team]] = t.visible; t.effacer()
	noter("en ligne, chaque appareil ne montre que l'équipe de sa personne", vu == {"appareil 0, équipe 0": true, "appareil 0, équipe 1": false, "appareil 1, équipe 0": false, "appareil 1, équipe 1": true}, str(vu))
	jeu.ligne = null; jeu.s = Simulation.new(); jeu.cmd = Commande.new(); jeu.cmd2 = Commande.new(); jeu.s.commandes.assign([jeu.cmd]); jeu.s.creer_joueurs(); jeu.s.placer_equipes()

# ---------- réglage
func _menus() -> void:
	var t: Traces = jeu.traces; var mal := []
	if not t.actif: mal.append("coupé au départ")
	jeu.s.phase = Regles.Phase.MENU
	for page in ["accueil", "pause"]: # clavier et manette : les flèches mènent du son aux courses
		for oui in [false, true]:
			jeu.ui.menu(page); await images(2)
			var l: Array = jeu.ui.voile.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion()); var fort: Button = l.filter(func(b): return b.text == Son.NIVEAUX[2])[0]
			var b: Control = fort.find_valid_focus_neighbor(SIDE_RIGHT)
			if b == null or b.text != "Avec" or b.find_valid_focus_neighbor(SIDE_LEFT) != fort: mal.append(page + " : hors d'atteinte"); continue
			if not oui: b = b.find_valid_focus_neighbor(SIDE_RIGHT)
			b.pressed.emit()
			if t.actif != oui: mal.append("%s : %s sans effet" % [page, b.text])
	jeu.tactile.actif = true
	for voulu in [false, true]:
		jeu.ui.menu("reglages"); await images(2)
		for b: Button in jeu.ui.voile.find_children("*", "Button", true, false):
			if b.text.begins_with("Courses annoncées") and not b.is_queued_for_deletion(): b.pressed.emit(); break
		if t.actif != voulu: mal.append("tactile")
	jeu.tactile.actif = false; jeu.ui.fermer_menu()
	noter("avec ou sans, au clavier, à la manette et au doigt ; avec au départ", mal.is_empty(), str(mal))

# ---------- matchs entiers
## Ce que l'écran ne doit jamais montrer, à chaque image.
func surveiller(mal: Dictionary, der: Array) -> void:
	var t: Traces = jeu.traces; var s: Simulation = jeu.s
	if t.equipe >= 0 and s.phase == Regles.Phase.JEU and not s.tm[t.equipe].combo.is_empty(): der[0] = 0.0
	else: der[0] += DT
	if not t.visible: return
	if not jeu.rejeu.is_empty() or jeu.real.tourne() or jeu.immersif or jeu.gros_plan: mal["hors du direct"] = mal.get("hors du direct", 0) + 1
	if der[0] > Traces.FONDU + 0.05: mal["traîne"] = mal.get("traîne", 0) + 1
	if not s.auto and t.equipe != jeu.cmd.team: mal["adversaire"] = mal.get("adversaire", 0) + 1

func _match_auto() -> void:
	var suites := []; var mal := {}; var vus := 0; var annonces := 0; var autres := {}
	for avec in [true, false]:
		ouvrir(); jeu.traces.actif = avec
		for o in jeu.real.chances: jeu.real.chances[o] = 1.0 # autant de passages sur le public que possible
		jeu.jouer(true, 120.0, 25); var s: Simulation = jeu.s; var suite := []; var der := [9.0]; var avant := false; var cri := s.cri_n; var k := 0
		while s.phase != Regles.Phase.FIN and k < 60 * 500:
			image_vite(); k += 1
			if k % 60 == 0: suite.append(hash([var_to_bytes(I.prendre(s)), s.alea.state, s.t, s.score]))
			if k % 600 == 0: await images(1)
			if avec:
				surveiller(mal, der); annonces += s.cri_n - cri
				if not jeu.rejeu.is_empty(): autres["ralentis"] = true
				if jeu.real.tourne(): autres["public"] = true
				if jeu.traces.visible and not avant: vus += 1
			elif jeu.traces.visible: mal["coupé"] = true
			avant = jeu.traces.visible; cri = s.cri_n
		suites.append(suite); await fermer()
	noter("match automatique : un tracé par annonce, jamais hors du direct", mal.is_empty() and vus == annonces and annonces > 2 and autres.size() == 2, "%d tracés pour %d annonces, avec ralentis et passages sur le public" % [vus, annonces] if mal.is_empty() else str(mal))
	noter("match automatique : le même avec et sans", suites[0] == suites[1] and suites[0].size() > 200, "%d relevés, un par seconde, jusqu'au coup de sifflet final" % suites[0].size())

## Une personne simulée commande les Hérons.
func _match_personne() -> void:
	var suites := []; var mal := {}; var vus := 0; var annonces := [0, 0]; var duels := 0
	for avec in [true, false]:
		ouvrir(); jeu.traces.actif = avec; jeu.jouer(false, 120.0, 20)
		var s: Simulation = jeu.s; var per = PERSONNE.new(20); var suite := []; var der := [9.0]; var avant := false; var cri := s.cri_n; var k := 0; var duel := false
		while s.phase != Regles.Phase.FIN and k < 60 * 400:
			per.jouer(s, jeu.cmd); s.pas(); s.sons.clear(); k += 1; jeu._camera(DT, false); jeu.traces.maj(DT)
			if k % 60 == 0: suite.append(hash([var_to_bytes(I.prendre(s)), s.alea.state, s.t, s.score]))
			if k % 600 == 0: await images(1)
			if avec:
				surveiller(mal, der)
				if s.cri_n != cri: annonces[s.cri.team] += 1
				if jeu.immersif and not duel: duels += 1
				if jeu.traces.visible and not avant: vus += 1
			elif jeu.traces.visible: mal["coupé"] = true
			avant = jeu.traces.visible; cri = s.cri_n; duel = jeu.immersif
		suites.append(suite); await fermer()
	noter("match d'une personne : les annonces de son équipe, jamais celles de l'adversaire", mal.is_empty() and annonces.min() > 1 and vus == annonces[0] and duels > 0, "%d tracés pour %d annonces de son équipe ; %d de l'adversaire, non montrées ; %d duel au tir" % [vus, annonces[0], annonces[1], duels] if mal.is_empty() else str(mal))
	noter("match d'une personne : le même avec et sans", suites[0] == suites[1] and suites[0].size() > 200, "%d relevés, un par seconde, jusqu'au coup de sifflet final" % suites[0].size())
