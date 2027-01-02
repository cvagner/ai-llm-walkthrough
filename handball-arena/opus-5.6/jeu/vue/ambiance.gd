class_name Ambiance extends RefCounted
## Humeur de la salle : lit les événements du match et dit au public quand se lever, applaudir ou gronder. Sert à l'image (Salle) et au son (Son).
## Ne modifie jamais la simulation. Camp 0 : Hérons, à domicile ; camp 1 : Atlas.

var debout := [0.0, 0.0]      ## part du camp qui se lève, 0 à 1
var claque := [0.0, 0.0]      ## part du camp qui applaudit
var tension := 0.0            ## 0 calme, 1 action décisive
var gronde := 0.0             ## réprobation du public
var tambour := false          ## le kop accompagne l'attaque des Hérons
var tambour_t := 0.0          ## temps écoulé depuis le premier coup
const COUP := 0.5             ## s entre deux coups (120 à la minute)
var neufs: Array = []         ## événements lus à cette image, pour le son
var _lu := 0
var _d := [0.0, 0.0]
var _c := [0.0, 0.0]
var _part := [0.0, 0.0] ## part du camp que l'action en cours fait applaudir
var _g := 0.0
var _pic := 0.0
var _repos := 6.0

func cadence() -> float:
	return fposmod(tambour_t / COUP, 1.0) if tambour else -1.0

## Ce que voit et entend le public à cet instant : noté pour la vidéo à partager (Partage), puis remis en place.
func etat() -> Array:
	return [debout[0], debout[1], claque[0], claque[1], tension, gronde, tambour, tambour_t]
func remettre(e: Array) -> void:
	debout = [e[0], e[1]]; claque = [e[2], e[3]]; tension = e[4]; gronde = e[5]; tambour = e[6]; tambour_t = e[7]

func oublier() -> void:
	_lu = 0; neufs.clear(); _d = [0.0, 0.0]; _c = [0.0, 0.0]; _g = 0.0; _pic = 0.0; tambour = false; _repos = 6.0

func _reagir(e: Dictionary) -> void:
	var k: int = e.team
	match String(e.c):
		"but": _d[k] = 5.0 if k == 0 else 4.0; _applaudir(k, 0.92, 5.0); _pic = 1.0; tambour = false; _repos = 9.0
		"arret": _applaudir(k, 0.75, 2.2); _pic = 0.8
		"contre": _applaudir(k, 0.55, 1.6); _pic = 0.7
		"poteau", "poteau-rentrant": _pic = 0.9
		"interception", "ballon-vole": _applaudir(k, 0.42, 1.2); _pic = maxf(_pic, 0.6)
		"percee", "tir-voie-libre": _pic = maxf(_pic, 0.75)
		"2min", "disqualification":
			_applaudir(1 - k, 0.5, 1.8)
			if k == 0: _g = 4.0
		"avertissement-passif": _applaudir(1 - k, 0.35, 2.0) # les supporters de l'équipe qui défend l'encouragent
		"jeu-passif":
			_applaudir(1 - k, 0.6, 2.2)
			if k == 0: _g = 2.2
		"zone", "faute-tireur":
			if k == 0: _g = 2.2
		"mi-temps", "fin": _applaudir(0, 0.9, 6.0); _applaudir(1, 0.9, 6.0); tambour = false; _repos = 20.0
	if String(e.c).begins_with("tir:"): _pic = maxf(_pic, 0.7)

## Fait applaudir une part du camp pendant un temps ; un geste plus modeste ne coupe pas une ovation en cours.
func _applaudir(k: int, part: float, duree: float) -> void:
	_part[k] = maxf(part, _part[k] if _c[k] > 0.0 else 0.0); _c[k] = maxf(_c[k], duree)

## La caméra passe sur ce camp (Realisation) : il reste debout et applaudit tant qu'elle le demande, puis se rassoit comme d'habitude.
func tenir(k: int) -> void:
	_d[k] = maxf(_d[k], 0.3); _applaudir(k, 0.75, 0.3)

func maj(dt: float, s: Regles, vivant: bool) -> void:
	neufs.clear()
	if s.ev_n < _lu:
		oublier()
	if s.ev_n > _lu:
		neufs = s.ev.slice(maxi(0, s.ev.size() - (s.ev_n - _lu))); _lu = s.ev_n
		for e in neufs:
			if s.t - float(e.t) < 1.0: _reagir(e)
	if dt <= 0.0:
		return
	var fond := 0.12
	if vivant and s.phase == Regles.Phase.JEU and s.poss >= 0:
		var u: float = 20.0 - s.dir[s.poss] * s.b.x
		fond = lerpf(0.42, 0.16, clampf((u - 7.0) / 9.0, 0.0, 1.0))
		if s.passif: fond += 0.15
		if absi(s.score[0] - s.score[1]) <= 1 and s.half == 1 and s.clock > s.half_len * 0.8: fond += 0.25 # fin de match serrée
	_pic = maxf(0.0, _pic - dt * 0.55)
	tension += (maxf(fond, _pic) - tension) * (1.0 - exp(-dt * (5.0 if _pic > tension else 1.2)))
	_g = maxf(0.0, _g - dt); gronde = move_toward(gronde, 1.0 if _g > 0.0 else 0.0, dt * (2.0 if _g > 0.0 else 0.7))
	# tambour : pendant les attaques placées des Hérons, une dizaine de secondes, puis une pause
	_repos -= dt
	if tambour:
		tambour_t += dt
		if tambour_t > 11.9 or s.phase == Regles.Phase.MENU: tambour = false; _repos = 22.0
	elif _repos <= 0.0 and vivant and s.entr.is_empty() and s.phase == Regles.Phase.JEU and s.poss == 0 and s.tm[0].st == Regles.PLACE:
		tambour = true; tambour_t = 0.0
	for k in 2:
		_d[k] = maxf(0.0, _d[k] - dt); _c[k] = maxf(0.0, _c[k] - dt)
		debout[k] = move_toward(debout[k], 1.0 if _d[k] > 0.0 else 0.0, dt * (0.95 if _d[k] > 0.0 else 0.3)) # ils se lèvent en une seconde et se rassoient en trois, chacun à son tour
		var but_c: float = _part[k] if _c[k] > 0.0 else 0.22 if tambour and k == 0 else 0.0
		claque[k] = move_toward(claque[k], but_c, dt * (0.9 if but_c > claque[k] else 0.22)) # les applaudissements gagnent le camp, puis s'éteignent en trois ou quatre secondes
