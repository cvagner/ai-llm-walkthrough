class_name Tactile extends Control
## Commandes tactiles : un stick flottant sous le pouce gauche, quatre boutons sous le pouce droit.
## TIR, PASSE et DUEL se font du même geste : appuyer, glisser vers la direction voulue, relâcher. Sans glisser, la direction est celle du stick ; pour un tir, l'aide choisit le coin.
## Une passe se feinte en revenant au point de départ avant de relâcher.
## Les tailles sont en unités de l'affichage : environ 10 par millimètre sur un téléphone.

const STICK := 86.0     ## course du stick
const SEUIL := 28.0     ## glissement à partir duquel une direction est choisie (moins de 3 mm : un doigt qui tremble)
const BOUTONS := {tir = [185.0, 141.0, 80.0], passe = [349.0, 111.0, 58.0], feinte = [314.0, 260.0, 58.0], combi = [168.0, 305.0, 58.0]} ## écart au bord droit, au bord bas, rayon
const NOMS := {tir = ["TIR", "CONTACT"], passe = ["PASSE", "CONTRE"], feinte = ["DUEL", "JOUEUR"], combi = ["COMBI", "SYSTÈME"]} ## en attaque, en défense
const JAUNE := Color("ffc53d")

var jeu: Node3D
var actif := false
var doigts := {}              ## par doigt : rôle, point de départ, position, geste déjà fait, appui en défense
var vise := Vector2.ZERO      ## coin choisi en glissant : x vers la droite du tireur, y vers le bas ; nul : l'aide choisit
var receveur := -1            ## coéquipier désigné tant que PASSE est appuyé
var touche := false           ## écran touché depuis la dernière image
var _frappe := 0              ## appui bref sur TIR : tenu quelques images, pour que la simulation le voie
var _plein := false           ## plein écran déjà demandé pendant un match en ligne
var _plongee := false         ## vue par les yeux du tireur à l'image précédente
var _gras: Font = load("res://assets/polices/BarlowCondensed-Bold.ttf")

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE

static func telephone() -> bool:
	return ["web_android", "web_ios", "android", "ios"].any(func(f): return OS.has_feature(f))

## Nom de la puce graphique. Un navigateur ne donne le vrai qu'à qui le demande par cette extension.
static func puce() -> String:
	if not OS.has_feature("web"): return RenderingServer.get_video_adapter_name()
	return str(JavaScriptBridge.eval("(function(){try{var g=document.getElementById('canvas').getContext('webgl2'),e=g.getExtension('WEBGL_debug_renderer_info');return String(g.getParameter(e?e.UNMASKED_RENDERER_WEBGL:g.RENDERER))}catch(e){return ''}})()", true))
## Puces d'entrée et de milieu de gamme, comme l'Adreno 618 du Pixel 4a. Un nom inconnu ou caché ne compte pas : le jeu mesurera.
static func puce_modeste(nom: String) -> bool:
	var r := RegEx.create_from_string("Adreno[^0-9]*(\\d{3})\\b").search(nom)
	if r != null: return int(r.get_string(1)) < 630
	return RegEx.create_from_string("Mali-(T\\d|4\\d\\d|G31|G51|G52|G57)|PowerVR (Rogue|SGX)").search(nom) != null

func centre(b: String) -> Vector2:
	return size - Vector2(BOUTONS[b][0], BOUTONS[b][1])
func centre_pause() -> Vector2:
	return Vector2(size.x - 107.0, 50.0)

func _en_jeu() -> bool:
	return actif and not jeu.pause and jeu.s.phase != Regles.Phase.MENU
func _dirige() -> bool: ## une personne joue : ni exhibition, ni ralenti, ni gros plan sur l'arbitre, ni passage sur le public
	return jeu.rejeu.is_empty() and not jeu.gros_plan and not jeu.real.tourne() and not (jeu.s.auto and jeu.s.entr.is_empty())

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed and not actif: jeu.passer_au_tactile(true)
		if e.pressed and jeu.ligne != null and not _plein: _plein = true; MenuTactile._plein_ecran() # venu par un lien : aucun bouton du menu n'a été touché
		if e.pressed and _en_jeu(): _poser(e.index, e.position)
		elif not e.pressed: _lever(e.index, e.canceled)
	elif e is InputEventScreenDrag and doigts.has(e.index):
		_glisser(e.index, e.position)
	elif actif and (e is InputEventKey or e is InputEventJoypadButton) and e.pressed:
		jeu.passer_au_tactile(false) # clavier ou manette : les boutons s'effacent

