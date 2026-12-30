extends Node
## Parcours d'interface : lance le vrai jeu, appuie sur les touches et vérifie l'effet. godot --headless tests/parcours.tscn
var jeu: Node3D
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| %s | interface | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

func touche(k: Key, bas: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k; e.keycode = k; e.pressed = bas
	Input.parse_input_event(e)
func bouton(b: JoyButton, bas: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b; e.pressed = bas; e.device = 0
	Input.parse_input_event(e)
func images(n: int) -> void:
	for i in n: await get_tree().process_frame
func taper(k: Key) -> void:
	touche(k, true); await images(3); touche(k, false); await images(3)
func empreinte() -> int:
	var s: Simulation = jeu.s
	return hash([var_to_bytes(I.prendre(s)), s.alea.state, s.t, s.clock, s.phase, s.score])

const I = preload("res://vue/instantane.gd")

func _ready() -> void:
	Engine.max_fps = 0
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu)
	var s: Simulation = jeu.s
	await images(5)
	noter("Menu à l'ouverture", jeu.pause and s.phase == Regles.Phase.MENU and jeu.ui.voile.visible)
	await taper(KEY_ENTER)
	noter("Entrée lance le match", not jeu.pause and s.phase != Regles.Phase.MENU and not jeu.ui.voile.visible)
	# déplacement : les quatre directions, à l'écran
	jeu.geste = -1
	for d in [[KEY_D, Vector2(1, 0)], [KEY_W, Vector2(0, -1)], [KEY_LEFT, Vector2(-1, 0)], [KEY_DOWN, Vector2(0, 1)]]:
		await attaque()
		var q := s.p[jeu.cmd.joueur]
		touche(KEY_SHIFT, true); touche(d[0], true)
		# vitesse relevée tant que la personne dirige : foncer dans la défense peut faire siffler une faute
		var v := Vector2.ZERO; var fin := ""
		for i in 28:
			await attendre(0.02)
			if s.phase != Regles.Phase.JEU or jeu.cmd.joueur != q.id:
				fin = " ; arrêt : %s après %.2f s" % [s.msg, i * 0.02]; break
			v = Vector2(q.vx, q.vz)
		touche(d[0], false); touche(KEY_SHIFT, false)
		noter("Déplacement au clavier : " + OS.get_keycode_string(d[0]), v.length() > 1.0 and v.normalized().dot(d[1]) > 0.8, "vitesse %.1f m/s, écart %d°%s" % [v.length(), roundi(rad_to_deg(absf(v.angle_to(d[1])))), fin])
	# passe et tir, clavier puis manette
	for cas in ["clavier", "manette"]:
		await attaque()
		var ph: int = s.b.porteur
		if cas == "clavier": touche(KEY_SPACE, true)
		else: bouton(JOY_BUTTON_A, true)
		await attendre(0.35)
		if cas == "clavier": touche(KEY_SPACE, false)
		else: bouton(JOY_BUTTON_A, false)
		noter("Passe, " + cas, ph >= 0 and ph == dirige and s.ev.any(func(e): return e.c == "passe"), "porteur dirigé n° %d" % s.p[ph].num)
		await attaque()
		if cas == "clavier": touche(KEY_J, true)
		else: bouton(JOY_BUTTON_X, true)
		await attendre(0.35)
		var arme: bool = jeu.cmd.arme
		if cas == "clavier": touche(KEY_J, false)
		else: bouton(JOY_BUTTON_X, false)
		var tire := false
		for i in 40:
			await attendre(0.02); tire = tire or s.p[dirige].act == Joueur.TIR
		noter("Tir, " + cas, arme and tire, "armé pendant l'appui, tir au relâcher")
	# pause : rien n'avance
	jeu.jouer(true, 120.0, 7); jeu.vue = 0
	await attendre(1.0); await taper(KEY_ESCAPE)
	var h := empreinte(); await images(30)
	noter("Pause : la simulation est arrêtée", jeu.pause and h == empreinte())
	await taper(KEY_ESCAPE); var t0 := s.t; await attendre(0.2)
	noter("Reprise", not jeu.pause and s.t > t0)
	await taper(KEY_C); noter("Caméra suivante", jeu.vue == 1); jeu.vue = 0
	# ralenti après un but : image seulement
	var but := false
	for k in 40000:
		jeu._avancer(1.0 / 60.0)
		if not jeu.rejeu.is_empty(): but = true; break
	noter("Ralenti déclenché après un but", but, "but à t = %.1f s" % s.t)
	if but:
		h = empreinte(); var n := 0
		while not jeu.rejeu.is_empty() and n < 6000:
			jeu._rejouer(1.0 / 60.0); jeu._afficher(1.0 / 60.0); n += 1
		noter("Ralenti sans effet sur la partie", h == empreinte() and n < 6000, "%.1f s de ralenti" % (n / 60.0))
	# fin de match
	jeu.jouer(true, 20.0, 3)
	for k in 30000:
		if jeu.pause: break
		if not jeu.rejeu.is_empty(): jeu.rejeu = {}; jeu.but_a = -1
		jeu._avancer(1.0 / 60.0)
	noter("Fin de match affichée", jeu.pause and s.phase == Regles.Phase.FIN and jeu.ui.voile.visible)
	get_tree().quit(1 if ko else 0)

## Attaque placée, ballon au demi-centre dirigé par la personne, sans combinaison ni défenseur au contact.
var dirige := -1
func attaque() -> void:
	var s: Simulation = jeu.s
	jeu.entrainer("combo", 0); jeu.vue = 0
	s.entr = {}; s.auto = false; s.tm[0].combo = {}; s.tm[0].etape = -1; s.tm[0].passes = 0
	for r in range(1, 7):
		s._ecarter(s.p[7 + r], r)
	await attendre(0.1); s.ev.clear()
	dirige = jeu.cmd.joueur

func attendre(sec: float) -> void:
	var t: float = jeu.s.t
	for i in 4000:
		if jeu.s.t - t >= sec: return
		await get_tree().process_frame
