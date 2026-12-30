extends Node
## Deux joueurs et aide au jeu : vrais événements de clavier et de manette dans le vrai jeu. godot --headless tests/deux.tscn
var jeu: Node3D
var s: Simulation
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| %s | interface | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func touche(k: Key, bas: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k; e.keycode = k; e.pressed = bas
	Input.parse_input_event(e)
func bouton(b: JoyButton, bas: bool, n: int) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b; e.pressed = bas; e.device = n
	Input.parse_input_event(e)
func stick(v: Vector2, n: int) -> void:
	for i in 2:
		var e := InputEventJoypadMotion.new()
		e.axis = [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y][i]; e.axis_value = v[i]; e.device = n
		Input.parse_input_event(e)
func attendre(sec: float) -> void:
	var t: float = s.t
	for i in 4000:
		if s.t - t >= sec: return
		await get_tree().process_frame

## Attaque placée des Hérons, ballon au demi-centre ; les défenseurs restent en place seulement pour le face à face.
func attaque(mode: int, manettes: Array[int], deux_manettes := false) -> void:
	jeu.a_deux = mode; jeu.deux_manettes = deux_manettes; Entrees.manettes.assign(manettes); Entrees.rattacher()
	jeu.entrainer("combo", 0); jeu._asseoir(false); jeu.vue = 0
	s.entr = {}; s.auto = false; s.tm[0].combo = {}; s.tm[0].etape = -1; s.tm[0].passes = 0
	for c in s.commandes:
		c.choisi = -1; c.meneur = false
	if mode != jeu.FACE_A_FACE:
		for r in range(1, 7):
			s._ecarter(s.p[7 + r], r)
	await attendre(0.1); s.ev.clear()

func _ready() -> void:
	Engine.max_fps = 0
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu)
	s = jeu.s
	for i in 5: await get_tree().process_frame
	# menu : sans manette, on ne peut pas commencer à deux
	Entrees.manettes.clear(); jeu.a_deux = jeu.FACE_A_FACE; jeu.ui.menu("accueil")
	await get_tree().process_frame
	var bloque: bool = jeu.manettes_manquantes() == 1
	jeu.deux_manettes = true
	noter("Deux joueurs : manettes manquantes comptées", bloque and jeu.manettes_manquantes() == 2, "clavier et manette : 1 ; deux manettes : 2")

	# face à face, puis deux manettes : chaque appareil ne dirige que sa personne
	for cas in [["clavier et manette", [0], false, -1, 0], ["deux manettes", [3, 5], true, 3, 5]]:
		var m: Array[int] = []; m.assign(cas[1])
		await attaque(jeu.FACE_A_FACE, m, cas[2])
		var a := s.p[jeu.cmd.joueur]; var b := s.p[jeu.cmd2.joueur]
		var ok := a.team == 0 and b.team == 1 and s.porteur() == a
		var za := a.z; var xb := b.x
		if cas[3] < 0: touche(KEY_S, true)
		else: stick(Vector2(0, 1), cas[3])
		stick(Vector2(-1, 0), cas[4])
		await attendre(0.3)
		var va := Vector2(a.vx, a.vz); var vb := Vector2(b.vx, b.vz)
		if cas[3] < 0: touche(KEY_S, false)
		else: stick(Vector2.ZERO, cas[3])
		stick(Vector2.ZERO, cas[4])
		noter("Face à face, %s : chacun dirige son joueur" % cas[0], ok and va.y > 1.5 and absf(va.x) < 1.0 and vb.x < -1.0 and absf(vb.y) < 1.0, "attaquant %.1f m/s vers le bas, défenseur %.1f m/s vers la gauche" % [va.y, -vb.x])
		await attaque(jeu.FACE_A_FACE, m, cas[2])
		var avant: int = jeu.cmd2.joueur; var sys: int = s.def_sys[1]
		bouton(JOY_BUTTON_B, true, cas[4]); await attendre(0.06); bouton(JOY_BUTTON_B, false, cas[4])
		var change: bool = jeu.cmd2.joueur != avant
		bouton(JOY_BUTTON_Y, true, cas[4]); await attendre(0.06); bouton(JOY_BUTTON_Y, false, cas[4])
		noter("Face à face, %s : défenseur et système changés par le joueur 2" % cas[0], change and s.def_sys[1] == (sys + 1) % 3 and s.def_sys[0] == s.def_sys[0], "défense %s puis %s" % [Terrain.NOMS_DEF[sys], Terrain.NOMS_DEF[s.def_sys[1]]])

	# même équipe : deux attaquants distincts, la passe sans direction va au partenaire, qui prend le ballon
	await attaque(jeu.ENSEMBLE, [0] as Array[int])
	var j1: int = jeu.cmd.joueur; var j2: int = jeu.cmd2.joueur
	var ok := j1 >= 0 and j2 >= 0 and j1 != j2 and s.p[j2].team == 0 and s.b.porteur == j1
	noter("Même équipe : deux attaquants dirigés", ok, "n° %d et n° %d" % [s.p[j1].num, s.p[j2].num])
	touche(KEY_K, true); await attendre(0.05); touche(KEY_K, false)
	for i in 60:
		await attendre(0.02)
		if s.b.porteur == j2: break
	noter("Même équipe : passe au partenaire", s.b.porteur == j2 and jeu.cmd2.joueur == j2 and jeu.cmd.joueur == j1, "le ballon passe du joueur 1 au joueur 2, chacun garde le sien")
	bouton(JOY_BUTTON_X, true, 0); await attendre(0.3)
	var arme: bool = jeu.cmd2.arme and not jeu.cmd.arme
	bouton(JOY_BUTTON_X, false, 0)
	var tire := false
	for i in 40:
		await attendre(0.02); tire = tire or s.p[j2].act == Joueur.TIR
	noter("Même équipe : tir du joueur 2", arme and tire)

	# manette débranchée en cours de partie
	jeu.a_deux = jeu.FACE_A_FACE; jeu.deux_manettes = false; Entrees.manettes.assign([0]); jeu.jouer(false, 60.0, 5)
	await attendre(0.2); Entrees.manettes.clear(); jeu._manette_changee(0, false)
	noter("Manette débranchée : pause", jeu.pause and jeu.ui.voile.visible)

	# match entier à deux, appuis au hasard : aucune erreur, personne ne perd son joueur
	for mode in [jeu.FACE_A_FACE, jeu.ENSEMBLE]:
		jeu.a_deux = mode; jeu.jouer(false, 60.0, 11); jeu.pause = true
		var al := RandomNumberGenerator.new(); al.seed = 4
		var melange := 0; var sans := 0; var n := 0
		while s.phase != Regles.Phase.FIN and s.t < 260.0:
			if int(s.t * 60.0) % 20 == 0:
				for c in s.commandes:
					c.mx = al.randf_range(-1, 1); c.mz = al.randf_range(-1, 1); c.tir = al.randf() < 0.12; c.passe = al.randf() < 0.25; c.feinte = al.randf() < 0.05; c.combi = al.randf() < 0.02; c.changer = al.randf() < 0.05
			s.pas(); n += 1
			var c1 := s.commandes[0]; var c2 := s.commandes[1]
			if c1.joueur >= 0 and c1.joueur == c2.joueur or c1.joueur >= 0 and s.p[c1.joueur].team != c1.team or c2.joueur >= 0 and s.p[c2.joueur].team != c2.team: melange += 1
			if s.phase == Regles.Phase.JEU and not s.coup_jete and s.b.etat == Regles.B_TENU and s.p[s.b.porteur].role != 0 and c1.joueur < 0 and c2.joueur < 0: sans += 1
		noter("Match entier à deux, %s" % ("face à face" if mode == jeu.FACE_A_FACE else "même équipe"), s.phase == Regles.Phase.FIN and melange == 0 and sans == 0, "%d à %d en %d pas, joueurs jamais confondus" % [s.score[0], s.score[1], n])

	# un geste demandé pendant un arrêt de jeu ne part pas tout seul à la reprise
	var fantomes := 0; var reprises := 0
	jeu.a_deux = jeu.SEUL; jeu.set_process(false)
	for g in 4:
		s.def_sys = [0, 2]; jeu.jouer(false, 300.0, 20 + g)
		var c: Commande = s.commandes[0]; c.mx = 0.0; c.mz = 0.0; c.tir = false; c.dribble = false; var appuye := false; var depuis := -1
		for k in 60 * 100:
			if s.phase == Regles.Phase.ARRET and not appuye:
				appuye = true; c.passe = true; c.contre = true; c.feinte = true
			var n: int = s.ev_n; var h := s.porteur()
			s.pas(); s.sons.clear()
			if not appuye or s.phase != Regles.Phase.JEU: continue
			depuis += 1
			if h != null and h.role != Terrain.GB and s.ev.slice(s.ev.size() - (s.ev_n - n)).any( # le gardien relance de lui-même : c'est voulu
				func(e): return e.team == 0 and (e.c == "passe" or String(e.c).begins_with("duel:"))): fantomes += 1
			if depuis > 90: reprises += 1; appuye = false; depuis = -1
	jeu.set_process(true)
	noter("Un geste demandé pendant un arrêt ne part pas à la reprise", reprises > 30 and fantomes == 0, "%d reprises, %d gestes involontaires" % [reprises, fantomes])

	# aide au jeu : courir longtemps vers le but sans toucher au dribble ne fait ni marcher ni entrer en zone
	for aide in [true, false]:
		jeu.cmd.aide = aide
		await attaque(jeu.SEUL, [] as Array[int])
		var q := s.p[jeu.cmd.joueur]; var drible := false; var zone := 9.0
		touche(KEY_D, true)
		for i in 110:
			await attendre(0.02)
			if s.phase != Regles.Phase.JEU: break
			drible = drible or q.drib; zone = minf(zone, Terrain.zone_dist(20.0 - q.x, q.z))
		touche(KEY_D, false)
		var faute := s.phase != Regles.Phase.JEU
		if aide: noter("Avec l'aide : il dribble seul et s'arrête à la ligne", drible and not faute and zone > 6.0, "au plus près : %.2f m du but" % zone)
		else: noter("Sans l'aide : le marcher est sifflé", faute, s.msg)
	jeu.cmd.aide = true
	# tir sans viser : dans le but, loin du gardien
	var loin := 0
	for i in 6:
		await attaque(jeu.SEUL, [] as Array[int])
		var q := s.p[jeu.cmd.joueur]
		touche(KEY_J, true); await attendre(0.25); touche(KEY_J, false); await attendre(0.08)
		if q.act == Joueur.TIR and absf(q.aim.z - s.p[7].z) > 0.7 and absf(q.aim.z) < 1.4: loin += 1
	noter("Avec l'aide : le tir vise le coin ouvert", loin >= 5, "%d fois sur 6" % loin)
	get_tree().quit(1 if ko else 0)
