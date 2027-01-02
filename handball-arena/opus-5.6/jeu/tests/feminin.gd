extends Node
## Handball féminin : réglage gardé, tirage au sort, match masculin intact, même mode des deux côtés en ligne, textes accordés, gestes sur le corps des joueuses.
## godot --headless tests/feminin.tscn -- [reglage|textes|tirs|match]
const I = preload("res://vue/instantane.gd")
const JEU := preload("res://jeu.gd")
const Autre = preload("res://tests/ligne.gd")
const DT := 1.0 / 60.0
var jeu: Node3D
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Féminin : %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func images(n: int) -> void:
	for i in n: await get_tree().process_frame
func ouvrir() -> void:
	jeu = load("res://jeu.tscn").instantiate(); add_child(jeu); jeu.set_process(false)
func fermer() -> void:
	jeu.queue_free(); await images(2)
func avancer() -> void:
	jeu._avancer(DT); jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(DT)

func _ready() -> void:
	Engine.max_fps = 0
	JEU.reglages = "user://essai-feminin.cfg"; _oublier() # ni lire ni changer les réglages de la personne qui joue sur cet ordinateur
	var a := OS.get_cmdline_user_args(); ouvrir()
	if a.is_empty() or a[0] == "reglage": await _reglage(); _tirage(); _intact(); _equipes(); _en_ligne(); _tres_legere()
	if a.is_empty() or a[0] == "textes": await _textes()
	if a.is_empty() or a[0] == "tirs": await _tirs()
	if a.is_empty() or a[0] == "match": await _match()
	_oublier(); await fermer()
	await get_tree().create_timer(0.3).timeout # le mixeur rend ses flux un peu après l'arrêt
	get_tree().quit(1 if ko else 0)
func _oublier() -> void:
	if FileAccess.file_exists(JEU.reglages): DirAccess.remove_absolute(ProjectSettings.globalize_path(JEU.reglages))

## Sans choix : au hasard. Un choix se retrouve au lancement suivant, à côté du niveau d'image ; il se fait dans les deux menus.
func _reglage() -> void:
	var mal := []
	if jeu.mode_de_depart() != jeu.AU_HASARD: mal.append("sans réglage : %s" % jeu.MODES[jeu.mode_de_depart()])
	jeu.choisir_qualite(jeu.LEGERE)
	for m in [jeu.FEMININ, jeu.MASCULIN, jeu.AU_HASARD]:
		jeu.choisir_mode(m); jeu.mode = -1
		if jeu.mode_de_depart() != m or jeu.qualite_de_depart(false) != jeu.LEGERE: mal.append("%s n'est pas gardé" % jeu.MODES[m])
	jeu.choisir_qualite(jeu.NORMALE)
	if jeu.mode_de_depart() != jeu.AU_HASARD: mal.append("le niveau d'image efface le mode")
	for texte in ["[match]\n\nequipes=\"Autre\"\n", "[match]\n\nequipes=3\n"]:
		var f := FileAccess.open(JEU.reglages, FileAccess.WRITE); f.store_string(texte); f.close()
		if jeu.mode_de_depart() != jeu.AU_HASARD: mal.append("réglage abîmé : " + texte)
	for tactile in [false, true]:
		jeu.tactile.actif = tactile
		for m in [2, 1, 0]:
			jeu.ui.menu("reglages" if tactile else "accueil"); await images(2)
			for b: Button in jeu.ui.voile.find_children("*", "Button", true, false):
				if b.text == jeu.MODES[m] and not b.is_queued_for_deletion(): b.pressed.emit(); break
			if jeu.mode != m or jeu.mode_de_depart() != m: mal.append("%s : bouton « %s » sans effet" % ["tactile" if tactile else "ordinateur", jeu.MODES[m]])
			if m > 0 and jeu.gens[0].femme != (m == jeu.FEMININ): mal.append("les équipes ne changent pas derrière le menu")
	jeu.tactile.actif = false; jeu.ui.fermer_menu()
	noter("choix du mode gardé, dans les deux menus", mal.is_empty(), "au hasard tant que rien n'est choisi" if mal.is_empty() else "; ".join(mal))

func _tirage() -> void:
	seed(4); jeu.mode = jeu.AU_HASARD; jeu._tirage = -1
	var f := 0; var suite := 0; var pire := 0; var der := false; var alea: int = jeu.s.alea.state
	for i in 1000:
		var x: bool = jeu.tirer(); f += int(x); suite = suite + 1 if i > 0 and x == der else 1; pire = maxi(pire, suite); der = x
	var forces := 0
	for i in 40:
		jeu.mode = jeu.FEMININ; forces += int(jeu.tirer()); jeu.mode = jeu.MASCULIN; forces += int(not jeu.tirer())
	noter("tirage à pile ou face, sans toucher au hasard du match", f > 440 and f < 560 and pire < 20 and forces == 80 and jeu.s.alea.state == alea, "%d matchs féminins sur 1000, %d de suite au plus ; choix forcé suivi 80 fois sur 80" % [f, pire])

