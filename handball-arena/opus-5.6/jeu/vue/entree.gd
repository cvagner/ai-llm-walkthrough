class_name EntreeEquipes extends Node
## Entrée des équipes avant le premier match lancé depuis l'ouverture du jeu. Chaque équipe, dans sa moitié, forme un rang dans la longueur du terrain, le premier arrivé près de la ligne médiane ;
## chaque arrivant longe le rang et salue de la main tous ceux qui y sont : le poing contre le poing, ou la paume bien haut contre la paume. Ils saluent les deux côtés de la salle, se croisent en file et font de même avec chaque adversaire,
## puis rejoignent en trottinant leur place d'engagement.
## Affichage seul : la simulation attend son premier pas et n'en sait rien. Tout se déduit de la graine du match : deux appareils voient la même entrée.
## Repère : x vers la droite, z vers la caméra du match ; u : distance à la ligne médiane, dans sa propre moitié.

const I = preload("res://vue/instantane.gd")
const DT := Regles.DT
## Ordre dans la file, par poste : le gardien d'abord, il a le plus long chemin à faire ensuite ; les autres, dans l'ordre qui fait le moins se croiser les retours.
const FILE := [Terrain.GB, Terrain.ALG, Terrain.ARG, Terrain.DC, Terrain.ARD, Terrain.ALD, Terrain.PVT]
const TETE := 1.9          ## du premier du rang à la ligne médiane (m)
const ECART := 1.0         ## entre deux joueurs du rang
const RANG_Z := 1.2
const COULOIR := 0.97      ## des épaules du rang à celui qui le longe
const CADENCE := 0.66      ## s entre deux arrivées
const PREMIER := 0.6       ## s avant que le premier soit à sa place
const AXE := 1.3           ## le croisement : z de la ligne où les mains se touchent
const VOIE := 0.52         ## de cette ligne à chaque file, au plus : moins quand les épaules sont étroites et les bras courts
const CROISE := 2.0        ## m/s, chacun de son côté, en moyenne
const FILE_ECART := 1.45   ## entre deux joueurs d'une file, en moyenne : de quoi passer du poing à la paume entre deux adversaires
const SUITE := 0.85         ## s : au-dessous, la main reste levée d'une tape à la suivante
const PORTEE := 0.97       ## paume levée : part de la longueur du bras entre l'épaule et le poignet, au plus (coude à 150 degrés)
const LATERAL := 4.6       ## m/s² au plus dans un virage
const GARDE := 0.35        ## s : l'appui qui a lancé le match n'abrège pas l'entrée

var jeu: Node3D
var permise := false       ## le jeu lancé normalement ; un script de contrôle la demande
var imposee := false       ## à chaque match, même avec une graine fixée : pour un script de contrôle
var premier := true        ## aucun match encore depuis l'ouverture du jeu
var plan: Plan             ## nul : pas d'entrée en cours
var t := 0.0               ## s depuis le début
var _k := -1               ## pas affiché
var _bras := [[], []]      ## bras menés à ce pas et au suivant, par joueur
var _tapes: Array = []     ## [instant, place] de chaque tape à faire entendre
var _fin := false          ## abrégée : à l'image suivante
var _coupe := false        ## la vue vient de sauter
var _plan_vu := -1
var _tenus: Array[Callable] = [] ## appuis qui l'ont abrégée, encore tenus : ils ne commandent rien dans le match

# ---------- dans le jeu
func brancher(j: Node3D) -> void:
	jeu = j; permise = get_tree().current_scene == j
func tourne() -> bool:
	return plan != null and jeu.s.phase != Regles.Phase.MENU
## Un match commence. L'entrée n'a lieu qu'au premier (voulue) ; un script qui fixe la graine veut le jeu tout de suite, sauf s'il la demande. Vrai si elle a lieu.
func lancer(graine: int, hasard: int, voulue: bool) -> bool:
	premier = false
	if not permise or not imposee and (graine >= 0 or not voulue): return false
	var s: Simulation = jeu.s
	jeu.ballon.position = Vector3(s.b.x, s.b.y, s.b.z); jeu._camera(0.0, true) # la caméra du match attend déjà au centre : le retour la rejoint
	plan = prevoir(s, hasard, jeu.gens); t = 0.0; _k = -1; _fin = false; _coupe = true; _plan_vu = -1; _tenus.clear(); _tapes.clear()
	for i in 14: for x: Tape in plan.tapes[i]: if i < x.vers: _tapes.append([x.t, x.ou])
	_tapes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_poser()
	for n in 3: _animer(0.1) # ils courent déjà à la première image
	jeu.ui.annoncer("Entrée des équipes — %s pour l'abréger" % ("touchez l'écran" if jeu.tactile.actif else "une touche"))
	return true
## Nouveau match, entraînement : rien ne reste d'une entrée interrompue.
func oublier() -> void:
	plan = null; _fin = false; _tenus.clear()
	for g: Personnage in jeu.gens: _lacher(g)
func _lacher(g: Personnage) -> void:
	if g.accueil.is_empty() and g.visage.impose.is_empty(): return
	for c: String in g.accueil: g._serrer(c, 0.0)
	g.accueil = {}; g.visage.impose = {}
func avancer(dt: float) -> void:
	var l: PartieEnLigne = jeu.ligne
	t += dt
	var ailleurs: bool = l != null and (l.ses_rejeux - l.rejeux) & 0xff in range(1, 128) and plan.duree() - t > 0.4 # l'autre personne l'a abrégée ; s'il ne reste presque rien, elle va à son terme
	if _fin or ailleurs: _conclure(true)
	elif t >= plan.duree(): _conclure(false)
	else: _poser(); _ambiance(dt)
func _conclure(net: bool) -> void:
	if jeu.ligne != null: jeu.ligne.rejeux += 1 # même compteur que les ralentis : l'autre machine finit aussi la sienne
	plan = null; _fin = false
	for g: Personnage in jeu.gens: _lacher(g)
	jeu.avant = I.prendre(jeu.s); jeu.apres = jeu.avant; jeu.acc = 0.0
	if not net: return
	for n in 3: _animer(0.1)
	_coupe = true; jeu._camera(0.0, true)
func _animer(dt: float) -> void:
	var g: PackedFloat32Array = jeu.apres
	for i in I.JOUEURS: jeu.gens[i].maj(jeu.avant, g, i * I.N, 1.0, dt, Vector3(g[I.BALLON], g[I.BALLON + 1], g[I.BALLON + 2]))
## Donne à l'affichage les deux instantanés qui encadrent t, et les bras à mener.
func _poser() -> void:
	var k := mini(int(t / DT), plan.n - 2)
	if k != _k:
		jeu.avant = jeu.apres if k == _k + 1 and _k >= 0 else photo(plan, k, _bras[0])
		if k == _k + 1 and _k >= 0: _bras[0] = _bras[1]
		_bras[1] = []; jeu.apres = photo(plan, k + 1, _bras[1]); _k = k
	jeu.acc = clampf(t - k * DT, 0.0, DT); var a: float = jeu.acc / DT
	for i in 14:
		var g: Personnage = jeu.gens[i]; var b0: Dictionary = _bras[0][i]; var b1: Dictionary = _bras[1][i]; var r := {}
		for c: String in ["L ", "R "]:
			if not b0.has(c) and not b1.has(c): continue
			var b: Array = b1[c] if b1.has(c) else b0[c]; var o: Vector3 = b[2]; var v: Vector3 = b[4]
			r[c] = [lerpf(b0[c][0] if b0.has(c) else 0.0, b1[c][0] if b1.has(c) else 0.0, a), Vector3(-o.z, o.y, o.x), b[3], Vector3(-v.z, v.y, v.x)] # du repère du joueur à celui du squelette
		g.accueil = r
		var j := _gaiete(plan, i, t)
		g.visage.impose = {"joie": j, "clin": g.visage.cligner(t)} if j > 0.01 else {}
## Un sourire pour celui dont on tape la main, et pour le public : plus ou moins franc selon les gens.
static func _gaiete(p: Plan, i: int, x: float) -> float:
	var s: Dictionary = p.saluts[i]; var j := 0.0
	for a: Tape in p.tapes[i]: j = maxf(j, smoothstep(a.t - 0.6, a.t - 0.1, x) * (1.0 - smoothstep(a.t + 0.3, a.t + 1.0, x)))
	return maxf(j, smoothstep(s.a, s.a + 0.5, x) * (1.0 - smoothstep(s.c, s.c + 0.8, x))) * lerpf(0.2, 0.75, s.h)
func _ambiance(dt: float) -> void:
	var salle: Ambiance = jeu.ambiance; var dernier := -1.0
	for c in 2: # la salle applaudit dès l'entrée, se lève au salut, puis se rassoit
		if t > plan.j.salut - 0.6 and t < plan.j.croise + 0.5: salle.tenir(c)
		elif t < plan.j.croise + 3.0: salle._applaudir(c, 0.55 if c == 0 else 0.38, 0.4)
	while not _tapes.is_empty() and _tapes[0][0] <= t:
		var x: Array = _tapes.pop_front()
		if x[0] - dernier > 0.05: jeu.son.jouer("main", randf_range(0.10, 0.17), x[1], randf_range(1.0, 1.25)); dernier = x[0]
	if t >= plan.j.salut and t - dt < plan.j.salut: jeu.son.jouer("bravo", 0.34)

