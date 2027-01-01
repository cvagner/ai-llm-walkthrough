extends Node
## Duel au tir : vraies touches, vrai jeu. Le coin choisi, le gardien qui anticipe, le duel en match, le bloc pour une personne. godot --headless tests/face.tscn
const DT := 1.0 / 60.0
const Personne = preload("res://tests/personne.gd")
var jeu: Node3D
var s: Simulation

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| %s | duel au tir | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])

## Joue un duel d'entraînement en tenant des directions. Durées réelles de l'envol, du vol et après le départ du gardien, point visé au lâcher, résultat.
func duel(graine: int, touches: Array) -> Dictionary:
	s.alea.seed = graine; jeu.entrainer("face", 0); jeu.allure = 1.0
	tenir(touches)
	var r := {envol = 0.0, vol = 0.0, vise = Vector2.ZERO, res = "", part = -1.0}
	for i in 1500:
		jeu._image(DT)
		if s.vs.is_empty(): continue
		if s.vs.e == DuelTir.ARME:
			r.envol += DT; r.vise = Vector2(s.vs.z, s.vs.y)
			if s.vs.lu: r.part = maxf(r.part, 0.0) + DT
		if s.vs.e == DuelTir.VOL: r.vol += DT
		if s.vs.e == DuelTir.FINI: r.res = s.vs.res; break
	tenir([])
	return r
func tenir(touches: Array) -> void:
	for a in ["gauche", "droite", "haut", "bas"]:
		if a in touches: Input.action_press(a)
		else: Input.action_release(a)

## Match à une ou deux personnes, tireur seul à dist mètres du but, le tirage prévoyant un duel tout de suite.
func pose(sim: Simulation, deux: bool, dist: float, z := 0.0, avec := true) -> void:
	sim.commandes = [Commande.new()]
	if deux: sim.commandes.append(Commande.new()); sim.commandes[1].team = 1
	for c in sim.commandes: c.aide = true
	sim.auto = false; sim.creer_joueurs(); sim.debuter(sim.alea.seed, 300.0); sim.preparer_duels(avec, 1); sim.vs_plan = {0: [0.0]}
	sim.phase = Regles.Phase.JEU; sim.rs.type = ""; sim.coup_jete = false; sim.tm[0].st = Regles.PLACE
	for r in range(1, 7): sim._ecarter(sim.p[7 + r], r); sim._ecarter(sim.p[r], r)
	var q := sim.p[Terrain.DC]; q.off = false; q.x = 20.0 - dist; q.z = z; q.yaw = 0.0; q.act = 0
	sim.p[7].x = 18.4; sim.p[7].z = z * 0.15; sim.poss = -1; sim.donner(q); sim.commandes[0].joueur = q.id
	for i in 4: sim.pas()
	sim.commandes[0].tir = true
	for i in 3: sim.pas()
	sim.commandes[0].tir = false; sim.pas()

func _ready() -> void:
	if "personne" in OS.get_cmdline_user_args():
		_personne(); get_tree().quit()
		return
	jeu = load("res://jeu.tscn").instantiate(); add_child(jeu); jeu.set_process(false); s = jeu.s
	for i in 3: await get_tree().process_frame
	var t := duel(3, ["gauche", "haut"])
	noter("Ralenti progressif : lent pour choisir, puis la balle part à vitesse réelle", t.envol > 2.0 and t.envol < 3.2 and t.part > 0.5 and t.vol < 0.6, "%.1f s de l'envol au lâcher, dont %.1f s après le départ du gardien ; vol du ballon %.1f s" % [t.envol, t.part, t.vol])
	var ok := true; var det := []
	for c in [[["gauche", "haut"], Vector2(-1.22, 1.78)], [["droite", "haut"], Vector2(1.22, 1.78)], [["gauche", "bas"], Vector2(-1.22, 0.18)], [["droite", "bas"], Vector2(1.22, 0.18)], [["droite"], Vector2(1.22, 0.98)], [[], Vector2(0.0, 0.98)]]:
		var r := duel(5, c[0]); ok = ok and (r.vise as Vector2).distance_to(c[1]) < 0.06; det.append("%s %.2f ; %.2f m" % ["+".join(c[0]) if c[0] else "rien", r.vise.x, r.vise.y])
	noter("Chaque direction donne son coin, vue par les yeux du tireur", ok, ", ".join(det))
	duel(6, []); jeu._image(DT)
	var tete: Vector3 = jeu.gens[s.vs.q].tete()
	noter("Vue immersive : la caméra est dans les yeux du tireur", jeu.immersif and jeu.cam.position.distance_to(tete) < 0.5, "à %.0f cm de sa tête" % (jeu.cam.position.distance_to(tete) * 100.0))
	await _mire()
	await _choix()
	_en_match()
	get_tree().quit()

