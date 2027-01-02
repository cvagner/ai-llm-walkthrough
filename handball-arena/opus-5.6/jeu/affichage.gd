class_name Affichage extends CanvasLayer
## Tableau de score, messages, jauges et menus.

const TURQ := Color("00b2a9")
const CLAIR := Color("80d8d4")
const BLEU := Color("1f3a93")
const NUIT := Color("042368")
const FOND := Color("0f1826")
const GRIS := Color("9299a5")

const CREDITS := "Personnages : Microsoft Rocketbox (MIT). Déplacements : The 100STYLE Dataset, Ian Mason et al., adaptés (CC BY 4.0). Public : enregistrements de Beeld en Geluid, extraits et filtrés (CC BY-SA 3.0), et d'Amada44 (CC0). Sifflet : SpliceSound (CC0). Annonces : voix de synthèse Piper, d'après les corpus UPMC Pierre et Jessica (CC BY-SA 4.0). Moteur : Godot (MIT)."

var jeu: Node3D
var page := "accueil"      ## dernier menu ouvert
var tourner := ColorRect.new() ## téléphone tenu à la verticale
var gras: Font = load("res://assets/polices/BarlowCondensed-Bold.ttf")
var demi: Font = load("res://assets/polices/BarlowCondensed-SemiBold.ttf")
var moyen: Font = load("res://assets/polices/BarlowCondensed-Medium.ttf")
var hud := Control.new()
var mire := Mire.new()     ## duel au tir
var voile := ColorRect.new()
var l_score: Array[Label] = []
var l_temps: Label
var l_mt: Label
var l_msg: Label
var p_msg: PanelContainer
var l_info: Label
var p_info: PanelContainer
var l_passif: PanelContainer
var passes_vues := -1          ## passes restantes affichées dans ce bandeau
var l_excl: Label
var bords: Array[Dictionary] = [] ## tableau de bord de chaque personne : barre, pas, temps, geste, force, mode
var l_mesures: Label
var l_attente: Label
var p_attente: PanelContainer ## match en ligne : pourquoi l'image est arrêtée
var info_t := 0.0
var annonce_n := 0
var bulle: PanelContainer      ## au-dessus de la tête du demi-centre : le nom de l'enclenchement qu'il annonce
var l_bulle: Label
var pointe: Polygon2D
var bulle_t := 0.0
var cri_n := 0
var duree := 300.0

func _boite(c: Color, rayon := 6, marge := Vector2(14, 6)) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c; b.set_corner_radius_all(rayon)
	b.content_margin_left = marge.x; b.content_margin_right = marge.x; b.content_margin_top = marge.y; b.content_margin_bottom = marge.y
	return b

## Texte tel qu'il s'affiche : au féminin quand les équipes le sont.
func dit(t: String) -> String:
	return Accord.feminin(t) if jeu.s.feminin else t
func _texte(t: String, taille: int, f: Font = null, c := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = dit(t); l.add_theme_font_size_override("font_size", taille); l.add_theme_font_override("font", f if f else demi); l.add_theme_color_override("font_color", c)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _panneau(style: StyleBox, contenu: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style); p.add_child(contenu); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

## Centre un élément dans une bande de toute la largeur, à decal pixels du haut (ou du bas si decal est négatif).
func _ancrer(c: Control, haut: bool, decal: float) -> void:
	var z := HBoxContainer.new()
	z.alignment = BoxContainer.ALIGNMENT_CENTER; z.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(z)
	z.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if haut else Control.PRESET_BOTTOM_WIDE)
	z.grow_vertical = Control.GROW_DIRECTION_END if haut else Control.GROW_DIRECTION_BEGIN
	z.offset_top = decal; z.offset_bottom = decal
	z.add_child(c)

func _jauge(l: float) -> ProgressBar:
	var j := ProgressBar.new()
	j.custom_minimum_size = Vector2(l, 9); j.show_percentage = false; j.max_value = 1.0; j.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	j.add_theme_stylebox_override("background", _boite(Color("3a4456"), 4, Vector2.ZERO)); j.add_theme_stylebox_override("fill", _boite(TURQ, 4, Vector2.ZERO))
	return j