# ---------- abréger
func _input(e: InputEvent) -> void:
	if not tourne() or jeu.pause: return
	if e is InputEventKey and e.pressed and e.physical_keycode >= KEY_0 and e.physical_keycode <= KEY_9: get_viewport().set_input_as_handled() # sinon, il choisirait un geste de tir
	if t < GARDE or _fin: return
	if e is InputEventKey:
		var k: Key = e.physical_keycode
		if e.pressed and not e.echo and k not in [KEY_F11, KEY_F3, KEY_N, KEY_ALT, KEY_META, KEY_CTRL]: _abreger(Input.is_physical_key_pressed.bind(k)) # plein écran, mesures et son restent ce qu'ils sont
	elif e is InputEventJoypadButton:
		if e.pressed: _abreger(Input.is_joy_button_pressed.bind(e.device, e.button_index))
	elif e is InputEventJoypadMotion:
		var d: int = e.device; var x: JoyAxis = e.axis
		if x >= JOY_AXIS_TRIGGER_LEFT and e.axis_value > 0.5: _abreger(func() -> bool: return Input.get_joy_axis(d, x) > 0.3)
	elif e is InputEventMouseButton:
		if e.pressed and e.button_index <= MOUSE_BUTTON_MIDDLE: _abreger(Input.is_mouse_button_pressed.bind(e.button_index))
	elif e is InputEventScreenTouch and e.pressed: _fin = true # ce doigt n'est posé sur aucune commande : rien à retenir
func _abreger(tenu: Callable) -> void:
	_fin = true; _tenus.append(tenu)
## Tant que l'appui qui a abrégé l'entrée n'est pas relâché, la personne ne commande rien.
func taire(c: Commande) -> void:
	if _tenus.is_empty(): return
	_tenus = _tenus.filter(func(f: Callable) -> bool: return f.call())
	c.vider(); c.tir = false; c.dribble = false; c.mx = 0.0; c.mz = 0.0

# ---------- caméra
## Plans, dans l'ordre : [début, place au début et à la fin, point visé au début et à la fin, focale]. Le dernier se prolonge pendant le retour à la caméra du match.
func _prises() -> Array:
	var j := plan.j
	return [
		[0.0, Vector3(0.0, 2.1, 11.2), Vector3(0.0, 1.9, 9.8), Vector3(0.0, 1.35, 0.0), Vector3(0.0, 1.25, 0.0), 35.0],
		[2.6, Vector3(-4.2, 1.75, 5.9), Vector3(-6.4, 1.75, 6.1), Vector3(-2.2, 1.2, 1.3), Vector3(-3.9, 1.2, 1.3), 33.0],
		[5.1, Vector3(6.0, 1.75, 6.1), Vector3(8.2, 1.75, 6.1), Vector3(3.9, 1.2, 1.3), Vector3(5.8, 1.2, 1.3), 33.0],
		[j.salut - 0.35, Vector3(-9.5, 1.9, 6.6), Vector3(-7.9, 2.0, 7.2), Vector3(-1.0, 1.5, -1.0), Vector3(0.2, 1.5, -1.0), 44.0],
		[j.croise + 0.1, Vector3(11.4, 2.3, 0.95), Vector3(8.8, 2.35, 1.45), Vector3(1.0, 1.22, 1.3), Vector3(0.0, 1.22, 1.3), 18.5], # dans l'axe : on voit les mains entre les deux files
	]
## Pose la caméra pendant l'entrée, puis la rend d'un seul mouvement. Reçoit celle du match, qui attend au centre. Vrai si la vue vient de sauter.
func filmer(cam: Camera3D, pos: Vector3, but: Vector3, fov: float) -> bool:
	var saut := _coupe; _coupe = false
	if not tourne(): return saut
	var l := _prises(); var n := l.size() - 1
	while n > 0 and t < l[n][0]: n -= 1
	if n != _plan_vu: _plan_vu = n; saut = true
	var x: Array = l[n]; var bout: float = l[n + 1][0] if n < l.size() - 1 else plan.j.tapes
	var u: float = (t - x[0]) / (bout - x[0]); if u > 1.0: u = 1.0 + 0.25 * (1.0 - exp(-(u - 1.0) * 4.0)) # le glissement s'éteint pendant le retour
	var k: float = smoothstep(0.0, 1.0, (t - plan.j.tapes + 0.5) / (plan.duree() - plan.j.tapes))
	var de: Vector3 = (x[1] as Vector3).lerp(x[2], u)
	cam.position = Vector3(lerpf(de.x, pos.x, k), lerpf(de.y, pos.y, pow(k, 0.65)), lerpf(de.z, pos.z, k)) # elle monte d'abord : on court dessous
	cam.fov = lerpf(x[5], fov, k)
	cam.look_at((x[3] as Vector3).lerp(x[4], u).lerp(but, k), Vector3.UP)
	return saut

# ---------- trajets
## Une courbe au sol et l'instant où chaque point est atteint : allure voulue, virages, départ et arrivée en douceur.
class Trajet:
	const DS := 0.1
	var c := Curve2D.new()
	var l := 0.0
	var pas := 0.1
	var quand := PackedFloat32Array()
	var v := PackedFloat32Array()
	var _k := 0
	func aller(ou: Vector2, entre := Vector2.ZERO, sort := Vector2.ZERO) -> Trajet:
		c.add_point(ou, entre, sort); return self
	## allures : [distance, m/s], chaque allure vaut à partir de sa distance. v0 : vitesse au départ.
	## loi : allure propre à chacun, un point tous les DS m ; elle remplace les allures tant qu'elle dure.
	func regler(debut: float, v0: float, allures: Array, acc: float, frein: float, loi := PackedFloat32Array()) -> Trajet:
		c.bake_interval = 0.05; l = c.get_baked_length()
		var n := maxi(3, ceili(l / DS)); pas = l / n; v.resize(n + 1); quand.resize(n + 1)
		var pts := PackedVector2Array(); var w := maxi(1, roundi(0.25 / pas))
		for i in n + 1: pts.append(c.sample_baked(i * pas))
		for i in n + 1:
			var s := i * pas; var vise := 0.0
			for a: Array in allures: if s >= a[0]: vise = a[1]
			if s < (loi.size() - 1) * DS: vise = loi[int(s / DS)]
			var avant := pts[i] - pts[maxi(0, i - w)]; var apres := pts[mini(n, i + w)] - pts[i]
			if avant.length() > 0.1 and apres.length() > 0.1: vise = minf(vise, sqrt(EntreeEquipes.LATERAL * w * pas / maxf(0.001, absf(avant.angle_to(apres)))))
			v[i] = minf(vise, (l - s) * 5.0 + 0.05) # les derniers centimètres se font de plus en plus lentement
		v[0] = minf(v[0], v0); v[n] = 0.0
		for i in range(n - 1, -1, -1): v[i] = minf(v[i], sqrt(v[i + 1] * v[i + 1] + 2.0 * frein * pas))
		for i in range(1, n + 1): v[i] = minf(v[i], sqrt(v[i - 1] * v[i - 1] + 2.0 * acc * pas))
		quand[0] = debut
		for i in range(1, n + 1): quand[i] = quand[i - 1] + 2.0 * pas / (v[i - 1] + v[i])
		return self
	func decaler(de: float) -> void:
		for i in quand.size(): quand[i] += de
	func arrivee() -> float: return quand[-1]
	## Instant où la distance s est parcourue.
	func a(s: float) -> float:
		var i := clampi(int(s / pas), 0, quand.size() - 2)
		return lerpf(quand[i], quand[i + 1], clampf(s / pas - i, 0.0, 1.0))
	## Distance parcourue à un instant. Les appels se suivent dans le temps.
	func parcouru(x: float) -> float:
		if x <= quand[0]: return 0.0
		if x >= quand[-1]: return l
		if quand[_k] > x: _k = 0
		while quand[_k + 1] < x: _k += 1
		var d := x - quand[_k]; var duree := quand[_k + 1] - quand[_k]
		return minf(l, _k * pas + v[_k] * d + (v[_k + 1] - v[_k]) * d * d / (2.0 * duree))
	func ou(x: float) -> Vector2:
		return c.sample_baked(parcouru(x), true)

## Une tape, poing contre poing ou paume contre paume, vue par l'un des deux. Chacun garde tout son bras de son côté du plan qui les sépare.
class Tape:
	var t := 0.0
	var ou := Vector3.ZERO     ## point de contact, dans la salle
	var mur := Vector3.ZERO    ## vers l'autre, d'équerre avec le plan vertical qui les sépare : rien ne le franchit, seules les mains l'atteignent
	var sens := Vector3.ZERO   ## où regarde la paume, ou l'axe du poing : de ce joueur vers l'autre
	var poing := false         ## poing fermé à hauteur de poitrine ; sinon paume ouverte, bras levé
	var vers := 0              ## l'autre
	var droite := true         ## main droite
	var suite := Vector3.ZERO  ## vitesse commune des deux mains pendant le contact
	var elan := 0.46           ## s pour lever le bras : plus long quand il se balançait encore

