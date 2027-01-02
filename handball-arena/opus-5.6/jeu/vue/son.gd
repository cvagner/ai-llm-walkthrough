class_name Son extends Node
## Sons du match. Lit la simulation et l'humeur de la salle (Ambiance), n'écrit rien dans le jeu ; ses tirages ne passent pas par ceux de la simulation.

const DOS := "res://assets/sons/%s.ogg"
const VARIANTES := {rebond = 4, main = 3, tir = 3, parade = 3, poteau = 4, filet = 2, crissement = 5, but = 2, oh = 3}
const NIVEAUX := ["Coupé", "Doux", "Fort"]

var niveau := 2: ## 0 coupé, 1 doux, 2 fort
	set(n):
		niveau = clampi(n, 0, 2)
		AudioServer.set_bus_mute(0, niveau == 0); AudioServer.set_bus_volume_db(0, [-60.0, -13.0, -2.0][niveau])
var temoin := Callable()      ## prévenu de chaque son joué (Partage)
var joues := {}               ## nombre de déclenchements par son : sert aux contrôles
var fonds := {}               ## boucles du public
var _flux := {}
var _voix: Array[AudioStreamPlayer3D] = []
var _tour := 0
var _file := []               ## [délai, nom, volume, hauteur, position]
var _sifflet := 0.0           ## délai avant de pouvoir siffler de nouveau
var _etat := 0
var femmes := false           ## voix des annonces
var _poteau_t := 9.0          ## temps depuis le dernier poteau
var _v := PackedVector2Array()
var _a := PackedFloat32Array()
var _dur := PackedByteArray()

func _ready() -> void:
	for n in ["sifflet_court", "sifflet_long", "corne", "bravo"]:
		_flux[n] = load(DOS % n)
	for n in VARIANTES:
		for i in VARIANTES[n]:
			_flux["%s_%d" % [n, i]] = load(DOS % ("%s_%d" % [n, i]))
	annonceurs(femmes)
	for n in ["murmure", "pression", "applaudissements", "gronde", "tambours"]:
		var st: AudioStreamOggVorbis = load(DOS % n)
		st.loop = true
		var j := AudioStreamPlayer.new()
		j.stream = st; j.volume_linear = 0.0
		add_child(j)
		fonds[n] = j
	for i in 16:
		var j := AudioStreamPlayer3D.new() # placé dans la salle : la caméra décide de la gauche et de la droite, pas du volume
		j.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED; j.attenuation_filter_cutoff_hz = 20500.0; j.panning_strength = 0.8; j.max_distance = 0.0
		add_child(j)
		_voix.append(j)
	_v.resize(16); _a.resize(16); _dur.resize(16)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, lim)
	niveau = niveau
	_decoder(_flux.values() + fonds.values().map(func(j): return j.stream))

## Voix des annonces criées : une par équipe, d'homme ou de femme.
func annonceurs(f: bool) -> void:
	femmes = f; var l := []
	for c in Combinaisons.LISTE:
		if not c.has("cri"): continue
		for i in 2: _flux["cri_%s_%d" % [c.k, i]] = load(DOS % ("cri_%s%s_%d" % ["f_" if f else "", c.k, i])); l.append(_flux["cri_%s_%d" % [c.k, i]])
	if is_node_ready(): _decoder(l)
func _decoder(l: Array) -> void:
	if OS.has_feature("web"): # le navigateur décode un son à sa première lecture : 30 à 45 ms d'à-coup en plein jeu. Autant le faire au chargement (0,3 s)
		for x: AudioStream in l:
			if not AudioServer.is_stream_registered_as_sample(x): AudioServer.register_stream_as_sample(x)

func _exit_tree() -> void:
	for j in _voix + fonds.values():
		j.stop(); j.stream = null
	_flux.clear()
	if AudioServer.get_bus_effect_count(0) > 0: AudioServer.remove_bus_effect(0, 0)

