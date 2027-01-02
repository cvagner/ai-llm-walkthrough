class_name Entrees
## Clavier, souris et manettes. Les touches sont repérées par leur position : ZQSD sur un clavier AZERTY, WASD sur un QWERTY.
## Quatre actions suffisent, les mêmes en attaque et en défense : tir / contact, passe / contre, duel / changer de joueur, combinaison / système.
## Chaque action existe en quatre jeux : "" (tous les appareils, un seul joueur), "c_" (clavier et souris), "a_" et "b_" (première et seconde manette).

const CLAVIER := {
	haut = [KEY_W, KEY_UP], bas = [KEY_S, KEY_DOWN], gauche = [KEY_A, KEY_LEFT], droite = [KEY_D, KEY_RIGHT],
	tir = [KEY_J], passe = [KEY_K, KEY_SPACE], feinte = [KEY_L, KEY_H], combi = [KEY_SEMICOLON, KEY_M],
	dribble = [KEY_SHIFT], kungfu = [KEY_G], changer = [KEY_F], espagnole = [KEY_E], yago = [KEY_Y], croise = [KEY_R], systeme = [KEY_V], temps_mort = [KEY_B],
}
const SOURIS := {tir = MOUSE_BUTTON_LEFT, passe = MOUSE_BUTTON_RIGHT}
const MANETTE := {
	tir = JOY_BUTTON_X, passe = JOY_BUTTON_A, feinte = JOY_BUTTON_B, combi = JOY_BUTTON_Y, kungfu = JOY_BUTTON_RIGHT_STICK,
	espagnole = JOY_BUTTON_DPAD_UP, yago = JOY_BUTTON_DPAD_RIGHT, croise = JOY_BUTTON_DPAD_LEFT, systeme = JOY_BUTTON_DPAD_DOWN,
	geste_moins = JOY_BUTTON_LEFT_SHOULDER, geste_plus = JOY_BUTTON_RIGHT_SHOULDER,
}
const AXES := [["gauche", JOY_AXIS_LEFT_X, -1.0], ["droite", JOY_AXIS_LEFT_X, 1.0], ["haut", JOY_AXIS_LEFT_Y, -1.0], ["bas", JOY_AXIS_LEFT_Y, 1.0], ["dribble", JOY_AXIS_TRIGGER_RIGHT, 1.0]]
## Actions communes à tous.
const COMMUNES := {camera = [KEY_C], pause = [KEY_ESCAPE, KEY_P], ralenti = [KEY_T], plein_ecran = [KEY_F11], mesures = [KEY_F3], son = [KEY_N], video = [KEY_I]}
const COMMUNES_MANETTE := {camera = JOY_BUTTON_BACK, pause = JOY_BUTTON_START}

static var manettes: Array[int] = [] ## numéros des manettes branchées, dans l'ordre

static func declarer() -> void:
	for a in COMMUNES:
		_action(a)
		for k in COMMUNES[a]:
			_touche(a, k)
	for a in COMMUNES_MANETTE:
		_bouton(a, COMMUNES_MANETTE[a], -1)
	for s in ["", "c_", "a_", "b_"]:
		for t in [CLAVIER, MANETTE]:
			for a in t:
				_action(s + a)
	for s in ["", "c_"]:
		for a in CLAVIER:
			for k in CLAVIER[a]:
				_touche(s + a, k)
		for a in SOURIS:
			var e := InputEventMouseButton.new()
			e.button_index = SOURIS[a]; e.device = -1
			InputMap.action_add_event(s + a, e)
	_manette("", -1)
	recenser()

## Rattache les jeux "a_" et "b_" aux manettes branchées, à l'ouverture et à chaque branchement.
static func recenser() -> void:
	manettes.assign(Input.get_connected_joypads())
	rattacher()
static func rattacher() -> void:
	for i in 2:
		var s: String = ["a_", "b_"][i]
		for a in MANETTE:
			InputMap.action_erase_events(s + a)
		for x in AXES:
			InputMap.action_erase_events(s + x[0])
		if i < manettes.size():
			_manette(s, manettes[i])

static func _manette(s: String, appareil: int) -> void:
	for a in MANETTE:
		_bouton(s + a, MANETTE[a], appareil)
	for x in AXES:
		var e := InputEventJoypadMotion.new()
		e.axis = x[1]; e.axis_value = x[2]; e.device = appareil
		InputMap.action_add_event(s + x[0], e)