## Tout ce qui est prévu : places, orientations et foulées à chaque pas, tapes et saluts.
class Plan:
	var n := 0                     ## pas
	var x: Array[PackedFloat32Array] = []
	var z: Array[PackedFloat32Array] = []
	var cap: Array[PackedFloat32Array] = []
	var ph: Array[PackedFloat32Array] = []
	var tapes: Array = []          ## par joueur : ses tapes, dans l'ordre
	var cles: Array = []           ## par joueur : [instant, main (devant, haut, droite), vitesse avant, vitesse après]
	var saluts: Array = []         ## par joueur : {a, b, c : début, demi-tour, fin ; d : il part croiser ; ga, gb : gestes ; h : son hasard}
	var fin: PackedFloat32Array    ## premier instantané du match
	var base: PackedFloat32Array   ## le même, personne n'y faisant rien : une revanche garde des restes du match précédent
	var tailles := PackedFloat32Array()
	var voie := EntreeEquipes.VOIE ## de la ligne du croisement à chaque file (m)
	var rythmes: Array = []        ## par joueur : son allure au croisement (voir _rythmer)
	var poings: Array = []         ## par joueur, puis par autre joueur : vrai s'ils se saluent du poing
	var j := {}                    ## instants marquants
	func duree() -> float: return (n - 1) * EntreeEquipes.DT
	func place(i: int, k: int) -> Vector2: return Vector2(x[i][k], z[i][k])

static func h(n: float) -> float: return Regles.hash1(n)

## Prépare l'entrée qui mène à l'instantané « fin ». gens : les personnages, dont le squelette donne la hauteur des épaules et la longueur des bras.
static func prevoir(s: Regles, graine: int, gens: Array) -> Plan:
	var p := Plan.new(); p.fin = I.prendre(s)
	var g := fposmod(graine * 0.6180339, 97.0)
	for q in s.p: p.tailles.append(q.h); p.tapes.append([]); p.cles.append([]); p.saluts.append({})
	p.base = p.fin.duplicate()
	for i in 16:
		for c in I.N: p.base[i * I.N + c] = 0.0
		for c in 2: p.base[i * I.N + [I.G_X, I.D_X][c]] = 0.1; p.base[i * I.N + [I.G_Y, I.D_Y][c]] = 0.9; p.base[i * I.N + [I.G_Z, I.D_Z][c]] = [-0.26, 0.26][c]
	# l'arrivée : du coin de la salle vers la ligne médiane, derrière le rang, puis le long du rang
	var arrive: Array[Trajet] = []; var croise: Array[Trajet] = []
	arrive.resize(16); croise.resize(16)
	var r := 1.5; var zc := RANG_Z + COULOIR - r; var uc := TETE + 0.35
	var loin := Vector2(15.5, -10.3)
	for e in 2:
		var m: float = -s.dir[e] # sens de sa moitié
		var vers := func(u: float, z: float) -> Vector2: return Vector2(m * u, z)
		for k in 7:
			var i: int = e * 7 + FILE[k]; var tr := Trajet.new(); var place := Vector2(TETE + k * ECART, RANG_Z)
			tr.aller(vers.call(21.6, -11.8), Vector2.ZERO, Vector2(-m * 2.5, 0.5))
			if k == 0:
				var d := (place - loin).normalized()
				tr.aller(vers.call(loin.x, loin.y), vers.call(1.6, -0.9), vers.call(d.x, d.y) * 2.0)
				tr.aller(vers.call(place.x, place.y), vers.call(-d.x, -d.y) * 2.0)
				tr.regler(0.0, 3.9, [[0.0, 3.9]], 3.0, 3.4)
				tr.decaler(PREMIER - tr.arrivee())
			else:
				var de := loin - Vector2(uc, zc); var a0 := atan2(de.y, de.x) - acos(r / de.length()) + TAU; var a1 := PI * 0.5 # de la tangente au couloir, en passant côté médiane
				var d := Vector2(sin(a0), -cos(a0))
				tr.aller(vers.call(loin.x, loin.y), vers.call(1.6, -0.9), vers.call(d.x, d.y) * 2.0)
				var nb := 3; var da := (a1 - a0) / nb; var lon := 4.0 / 3.0 * tan(absf(da) / 4.0) * r
				for b in nb + 1:
					var a := a0 + da * b; var tg := Vector2(sin(a), -cos(a)) * lon
					tr.aller(vers.call(uc + cos(a) * r, zc + sin(a) * r), vers.call(-tg.x, -tg.y) if b > 0 else Vector2.ZERO, vers.call(tg.x, tg.y) if b < nb else vers.call(0.3, 0.0))
				var avant := place.x - 0.72 # il va presque jusqu'à sa hauteur : le coude de son voisin a de la place
				if avant > uc + 0.35: tr.aller(vers.call(avant, RANG_Z + COULOIR), vers.call(-0.3, 0.0), vers.call(0.5, 0.0))
				tr.aller(vers.call(place.x, place.y), vers.call(-0.33, 0.24))
				var base := tr.c; base.bake_interval = 0.05
				var s_tete := base.get_closest_offset(vers.call(uc - r, zc)) # il passe devant le premier
				tr.regler(0.0, 3.9, [[0.0, 3.8 + 0.25 * h(i * 3.1 + g)], [s_tete - 2.4, 2.95]], 3.0, 4.2)
				tr.decaler(PREMIER + k * CADENCE + (0.10 if k > 1 else 0.0) + (h(i * 5.3 + g) - 0.5) * 0.06 - 0.1 - tr.a(s_tete))
			arrive[i] = tr
	p.j.rang = 0.0
	for i in 14: p.j.rang = maxf(p.j.rang, arrive[i].arrivee())
	# le salut : chacun commence, se retourne et finit à son heure
	var salut: float = p.j.rang - 0.85 # le dernier arrivé ralentit encore
	p.j.salut = salut; p.j.croise = salut + 2.20
	_rythmer(p, g)
	for i in 14:
		var k := FILE.find(i % 7); var a := h(i * 7.7 + g)
		var debut := maxf(salut - 0.36 * (5 - k) + 0.30 * a + (0.35 if k == 5 else 0.0), arrive[i].arrivee() - 0.08) # dès que le dernier arrivant l'a dépassé ; lui-même, une fois à sa place
		var part: float = p.j.croise + k * (FILE_ECART - ECART) / CROISE + p.rythmes[i][0] # la file s'étire en partant
		p.saluts[i] = {a = debut, b = salut + 0.70 + 0.05 * k + 0.40 * h(i * 2.9 + g), c = part - 0.45 + 0.25 * h(i * 4.7 + g), d = part, ga = (i + int(g)) % 3, gb = (i + int(g) + 1 + int(a * 2.0)) % 3, h = a}
	# le croisement puis le retour
	for q: Personnage in gens.slice(0, 14): p.voie = minf(p.voie, _epaule(q, 0.0).x * q.scale.x + 0.335)
	for e in 2:
		for k in 7: croise[e * 7 + FILE[k]] = _croiser(p, s, e, k, RETOUR[e][k])
	_ecarter(p, s, croise)
	# arbitres : au centre pendant la présentation, l'un pose le ballon, l'autre va prendre sa place
	p.j.ballon = salut + 1.55 # il se baisse
	var a14 := Trajet.new().aller(Vector2(-0.50, -1.5)).aller(Vector2(0.0, -0.52), Vector2(-0.1, -0.4)).regler(salut - 0.2, 0.0, [[0.0, 1.5]], 2.2, 2.2)
	var b14 := Trajet.new().aller(Vector2(0.0, -0.52), Vector2.ZERO, Vector2(0.25, -0.5)).aller(Vector2(p.fin[14 * I.N + I.X], p.fin[14 * I.N + I.Z]), Vector2(0.0, 2.0)).regler(p.j.ballon + 1.05, 0.0, [[0.0, 2.3]], 2.2, 2.2)
	var a15 := Trajet.new().aller(Vector2(0.50, -1.5), Vector2.ZERO, Vector2(1.2, -0.5)).aller(Vector2(6.0, -2.2), Vector2(-1.5, 0.1), Vector2(2.5, -0.1)).aller(Vector2(13.8, 1.6), Vector2(-0.6, -2.4), Vector2(0.4, 1.8)).aller(Vector2(p.fin[15 * I.N + I.X], p.fin[15 * I.N + I.Z]), Vector2(0.3, -2.0)).regler(salut + 0.5, 0.0, [[0.0, 2.9]], 2.4, 2.4) # au large du rang, et derrière la caméra du croisement
	var bout := maxf(b14.arrivee(), a15.arrivee())
	for i in 14: bout = maxf(bout, croise[i].arrivee())
	p.j.fin = bout + 0.25; p.n = ceili(p.j.fin / DT) + 1
	for i in 16: _marcher(p, s, i, arrive[i], croise[i], a14, b14, a15)
	_choisir(p, g); _taper(p, s, gens)
	return p