func brancher(j: Node3D) -> void:
	jeu = j
	hud.set_anchors_preset(Control.PRESET_FULL_RECT); hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	# tableau de score
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	for i in 2:
		var nom := _panneau(_boite(Color(FOND, 0.92), 0, Vector2(18, 6)), _texte(["HÉRONS", "ATLAS"][i], 24, gras))
		(nom.get_theme_stylebox("panel") as StyleBoxFlat).set("border_width_left" if i == 0 else "border_width_right", 6)
		(nom.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color("f2f4f6") if i == 0 else Color("c8202f")
		var n := _texte("0", 34, gras, CLAIR)
		n.custom_minimum_size.x = 44; n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_score.append(n)
		var pn := _panneau(_boite(NUIT, 0, Vector2(8, 0)), n)
		if i == 0:
			h.add_child(nom); h.add_child(pn)
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", -6)
			l_temps = _texte("00:00", 24, gras); l_mt = _texte("1re MI-TEMPS", 16, demi, Color("c7d0dd"))
			for l in [l_temps, l_mt]:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.custom_minimum_size.x = 92; v.add_child(l)
			h.add_child(_panneau(_boite(Color(FOND, 0.92), 0, Vector2(8, 2)), v))
		else:
			h.add_child(pn); h.add_child(nom)
	_ancrer(h, true, 16)
	l_excl = _texte("", 17)
	_ancrer(l_excl, true, 66)
	l_msg = _texte("", 30, gras)
	var sm := _boite(Color(FOND, 0.93), 6, Vector2(24, 6))
	sm.border_width_bottom = 4; sm.border_color = TURQ
	p_msg = _panneau(sm, l_msg); p_msg.modulate.a = 0.0
	_ancrer(p_msg, true, 96)
	l_passif = _panneau(_boite(Color("ffc53d"), 4, Vector2(14, 2)), _texte("", 26, gras, Color("111111"))); l_passif.visible = false
	_ancrer(l_passif, true, 98)
	l_attente = _texte("", 30, gras, FOND)
	p_attente = _panneau(_boite(Color("ffc53d"), 6, Vector2(26, 8)), l_attente); p_attente.visible = false
	_ancrer(p_attente, true, 210)
	l_info = _texte("", 21)
	var si := _boite(Color(NUIT, 0.93), 4, Vector2(18, 5))
	si.border_width_left = 5; si.border_color = TURQ
	p_info = _panneau(si, l_info); p_info.modulate.a = 0.0
	_ancrer(p_info, false, -72)
	l_bulle = _texte("", 27, gras, FOND)
	var sb := _boite(CLAIR, 8, Vector2(16, 2)); sb.border_width_bottom = 4
	bulle = _panneau(sb, l_bulle); bulle.visible = false; bulle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pointe = Polygon2D.new(); pointe.polygon = PackedVector2Array([Vector2(-9, 0), Vector2(9, 0), Vector2(0, 13)])
	bulle.add_child(pointe); hud.add_child(bulle)
	var z := HBoxContainer.new() # tableaux de bord : un au centre, ou un de chaque côté à deux
	z.alignment = BoxContainer.ALIGNMENT_CENTER; z.mouse_filter = Control.MOUSE_FILTER_IGNORE; z.add_theme_constant_override("separation", 60)
	for i in 2:
		bords.append(_bord(jeu.TEINTES[i])); z.add_child(bords[i].barre)
	_ancrer(z, false, -18)
	l_mesures = _texte("mesure…", 18, moyen, CLAIR); l_mesures.position = Vector2(16, 12); l_mesures.visible = false
	add_child(l_mesures)
	mire.jeu = jeu; add_child(mire)
	add_child(jeu.tactile); jeu.tactile.jeu = jeu
	voile.color = Color(NUIT, 0.55); voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(voile)
	tourner.color = FOND; tourner.set_anchors_preset(Control.PRESET_FULL_RECT); tourner.visible = false
	var t := _texte("Tournez le téléphone\npour jouer", 64, gras)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; t.set_anchors_preset(Control.PRESET_FULL_RECT)
	tourner.add_child(t); add_child(tourner)

## Taille des textes et des boutons : agrandie sur un petit écran tenu dans les mains.
func adapter() -> void:
	var f := get_window()
	var haut := mini(f.size.x, f.size.y) / maxf(1.0, DisplayServer.screen_get_scale()) # environ 410 sur un téléphone, 800 sur une tablette
	f.content_scale_factor = clampf(660.0 / maxf(1.0, haut), 1.0, 1.6) if jeu.tactile.actif else 1.0

## Tableau de bord d'une personne : pas, trois secondes, geste, force du tir.
func _bord(teinte: Color) -> Dictionary:
	var d := {pas = []}
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 12)
	b.add_child(_texte("Pas", 17, moyen, GRIS))
	for i in 3:
		var r := Panel.new()
		r.custom_minimum_size = Vector2(12, 12); r.size_flags_vertical = Control.SIZE_SHRINK_CENTER; r.add_theme_stylebox_override("panel", _boite(Color("4e5768"), 6, Vector2.ZERO))
		d.pas.append(r); b.add_child(r)
	b.add_child(_texte("3 s", 17, moyen, GRIS)); d.temps = _jauge(76); b.add_child(d.temps)
	b.add_child(_texte("Tir", 17, moyen, GRIS)); d.geste = _texte("auto", 18); d.geste.custom_minimum_size.x = 118; b.add_child(d.geste)
	b.add_child(_texte("Force", 17, moyen, GRIS)); d.force = _jauge(76); b.add_child(d.force)
	d.mode = _texte("", 17, moyen, CLAIR); b.add_child(d.mode)
	var st := _boite(Color(FOND, 0.88), 8, Vector2(18, 7))
	st.border_width_left = 6; st.border_color = teinte
	d.barre = _panneau(st, b)
	return d

