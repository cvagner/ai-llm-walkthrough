extends Node
## Match en ligne dans le vrai jeu : l'autre machine est simulée sans affichage. godot --headless res://tests/ligne_jeu.tscn
const Autre = preload("res://tests/ligne.gd")
var jeu: Node3D
var m: Autre.Machine
var p: PartieEnLigne
var ko := 0
var tourne := true

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| En ligne, dans le jeu : %s | interface | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func _process(dt: float) -> void:
	if m != null and tourne:
		m.image = dt * 1000.0; m.jouer(Time.get_ticks_usec() / 1000.0)
## Attend qu'une condition soit vraie, au plus `sec` secondes réelles.
func jusque(f: Callable, sec: float) -> bool:
	var fin := Time.get_ticks_msec() + sec * 1000.0
	while Time.get_ticks_msec() < fin:
		if f.call(): return true
		await get_tree().process_frame
	return false
func boutons() -> Array:
	return jeu.ui.voile.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return b.text)
func appuyer(texte: String) -> bool:
	for b: Button in jeu.ui.voile.find_children("*", "Button", true, false):
		if b.text == texte and not b.is_queued_for_deletion() and not b.disabled: b.pressed.emit(); return true
	return false
func touche(a: String, bas: bool) -> void:
	if bas: Input.action_press(a)
	else: Input.action_release(a)
## Même état au même pas : les empreintes échangées chaque seconde concordent.
func accord() -> bool:
	var communs := p._empreintes.keys().filter(func(x): return m.p._empreintes.has(x))
	return p.ecart < 0 and m.p.ecart < 0 and communs.size() >= 2 and communs.all(func(x): return p._empreintes[x] == m.p._empreintes[x])

func relier(rang: int, r: Dictionary) -> void:
	var a := Autre.Bout.new(); var b := Autre.Bout.new()
	a.autre = b; b.autre = a
	m = Autre.Machine.new(); m.lent = FilLent.new(b, 0.0, 0.0, 0.0); m.bot.seed = 4; m.suivante = 0.0
	m.p = PartieEnLigne.new(null, m.lent, 1 - rang, r); m.p.commencer(m.neuve())
	p = PartieEnLigne.new(null, a, rang, r)
	jeu.commencer_ligne(p)