## Une image, puis une vraie image du moteur : les touches pressées ne le restent pas.
func image() -> void:
	jeu._image(DT); await get_tree().process_frame
## Duel en plein match, au clavier : la personne courait vers le but. gestes : [instant, touches tenues, TIR]. Point visé au lâcher, place de la mire, durée, direction encore tenue.
func au_clavier(gestes: Array) -> Dictionary:
	tenir(["droite"]); jeu.duels = true; jeu.jouer(false, 300.0, 7); pose(s, false, 6.8); s.commandes[0].aide = true
	var r := {duree = 0.0, vise = Vector2.ZERO, mire = Vector2.ZERO, vue = 0.0, libre = 0.0, centre = 9.0, apres = 0.0, avant = 9.0}; var fait := 0
	for i in 600:
		await image()
		if s.vs.is_empty() or s.vs.e > DuelTir.ARME: break
		r.duree += DT; r.vise = Vector2(s.vs.z, s.vs.y); r.mire = jeu.ui.mire.ou; r.vue += DT * int(jeu.ui.mire.visible)
		if fait == 0: r.centre = Vector2(s.vs.z, s.vs.y).distance_to(Vector2(0.0, DuelTir.CENTRE))
		if r.avant > 8.0 and fait > 1: r.avant = jeu.ui.mire.ou.y
		if fait == gestes.size(): r.apres += DT
		if fait < gestes.size() and r.duree >= gestes[fait][0]:
			tenir(gestes[fait][1])
			if gestes[fait].size() > 2: Input.action_press("tir")
			fait += 1
	Input.action_release("tir"); tenir([])
	for i in 3: await get_tree().process_frame
	return r
func _mire() -> void:
	var t := await au_clavier([[0.8, ["haut"]], [1.1, []], [1.2, ["gauche"]], [1.5, []]])
	noter("Clavier : les flèches placent la mire, qui reste où on la laisse", t.vise.distance_to(Vector2(-1.22, 1.78)) < 0.03 and t.mire.distance_to(t.vise) < 0.03 and t.vue > t.duree - 0.05, "haut, puis gauche : %.2f m de large, %.2f m de haut ; mire à %.0f cm du point visé, visible %.1f s sur %.1f" % [t.vise.x, t.vise.y, t.mire.distance_to(t.vise) * 100.0, t.vue, t.duree])
	noter("Clavier : la flèche tenue pour courir ne déplace pas la mire", t.centre < 0.01, "à %.0f cm du centre tant que la même flèche est tenue" % (t.centre * 100.0))
	noter("Clavier : sans validation, le ballon part tout seul", t.duree > 2.2 and t.duree < 3.6, "après %.1f s" % t.duree)
	var v := await au_clavier([[0.6, ["bas"]], [0.9, []], [1.0, [], true]])
	noter("Clavier : TIR valide la mire", v.duree < 1.6 and v.vise.distance_to(Vector2(0.0, 0.18)) < 0.03, "ballon parti %.2f s après la touche, à %.2f m de haut" % [v.duree - 1.0, v.vise.y])
	var e := await au_clavier([[0.8, ["gauche"]], [0.86, []]])
	noter("Clavier : une touche effleurée règle au plus près", absf(e.vise.x) > 0.05 and absf(e.vise.x) < 0.45, "mire déplacée de %.0f cm" % absf(e.vise.x * 100.0))

## Le choix décide : 0 à contre-pied, 1 coin tenu sans regarder, 2 au centre ; puis une personne au but : 3 même coin, 4 autre côté.
func _choix() -> void:
	var n := [0, 0, 0, 0, 0]; var total := [0, 0, 0, 0, 0]
	for g in 60:
		for st in 5:
			var sim := Simulation.new(); sim.alea.seed = 100 + g
			pose(sim, st >= 3, 6.2 + 0.02 * g, (g % 7 - 3) * 0.9)
			if sim.vs.is_empty(): continue
			total[st] += 1
			var h := 1.0 if g & 1 else -1.0; var y := 1.0 if g & 2 else 0.0; var res := ""
			for i in 200:
				var c: Commande = sim.commandes[0]
				if st == 0 and sim.vs.lu and sim.vs.ant != 0: h = -float(sim.vs.ant)
				c.vise_auto = false; c.vise_h = 0.0 if st == 2 else h; c.vise_v = 0.5 if st == 2 else y
				if st >= 3: sim.commandes[1].vise_auto = false; sim.commandes[1].vise_h = h if st == 3 else -h; sim.commandes[1].vise_v = y
				sim.pas()
				if sim.vs.is_empty(): break
				if sim.vs.e == DuelTir.FINI: res = sim.vs.res; break
			n[st] += int(res == "but")
		if g % 12 == 0: await get_tree().process_frame
	noter("Le choix du coin décide du but", total[0] > 50 and n[0] > total[0] * 0.7 and n[0] > n[1] + 6, "à contre-pied %d buts sur %d, coin tenu sans regarder %d, au centre %d" % [n[0], total[0], n[1], n[2]])
	noter("À deux face à face : le second joueur garde le but", n[3] < total[3] * 0.25 and n[4] > total[4] * 0.7, "bon coin deviné : %d buts sur %d ; parti de l'autre côté : %d" % [n[3], total[3], n[4]])