## Retour, par équipe et par rang dans la file : allure (m/s), ligne droite avant de tourner, largeur du demi-tour, longueur et direction (rad) de l'élan vers sa place.
## Réglé pour que personne ne se frôle : tests/entree.gd le vérifie.
const RETOUR := [
	[[5.70, 0.43, 2.17, 4.49, 0.43], [4.80, 0.00, 1.90, 3.20, -0.12], [4.80, 0.56, 1.73, 2.01, 0.08], [4.80, 0.00, 1.61, 1.83, 0.48], [4.80, 0.48, 1.76, 3.06, 1.30], [4.80, 0.88, 1.52, 4.37, 1.30], [4.80, 0.00, 1.40, 2.08, 0.70]],
	[[5.70, 0.00, 1.93, 4.44, 0.64], [4.73, 0.19, 2.22, 0.93, 0.16], [4.80, 0.00, 1.75, 3.03, 0.25], [4.73, 0.28, 1.94, 4.50, 1.30], [4.80, 0.91, 1.50, 4.50, 0.33], [4.80, 0.33, 1.40, 2.18, 0.85], [4.80, 0.00, 1.40, 2.26, 0.83]],
]
## Au croisement, chacun va à son rythme : il part à son heure, traîne ou presse le pas, puis rattrape ce qu'il a perdu avant de sortir de la file, où les retours sont réglés.
## Un rythme : [retard au départ, à la sortie, puis quatre ondulations], en s. retard(y, w) : temps perdu à la part w de la ligne droite sur quelqu'un qui irait toujours à CROISE. Il part et finit à cette allure.
const ONDES := [0.20, 0.17, 0.13, 0.09]
const LAISSE := 0.255      ## s : de quoi ramener la main et la relever entre deux adversaires
const ALLURES := [1.50, 3.00] ## m/s : du plus lent au plus pressé
static func retard(y: Array, w: float) -> float:
	var c := cos(PI * w)
	return lerpf(y[0], y[1], w * w * (3.0 - 2.0 * w)) + (1.0 - c * c) * (y[2] + c * (y[3] + c * (y[4] + c * y[5])))
static func _droit(k: int) -> float: return TETE + k * ECART + (6 - k) * 0.5 * FILE_ECART + 0.25 # du rang au dernier adversaire (m)
## Tire les rythmes, puis en change un à la fois tant qu'il y a mieux : ni deux tapes trop proches pour la même main, ni deux coéquipiers sur les talons, ni plusieurs paires qui tapent ensemble.
static func _rythmer(p: Plan, g: float) -> void:
	var y: Array = []; var perdu: Array = []; var vite := PackedFloat32Array() # par équipe et rang : son rythme, son retard en face de chaque adversaire, ce que coûte une allure trop lente ou trop pressée
	for i in 14: y.append([]); perdu.append([]); vite.append(0.0)
	var cout := INF
	for essai in range(-14, 130):
		var i: int = essai + 14 if essai < 0 else int(h(essai * 3.9 + g) * 13.999); var k := i % 7; var d := _droit(k); var l := [0.26 * h(essai * 6.1 + g), 0.10 * (h(essai * 2.3 + g) - 0.5)]
		for q in 4: l.append(ONDES[q] * (2.0 * h(essai * (7.3 + q) + g * 1.7 + q * 11.0) - 1.0))
		var res := []; var c := 0.0; var avant := retard(l, 0.0)
		for q in range(1, 13):
			var la := retard(l, q / 12.0); var al := 1.0 / maxf(0.1, 1.0 / CROISE + (la - avant) * 12.0 / d); avant = la; c += 8.0 * (maxf(0.0, ALLURES[0] - al) + maxf(0.0, al - ALLURES[1]))
		for q in 7: res.append(retard(l, (d - 0.25 - (6 - q) * 0.5 * FILE_ECART) / d))
		var a := [y[i], perdu[i], vite[i]]; y[i] = l; perdu[i] = res; vite[i] = c
		if essai < -1: continue
		c = _gene(perdu)
		for x in vite: c += x
		if c < cout: cout = c
		else: y[i] = a[0]; perdu[i] = a[1]; vite[i] = a[2]
	p.rythmes.resize(14)
	for i in 14: p.rythmes[i / 7 * 7 + FILE[i % 7]] = y[i]
static func _gene(perdu: Array) -> float:
	var l := PackedFloat32Array(); var c := 0.0; var pas := FILE_ECART * 0.5 / CROISE
	for a in 7: for b in 7: l.append((a + b) * pas + 0.5 * (perdu[a][b] + perdu[7 + b][a]))
	for a in 7:
		for b in 6:
			for d: float in [l[a * 7 + b + 1] - l[a * 7 + b], l[b * 7 + 7 + a] - l[b * 7 + a]]:
				if d < LAISSE: c += 4000.0 * (LAISSE - d) * (LAISSE - d)
				elif d > 0.58: c += 40.0 * (d - 0.58) * (d - 0.58)
	l.sort()
	for k in range(2, l.size()): c += 0.12 * maxf(0.0, 1.0 - (l[k] - l[k - 2]) / 0.09) # jamais trois ensemble
	return c
## Trajet du croisement : du rang à sa file, tout droit jusqu'au dernier adversaire, puis le retour à la place d'engagement.
static func _croiser(p: Plan, s: Regles, e: int, k: int, r: Array) -> Trajet:
	var d: float = s.dir[e]; var i: int = e * 7 + FILE[k]; var voie := AXE - d * p.voie; var de := Vector2(-d * (TETE + k * ECART), RANG_Z)
	var sortie := Vector2(d * ((6 - k) * 0.5 * FILE_ECART + 0.25 + r[1]), voie) # il croise le dernier à mi-chemin
	var a := Vector2(p.fin[i * I.N + I.X], p.fin[i * I.N + I.Z]); var cote := -d # il sort à gauche, à l'opposé des adversaires
	var tr := Trajet.new()
	tr.aller(de, Vector2.ZERO, Vector2(d * 0.45, 0.0)).aller(Vector2(de.x + d * 1.2, voie), Vector2(-d * 0.45, 0.0), Vector2(d * 0.3, 0.0)).aller(sortie, Vector2(-d * 0.3, 0.0), Vector2(d * r[2] * 0.66, 0.0))
	var droit := tr.c.get_baked_length()
	var tourne := sortie + Vector2(-d * 0.1, cote * r[2]); var vers := (a - tourne).normalized().rotated(r[4])
	tr.aller(tourne, -vers * r[2] * 0.66, vers * r[3]).aller(a, (tourne - a).normalized() * r[3])
	var loi := PackedFloat32Array(); var n := int((droit - r[1]) / Trajet.DS); var y: Array = p.rythmes[i]
	for q in n: loi.append(1.0 / (1.0 / CROISE + (retard(y, (q + 1.0) / n) - retard(y, float(q) / n)) / Trajet.DS))
	return tr.regler(p.saluts[i].d, 0.0, [[0.0, CROISE], [droit, r[0]]], 4.4, 4.2, loi)
## Les sorties ne sont plus régulières : quand deux retours se gênent, l'un des deux presse ou retient le pas, tourne plus tard ou part plus à gauche ou à droite, au mieux pour tous.
const ECARTS := [[-0.5, 0.0, 0.0], [0.5, 0.0, 0.0], [-0.9, 0.0, 0.0], [0.0, 0.35, 0.0], [0.0, 0.0, 0.3], [0.0, 0.0, -0.3], [-0.5, 0.3, 0.25], [-0.5, 0.0, -0.3]] ## allure (m/s), ligne droite (m), élan (rad)
const LARGE := 0.85        ## m, d'axe en axe
static func _ecarter(p: Plan, s: Regles, croise: Array[Trajet]) -> void:
	const PAS := 0.07
	var de: float = p.j.croise + 1.2; var bout := de
	for i in 14: bout = maxf(bout, croise[i].arrivee())
	var n := ceili((bout + 1.0 - de) / PAS)
	var suivre := func(tr: Trajet) -> PackedVector2Array:
		var l := PackedVector2Array()
		for k in n: l.append(tr.ou(de + k * PAS))
		return l
	var ou: Array = []
	for i in 14: ou.append(suivre.call(croise[i]))
	var pres := func(i: int, l: PackedVector2Array) -> Array: # au plus près de quelqu'un, et de qui
		var d := LARGE * LARGE; var qui := -1
		for o in 14:
			if o == i: continue
			var z: PackedVector2Array = ou[o]
			for k in n:
				var x := l[k].distance_squared_to(z[k])
				if x < d: d = x; qui = o
		return [d, qui]
	for tour in 6:
		var i := -1; var pire := LARGE * LARGE; var o := -1
		for q in 14:
			var x: Array = pres.call(q, ou[q])
			if x[0] < pire: pire = x[0]; i = q; o = x[1]
		if i < 0: return
		var mieux := pire; var choix := []
		for q: int in [i, o]:
			var e := q / 7; var k := FILE.find(q % 7); var r: Array = RETOUR[e][k]
			for c: Array in ECARTS:
				var tr := _croiser(p, s, e, k, [r[0] + c[0], r[1] + c[1], r[2], r[3], r[4] + c[2]]); var l: PackedVector2Array = suivre.call(tr); var d: float = pres.call(q, l)[0]
				if d > mieux: mieux = d; choix = [q, tr, l]
		if choix.is_empty(): return
		croise[choix[0]] = choix[1]; ou[choix[0]] = choix[2]