func _poser(i: int, ou: Vector2) -> void:
	if ou.distance_to(centre_pause()) < 56.0:
		oublier(); jeu.basculer_pause.call_deferred(); return
	touche = true
	if not _dirige(): return
	var d := {quoi = "", de = ou, a = ou, fait = false, loin = Vector2.ZERO, defense = jeu.s.poss != jeu.cmd.team}
	if jeu.immersif: d.quoi = "vue" # duel au tir : l'écran entier sert à viser
	else:
		var pres := 1.35 # un doigt un peu à côté compte quand même ; le bouton le plus proche l'emporte
		for b in BOUTONS:
			var k: float = ou.distance_to(centre(b)) / BOUTONS[b][2]
			if k < pres: pres = k; d.quoi = b
		if d.quoi == "" and ou.x < size.x * 0.5: d.quoi = "stick"
	if d.quoi == "" or d.quoi != "vue" and _doigt(d.quoi) != null: return
	doigts[i] = d
	var c: Commande = jeu.entree()
	match d.quoi:
		"tir": vise = Vector2.ZERO; _frappe = 4
		"combi": c.combi = true
		"passe": if d.defense: c.contre = true; d.fait = true
		"feinte": if d.defense: c.changer = true; d.fait = true

func _glisser(i: int, ou: Vector2) -> void:
	var d: Dictionary = doigts[i]
	d.a = ou
	var v: Vector2 = d.a - d.de
	match d.quoi:
		"stick": if v.length() > STICK: d.de = d.a - v.normalized() * STICK # le stick suit le pouce
		"tir", "vue": if v.length() > SEUIL: vise = v.normalized()
		"passe": if v.length() > maxf(1.5 * SEUIL, d.loin.length()): d.loin = v
		"feinte": if v.length() > SEUIL and not d.fait: d.fait = true; _demander("feinte", v) # part aussitôt : le côté est déjà choisi

func _lever(i: int, annule: bool) -> void:
	if not doigts.has(i): return
	var d: Dictionary = doigts[i]
	doigts.erase(i)
	if annule or d.fait or jeu.pause: return
	var v: Vector2 = d.a - d.de
	if d.quoi == "passe" and v.length() < 0.5 * d.loin.length(): _demander("passe", d.loin); jeu.entree().feinte = true # le doigt est revenu : le ballon aussi
	elif d.quoi in ["passe", "feinte"]: _demander(d.quoi, v if v.length() > SEUIL else Vector2.ZERO)

func _demander(quoi: String, v: Vector2) -> void:
	var c: Commande = jeu.entree()
	var r: Vector2 = v.normalized().rotated(-jeu._lacet())
	c.set(quoi, true); c.vers_x = r.x; c.vers_z = r.y

func _doigt(quoi: String) -> Variant:
	for d in doigts.values():
		if d.quoi == quoi: return d
	return null
func oublier() -> void:
	doigts.clear(); _frappe = 0; vise = Vector2.ZERO; receveur = -1

## Remplit la commande, comme Entrees.lire pour le clavier et les manettes.
func lire(c: Commande, lacet: float) -> void:
	if jeu.immersif != _plongee: # la vue change d'un coup : les doigts déjà posés repartent d'où ils sont
		_plongee = jeu.immersif; vise = Vector2.ZERO
		for d in doigts.values(): d.de = d.a; d.quoi = "vue" if _plongee else "stick" if d.a.x < size.x * 0.5 else ""
	var k = _doigt("stick")
	var v: Vector2 = (k.a - k.de) / STICK if k != null else Vector2.ZERO
	v = Vector2.ZERO if v.length() < 0.2 else v.limit_length()
	var r := v.rotated(-lacet)
	c.mx = r.x; c.mz = r.y; c.dribble = false; c.validera = false
	c.tir = _doigt("tir") != null or _frappe > 0
	_frappe = maxi(0, _frappe - 1)
	if c.arme:
		c.vise_auto = vise == Vector2.ZERO
		c.vise_h = 1.0 if c.vise_auto else vise.x * (1.0 if _plongee else _second_poteau(c))
		c.vise_v = clampf(0.5 - vise.y * 0.5, 0.0, 1.0)
		if not c.vise_auto and not _plongee: # du cercle au carré : une diagonale vaut un coin
			var m := maxf(absf(vise.x), absf(vise.y))
			c.vise_h = clampf(c.vise_h / m, -1.0, 1.0); c.vise_v = clampf(0.5 - vise.y / m * 0.5, 0.0, 1.0)
	receveur = -1
	k = _doigt("passe")
	if k != null and not k.fait and k.a.distance_to(k.de) > SEUIL and c.joueur >= 0 and jeu.s.b.porteur == c.joueur:
		var w: Vector2 = (k.a - k.de).normalized().rotated(-lacet)
		var q: Joueur = jeu.s.receveur_vise(jeu.s.p[c.joueur], w.x, w.y)
		receveur = q.id if q != null else -1