static func _touche(a: String, k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k; e.device = -1
	InputMap.action_add_event(a, e)
static func _bouton(a: String, b: JoyButton, appareil: int) -> void:
	_action(a)
	var e := InputEventJoypadButton.new()
	e.button_index = b; e.device = appareil
	InputMap.action_add_event(a, e)
static func _action(a: String) -> void:
	if not InputMap.has_action(a):
		InputMap.add_action(a, 0.25)

## Numéro de la manette lue par une personne, -1 s'il n'y en a pas.
static func manette_de(source: String) -> int:
	var i := 1 if source == "b_" else 0
	return manettes[i] if source != "c_" and i < manettes.size() else -1

## Remplit la commande d'une personne. lacet : rotation de la caméra autour de la verticale.
static func lire(c: Commande, lacet: float, dt := 1.0 / 60.0) -> void:
	var s := c.source
	var v := Input.get_vector(s + "gauche", s + "droite", s + "haut", s + "bas", 0.2) # repère de l'écran : x vers la droite, y vers le bas
	var r := v.rotated(-lacet)
	c.mx = r.x; c.mz = r.y
	c.tir = Input.is_action_pressed(s + "tir"); c.dribble = Input.is_action_pressed(s + "dribble")
	c.validera = true
	if c.mire > 0:
		_viser(c, s, dt)
		if Input.is_action_just_pressed(s + "tir"): c.valide = true
	else: c.mire_elan = -1.0
	if c.arme and c.mire == 0: # pendant l'armé, la direction sert à viser
		var m := manette_de(s)
		var j := Vector2(Input.get_joy_axis(m, JOY_AXIS_RIGHT_X), Input.get_joy_axis(m, JOY_AXIS_RIGHT_Y)) if m >= 0 else Vector2.ZERO
		var w := j if j.length() > 0.25 else v
		c.vise_auto = w.length() < 0.25
		c.vise_h = 1.0 if c.vise_auto else w.x
		c.vise_v = clampf(0.5 - w.y * 0.5, 0.0, 1.0)
	if Input.is_action_just_pressed(s + "passe"):
		c.passe = true; c.contre = true
	for a in ["feinte", "kungfu", "changer", "systeme", "temps_mort", "combi"]:
		if Input.is_action_just_pressed(s + a):
			c.set(a, true)
	for i in 3:
		if Input.is_action_just_pressed(s + ["espagnole", "yago", "croise"][i]): c.combinaison = i
	var dg := int(Input.is_action_just_pressed(s + "geste_plus")) - int(Input.is_action_just_pressed(s + "geste_moins"))
	if dg != 0:
		c.geste = wrapi(c.geste + 1 + dg, 0, 10) - 1

## Duel au tir. Les flèches déplacent la mire, qui reste où on la laisse ; le stick la pose directement, comme un manche. vise_h et vise_v vont alors d'un bord à l'autre du but.
static func _viser(c: Commande, s: String, dt: float) -> void:
	var k := Vector2(Input.get_action_strength(s + "droite") - Input.get_action_strength(s + "gauche"), Input.get_action_strength(s + "bas") - Input.get_action_strength(s + "haut"))
	if c.mire_elan < 0.0:
		c.mire_elan = 0.0; c.vise_h = 0.0; c.vise_v = 0.5; c.vise_auto = true; c.mire_de = k if c.mire == 2 else Vector2.ZERO
	if c.mire_de != Vector2.ZERO:
		if k.distance_to(c.mire_de) < 0.35: return
		c.mire_de = Vector2.ZERO
	var m := manette_de(s); var w := k if c.mire == 3 else Vector2.ZERO
	if m >= 0:
		for a: Array in [[JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y], [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]]:
			var j := Vector2(Input.get_joy_axis(m, a[0]), Input.get_joy_axis(m, a[1]))
			if j.length() > 0.25: w = j
	if w.length() > 0.25: # du cercle au carré : une diagonale vaut un coin
		w = (w * w.length() / maxf(absf(w.x), absf(w.y))).clamp(-Vector2.ONE, Vector2.ONE)
		var f := 1.0 - exp(-dt * 20.0)
		c.vise_h = lerpf(c.vise_h, w.x, f); c.vise_v = lerpf(c.vise_v, 0.5 - w.y * 0.5, f)
	elif k != Vector2.ZERO and c.mire != 3:
		c.mire_elan = minf(1.0, c.mire_elan + dt / 0.22)
		var pas := lerpf(1.6, 5.0, c.mire_elan) * dt # une touche effleurée règle au plus près ; tenue, elle va au poteau en un quart de seconde
		c.vise_h = clampf(c.vise_h + signf(k.x) * pas, -1.0, 1.0); c.vise_v = clampf(c.vise_v - signf(k.y) * pas * 0.5, 0.0, 1.0)
	else:
		c.mire_elan = 0.0; return
	c.vise_auto = false