func annoncer(t: String) -> void:
	l_info.text = dit(t); info_t = 4.0

## Un demi-centre annonce un enclenchement : son nom dans une bulle, et la consigne en bas pour l'équipe de la personne (pour les deux en exhibition).
func _crier(s: Simulation) -> void:
	if s.cri.is_empty() or not s.cri.has("j"): return
	_ecrire(l_bulle, dit(s.cri.n) + " !"); bulle_t = 1.9; bulle.reset_size()
	var teinte := Color("59d6ff") if s.cri.team == 0 else Color("ff5a63")
	(bulle.get_theme_stylebox("panel") as StyleBoxFlat).border_color = teinte; pointe.color = teinte
	var miens: bool = s.auto or (jeu.cmd.team == s.cri.team if jeu.ligne != null else s.commandes.any(func(c: Commande) -> bool: return c.team == s.cri.team))
	if miens: annoncer(("%s — " % s.nom_equipe(s.cri.team) if s.auto and s.entr.is_empty() else "") + s.cri.n + " : " + s.cri.detail)

func _placer_bulle(s: Simulation, dt: float) -> void:
	bulle_t = maxf(0.0, bulle_t - dt)
	bulle.visible = bulle_t > 0.0 and jeu.rejeu.is_empty() and not jeu.immersif and s.phase == Regles.Phase.JEU and s.cri.has("j") and not jeu.cam.is_position_behind(jeu.gens[s.cri.j].position)
	if not bulle.visible: return
	var o: Vector2 = jeu.cam.unproject_position(jeu.gens[s.cri.j].tete() + Vector3(0, 0.62, 0)) # au-dessus de la main levée
	var e := hud.size; var l := bulle.size
	bulle.position = Vector2(clampf(o.x - l.x * 0.5, 8.0, maxf(8.0, e.x - l.x - 8.0)), clampf(o.y - l.y - 15.0, 100.0, maxf(100.0, e.y - l.y - 120.0)))
	pointe.position = Vector2(clampf(o.x - bulle.position.x, 18.0, l.x - 18.0), l.y)
	bulle.modulate.a = minf(1.0, bulle_t / 0.25)

func attendre(t: String) -> void:
	p_attente.visible = t != ""
	if t != "": _ecrire(l_attente, t)

