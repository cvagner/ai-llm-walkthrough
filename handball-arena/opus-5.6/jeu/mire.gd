class_name Mire extends Control
## Mire du duel au tir : un cercle jaune, dessiné par-dessus l'image pour se voir sur n'importe quel maillot. Au clavier et à la manette, la consigne est écrite dessous.

const SOMBRE := Color(0.03, 0.05, 0.09, 0.45) ## fin liseré, pour les panneaux jaunes
const RAYON := 0.17 ## m, dans le plan du but
var jeu: Node3D
var ou := Vector2.ZERO    ## place montrée : largeur, hauteur dans le but
var _serre := 0.0         ## 0 : on vise ; 1 : le tir est parti
var _gras: Font = load("res://assets/polices/BarlowCondensed-Bold.ttf")

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE; set_anchors_preset(Control.PRESET_FULL_RECT); visible = false

## La personne qui tire tient-elle cet appareil ? À deux face à face sur le même écran, la mire la trahirait.
func _permise() -> bool:
	var v: Dictionary = jeu.s.vs
	if v.is_empty() or v.e > DuelTir.VOL or v.com < 0 or not jeu.rejeu.is_empty(): return false
	return v.com2 < 0 or jeu.ligne != null and jeu.s.commandes[v.com] == jeu.cmd

func maj(dt: float) -> void:
	var oui := _permise()
	if oui:
		var v: Dictionary = jeu.s.vs
		var c: Commande = jeu.viseur_de()
		var vers := Vector2(v.z, v.y) # la simulation avance au ralenti : pendant qu'on vise, la mire suit la main sans l'attendre
		if v.e == DuelTir.ARME and not v.valide and not c.vise_auto: vers = DuelTir.point(jeu.s, c)
		if not visible: ou = vers; _serre = 0.0
		ou = ou.lerp(vers, 1.0 - exp(-dt * 35.0))
		_serre = move_toward(_serre, 1.0 if v.valide or v.e == DuelTir.VOL else 0.0, dt * 7.0)
		queue_redraw()
	visible = oui

func _draw() -> void:
	var s: Simulation = jeu.s
	if s.vs.is_empty(): return
	var c: Commande = jeu.viseur_de()
	var la := Vector3(s.dir[s.p[s.vs.q].team] * (Regles.DL - 0.06), ou.y, ou.x)
	if jeu.cam.is_position_behind(la): return
	var m: Vector2 = jeu.cam.unproject_position(la)
	var r := maxf(26.0, m.distance_to(jeu.cam.unproject_position(la + Vector3(0, RAYON, 0)))) * lerpf(1.0, 0.8, _serre) # il se resserre un peu quand le tir part
	draw_arc(m, r, 0.0, TAU, 72, SOMBRE, 9.0, true)
	draw_arc(m, r, 0.0, TAU, 72, Tactile.JAUNE, 6.0, true)
	if c.validera and _serre == 0.0: _consigne(s)

func _consigne(s: Simulation) -> void:
	var manette: bool = Entrees.manette_de(s.commandes[s.vs.com].source) >= 0
	var clavier: bool = s.commandes[s.vs.com].source in ["", "c_"]
	var t := ("Flèches ou stick : viser      J ou X : tirer" if manette else "Flèches : viser      J : tirer") if clavier else "Stick : viser      X : tirer"
	var l := _gras.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	var o := Vector2((size.x - l) * 0.5, size.y - 150.0)
	draw_style_box(_fond, Rect2(o - Vector2(24, 40), Vector2(l + 48, 56)))
	draw_string(_gras, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 34)
static var _fond := _boite()
static func _boite() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.03, 0.05, 0.09, 0.88); b.set_corner_radius_all(6); b.border_width_left = 5; b.border_color = Tactile.JAUNE
	return b