## Place, orientation et foulée d'un personnage à chaque pas.
static func _marcher(p: Plan, s: Regles, i: int, arrive: Trajet, croise: Trajet, a14: Trajet, b14: Trajet, a15: Trajet) -> void:
	var x := PackedFloat32Array(); var z := PackedFloat32Array(); var caps := PackedFloat32Array(); var ph := PackedFloat32Array()
	x.resize(p.n); z.resize(p.n); caps.resize(p.n); ph.resize(p.n)
	var ho := p.tailles[i]; var fin := p.fin[i * I.N + I.CAP]; var cap := 0.0; var vc := 0.0; var foulee := fposmod(i * 0.37, 1.0)
	var m := 0.0 if i > 13 else -float(s.dir[i / 7]); var sa: Dictionary = p.saluts[i]; var avant := Vector2.ZERO
	var biais := (h(i * 9.1 + 3.0) - 0.5) * 0.22
	for k in p.n:
		var t := k * DT; var ou: Vector2; var vise := INF; var reste := INF
		if i == 14: ou = a14.ou(t) if t < p.j.ballon + 1.0 else b14.ou(t); reste = INF if t < p.j.ballon + 1.0 else b14.l - b14.parcouru(t)
		elif i == 15: ou = a15.ou(t); reste = a15.l - a15.parcouru(t)
		elif t < p.j.croise: ou = arrive.ou(t)
		else: ou = croise.ou(t); reste = croise.l - croise.parcouru(t)
		x[k] = ou.x; z[k] = ou.y
		var vit := (ou - avant) / DT if k > 0 else Vector2.ZERO; avant = ou
		if k == 0: vit = ((a14 if i == 14 else a15 if i == 15 else arrive).ou(DT) - ou) / DT
		var sp := vit.length()
		# où il fait face
		if i > 13:
			vise = PI * 0.5 if reste > 1e9 or i == 15 and t < p.j.salut + 0.4 else fin if reste < 1.0 else vit.angle() if sp > 0.5 else INF
		elif t < sa.a: vise = vit.angle() - m * 0.55 * smoothstep(RANG_Z - 1.2, RANG_Z, ou.y) if sp > 2.1 else PI * 0.5 + m * 0.50 + biais # il longe le rang, un peu tourné vers lui ; à sa place, vers ceux qui arrivent
		elif t < sa.b: vise = PI * 0.5 + biais
		elif t < sa.d - 0.25: vise = -PI * 0.5 + biais
		elif reste < 1.5: vise = fin
		elif croise.l - reste < 2.2: vise = lerp_angle(0.0 if m < 0.0 else PI, vit.angle(), 0.3 if sp > 0.5 else 0.0) # en rejoignant sa file, il regarde déjà ceux d'en face : sa main est prête pour le premier
		else: vise = vit.angle() if sp > 0.5 else INF
		if k == 0: cap = vise if vise != INF else fin
		if vise != INF:
			var ec := angle_difference(cap, vise)
			if absf(ec) > 2.3: # demi-tour : toujours du côté du jeu ; pour saluer l'autre tribune, chacun du sien
				var sens := 1.0 if h(i * 8.3 + 1.0) < 0.5 else -1.0
				if t > p.j.croise: sens = signf(angle_difference(cap, atan2(-ou.y, -ou.x)))
				if absf(vc) > 1.0: sens = signf(vc)
				if ec * sens < 0.0: ec += TAU * sens
			vc += (clampf(ec * 7.0, -5.0, 5.0) - vc) * (1.0 - exp(-DT * 16.0))
		else: vc *= exp(-DT * 16.0)
		cap = wrapf(cap + vc * DT, -PI, PI); caps[k] = cap
		if sp > 0.05:
			var av := (vit.x * cos(cap) + vit.y * sin(cap)) / sp
			foulee += sp * DT / Regles.foulee(sp, av, ho)
			if i > 13: foulee += absf(vc) * DT * Regles.PAS_PIVOT / Regles.foulee(sp, av, ho)
		elif i > 13: foulee += absf(vc) * DT * Regles.PAS_PIVOT / 0.9
		ph[k] = fposmod(foulee, 1.0)
	p.x.append(x); p.z.append(z); p.cap.append(caps); p.ph.append(ph)

# ---------- poing contre poing, paume contre paume
## Poing ou paume, pour chaque paire. Chacun a son penchant ; à deux, c'est la somme qui décide. Parmi quelques tirages, celui où personne ne fait longtemps la même chose.
static func _choisir(p: Plan, g: float) -> void:
	var suites: Array = [] # paires que quelqu'un enchaîne
	for e in 2:
		for k in 7:
			var i: int = e * 7 + FILE[k]; var l := []; var m := []; var c := []
			for q in k: l.append([i, e * 7 + FILE[q]])
			for q in range(k + 1, 7): m.append([i, e * 7 + FILE[q]])
			for q in 7: c.append([i, (1 - e) * 7 + FILE[q]])
			suites.append_array([l, m, c])
	var mieux := INF
	for essai in 10:
		var w := []; var tous := [[], [], []]
		for i in 14:
			w.append([])
			for o in 14:
				var v := h(minf(i, o) * 17.3 + maxf(i, o) * 5.9 + g + essai * 3.7) + 0.45 * (h(i * 4.3 + g) + h(o * 4.3 + g))
				if i / 7 == o / 7 and absi(FILE.find(i % 7) - FILE.find(o % 7)) == 1: v -= 9.0 # du poing avec celui qui vient d'arriver : il se tourne encore, il n'a pas le temps de lever le bras
				w[i].append(v)
				if i < o: tous[2 if i / 7 != o / 7 else i / 7].append(v)
		var seuils := []
		for l: Array in tous: l.sort(); seuils.append((l[(l.size() - 1) / 2] + l[(l.size() + 1) / 2]) * 0.5) # autant de l'un que de l'autre
		for i in 14: for o in 14: w[i][o] = w[i][o] < seuils[2 if i / 7 != o / 7 else i / 7]
		var cout := 0.0
		for passe in 6: # au-delà de trois fois le même geste, le deuxième de la série change
			cout = 0.0
			for l: Array in suites:
				var n := 0
				for q in l.size():
					n = n + 1 if q > 0 and w[l[q][0]][l[q][1]] == w[l[q - 1][0]][l[q - 1][1]] else 1
					if n < 4: continue
					var x: Array = l[q - 2]; w[x[0]][x[1]] = not w[x[0]][x[1]]; w[x[1]][x[0]] = w[x[0]][x[1]]; cout += 1.0; n = 2
			if cout == 0.0: break
		if cout < mieux: mieux = cout; p.poings = w
		if mieux == 0.0: break
static func _taper(p: Plan, s: Regles, gens: Array) -> void:
	var bras := 9.0 # le plus court des bras : les distances du corps à la main en dépendent
	var ep := PackedFloat32Array() # de l'axe du corps à l'épaule, pour chacun
	for q: Personnage in gens.slice(0, 14): bras = minf(bras, (q.lon["R bras"] + q.lon["R avant"]) * q.scale.y); ep.append(_epaule(q, 0.0).x * q.scale.x)
	for e in 2:
		var m: float = -s.dir[e]
		for k in range(1, 7):
			var i: int = e * 7 + FILE[k]; var debut := 0
			while debut < p.n - 2 and (p.x[i][debut + 1] - p.x[i][debut]) * m <= 0.0: debut += 1 # il a contourné le premier
			var quand := debut; var derniere := -99
			for l in k: # il longe le rang : la main du côté du rang, la droite pour l'équipe de gauche
				var o: int = e * 7 + FILE[l]; var poing: bool = p.poings[i][o]; var ecart := bras * 0.86 if poing else 0.95 * _au_large(p, gens, i, o) # au sol, de l'épaule à la main
				while quand < p.n - 2 and (_main(p, i, quand, 0.44, 0.0).x - _main(p, o, quand, 0.46, 0.30 * -m).x) * m < 0.0: quand += 1 # il arrive à sa hauteur
				var n := quand; var ou := Vector2.ZERO; var mieux := INF; var mur := Vector2(0.0, -1.0)
				for q in range(maxi(maxi(debut, quand - 14), derniere + 18), mini(maxi(quand + 8, derniere + 22), p.n - 2)): # les mains se rejoignent entre les deux épaules, devant chacun des deux
					var a := _main(p, i, q, 0.0, ep[i] * -m); var b := _main(p, o, q, 0.0, ep[o] * -m)
					var vers := _elan(p, i, q).normalized(); var mu := Vector2(-vers.y, vers.x) * -m # le plan qui les sépare suit sa marche, même quand il contourne le premier ou rejoint sa place
					for w in 27:
						var c := b - vers * (0.04 + 0.045 * (w / 3)) + mu * ((a - b).dot(mu) * (0.42 + 0.08 * (w % 3))); var cout := 2.0 * absf(a.distance_to(c) - ecart) + absf(b.distance_to(c) - ecart) + 0.004 * absf(q - quand) + (3.0 * absf((c - a).cross((b - a).normalized())) if poing else 0.0)
						for x: int in [i, o]:
							var la := _dans(p, x, q, Vector3(c.x, 0.0, c.y)); cout += 3.0 * maxf(0.0, (0.38 if poing else 0.32) - la.x) + 1.5 * maxf(0.0, 0.16 + la.z * m) # devant chacun, et du côté de la main qui tape
						if cout < mieux: mieux = cout; n = q; ou = c; mur = mu
				var v := _elan(p, i, n); derniere = n
				_noter(p, gens, i, o, n, ou, mur, v.normalized(), m < 0.0, v * 0.5)
	for a in 7:
		var n := int(p.j.croise / DT)
		for b in 7:
			var i: int = FILE[a]; var o: int = 7 + FILE[b]; var d: float = s.dir[0]
			var loin := 0.37 if p.poings[i][o] else clampf(sqrt(maxf(0.01, pow(_au_large(p, gens, i, o), 2.0) - pow(p.voie - minf(ep[i], ep[o]), 2.0))), 0.31, 0.46)
			while n < p.n - 2 and (p.x[o][n] - p.x[i][n]) * d > 2.0 * loin: n += 1
			_noter(p, gens, i, o, n, Vector2((p.x[i][n] + p.x[o][n]) * 0.5, AXE), Vector2(0.0, d), Vector2(d, 0.0), true, Vector2.ZERO)
	p.j.tapes = 0.0
	for i in 14: for x: Tape in p.tapes[i]: if x.t < p.j.croise: p.saluts[i].a = maxf(p.saluts[i].a, x.t + 0.12) # il salue une fois sa dernière tape finie
	for i in 14:
		for x: Tape in p.tapes[i]: p.j.tapes = maxf(p.j.tapes, x.t)
		p.tapes[i].sort_custom(func(a: Tape, b: Tape) -> bool: return a.t < b.t)
		_enchainer(p, i)