## Jeu passif : tant que l'arbitre a le bras levé, les passes qu'il reste. Le bandeau grossit un instant à chaque passe comptée, et vire au rouge quand il faut tirer.
func _compter_passes(n: int, k: float) -> void:
	l_passif.visible = n >= 0
	var h := 150.0 if n >= 0 else 96.0; var z: Control = p_msg.get_parent() # les annonces passent dessous : elles durent peu, et le bandeau ne cache pas le jeu sur un petit écran
	z.offset_top = h; z.offset_bottom = h
	if n >= 0: _ecrire(l_passif.get_child(0), dit(JeuPassif.texte(n)))
	if n != passes_vues:
		passes_vues = n
		if n >= 0: l_passif.scale = Vector2.ONE * 1.35; (l_passif.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Color("ff6a4d") if n == 0 else Color("ffc53d")
	l_passif.pivot_offset = l_passif.size * 0.5; l_passif.scale += (Vector2.ONE - l_passif.scale) * k * 0.5

func _ecrire(l: Label, t: String) -> void:
	if l.text != t:
		l.text = t

func maj(dt: float) -> void:
	var s: Simulation = jeu.s
	var clip: bool = jeu.partage.tourne() # vidéo à partager : seuls le score et les messages du passage montré
	var n: Array = jeu.partage.tableau() if clip else [s.score[0], s.score[1], s.clock, s.half, s.msg if s.msg_t > 0.0 and jeu.rejeu.is_empty() else ""]
	hud.visible = s.phase != Regles.Phase.MENU
	tourner.visible = jeu.tactile.actif and get_window().size.x < get_window().size.y
	for i in 2:
		_ecrire(l_score[i], str(n[i]))
	var sec := int(n[2])
	_ecrire(l_temps, "%02d:%02d" % [sec / 60, sec % 60])
	_ecrire(l_mt, "ENTRAÎNEMENT" if not s.entr.is_empty() else "2e MI-TEMPS" if n[3] else "1re MI-TEMPS")
	if n[4] != "":
		_ecrire(l_msg, dit(n[4]))
		l_msg.add_theme_font_size_override("font_size", 58 if n[4].begins_with("BUT") else 30)
	var k := 1.0 - exp(-dt * 12.0)
	p_msg.modulate.a += ((1.0 if n[4] != "" else 0.0) - p_msg.modulate.a) * k
	l_mesures.modulate.a = 0.0 if clip else 1.0
	if s.annonce_n != annonce_n:
		annonce_n = s.annonce_n; annoncer(s.annonce.replace("avec les directions", "en glissant le pouce") if jeu.tactile.actif else s.annonce)
	if s.cri_n != cri_n:
		cri_n = s.cri_n; _crier(s)
	_placer_bulle(s, dt)
	info_t = maxf(0.0, info_t - dt)
	p_info.modulate.a = 0.0 if clip else p_info.modulate.a + ((1.0 if info_t > 0.0 else 0.0) - p_info.modulate.a) * k
	_compter_passes(n[6] if clip else JeuPassif.affiche(s), k)
	var ex := PackedStringArray()
	for i in 14:
		if s.p[i].exclu in [1, 2] and not clip:
			ex.append("%s n° %d exclu, %s" % [s.nom_equipe(s.p[i].team), s.p[i].num, "retour après la prochaine attaque" if s.p[i].exclu == 1 else "retour à la fin de cette attaque"])
	_ecrire(l_excl, dit("   ".join(ex)))
	var h := s.porteur()
	var deux: bool = s.commandes.size() > 1 and jeu.ligne == null
	for k2 in 2:
		var b := bords[k2]
		b.barre.visible = k2 < s.commandes.size() and (jeu.ligne == null or s.commandes[k2] == jeu.cmd) and (not s.auto or not s.entr.is_empty()) and not jeu.arrivee.tourne() and not clip
		if not b.barre.visible:
			continue
		var c := s.commandes[k2]
		var mien := h != null and h.id == c.joueur
		for i in 3:
			(b.pas[i].get_theme_stylebox("panel") as StyleBoxFlat).bg_color = TURQ if mien and i < h.steps else Color("4e5768")
		b.temps.value = clampf(h.hold_t / 3.0, 0.0, 1.0) if mien and not h.drib else 0.0
		b.force.value = c.charge if c.arme else 0.0
		_ecrire(b.geste, "auto" if c.geste < 0 else Gestes.TIRS[c.geste].nom)
		var etat: String = ("Entraînement" if jeu.tactile.actif else "Entraînement — T : ralenti") if not s.entr.is_empty() else "Exhibition" if s.auto else "Attaque" if s.poss == c.team else "Défense " + Terrain.NOMS_DEF[s.def_sys[c.team]]
		_ecrire(b.mode, "Joueur %d · %s" % [k2 + 1, etat] if deux else etat)

# ---------- menus
func fermer_menu() -> void:
	voile.visible = false
	for c in voile.get_children():
		c.queue_free()

func _bouton(t: String, f: Callable, fort := false, choisi := false) -> Button:
	var b := Button.new()
	b.text = dit(t); b.add_theme_font_override("font", demi); b.add_theme_font_size_override("font_size", 25 if fort else 19)
	var n := _boite(TURQ if fort else NUIT if choisi else BLEU, 4, Vector2(26, 10) if fort else Vector2(15, 6))
	n.set_border_width_all(2); n.border_color = TURQ if fort or choisi else BLEU
	var s := n.duplicate() as StyleBoxFlat
	s.bg_color = CLAIR if fort else NUIT; s.border_color = CLAIR
	b.add_theme_stylebox_override("normal", n); b.add_theme_stylebox_override("hover", s); b.add_theme_stylebox_override("focus", s); b.add_theme_stylebox_override("pressed", s)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, FOND if fort else CLAIR if choisi else Color.WHITE)
	b.pressed.connect(f)
	return b