## Joue un son tout de suite, ou après un délai.
func jouer(nom: String, volume: float, pos := Vector3.ZERO, hauteur := 1.0, delai := 0.0) -> void:
	if delai > 0.0:
		_file.append([delai, nom, volume, hauteur, pos])
		return
	joues[nom] = joues.get(nom, 0) + 1
	var n := nom
	if VARIANTES.has(nom): n = "%s_%d" % [nom, randi() % int(VARIANTES[nom])]
	hauteur *= randf_range(0.97, 1.03)
	if temoin.is_valid(): temoin.call(n, volume, hauteur, pos)
	if niveau > 0: emettre(n, volume, hauteur, pos)
## Un enregistrement précis, sur une voix libre.
func emettre(n: String, volume: float, hauteur: float, pos: Vector3) -> void:
	var j := _voix[_tour]
	for k in _voix.size(): # une voix libre de préférence, sinon la plus ancienne
		var l := _voix[(_tour + k) % _voix.size()]
		if not l.playing:
			j = l; break
	_tour = (_voix.find(j) + 1) % _voix.size()
	j.stream = _flux[n]; j.volume_linear = volume; j.pitch_scale = hauteur; j.position = pos
	j.play()

func siffler(long := false, volume := 0.34) -> void:
	if _sifflet > 0.0:
		return
	_sifflet = 0.5
	jouer("sifflet_long" if long else "sifflet_court", volume, Vector3(0, 1.7, 0))

## Événements brefs de la simulation, à chaque pas.
func entendre(code: String, s: Regles) -> void:
	var p := Vector3(s.b.x, s.b.y, s.b.z)
	match code:
		"rebond": jouer("rebond", clampf(0.10 + absf(s.b.vy) * 0.045, 0.12, 0.42), p)
		"rebond-dribble": jouer("rebond", 0.30, p)

func _evenement(e: Dictionary, s: Regles) -> void:
	var c: String = e.c
	var p := Vector3(s.b.x, s.b.y, s.b.z)
	if c in ["reprise:jf", "reprise:7m", "reprise:touche"]: siffler()
	if c.begins_with("combinaison:") and s.cri.has("j"): # le demi-centre annonce, chaque équipe a sa voix
		var j: Joueur = s.p[s.cri.j]
		jouer("cri_%s_%d" % [s.cri.k, s.cri.team], 0.62, Vector3(j.x, 1.7, j.z))
	match c:
		"sifflet": siffler()
		"passe", "passe-kung-fu": jouer("main", 0.10, p, 1.25)
		"reception", "ramasse", "ramasse-arret", "interception", "ballon-vole": jouer("main", 0.30, p)
		"arret": jouer("parade", 0.62, p); jouer("oh" if e.team == 1 else "bravo", 0.42, p, 1.0, 0.12)
		"contre": jouer("parade", 0.55, p, 1.12); jouer("oh" if e.team == 1 else "bravo", 0.30, p, 1.0, 0.1)
		"poteau": jouer("poteau", clampf(0.45 + e.a * 0.022, 0.5, 1.0), p); jouer("oh", 0.55, p, 1.0, 0.12)
		"poteau-rentrant": _poteau_t = 0.0; jouer("poteau", clampf(0.45 + e.a * 0.022, 0.5, 1.0), p) # le même claquement, puis le filet et le but
		"but":
			jouer("filet", 0.62, p, 1.0, 0.09 if _poteau_t == 0.0 else 0.0); _sifflet = 0.0
			jouer("sifflet_court", 0.32, Vector3(p.x, 1.7, 0), 1.0, 0.30); jouer("sifflet_court", 0.32, Vector3(p.x, 1.7, 0), 1.0, 0.62); _sifflet = 1.4
			jouer("but", 0.78 if e.team == 0 else 0.30, Vector3(-20 if e.team == 0 else 20, 4, 0), 1.0, 0.05)
			if e.team == 1: jouer("oh", 0.34, Vector3(-10, 4, 0), 0.94, 0.15)
		"arret-temps": # règle 2.9 : trois coups brefs
			for k in 3: jouer("sifflet_court", 0.36, Vector3(0, 1.7, 0), 1.0, 0.30 * k)
			_sifflet = 1.2
		"mi-temps", "fin": jouer("corne", 0.50); _sifflet = 0.0; siffler(true, 0.38); jouer("sifflet_long", 0.38, Vector3(0, 1.7, 0), 1.0, 1.3)
		"temps-mort": jouer("corne", 0.42)
		"chute": # un corps sur le parquet, et la salle qui réagit
			var q: Joueur = s.p[e.a]
			jouer("rebond", 0.42, Vector3(q.x, 0.2, q.z), 0.55, Chocs.SOL[q.ch_type]); jouer("oh", 0.24, Vector3(q.x, 4, q.z), 0.97, 0.25)