func _en_match() -> void:
	# les conditions : à 6 m, seul, au plus une fois par tranche, jamais sans le réglage
	var sim := Simulation.new(); pose(sim, false, 6.8); var pres := not sim.vs.is_empty()
	sim = Simulation.new(); pose(sim, false, 10.0); var loin := sim.vs.is_empty() and sim.p[Terrain.DC].act == Joueur.TIR
	noter("Duel en match : seulement à 6 m", pres and loin, "à 6,8 m : duel ; à 10 m : tir ordinaire")
	sim = Simulation.new(); pose(sim, false, 6.8, 0.0, false)
	noter("Duel en match : réglage sur « Sans »", sim.vs.is_empty() and sim.p[Terrain.DC].act == Joueur.TIR, "tir ordinaire à 6,8 m")
	# la vue : elle entre et sort d'un coup, le jeu reprend sa vitesse
	jeu.duels = true; jeu.jouer(false, 300.0, 7); var g0: Dictionary = s.vs_plan
	pose(s, false, 6.8); s.commandes[0].aide = true; jeu.film.clear()
	jeu._image(DT); var dedans: bool = jeu.immersif; var tenu := 0.0
	tenir(["droite", "bas"])
	for i in 900:
		jeu._image(DT)
		if s.vs.is_empty(): break
		if s.vs.e == DuelTir.ARME: tenu += DT
	tenir([])
	for i in 30: jeu._image(DT)
	noter("Duel en match : la vue change, laisse le temps de choisir, puis revient", dedans and tenu > 1.6 and tenu < 3.5 and not jeu.immersif and jeu.allure > 0.95, "%.1f s pour choisir" % tenu)

## Quatre matchs joués par une personne simulée : le pivot bloque pour elle, sa passe vers lui rebondit, les duels restent rares.
func _personne() -> void:
	var b := 0; var servi := 0; var rebonds := 0; var att := 0; var plante := 0.0; var par := []; var trop := 0; var ecrans := 0
	for g in [1, 2, 3, 4]:
		var sim := Simulation.new(); var c := Commande.new(); c.aide = true; sim.commandes = [c]; sim.auto = false; sim.creer_joueurs(); sim.def_sys = [2, g % 3]; sim.debuter(60 + g, 300.0); sim.preparer_duels(true, 60 + g)
		var qui := Personne.new(g); var k := 0; var pos := -1; var tr := {}; var en := false; var ecran := 0.0
		while sim.phase != Regles.Phase.FIN and sim.t < 1400.0:
			qui.jouer(sim, c); sim.pas()
			if sim.poss != pos: pos = sim.poss; att += int(pos == 0); ecran = 0.0
			if pos == 0 and not sim.tm[0].combo.is_empty() and sim.p[Terrain.PVT].stance == 3: # pendant un enclenchement, son pivot fait écran lui aussi
				if ecran < 0.3 and ecran + Regles.DT >= 0.3: ecrans += 1
				ecran += Regles.DT
			if sim.tm[0].mvt == Appels.BLOC and sim.tm[0].mvt_e == 1: plante += Regles.DT
			if not sim.vs.is_empty() and not en:
				var n := int(sim.clock / DuelTir.TRANCHE); tr[n] = tr.get(n, 0) + 1; trop += int(tr[n] > 3)
			en = not sim.vs.is_empty()
			while k < sim.ev.size():
				var e := sim.ev[k]; k += 1
				if e.team == 0: b += int(e.c == "bloc"); servi += int(e.c == "bloc-pivot" and sim.porteur() != null and Vector2(sim.p[e.a].x - sim.porteur().x, sim.p[e.a].z - sim.porteur().z).length() < 6.5); rebonds += int(e.c == "passe-rebond")
		par.append(tr.values())
		if tr.get(0, 0) == 0 or tr.get(1, 0) == 0: trop += 1
	noter("Bloc du pivot : aussi quand une personne joue", b + ecrans > att * 0.5 and b > att * 0.3 and plante > 15.0, "%d blocs et %d écrans pendant un enclenchement pour %d attaques en quatre matchs, planté %.0f s" % [b, ecrans, att, plante])
	noter("Bloc du pivot : la passe d'une personne vers lui rebondit", servi > 3 and rebonds >= servi - 1, "%d passes au pivot à moins de 6,5 m, %d à rebond" % [servi, rebonds])
	noter("Duel en match : un à trois par tranche de quatre minutes", trop == 0, "%s en quatre matchs de 2 × 5 min" % str(par))