func _rang(v: VBoxContainer, titre: String, boutons: Array) -> void:
	if titre != "":
		v.add_child(_texte(dit(titre).to_upper(), 17, gras, CLAIR))
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8); f.add_theme_constant_override("v_separation", 8)
	for b in boutons:
		f.add_child(b)
	v.add_child(f)

func _sons(type: String) -> Array:
	var l := []
	for i in 3:
		l.append(_bouton(Son.NIVEAUX[i], func(): jeu.son.niveau = i; menu(type), false, jeu.son.niveau == i))
	return l

## Son et courses au sol, côte à côte : deux rangées de plus ne tiendraient pas dans l'écran.
func _son_et_courses(v: VBoxContainer, type: String) -> void:
	var courses := []
	for oui in [true, false]: courses.append(_bouton("Avec" if oui else "Sans", func(): jeu.traces.actif = oui; menu(type), false, jeu.traces.actif == oui))
	_cote_a_cote(v, ["Son", _sons(type)], ["Courses au sol — celles d'un enclenchement, en jaune, quand il est annoncé", courses])
func _cote_a_cote(v: VBoxContainer, a: Array, b: Array) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 30)
	for x in [a, b]:
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 9); c.custom_minimum_size.x = 220
		_rang(c, x[0], x[1]); h.add_child(c)
	var g: Button = a[1][-1]; var d: Button = b[1][0]
	g.focus_neighbor_right = g.get_path_to(d); d.focus_neighbor_left = d.get_path_to(g) # sinon les flèches montent à une autre rangée
	v.add_child(h)