func trace(sec: float) -> int:
	var h := 0; var s: Simulation = jeu.s
	while s.t < sec:
		s.pas(); s.sons.clear()
		h = hash([h, s.b.x, s.b.y, s.b.z])
		for q in s.p: h = hash([h, q.x, q.z, q.y, q.yaw])
	return h
## Une graine imposée rejoue le même match masculin, quels que soient le réglage et le match d'avant.
func _intact() -> void:
	jeu.equiper(true); jeu.mode = jeu.MASCULIN; jeu.jouer(true, 300.0, 7); var a := trace(40.0); var homme: bool = not jeu.s.feminin
	jeu.mode = jeu.FEMININ; jeu.jouer(true, 300.0); var femme: bool = jeu.s.feminin and jeu.gens[3].femme; trace(15.0)
	jeu.jouer(true, 300.0, 7); homme = homme and not jeu.s.feminin and not jeu.gens[3].femme; var b := trace(40.0)
	jeu.jouer(true, 300.0, 7, true); femme = femme and jeu.s.feminin; var c := trace(40.0)
	noter("un match masculin reste le même après un match féminin", homme and femme and a == b and a != c, "40 s comparées pas à pas, même graine")

func _equipes() -> void:
	var tailles := []; var tetes := {}; var mal := []
	for f in [false, true]:
		jeu.equiper(f); jeu.s.debuter(5); var t := 0.0
		for i in 14: t += jeu.s.p[i].h * 1.88 / 14.0
		tailles.append(t)
		if absf(jeu.ballon.mesh.radius - jeu.s.br) > 1e-6: mal.append("le ballon affiché n'a pas la taille du ballon joué")
	for g: Personnage in jeu.gens:
		if not g.femme: mal.append("un homme parmi les joueuses")
		for m: MeshInstance3D in g.sk.get_children():
			if m.mesh.resource_path.get_file().begins_with("tete_"): tetes[m.mesh.resource_path] = true
	var tour: float = jeu.s.br * TAU * 100.0
	if tour < 54.0 or tour > 56.0: mal.append("ballon de %.1f cm" % tour)
	if jeu.s.br >= Terrain.BALLON_R or tailles[1] > tailles[0] - 0.1: mal.append("tailles %s" % str(tailles))
	if jeu.son._flux["cri_yago_0"].resource_path.get_file() != "cri_f_yago_0.ogg": mal.append("annonces d'homme")
	noter("joueuses, ballon et voix du mode féminin", mal.is_empty() and tetes.size() >= 9, "%d têtes différentes, %.2f m en moyenne contre %.2f m, ballon de %.1f cm de tour (taille 2 : 54 à 56)" % [tetes.size(), tailles[1], tailles[0], tour] if mal.is_empty() else "; ".join(mal))

## Le code d'invitation porte le mode de la personne qui invite ; les deux jeux le suivent, même si l'autre a choisi l'inverse.
func _en_ligne() -> void:
	var sdp := "a=ice-ufrag:0cJ9\r\na=ice-pwd:en2m91+uDKBYAstV1S7V1y1x\r\na=fingerprint:sha-256 %s\r\n" % ":".join(range(32).map(func(i): return "%02X" % i))
	var mal := []
	for f in [true, false]:
		var r := {ensemble = false, duree = 300.0, duels = true, defense = 2, graine = 1234, feminin = f}
		var lu := CodePartie.lire(CodePartie.coder(true, sdp, ["candidate:1 1 udp 1677729535 203.0.113.7 39408 typ srflx raddr 0.0.0.0 rport 0"], r))
		if r.keys().any(func(k): return lu.get(k) != r[k]): mal.append("code relu : %s" % str(lu))
		jeu.mode = jeu.MASCULIN if f else jeu.FEMININ
		for rang in 2:
			var a := Autre.Bout.new(); var b := Autre.Bout.new(); a.autre = b; b.autre = a
			jeu.commencer_ligne(PartieEnLigne.new(null, a, rang, lu))
			if jeu.s.feminin != f or jeu.gens[2].femme != f or jeu.s.p[2].femme != f: mal.append("rang %d : mode différent" % rang)
			jeu.quitter()
	noter("en ligne, les deux jeux suivent la personne qui invite", mal.is_empty(), "code relu, puis match lancé des deux côtés" if mal.is_empty() else "; ".join(mal))