## +1 si le second poteau est à la droite du tireur, -1 s'il est à sa gauche. Même règle que la simulation au lâcher.
func _second_poteau(c: Commande) -> float:
	var q: Joueur = jeu.s.p[c.joueur]
	var d: float = jeu.s.dir[c.team]
	var cote := 1.0 if q.z > 0.4 else -1.0 if q.z < -0.4 else (1.0 if q.lefty else -1.0) * d
	return -cote * d

## Où ira le tir, dans le but : (hauteur, largeur). Même calcul que la simulation au lâcher.
func point_vise() -> Vector2:
	var c: Commande = jeu.cmd
	var q: Joueur = jeu.s.p[c.joueur]
	var cote := signf(_second_poteau(c) * jeu.s.dir[c.team] * c.vise_h)
	return Vector2(0.2 + c.vise_v * 1.55, absf(jeu.s.coin(q, cote)) * cote * absf(c.vise_h))

func maj() -> void:
	Input.emulate_mouse_from_touch = not _en_jeu() # dans les menus, le doigt vaut une souris ; en jeu, elle tirerait
	if not _en_jeu() and not doigts.is_empty(): oublier()
	visible = _en_jeu()
	if visible: queue_redraw()

func _draw() -> void:
	var p := centre_pause()
	_rond(p, 30.0, Color(0.06, 0.09, 0.15, 0.45), Color(1, 1, 1, 0.75), 2.0)
	for x in [-9.0, 4.0]: draw_rect(Rect2(p + Vector2(x, -11.0), Vector2(6, 22)), Color.WHITE)
	if not _dirige(): return
	var c: Commande = jeu.cmd
	if jeu.immersif: return
	var k = _doigt("stick")
	var o: Vector2 = k.de if k != null else Vector2(205.0, size.y - 190.0)
	_rond(o, STICK + 24.0, Color(0.06, 0.09, 0.15, 0.32 if k != null else 0.14), Color(1, 1, 1, 0.7 if k != null else 0.3), 2.0)
	_rond(k.a if k != null else o, 46.0, Color(0.85, 0.92, 1.0, 0.75 if k != null else 0.22), Color(1, 1, 1, 0.9 if k != null else 0.3), 2.0)
	var defense: bool = jeu.s.poss != c.team
	for b in BOUTONS:
		var d = _doigt(b)
		var m := centre(b); var r: float = BOUTONS[b][2]
		_rond(m, r, Color(Affichage.TURQ, 0.62) if d != null else Color(0.06, 0.09, 0.15, 0.42), Affichage.CLAIR if d != null or b == "tir" else Color(1, 1, 1, 0.75), 3.0 if b == "tir" else 2.0)
		if b == "tir" and c.arme: draw_arc(m, r + 8.0, -PI * 0.5, -PI * 0.5 + TAU * c.charge, 48, JAUNE, 6.0, true) # force
		var t: String = NOMS[b][int(defense)]
		var taille := 30 if b == "tir" and not defense else 23
		var l := _gras.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x
		var haut := -r - 14.0 if d != null else taille * 0.35 # sous le doigt, le nom passe au-dessus du bouton
		draw_string_outline(_gras, m + Vector2(-l * 0.5, haut), t, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 5, Color(0.04, 0.07, 0.12, 0.7))
		draw_string(_gras, m + Vector2(-l * 0.5, haut), t, HORIZONTAL_ALIGNMENT_LEFT, -1, taille)
		if d != null and not d.defense and b != "combi" and (d.a - d.de).length() > SEUIL:
			var u: Vector2 = (d.a - d.de).normalized()
			var q := m + u * (r + 34.0); var n := u.orthogonal() * 17.0
			draw_colored_polygon(PackedVector2Array([q + u * 20.0, q - u * 10.0 + n, q - u * 10.0 - n]), JAUNE)
	if c.arme and vise != Vector2.ZERO: _petit_but(Rect2(size.x - 292.0, 128.0, 180.0, 120.0))

## Le but vu par le tireur, et le coin choisi.
func _petit_but(r: Rect2) -> void:
	draw_rect(r.grow(12.0), Color(0.06, 0.09, 0.15, 0.6))
	draw_polyline(PackedVector2Array([r.position + Vector2(0, r.size.y), r.position, r.position + Vector2(r.size.x, 0), r.end]), Color.WHITE, 6.0, true)
	var w := vise / maxf(absf(vise.x), absf(vise.y))
	_rond(r.get_center() + w * (r.size * 0.5 - Vector2(20, 20)), 12.0, JAUNE, Color.WHITE, 2.0)

func _rond(m: Vector2, r: float, fond: Color, bord: Color, l: float) -> void:
	draw_circle(m, r, fond, true, -1.0, true); draw_arc(m, r, 0.0, TAU, 64, bord, l, true)