## Où est naturellement la main d'un joueur : devant lui et à sa droite (m).
static func _main(p: Plan, i: int, n: int, devant: float, droite: float) -> Vector2:
	var c := p.cap[i][n]
	return Vector2(p.x[i][n] + cos(c) * devant - sin(c) * droite, p.z[i][n] + sin(c) * devant + cos(c) * droite)
## Une tape entre i et o, vue par chacun des deux. ou : au sol ; la hauteur vient des épaules pour le poing, et pour la paume du bras le plus court.
## mur : de i vers o, d'équerre avec le plan qui les sépare ; vers : où va i, le long de ce plan.
static func _noter(p: Plan, gens: Array, i: int, o: int, n: int, ou: Vector2, mur: Vector2, vers: Vector2, droite: bool, suite: Vector2) -> void:
	var poing: bool = p.poings[i][o]; var y := 0.0; var sens := (mur + vers * 0.07).normalized() # les paumes se regardent en travers de la marche, à peine tournées vers l'avant
	if poing:
		for q in [i, o]: y += 0.5 * 0.85 * _epaule(gens[q], 0.0).y * gens[q].scale.y
		var cote := 1.0 if droite else -1.0; var e := (_main(p, o, n, 0.0, _epaule(gens[o], 0.0).x * gens[o].scale.x * cote) - _main(p, i, n, 0.0, _epaule(gens[i], 0.0).x * gens[i].scale.x * cote)).normalized(); sens = (e + mur * 0.35).normalized() # en biais, d'une épaule à l'autre
	else:
		y = _tete_haute(p, i, o)
		for q in [i, o]: y = minf(y, _plus_haut(gens[q], _dans(p, q, n, Vector3(ou.x, 0.0, ou.y))) - 0.13 * smoothstep(0.8, 2.5, _elan(p, q, n).distance_to(_elan(p, q, maxi(0, n - 24))))) # qui freine se tasse
	y += 0.04 * (h(i * 3.3 + o * 7.0) - 0.5) - (0.0 if poing else 0.02)
	for k in 2:
		var x := Tape.new(); x.t = n * DT; x.ou = Vector3(ou.x, y, ou.y); x.vers = o if k == 0 else i; x.droite = droite; x.suite = Vector3(suite.x, 0.0, suite.y); x.poing = poing
		x.sens = Vector3(sens.x, 0.0, sens.y) * (1.0 if k == 0 else -1.0); x.mur = Vector3(mur.x, 0.0, mur.y) * (1.0 if k == 0 else -1.0)
		p.tapes[i if k == 0 else o].append(x)
static func _elan(p: Plan, i: int, n: int) -> Vector2:
	return (p.place(i, n + 1) - p.place(i, n)) / DT
## Hauteur d'une paume haute : au front du plus petit des deux, les doigts au-dessus de sa tête. Plus haut, son bras ne pourrait se replier qu'en écartant le coude, jusque chez l'autre.
static func _tete_haute(p: Plan, i: int, o: int) -> float:
	return minf(p.tailles[i], p.tailles[o]) * 1.88 - 0.10
## À cette hauteur, distance au sol de l'épaule à la paume, le coude presque tendu : celle du bras le plus court (m).
static func _au_large(p: Plan, gens: Array, i: int, o: int) -> float:
	var d := INF
	for g: Personnage in [gens[i], gens[o]]:
		var y := _tete_haute(p, i, o) / g.scale.y - g.touchers("R ")[0].x; var e := _epaule(g, clampf((y - 1.45) / 0.6, 0.0, 1.0)); var l: float = (g.lon["R bras"] + g.lon["R avant"]) * PORTEE
		d = minf(d, sqrt(maxf(0.03, l * l - (y - e.y) * (y - e.y))) * g.scale.x)
	return d + 0.02
## Épaule droite au repos dans le repère du squelette (à droite, haut, devant). leve : de 0 à 1, elle monte avec le bras.
static func _epaule(g: Personnage, leve: float) -> Vector3:
	var c := g.sk.get_bone_global_rest(g.b["R Clavicle"]).origin; var v := (g.sk.get_bone_global_rest(g.b["R UpperArm"]).origin - c).rotated(Vector3(0, 0, 1), -0.42 * leve)
	return Vector3(absf(c.x + v.x), c.y + v.y, c.z + v.z)
## Jusqu'où une paume peut monter au-dessus d'un point (devant, _, à droite, en m), le coude presque tendu.
static func _plus_haut(g: Personnage, ou: Vector3) -> float:
	var l: float = (g.lon["R bras"] + g.lon["R avant"]) * PORTEE; var creux := g.touchers("R ")[0].x
	var y := 2.4
	while y > 1.5: # le poignet est sous la paume
		if _epaule(g, clampf((y - creux - 1.45) / 0.6, 0.0, 1.0)).distance_to(Vector3(absf(ou.z) / g.scale.x, y - creux, ou.x / g.scale.z - 0.03)) <= l: break
		y -= 0.01
	return y * g.scale.y