func _tres_legere() -> void:
	var lourds := 0
	jeu.equiper(false); jeu._regler_qualite(jeu.TRES_LEGERE); jeu.equiper(true)
	for g in jeu.gens: for m: MeshInstance3D in g.sk.get_children(): lourds += int(m.material_override is ShaderMaterial and not m.material_override.shader.resource_path.begins_with(Allege.LEGER))
	for m: MeshInstance3D in jeu.salle.public.find_children("*", "MeshInstance3D", true, false): lourds += int(m.material_override is ShaderMaterial and not m.material_override.shader.resource_path.begins_with(Allege.LEGER))
	jeu._regler_qualite(jeu.NORMALE); var legers := 0
	for g in jeu.gens: for m: MeshInstance3D in g.sk.get_children(): legers += int(m.material_override is ShaderMaterial and m.material_override.shader.resource_path.begins_with(Allege.LEGER))
	jeu.equiper(false)
	noter("changer d'équipes en image « Très légère », puis revenir", lourds == 0 and legers == 0, "%d matériaux oubliés à l'aller, %d au retour" % [lourds, legers])

## Plus un mot au masculin pour une joueuse, ni dans les menus ni dans les textes du match ; les personnes aux commandes restent des joueurs.
func _textes() -> void:
	var voulu := {"Arrêt du gardien !": "Arrêt de la gardienne !", "Le gardien est parti du bon côté": "La gardienne est partie du bon côté", "HÉRONS n° 5 exclu, retour": "HÉRONS n° 5 exclue, retour", "Ailier, rentre": "Ailière, rentre",
		"l'ailier droit attire son défenseur": "l'ailière droite attire sa défenseuse", "l'arrière droit, deuxième pivot, est servi et conclut": "l'arrière droite, deuxième pivot, est servie et conclut", "relais au pivot": "relais à la pivot",
		"le demi-centre tire": "la demi-centre tire", "Bloc du pivot": "Bloc de la pivot", "L'autre joueur est prêt.": "L'autre joueur est prêt.", "L'AUTRE JOUEUR EST PARTI": "L'AUTRE JOUEUR EST PARTI", "JOUEUR": "JOUEUSE"}
	var mal := []; var n := 0
	for t in voulu:
		if Accord.feminin(t) != voulu[t] or Accord.feminin(voulu[t]) != voulu[t]: mal.append("%s → %s" % [t, Accord.feminin(t)])
	var l := Array(Appels.NOMS) + Gestes.TIRS.map(func(g): return g.nom) + Duels.LISTE.map(func(d): return d.nom)
	for c in Combinaisons.LISTE:
		l.append(c.n); l.append(c.get("cri", ""))
		for v in c.v: l.append(v.n); l.append(v.n.replace("gauche", "#").replace("droite", "gauche").replace("droit", "gauche").replace("#", "droit")) # et jouée de l'autre côté
	l = l.map(func(t): return Accord.feminin(t))
	jeu.equiper(true)
	for tactile in [false, true]:
		jeu.tactile.actif = tactile
		for page in ["accueil", "pause", "entrainement", "ligne"] + (["aide", "reglages"] if tactile else []):
			jeu.ui.menu(page); await images(2)
			for x in jeu.ui.voile.find_children("*", "Button", true, false) + jeu.ui.voile.find_children("*", "Label", true, false): if not x.is_queued_for_deletion(): l.append(x.text)
	jeu.tactile.actif = false; jeu.ui.fermer_menu()
	var e := RegEx.create_from_string("(?i)\\b(gardien|ailier|tireur|porteur|défenseur|coéquipier|exclu|servi|(arrière|ailière) droit|(le|du|au) (pivot|demi-centre))\\b")
	for t: String in l:
		n += 1
		if e.search(t) != null: mal.append(t)
	noter("textes accordés", mal.is_empty() and n > 200, "%d textes relus" % n if mal.is_empty() else "; ".join(mal.slice(0, 4)))

## Le ballon plus petit reste dans la main des joueuses, à chaque geste de tir.
func _tirs() -> void:
	jeu.mode = jeu.FEMININ; var pire := 0.0; var ou := ""; var muets := []
	for g in Gestes.TIRS.size():
		jeu.s.alea.seed = 3; jeu.entrainer("tir", g); var n := 0
		for k in 2400:
			if k >= 700 and n > 0: break # un kung-fu demande parfois plusieurs essais
			if k % 60 == 0: await get_tree().process_frame
			avancer()
			var s: Simulation = jeu.s
			if s.b.etat != Regles.B_TENU: continue
			var q := s.p[s.b.porteur]
			if q.act != Joueur.TIR or q.hold_t < 0.09: continue # les premières images : elle attrape le ballon
			var p: Personnage = jeu.gens[q.id]; n += 1
			var d: float = (p.sk.global_transform * p.sk.get_bone_global_pose(p.b[("L " if q.lefty else "R ") + "Finger2"]).origin).distance_to(jeu.ballon.position)
			if d > pire: pire = d; ou = Gestes.TIRS[g].nom
		if n == 0 or not jeu.gens[3].femme: muets.append(Gestes.TIRS[g].nom)
	noter("ballon en main à chaque geste de tir", pire < 0.20 and muets.is_empty(), "%.0f cm au plus entre le ballon et la base des doigts (%s)%s" % [pire * 100.0, ou, "" if muets.is_empty() else ", sans tir : " + ", ".join(muets)])