func _ready() -> void:
	jeu = load("res://jeu.tscn").instantiate(); add_child(jeu)
	for i in 12: await get_tree().process_frame
	# un match local d'abord : rien ne doit en rester dans le match en ligne
	jeu.jouer(false, 300.0, 3)
	Engine.time_scale = 4.0
	await jusque(func(): return jeu.s.t > 4.0, 5.0)
	var r := {ensemble = false, duree = 120.0, duels = true, defense = 2, graine = 11}
	relier(1, r)
	noter("l'invité dirige la seconde équipe", jeu.s.commandes[1] == jeu.cmd and jeu.cmd.team == 1 and jeu.s.commandes[0].team == 0 and not jeu.ui.voile.visible)
	await jusque(func(): return p.k > 400, 10.0)
	noter("même match des deux côtés, après un match local", await jusque(accord, 5.0), "%d pas" % p.k)
	noter("un seul tableau de bord, le sien", not jeu.ui.bords[0].barre.visible and jeu.ui.bords[1].barre.visible)
	touche("droite", true)
	var vu := await jusque(func(): return m.p.s.commandes[1].mx > 0.9 and jeu.cmd.mx > 0.9, 3.0)
	touche("droite", false)
	noter("une touche tenue ici arrive en face", vu)
	noter("un but ouvre le ralenti", await jusque(func(): return not jeu.rejeu.is_empty(), 80.0), "score %d-%d" % [jeu.s.score[0], jeu.s.score[1]])
	m.p.rejeux += 1
	noter("ralenti abrégé par l'autre", await jusque(func(): return jeu.rejeu.is_empty(), 0.4) and p.rejeux == 1)
	Input.action_press("pause"); await get_tree().process_frame; await get_tree().process_frame; Input.action_release("pause")
	noter("ma pause est annoncée en face", jeu.pause and jeu.ui.page == "pause" and await jusque(func(): return m.p.sa_pause, 1.0))
	appuyer("Reprendre")
	m.arret = true; m.p.en_pause = true
	noter("la pause de l'autre s'affiche", await jusque(func(): return jeu.ui.p_attente.visible and jeu.ui.l_attente.text.contains("en pause"), 2.0) and not jeu.pause)
	m.arret = false; m.p.en_pause = false
	noter("puis s'efface", await jusque(func(): return not jeu.ui.p_attente.visible, 2.0))
	p.patience = 1500.0; tourne = false
	noter("silence : on le dit", await jusque(func(): return jeu.ui.l_attente.text.begins_with("En attente") and jeu.ui.p_attente.visible, 1.4))
	noter("silence prolongé : on propose de finir seul", await jusque(func(): return jeu.ui.page == "perdue" and boutons().has("Finir contre l'ordinateur"), 2.0) and jeu.ui.titre_perdue().contains("NE RÉPOND PLUS") and p.rapport().contains("silence"), p.rapport())
	tourne = true
	noter("l'autre revient : le match reprend seul", await jusque(func(): return not jeu.pause and not jeu.ui.voile.visible, 2.0) and await jusque(accord, 5.0))
	Input.action_press("pause"); await get_tree().process_frame; await get_tree().process_frame; Input.action_release("pause")
	tourne = false
	await jusque(func(): return jeu.ui.page == "perdue", 3.0)
	tourne = true
	noter("j'étais en pause quand l'autre s'est tu : à son retour, j'y suis encore", await jusque(func(): return jeu.ui.page == "pause", 2.0) and jeu.pause and boutons().has("Reprendre"))
	appuyer("Reprendre")
	m.p.absenter(true); m.jouer(Time.get_ticks_usec() / 1000.0); tourne = false # une dernière image passe encore
	noter("page de l'autre en arrière-plan : on le dit", await jusque(func(): return jeu.ui.l_attente.text.contains("quitté l'écran") and jeu.ui.p_attente.visible, 1.5))
	noter("et on l'attend plus longtemps", not await jusque(func(): return jeu.ui.page == "perdue", 2.0))
	m.p.absenter(false); tourne = true
	noter("à son retour, le match reprend", await jusque(func(): return not jeu.ui.p_attente.visible, 2.0) and await jusque(accord, 5.0))
	# revanche
	tourne = false; relier(0, {ensemble = true, duree = 3.0, duels = false, defense = 0, graine = 12}); tourne = true
	noter("l'hôte à deux dans la même équipe", jeu.s.commandes[0] == jeu.cmd and jeu.s.commandes[1].team == 0)
	noter("fin du match des deux côtés", await jusque(func(): return jeu.ui.page == "fin" and m.p.s.phase == Regles.Phase.FIN, 20.0), "%d-%d" % [jeu.s.score[0], jeu.s.score[1]])
	appuyer("Rejouer")
	noter("revanche : on attend l'accord de l'autre", boutons().has("En attente de l'autre joueur…") and await jusque(func(): return m.p.sa_revanche, 1.0))
	m.p.revanche = true
	await jusque(func(): return p.manche == 1, 1.0)
	m.p.manche = 1; m.p.commencer(m.neuve())
	await jusque(func(): return p.k > 130, 5.0)
	noter("revanche : même match des deux côtés", p.manche == 1 and await jusque(accord, 5.0))
	m.p.quitter(); tourne = false
	noter("départ de l'autre : annoncé", await jusque(func(): return jeu.ui.page in ["perdue", "fin_seul"], 1.0) and jeu.ui.titre_perdue().contains("PARTI"))
	# finir contre l'ordinateur
	relier(1, r); tourne = true
	await jusque(func(): return p.k > 200, 5.0)
	m.p.quitter(); tourne = false; m = null
	await jusque(func(): return jeu.ui.page == "perdue", 1.0)
	appuyer("Finir contre l'ordinateur")
	var t: float = jeu.s.t
	noter("finir contre l'ordinateur", await jusque(func(): return jeu.s.t > t + 5.0, 5.0) and jeu.ligne == null and jeu.s.commandes == [jeu.cmd] and jeu.cmd.team == 1)
	jeu.quitter(); jeu.jouer(false, 300.0, 3); t = jeu.s.t
	noter("puis un match local normal", await jusque(func(): return jeu.s.t > 3.0, 5.0) and jeu.cmd.team == 0 and jeu.entree() == jeu.cmd)
	get_tree().quit(1 if ko else 0)