## Chemin de la main d'une tape à la suivante, dans le repère du joueur. Elle arrive de son côté du plan, touche, reste collée à l'autre un instant
## — elle recule donc par rapport à lui, qui avance — puis revient vers sa propre épaule avant de croiser le bras d'en face.
const COLLE := [0.050, 0.022] ## s : paume, poing
static func _enchainer(p: Plan, i: int) -> void:
	var l: Array = p.tapes[i]; var cles: Array = []; var ho := p.tailles[i]
	for k in l.size():
		var x: Tape = l[k]; var n := roundi(x.t / DT); var avant: float = x.t - (l[k - 1] as Tape).t if k > 0 else 9.0; var apres: float = (l[k + 1] as Tape).t - x.t if k < l.size() - 1 else 9.0
		var v := (p.place(i, mini(n + 1, p.n - 1)) - p.place(i, maxi(0, n - 1))) / (2.0 * DT); var vit := Vector3(v.x, 0.0, v.y); var cote := 1.0 if x.droite else -1.0
		var prochaine: Tape = l[k + 1] if k < l.size() - 1 else null; var attend := v.length() < 1.2; var serre := 0.3 if attend else 1.0 # il se tourne vers l'autre : c'est tout son corps qui amène la main
		var repos := Vector3(0.18, 1.02 * ho, 0.30 * cote); var suit := _tourner(p, i, n, x.suite - vit); var mur := _tourner(p, i, n, x.mur); var axe := _tourner(p, i, n, x.sens)
		var rentre := Vector3(0.96, 0.0, -0.28 * cote) if attend else mur # sans serrer la main contre sa poitrine
		if avant > SUITE:
			x.elan = 0.70
			if avant > 1.3: cles.append([x.t - 0.62, repos, Vector3.ZERO, Vector3.ZERO])
			if not x.poing: cles.append([x.t - 0.30, _pres(p, i, x, -0.30, 0.16 * serre, lerpf(1.02 * ho, x.ou.y, 0.55)), Vector3(0.0, 2.2, 0.0), Vector3(0.0, 2.2, 0.0)])
		var a := minf(0.11, avant * 0.25)
		if x.poing:
			var arme := _dans(p, i, n, x.ou) - axe * 0.12 + Vector3(0.0, -0.01, 0.0)
			if attend: arme.z = cote * maxf(0.14, cote * arme.z) # pas contre sa poitrine
			cles.append([x.t - a, arme, axe * 0.3, axe * 0.3])
		else: cles.append([x.t - a, _pres(p, i, x, -a, 0.095 * serre, x.ou.y - 0.08) - Vector3(0.05 * serre, 0.0, 0.0), mur * 0.4 + Vector3(0.8 * serre, 0.5, 0.0), mur * 0.4 + Vector3(0.8 * serre, 0.5, 0.0)])
		cles.append([x.t, _dans(p, i, n, x.ou), axe * 0.9 if x.poing else mur * 0.9, suit])
		var c: float = COLLE[int(x.poing)]; var nc := mini(roundi((x.t + c) / DT), p.n - 1)
		cles.append([x.t + c, _dans(p, i, nc, x.ou + x.suite * c - x.mur * (0.018 if x.poing else 0.025)), suit - rentre * (1.6 if x.poing else 0.2), suit * 0.6 - rentre * (1.6 if x.poing else 0.8) - Vector3(0.0, 0.0 if x.poing else 1.2, 0.0)])
		if apres < SUITE:
			var pose := smoothstep(0.34, 0.52, apres) # le temps de redescendre à l'épaule : elle n'attend pas devant le visage
			var u := lerpf(0.45, 0.5, pose); var y := lerpf((x.ou.y + prochaine.ou.y) * 0.5 - (0.02 if x.poing or prochaine.poing else 0.14), minf(minf(x.ou.y, prochaine.ou.y), 0.70 * ho * 1.88), pose)
			var ici := _pres(p, i, x, apres * u, 0.15, y); ici.x = lerpf(ici.x, 0.20, 0.25 if x.poing and not prochaine.poing else 0.6) # du poing à la paume, elle se lève devant lui
			if attend: ici = ici.lerp(Vector3(0.18, y, 0.37 * cote), pose)
			ici.z = cote * maxf(0.16, cote * ici.z)
			for z: Tape in [x, prochaine]: # et bien en retrait du plan, là où l'autre passe
				var ki := clampi(roundi((x.t + apres * u) / DT), 0, p.n - 1); var mu := _tourner(p, i, ki, z.mur)
				if attend: ici -= mu * maxf(0.0, 0.14 - (_dans(p, i, ki, z.ou) - ici).dot(mu))
			var monte := Vector3(0.0, (prochaine.ou.y - x.ou.y) * (1.5 - pose) / maxf(0.28, apres), 0.0)
			cles.append([x.t + apres * u, ici, monte, monte])
			continue
		if not x.poing: cles.append([x.t + 0.32, _pres(p, i, x, 0.32, 0.18, lerpf(1.02 * ho, x.ou.y, 0.5)), Vector3(0.0, -1.6, 0.0), Vector3(0.0, -1.6, 0.0)])
		cles.append([x.t + minf(0.62, apres * (0.5 if prochaine == null or prochaine.poing else 0.42)), Vector3(0.16, 0.98 * ho, 0.30 * cote), Vector3.ZERO, Vector3.ZERO])
	p.cles[i] = cles
## Près du plan d'une tape, ecart s avant ou après : à la même avancée qu'au contact, en retrait du plan de « retrait ».
static func _pres(p: Plan, i: int, x: Tape, ecart: float, retrait: float, y: float) -> Vector3:
	var n := roundi(x.t / DT); var k := clampi(roundi((x.t + ecart) / DT), 0, p.n - 1)
	if ecart < 0.0 and _elan(p, i, n).length() < 1.2: k = n # il finit de se tourner sur place : sa main tourne avec lui
	var de := Vector3(p.x[i][n], 0.0, p.z[i][n]); var la := Vector3(p.x[i][k], 0.0, p.z[i][k])
	var ou := x.ou - de; ou -= x.mur * ou.dot(x.mur); ou += la; ou += x.mur * ((x.ou - ou).dot(x.mur) - retrait); ou.y = y
	ou = _dans(p, i, k, ou); k = clampi(roundi((x.t + ecart) / DT), 0, p.n - 1); var mu := _tourner(p, i, k, x.mur)
	return ou - mu * maxf(0.0, -(_dans(p, i, k, x.ou) - ou).dot(mu))
static func _dans(p: Plan, i: int, n: int, ou: Vector3) -> Vector3:
	return _tourner(p, i, n, ou - Vector3(p.x[i][n], 0.0, p.z[i][n]))
## Direction de la salle vue par le joueur : (devant, haut, droite).
static func _tourner(p: Plan, i: int, n: int, v: Vector3) -> Vector3:
	var c := p.cap[i][n]
	return Vector3(v.x * cos(c) + v.z * sin(c), v.y, -v.x * sin(c) + v.z * cos(c))

## Bras d'un joueur à un instant : par main, [part menée par l'entrée, place de ce qui touche (devant, haut, droite, en m), où regarde la paume, part de poing fermé, sens de l'avant-bras (nul : le coude se place seul)].
static func bras(p: Plan, i: int, t: float) -> Dictionary:
	var res := {}; var avant: Tape = null; var apres: Tape = null
	for x: Tape in p.tapes[i]:
		if x.t <= t: avant = x
		elif apres == null: apres = x
	var suivi := avant != null and apres != null and avant.droite == apres.droite and apres.t - avant.t < SUITE
	for x: Tape in [avant, apres]:
		if x == null or not suivi and (x.t < t - 0.6 or x.t > t + 0.8): continue
		var w := smoothstep(x.t - x.elan, x.t - x.elan * 0.35, t) * (1.0 - smoothstep(x.t + 0.16, x.t + 0.58, t))
		if w <= 0.0 and not suivi: continue
		var c := "R " if x.droite else "L "; var k := roundi(t / DT); var cote := 1.0 if x.droite else -1.0
		var face := Vector3(0.1, -1.0, -0.35 * cote).normalized() if x.poing else _tourner(p, i, clampi(k, 0, p.n - 1), x.sens); var ferme := float(x.poing); var ic := clampi(k, 0, p.n - 1)
		var sens := _tourner(p, i, ic, x.sens) + Vector3(0.0, 0.08, 0.0) if x.poing else _tourner(p, i, ic, x.mur) * 0.28 + Vector3(0.30, 1.0, 0.0) # paume levée : le coude sous la main, un peu en retrait du plan
		if res.has(c): # entre deux tapes de la même main
			var a: Array = res[c]; var u: float = smoothstep(0.15, 0.85, (t - avant.t) / (apres.t - avant.t)) if suivi else w / (w + a[0])
			res[c] = [1.0 if suivi else maxf(a[0], w), Vector3.ZERO, (a[2] as Vector3).lerp(face, u).normalized(), lerpf(a[3], ferme, u), (a[4] as Vector3).lerp(sens, u)]
		else: res[c] = [w, Vector3.ZERO, face, ferme, sens * smoothstep(-0.35, -0.08, t - x.t) if x == apres and not suivi else sens] # le bras qui se lève place son coude peu à peu
	if not res.is_empty():
		var l: Array = p.cles[i]; var k := 0
		while k < l.size() - 2 and l[k + 1][0] <= t: k += 1
		var a: Array = l[k]; var b: Array = l[k + 1]; var d: float = b[0] - a[0]; var u := clampf((t - a[0]) / maxf(d, 0.001), 0.0, 1.0)
		for c in res:
			res[c][1] = _hermite(a[1], a[3] * d, b[1], b[2] * d, u)
			res[c][4] = (_avant_bras(res[c][1], res[c][4], p.tailles[i]) as Vector3).lerp(res[c][4], res[c][3])
	var s: Dictionary = p.saluts[i]
	if s.is_empty() or t < s.a or t > s.c + MONTE: return res
	var w := smoothstep(s.a, s.a + 0.16, t) * (1.0 - smoothstep(s.c + MONTE - 0.20, s.c + MONTE, t)); var leve := smoothstep(s.a + 0.04, s.a + MONTE, t) * (1.0 - smoothstep(s.c, s.c + MONTE - 0.08, t)); var fondu := smoothstep(s.b - 0.05, s.b + 0.45, t)
	var ga := _saluer(s.ga, t, s.h, p.tailles[i]); var gb := _saluer(s.gb, t + 3.7, s.h, p.tailles[i])
	for c in ["L ", "R "]:
		var x: Array = [lerpf(ga[c][0], gb[c][0], fondu) * w, (ga[c][1] as Vector3).lerp(gb[c][1], fondu), (ga[c][2] as Vector3).lerp(gb[c][2], fondu).normalized(), 0.0, (ga[c][3] as Vector3).lerp(gb[c][3], fondu)]
		var bas := Vector3(0.16, 0.98 * p.tailles[i], 0.30 if c == "R " else -0.30)
		if res.has(c): bas = res[c][1]
		x[1] = bas.lerp(Vector3(0.52, 1.36 * p.tailles[i], bas.z * 0.85), leve).lerp(Vector3(0.52, 1.36 * p.tailles[i], bas.z * 0.85).lerp(x[1], leve), leve) # les mains montent et descendent devant lui, pas sur les côtés
		x[4] = _avant_bras(x[1], x[4], p.tailles[i])
		if res.has(c): # il tape encore dans une main
			var y: Array = res[c]; var k := clampf(x[0] / maxf(0.001, x[0] + y[0]), 0.0, 1.0)
			x = [maxf(x[0], y[0]), x[1], (y[2] as Vector3).lerp(x[2], k).normalized(), y[3] * (1.0 - k), (y[4] as Vector3).lerp(x[4], k)]
		if x[0] > 0.0: res[c] = x
	return res