## Un match entier de près : membres à leur longueur, pieds au sol, cheveux hors du dos.
func _match() -> void:
	jeu.duels = false; jeu.jouer(true, 300.0, 6, true); var s: Simulation = jeu.s
	var long := {}; var pire := 0.0; var pieds := PackedFloat32Array(); var dedans := 0; var queues := 0; var raide := 0; var epaule := 0; var sauts := PackedFloat32Array(); var bout := {}
	for k in 60 * 75:
		if k % 60 == 0: await get_tree().process_frame
		avancer()
		for i in 14: # la pointe, vue de la tête : elle ne saute pas d'une image à l'autre
			var p: Personnage = jeu.gens[i]
			if p.queue == null or s.p[i].off or not p.visible: bout.erase(i); continue
			var v: Vector3 = p.sk.get_bone_global_pose(p.b["Head"]).affine_inverse() * (p.sk.get_bone_global_pose(p.queue.os[1]) * p.queue.repos[1])
			if bout.has(i) and k > 60: sauts.append(v.distance_to(bout[i]))
			bout[i] = v
		if k % 5 or k < 60: continue
		for i in 16:
			var q := s.p[i]; var p: Personnage = jeu.gens[i]
			if q.off or not p.visible: continue
			var o := func(n: String) -> Vector3: return p.sk.global_transform * p.sk.get_bone_global_pose(p.b[n]).origin
			for c in ["L ", "R "]:
				for m in [["UpperArm", "Forearm"], ["Forearm", "Hand"], ["Thigh", "Calf"], ["Calf", "Foot"]]:
					var d: float = o.call(c + m[0]).distance_to(o.call(c + m[1])); var cle := "%d%s%s" % [i, c, m[0]]
					if long.has(cle): pire = maxf(pire, absf(d - long[cle]))
					else: long[cle] = d
			if q.y <= 0.0 and q.act in [Joueur.RIEN, Joueur.PASSE]:
				var y: float = minf(minf(o.call("L Toe0").y, o.call("R Toe0").y), minf(o.call("L Foot").y - 0.07, o.call("R Foot").y - 0.07)); pieds.append(y)
			if p.queue == null: continue
			for b in p.queue.bouts: # hors du buste : la colonne reste à plus d'une demi-épaisseur de dos
				queues += 1; dedans += int(Geometry3D.get_closest_point_to_segment(b, o.call("Spine1"), o.call("Neck")).distance_to(b) < 0.10)
			raide += int(p.queue.vits[1].length() < 0.001)
			for c in ["L ", "R "]: # ni dans l'épaule, ni dans le haut du bras : milieu et pointe de la mèche
				for b in [p.queue.bouts[0].lerp(p.queue.bouts[1], 0.5), p.queue.bouts[1]]:
					epaule += int(minf(Geometry3D.get_closest_point_to_segment(b, o.call("Neck"), o.call(c + "UpperArm")).distance_to(b), Geometry3D.get_closest_point_to_segment(b, o.call(c + "UpperArm"), o.call(c + "Forearm")).distance_to(b)) < 0.045)
	pieds.sort(); var n := pieds.size()
	# la carrure élargit les corps sans les grandir : un os change un peu de longueur en se couchant (deux fois moins que chez les hommes, plus carrés)
	noter("membres à leur longueur pendant un match", pire < 0.03, "écart de %.0f mm au plus, 75 s de match" % (pire * 1000.0))
	# la foulée a sa phase d'envol : le pied le plus bas monte alors, chez les hommes aussi
	noter("pieds au sol", n > 5000 and pieds[0] > -0.03 and pieds[n / 2] < 0.035 and pieds[int(n * 0.99)] < 0.18, "pied le plus bas à %.0f cm au moins, %.0f cm en moyenne, %.0f cm en pleine foulée, %d poses" % [pieds[0] * 100.0, pieds[n / 2] * 100.0, pieds[int(n * 0.99)] * 100.0, n])
	noter("queues de cheval hors du dos, et en mouvement", dedans < queues * 0.01 and queues > 2000 and raide < queues * 0.2, "%d mesures, %d dans le dos" % [queues, dedans])
	sauts.sort()
	noter("queues de cheval hors des épaules, sans à-coups", epaule < queues * 0.005 and sauts[int(sauts.size() * 0.999)] < 0.13, "%d mesures, %d dans une épaule ; la pointe bouge de %.0f mm au plus par image, à un millième près" % [queues * 2, epaule, sauts[int(sauts.size() * 0.999)] * 1000.0])