func maj(dt: float, s: Regles, a: Ambiance, vivant: bool) -> void:
	_sifflet = maxf(0.0, _sifflet - dt); _poteau_t += dt
	for e in a.neufs:
		if s.t - float(e.t) < 0.5: _evenement(e, s)
	for i in range(_file.size() - 1, -1, -1):
		_file[i][0] -= dt
		if _file[i][0] <= 0.0:
			var f: Array = _file[i]
			_file.remove_at(i); jouer(f[1], f[2], f[4], f[3])
	if vivant and dt > 0.0:
		if s.b.etat == Regles.B_VOL and _etat == Regles.B_TENU and s.b.kind == Regles.K_TIR:
			jouer("tir", 0.50, Vector3(s.b.x, s.b.y, s.b.z))
		_etat = s.b.etat
		for i in 16: # semelles : au départ d'une accélération ou d'un freinage franc, une fois sur quatorze
			var q: Joueur = s.p[i]
			var v := Vector2(q.vx, q.vz)
			_a[i] += ((v - _v[i]).length() / dt - _a[i]) * minf(1.0, dt / 0.12); _v[i] = v
			var dur := q.y < 0.02 and not q.off and _a[i] > (7.0 if _dur[i] else 10.5)
			if dur and not _dur[i] and randf() < 0.07: jouer("crissement", randf_range(0.05, 0.13), Vector3(q.x, 0, q.z), randf_range(0.92, 1.12))
			_dur[i] = 1 if dur else 0
	if s.phase == Regles.Phase.MENU: # au menu principal, silence
		_taire()
		return
	foule(dt, a, vivant)
## Le public ; à la pause, le tambour se tait avec les mains du kop et le reste baisse.
func foule(dt: float, a: Ambiance, vivant: bool) -> void:
	var menu := dt <= 0.0 # pause, fin du match : les applaudissements retombent, il reste un murmure
	fonds.tambours.stream_paused = dt <= 0.0
	var t := a.tension
	_fond("murmure", 0.10 if menu else 0.24 + 0.16 * t, dt)
	_fond("pression", 0.0 if menu else 0.36 * t * t, dt)
	_fond("applaudissements", 0.0 if menu else 0.42 * maxf(a.claque[0] if not a.tambour else 0.0, a.claque[1] * 0.5), dt)
	_fond("gronde", 0.0 if menu else 0.40 * a.gronde, dt)
	if dt > 0.0: _fond("tambours", 0.40 if a.tambour and vivant else 0.0, dt)

## Retour au menu : tout s'éteint en un quart de seconde, sans claquement.
func _taire() -> void:
	_file.clear()
	for j in _voix + fonds.values():
		if not j.playing: continue
		j.volume_linear = move_toward(j.volume_linear, 0.0, 0.05)
		if j.volume_linear <= 0.001 or j.stream_paused:
			j.stream_paused = false; j.stop()

func _fond(n: String, but: float, dt: float) -> void:
	var j: AudioStreamPlayer = fonds[n]
	if but > 0.004 and not j.playing:
		j.volume_linear = 0.0 if n != "tambours" else but; j.play()
	j.volume_linear = move_toward(j.volume_linear, but, maxf(dt, 0.004) * (1.6 if but > j.volume_linear else 0.55))
	if j.playing and but <= 0.004 and j.volume_linear <= 0.004:
		j.stop()