const MONTE := 0.55 ## s pour lever ou baisser les bras au salut
## Sens de l'avant-bras d'une main ouverte : celui du geste quand elle est levée ; à hauteur de taille, il va vers l'avant.
static func _avant_bras(ou: Vector3, sens: Vector3, ho: float) -> Vector3:
	return Vector3(0.9, 0.15, 0.1 * signf(ou.z)).lerp(sens, smoothstep(1.08 * ho, 1.42 * ho, ou.y))
static func _hermite(a: Vector3, va: Vector3, b: Vector3, vb: Vector3, u: float) -> Vector3:
	var u2 := u * u; var u3 := u2 * u
	return a * (2.0 * u3 - 3.0 * u2 + 1.0) + va * (u3 - 2.0 * u2 + u) + b * (3.0 * u2 - 2.0 * u3) + vb * (u3 - u2)
## Gestes du salut : bras levés, applaudissements, signe de la main. Chacun a sa cadence, qui flotte, et son ampleur. Les coudes restent sous les mains : le voisin est à un mètre.
## Par main : part, place, paume, sens de l'avant-bras.
static func _saluer(quoi: int, t: float, a: float, ho: float) -> Dictionary:
	var b := h(a * 57.0 + 1.0); var c := h(a * 91.0 + 2.0)
	match quoi:
		0: # bras levés
			var o := sin(t * lerpf(2.0, 3.4, b) + a * 6.0)
			return {"L ": [1.0, Vector3(0.20, (1.98 + 0.05 * o + 0.05 * c) * ho, -0.29 - 0.03 * o), Vector3(0.9, 0.0, 0.3), Vector3(0.15, 1.0, -0.08)], "R ": [1.0, Vector3(0.20, (1.98 - 0.05 * sin(t * 2.7 + b * 6.0) + 0.05 * c) * ho, 0.29 + 0.03 * o), Vector3(0.9, 0.0, -0.3), Vector3(0.15, 1.0, 0.08)]}
		1: # applaudissements, devant la poitrine ou au-dessus de la tête
			var phi := t * lerpf(17.0, 27.0, b) + 1.3 * sin(t * 1.1 + c * 6.0); var ouvre := 1.0 - pow(0.5 + 0.5 * sin(phi), 1.4)
			var haut := 1.34 + 0.10 * c if a < 0.6 else 1.90 + 0.06 * c
			var e := 0.004 + lerpf(0.09, 0.15, c) * ouvre
			return {"L ": [1.0, Vector3(0.36, haut * ho, -e), Vector3(0.15, 0.1, 1.0), Vector3.ZERO], "R ": [1.0, Vector3(0.36, haut * ho, e), Vector3(0.15, 0.1, -1.0), Vector3.ZERO]}
	var o := sin(t * lerpf(8.0, 12.0, b) + a * 6.0) # signe de la main
	var l := ["R ", "L "] if c < 0.75 else ["L ", "R "]; var cote := 1.0 if l[0] == "R " else -1.0
	return {l[0]: [1.0, Vector3(0.22, 1.90 * ho, (0.33 + 0.09 * o) * cote), Vector3(1.0, 0.1, 0.15 * o), Vector3(0.15, 1.0, 0.25 * o * cote)], l[1]: [0.0, Vector3(0.18, 1.0 * ho, -0.30 * cote), Vector3(0.3, 0.0, cote), Vector3.ZERO]}

# ---------- instantanés
## Ce que l'affichage doit savoir à un pas donné. L'entrée finie, c'est l'instantané du match lui-même.
static func photo(p: Plan, k: int, menes := []) -> PackedFloat32Array:
	if k >= p.n - 1:
		for i in 14: menes.append({})
		return p.fin
	var a := p.base.duplicate(); var t := k * DT
	for i in 16:
		var o := i * I.N
		a[o + I.X] = p.x[i][k]; a[o + I.Z] = p.z[i][k]; a[o + I.CAP] = p.cap[i][k]; a[o + I.PHASE] = p.ph[i][k]
		a[o + I.VX] = (p.x[i][k] - p.x[i][k - 1]) / DT if k > 0 else (p.x[i][1] - p.x[i][0]) / DT; a[o + I.VZ] = (p.z[i][k] - p.z[i][k - 1]) / DT if k > 0 else (p.z[i][1] - p.z[i][0]) / DT
		var ex := Vector3(1.0, 1.0 / p.tailles[i], 1.0)
		var b := bras(p, i, t) if i < 14 else {}
		if i < 14: menes.append(b)
		for c in b:
			var v: Vector3 = b[c][1] * ex; var d := I.G_X if c == "L " else I.D_X
			a[o + d] = v.x; a[o + d + 1] = v.y; a[o + d + 2] = v.z
		var r := _regard(p, i, k, t)
		a[o + I.R_X] = r.x; a[o + I.R_Y] = r.y; a[o + I.R_Z] = r.z
	a[I.TEMPS] = t
	_ballon(p, a, t)
	return a
static func _visage(p: Plan, i: int, k: int) -> Vector3:
	return Vector3(p.x[i][k], 1.66 * p.tailles[i], p.z[i][k])
static func _regard(p: Plan, i: int, k: int, t: float) -> Vector3:
	var o := i * I.N; var fin := Vector3(p.fin[o + I.R_X], p.fin[o + I.R_Y], p.fin[o + I.R_Z])
	if t > p.j.fin - 0.9: return fin
	var c := p.cap[i][k]; var devant := Vector3(p.x[i][k] + cos(c) * 8.0, 1.6 * p.tailles[i], p.z[i][k] + sin(c) * 8.0)
	if i > 13:
		if i == 14 and t > p.j.ballon - 0.3 and t < p.j.ballon + 0.75: return Vector3(0.0, 0.1, 0.0)
		return devant if t < p.j.salut + 1.0 or Vector2(p.x[i][k] - p.fin[o + I.X], p.z[i][k] - p.fin[o + I.Z]).length() > 1.0 else fin
	for x: Tape in p.tapes[i]:
		if x.t > t - 0.06 and x.t < t + 1.3: return _visage(p, x.vers, k)
	var s: Dictionary = p.saluts[i]
	if t > s.a and t < s.c + 0.2: # un point des tribunes, qui glisse lentement
		var cote := 1.0 if t < s.b else -1.0
		return Vector3(p.x[i][k] * 1.3 + 5.0 * sin(t * 0.9 + s.h * 6.0), 4.2 + 2.0 * s.h, 18.0 * cote)
	if t < s.a: return Vector3(signf(p.x[i][k]), 1.6, RANG_Z - 0.6) # vers ceux qui arrivent
	return devant
static func _ballon(p: Plan, a: PackedFloat32Array, t: float) -> void:
	var o := 14 * I.N; var u: float = t - p.j.ballon; const DUREE := 1.0
	if u >= DUREE * 0.45: # posé au centre : l'instantané du match le dit déjà
		if u < DUREE:
			a[o + I.ACTION] = Joueur.RAMASSE; a[o + I.AT] = u; a[o + I.AD] = DUREE; a[o + I.BRAS] = 1.0 if u < DUREE * 0.55 else 0.0
			_mains(a, o, Vector3(0.50, 0.14, 0.0).lerp(Vector3(0.3, 0.8, 0.0), smoothstep(0.45, 0.7, u)), 0.13 + 0.15 * smoothstep(0.45, 0.6, u))
		return
	var bas := smoothstep(0.0, 0.42, u); a[o + I.BRAS] = 1.0; a[o + I.PORTE] = 1.0
	if u > 0.0: a[o + I.ACTION] = Joueur.RAMASSE; a[o + I.AT] = u; a[o + I.AD] = DUREE
	_mains(a, o, Vector3(0.27, 1.06, 0.05).lerp(Vector3(0.50, 0.14, 0.0), bas), 0.10)
	var c := a[o + I.CAP]; var b := Vector3(a[o + I.X] + cos(c) * 0.3, 1.0, a[o + I.Z] + sin(c) * 0.3).lerp(Vector3(0, p.fin[I.BALLON + 1], 0), bas)
	for m in [I.BALLON, I.MAIN]: a[m] = b.x; a[m + 1] = b.y; a[m + 2] = b.z
	a[I.BALLON + 7] = Regles.B_TENU; a[I.BALLON + 8] = 14
static func _mains(a: PackedFloat32Array, o: int, m: Vector3, e: float) -> void:
	a[o + I.G_X] = m.x; a[o + I.G_Y] = m.y; a[o + I.G_Z] = m.z - e; a[o + I.D_X] = m.x; a[o + I.D_Y] = m.y; a[o + I.D_Z] = m.z + e