func menu(type: String) -> void:
	fermer_menu()
	voile.visible = true; page = type
	if jeu.tactile.actif:
		_poser_menu(MenuTactile.construire(self, type), Rect2(0.04, 0.03, 0.92, 0.94), Vector2(36, 18)); return
	if type in ["reglages", "aide"]: type = "accueil" if jeu.s.phase == Regles.Phase.MENU else "pause" # pages propres au tactile
	var s: Simulation = jeu.s
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	v.add_child(_texte({accueil = "HANDBALL ARENA", entrainement = "ENTRAÎNEMENT", pause = "PAUSE", fin = "FIN DU MATCH", fin_seul = "FIN DU MATCH", ligne = "JOUER EN LIGNE", perdue = titre_perdue()}[type], 44, gras))
	var trait_ := ColorRect.new()
	trait_.color = TURQ; trait_.custom_minimum_size = Vector2(72, 5); trait_.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(trait_)
	var premier: Button
	if type == "accueil":
		var gens := []
		for i in 3:
			gens.append(_bouton(["1 joueur", "2 joueurs : face à face", "2 joueurs : même équipe"][i], func(): jeu.a_deux = i; menu("accueil"), false, jeu.a_deux == i))
		var appareils := []
		for i in (2 if jeu.a_deux != jeu.SEUL else 0):
			appareils.append(_bouton(["Clavier et manette", "Deux manettes"][i], func(): jeu.deux_manettes = i == 1; menu("accueil"), false, jeu.deux_manettes == (i == 1)))
		var durees := []
		for d in [[120.0, "2 × 2 min"], [300.0, "2 × 5 min"], [600.0, "2 × 10 min"], [1800.0, "2 × 30 min"]]:
			durees.append(_bouton(d[1], func(): duree = d[0]; menu("accueil"), false, duree == d[0]))
		var manque: int = jeu.manettes_manquantes()
		premier = _bouton("Jouer", func(): if jeu.manettes_manquantes() == 0: jeu.jouer(false, duree), true)
		premier.disabled = manque > 0; premier.modulate.a = 0.45 if manque > 0 else 1.0
		_rang(v, "Match — " + ["Hérons (vous) contre Atlas", "Hérons (joueur 1) contre Atlas (joueur 2)", "Hérons (joueurs 1 et 2) contre Atlas"][jeu.a_deux], [premier, _bouton("Match d'exhibition", func(): jeu.jouer(true, duree), true), _bouton("Entraînement", func(): menu("entrainement"), true)] + ([_bouton("Jouer en ligne", func(): menu("ligne"), true)] if Salon.possible() else []))
		_rang(v, "Joueurs", gens)
		if jeu.a_deux != jeu.SEUL:
			_rang(v, "Commandes — joueur 1 : %s, joueur 2 : %s" % (["manette 1", "manette 2"] if jeu.deux_manettes else ["clavier", "manette"]), appareils)
			var n := Entrees.manettes.size()
			v.add_child(_texte("%s Branchez-la, puis appuyez sur un de ses boutons." % ("Il manque une manette." if manque == 1 else "Il manque deux manettes.") if manque > 0 else "%d manette%s détectée%s." % [n, "s" if n > 1 else "", "s" if n > 1 else ""], 17, moyen, Color("ffc53d") if manque > 0 else GRIS))
		_rang(v, "Aide au jeu — dribble et visée automatiques, pas de marcher ni d'entrée en zone par mégarde", [
			_bouton("Avec", func(): jeu.cmd.aide = true; jeu.cmd2.aide = true; menu("accueil"), false, jeu.cmd.aide), _bouton("Sans", func(): jeu.cmd.aide = false; jeu.cmd2.aide = false; menu("accueil"), false, not jeu.cmd.aide)])
		_rang(v, "Duel au tir — de temps en temps, à 6 m : vue par les yeux du tireur, au ralenti, face au gardien", [
			_bouton("Avec", func(): jeu.duels = true; menu("accueil"), false, jeu.duels), _bouton("Sans", func(): jeu.duels = false; menu("accueil"), false, not jeu.duels)])
		_rang(v, "Durée", durees)
		var defs := []
		for i in 3:
			defs.append(_bouton(Terrain.NOMS_DEF[i], func(): s.def_sys[1] = i; menu("accueil"), false, s.def_sys[1] == i))
		var modes := []
		for i in 3: modes.append(_bouton(jeu.MODES[i], func(): jeu.choisir_mode(i); menu("accueil"), false, jeu.mode == i))
		_cote_a_cote(v, ["Défense adverse", defs], ["Équipes — au hasard : tirées au sort à chaque match", modes])
		_son_et_courses(v, type)
	elif type == "ligne":
		premier = _bouton("Face à face", func(): creer_ligne(false), true)
		v.add_child(_texte(AIDE_LIGNE, 20, moyen))
		_rang(v, "Créer une partie — " + reglages_ligne(), [premier, _bouton("Même équipe, contre l'ordinateur", func(): creer_ligne(true), true)])
		_rang(v, "", [_bouton("J'ai reçu une invitation", func(): jeu.salon.coller()), _bouton("Retour", func(): menu("accueil"))])
	elif type == "entrainement":
		premier = _bouton("Retour", func(): menu("accueil"), true)
		_rang(v, "", [premier])
		var combis := []
		for i in Combinaisons.LISTE.size():
			for j in Combinaisons.LISTE[i].v.size():
				combis.append(_bouton("%s : %s" % [Combinaisons.LISTE[i].n, Combinaisons.LISTE[i].v[j].n], func(): jeu.entrainer("combo", i, j)))
		_rang(v, "Combinaisons", combis)
		var tirs := []
		for i in Gestes.TIRS.size():
			tirs.append(_bouton(Gestes.TIRS[i].nom, func(): jeu.entrainer("tir", i)))
		_rang(v, "Tirs", tirs)
		var duels := []
		for i in Duels.PIVOT:
			duels.append(_bouton(Duels.LISTE[i].nom, func(): jeu.entrainer("duel", i)))
		_rang(v, "Duels", duels)
		_rang(v, "Feintes", [_bouton("De passe", func(): jeu.entrainer("feinte", 0)), _bouton("De tir, à l'aile", func(): jeu.entrainer("tir", Gestes.AILIER)), _bouton("De tir, sur un jet de 7 m", func(): jeu.entrainer("tir", Gestes.SEPT_M))])
		_rang(v, "Duel au tir", [_bouton("Choisir son coin pendant l'envol, avec les directions", func(): jeu.entrainer("face", 0))])
		var appels := []
		for i in range(1, Appels.NOMS.size()):
			appels.append(_bouton(Appels.NOMS[i], func(): jeu.entrainer("appel", i)))
		_rang(v, "Sans ballon", appels)
	else:
		if type in ["fin", "fin_seul"]:
			v.add_child(_texte("HÉRONS %d – %d ATLAS" % [s.score[0], s.score[1]], 34, gras, CLAIR))
			premier = _bouton(texte_rejouer(), jeu.rejouer, true)
			if type == "fin_seul": premier.disabled = true; premier.modulate.a = 0.45
		elif type == "perdue":
			premier = _bouton("Finir contre l'ordinateur", jeu.finir_seul, true)
			v.add_child(_texte(detail_perdue(), 19, moyen))
		else:
			if s.commandes.size() > 1 and jeu.manettes_manquantes() > 0:
				v.add_child(_texte("Manette débranchée : rebranchez-la pour reprendre à deux.", 19, demi, Color("ffc53d")))
			premier = _bouton("Reprendre", func(): jeu.pause = false; fermer_menu(), true)
		_rang(v, "", [premier] + ([_bouton("Vidéo des 10 dernières secondes", jeu.partage.demander)] if jeu.partage.prete() and type != "perdue" else []) + [_bouton("Menu principal", jeu.quitter)])
		_son_et_courses(v, type)
	v.add_child(_commandes())
	if type == "accueil":
		var credits := _texte(CREDITS, 13, moyen, GRIS)
		credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; credits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(credits)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	_poser_menu(sc, Rect2(0.17, 0.05, 0.66, 0.61 if type in ["pause", "fin", "fin_seul", "perdue", "ligne"] else 0.90), Vector2(32, 24))
	premier.grab_focus.call_deferred()

# ---------- match en ligne : textes communs aux deux menus
const AIDE_LIGNE := "À deux, chacun sur son appareil. Vous envoyez un lien par messagerie, l'autre joueur vous renvoie un code à coller, et le match commence."
func creer_ligne(ensemble: bool) -> void:
	jeu.salon.creer(ensemble, duree, jeu.duels, jeu.s.def_sys[1])
func reglages_ligne() -> String:
	return "2 × %d min, %s, duels au tir : %s" % [roundi(duree / 60.0), equipes(), "avec" if jeu.duels else "sans"]
func equipes() -> String:
	return ["équipes au hasard", "équipes masculines", "équipes féminines"][jeu.mode]
func titre_perdue() -> String:
	if jeu.ligne == null: return ""
	return "L'AUTRE JOUEUR EST PARTI" if jeu.ligne.parti else "LES DEUX JEUX NE CONCORDENT PLUS" if jeu.ligne.ecart >= 0 else "L'AUTRE JOUEUR NE RÉPOND PLUS" if jeu.ligne.fil.ouverte() else "CONNEXION PERDUE"
func detail_perdue() -> String:
	return ("Le match reprendra tout seul si l'autre joueur revient.\n" if jeu.ligne.ecart < 0 and not jeu.ligne.parti and jeu.ligne.fil.ouverte() else "") + jeu.ligne.rapport()
func texte_rejouer() -> String:
	if jeu.ligne == null: return "Rejouer"
	return "L'autre joueur est parti" if page == "fin_seul" else "En attente de l'autre joueur…" if jeu.ligne.revanche else "Rejouer"

## Pose le menu dans son cadre ; r : part de l'écran occupée.
func _poser_menu(contenu: Control, r: Rect2, marge: Vector2) -> void:
	var fond := _boite(Color(FOND, 0.97), 10, marge)
	fond.border_width_top = 5; fond.border_color = TURQ
	var pn := PanelContainer.new()
	pn.add_theme_stylebox_override("panel", fond); pn.add_child(contenu)
	voile.add_child(pn)
	pn.set_anchors_preset(Control.PRESET_FULL_RECT)
	pn.anchor_left = r.position.x; pn.anchor_right = r.end.x; pn.anchor_top = r.position.y; pn.anchor_bottom = r.end.y
	pn.offset_left = 0; pn.offset_right = 0; pn.offset_top = 0; pn.offset_bottom = 0

func _commandes() -> Control:
	var l := [["Se déplacer", "ZQSD ou flèches", "stick gauche"],
		["TIR : maintenir pour armer, relâcher", "J ou clic gauche", "X"], ["PASSE vers la direction tenue", "K, Espace ou clic droit", "A"],
		["DUEL : côté tenu, roulette sans direction,\nschwenker pendant l'armé", "L ou H", "B"], ["COMBINAISON selon le porteur", "M", "Y"],
		["FEINTE DE TIR : maintenir au jet de 7 m ;\nà l'aile, appuyer de nouveau en l'air", "J", "X"], ["FEINTE DE PASSE : passe et duel ensemble", "K et L", "A et B"],
		["En défense : monter au contact (maintenir)", "J", "X"], ["En défense : contrer", "K", "A"], ["En défense : changer de défenseur", "L ou F", "B"], ["En défense : changer de système", "M ou V", "Y ou croix en bas"],
		["DUEL AU TIR : placer la mire, puis TIR", "flèches, puis J", "stick, puis X"],
		["Viser pendant l'armé (sinon, coin ouvert)", "haut, bas ; droite : 2e poteau", "stick droit"], ["Dribbler soi-même (maintenir)", "Maj", "gâchette droite"], ["Kung-fu", "G", "clic du stick droit"],
		["Choisir le geste de tir", "1 à 9 ; 0 : auto", "LB et RB"], ["Choisir la combinaison", "E espagnole, Y yago, R croisé", "croix : haut, droite, gauche"],
		["Caméra ; pause", "C ; Échap ou P", "Select ; Start"], ["Temps mort ; son ; plein écran ; mesures", "B ; N ; F11 ; F3", ""]]
	if Partage.possible(): l.append(["Vidéo des 10 dernières secondes", "I", ""])
	var g := GridContainer.new()
	g.columns = 6; g.add_theme_constant_override("h_separation", 18); g.add_theme_constant_override("v_separation", 3)
	var moitie := (l.size() + 1) / 2
	for i in moitie:
		for k in [i, i + moitie]:
			for c in 3:
				g.add_child(_texte(l[k][c] if k < l.size() else "", 16, moyen, [Color("c7d0dd"), CLAIR, GRIS][c]))
	var v := VBoxContainer.new()
	v.add_child(_texte("COMMANDES (CLAVIER, PUIS MANETTE)", 17, gras, CLAIR)); v.add_child(g)
	return v
