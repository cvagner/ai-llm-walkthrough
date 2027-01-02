class_name Suivi extends RefCounted
## Vue rapprochée : la caméra suit un joueur de derrière, tournée vers le but attaqué.
## Deux mécanismes la rendent fluide. Un ressort amorti absorbe les appuis et les crochets du joueur suivi. Quand ce joueur ou le sens de l'attaque change, la vue voulue saute d'un coup : l'écart avec la vue montrée se résorbe alors par une courbe qui garde la place, la vitesse et l'accélération du départ et arrive à l'arrêt. Elle tourne ainsi autour du joueur au lieu de traverser la scène.
## Les deux se calculent exactement, quelle que soit la durée de l'image. Ne fait que regarder : rien n'est écrit dans la simulation.

const I = preload("res://vue/instantane.gd")
const FOV := 43.0
const RECUL := 7.2       ## m derrière le joueur
const HAUT := 3.4        ## m : au-dessus des têtes et des buts
const AVANT := 6.0       ## m devant lui, le point visé
const VISE := 1.3        ## m, sa hauteur
const RESSORT := 6.4     ## 1/s : 0,3 s de retard sur un joueur lancé
const MARGE := 2.5       ## 1/s : plus lent, pour garder dans le cadre un ballon qui va de main en main
const LATERAL := 2.5     ## m de décalage au plus vers le ballon
const ELOIGNE := 2.0     ## m de recul en plus, au plus, quand le ballon est entre la caméra et le joueur : en défense
const PRES := 8.0        ## m : plus près du but, la vue ne pivote pas davantage
const BORDS := Vector2(24.2, 13.3) ## m, le long du terrain et en travers : la caméra s'arrête devant les tribunes
const SAUT := 2.0        ## m d'un coup : le joueur a été replacé (mi-temps, exercice), la vue saute avec lui
const ENTREE := 1.1      ## s pour venir d'une autre vue

var pos := Vector3.ZERO
var but := Vector3.ZERO
var fov := FOV
var ecoule := 0.0        ## s depuis l'image précédente, même quand le jeu est arrêté
var tient := false       ## elle avait déjà l'image ; sinon, elle vient d'une autre vue
var qui := -1            ## joueur suivi
var sens := 0.0          ## vers quel but
var _x := Vector3.ZERO   ## place au sol (x, z) et cap (y), lissés par le ressort
var _v := Vector3.ZERO
var _ecart := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO] ## à résorber : place et cap, vitesse, accélération
var _duree := 0.0
var _age := 0.0
var _retourne := false   ## elle change de but
var _m := Vector2.ZERO   ## décalage vers le ballon, recul en plus
var _mv := Vector2.ZERO
var _de := []            ## vue quittée
var _entre := 0.0
var _f: PackedFloat32Array ## image précédente
var _g: PackedFloat32Array
var _a := 0.0

## Une image de plus. Vrai si la vue a sauté.
func suivre(jeu: Node3D, dt: float, net: bool) -> bool:
	var s: Simulation = jeu.s; var fini := s.phase == Regles.Phase.FIN; var reste: bool = fini or jeu.but_a > 0 or not s.entr.is_empty() and s.poss != 0 # un but : on reste sur le tireur, face au but, jusqu'au ralenti ; à l'exercice, jusqu'à l'essai suivant
	if fini: dt = ecoule # le jeu s'arrête au coup de sifflet final ; lancée, la vue finit son mouvement
	var n := _choisir(s, jeu.cmd, reste); var d: float = sens if sens != 0.0 and (reste or s.poss < 0) else s.dir[maxi(s.poss, 0)]
	var f: PackedFloat32Array = jeu.avant; var g: PackedFloat32Array = jeu.apres; var a := clampf(jeu.acc / Regles.DT, 0.0, 1.0)
	var ou := _place(f, g, a, n); var c := _cible(ou, d); var saut := net
	if not tient and not net: _de = [jeu.c_pos, jeu.c_but, jeu.c_fov]; _entre = 0.0
	elif net: _de = []
	if tient and not net and _place(_f, _g, _a, n).distance_to(ou) > SAUT: saut = true; _de = []
	if saut or not tient: _x = c; _v = Vector3.ZERO; _duree = 0.0; _age = 0.0; _retourne = false
	elif dt > 0.0:
		var c0 := _cible(_place(_f, _g, _a, n), d)
		c0.y = _x.y + angle_difference(_x.y, c0.y); c.y = c0.y + angle_difference(c0.y, c.y)
		var u := (c - c0) / dt
		if n != qui or d != sens: _raccorder(c0 - u * (2.0 / RESSORT), u, s.phase == Regles.Phase.JEU)
		var v := _v - u; var p := (v + (_x - c0) * RESSORT + u * 2.0) * dt; var e := exp(-RESSORT * dt) # solution exacte pour une cible qui avance d'un trait pendant l'image
		_x = c - u * (2.0 / RESSORT) + (_x - c0 + u * (2.0 / RESSORT) + p) * e; _v = u + (v - p * RESSORT) * e; _age += dt
	if _age >= _duree: _retourne = false
	_degager(f, g, a, c, -1.0 if saut or not tient else dt)
	qui = n; sens = d; _f = f; _g = g; _a = a; tient = true
	_poser(dt)
	return saut

## Le joueur dirigé, sinon celui qui a le ballon ou va le recevoir ; pendant un arrêt, celui qui jouera. À défaut, on reste sur le même.
func _choisir(s: Simulation, c: Commande, reste: bool) -> int:
	if c.joueur >= 0: return c.joueur
	var h := s.porteur(); var n := qui
	if reste and qui >= 0: pass
	elif s.phase == Regles.Phase.ARRET: n = s.rs.exec if s.auto or s.poss == c.team else c.choisi if c.choisi >= 0 and not s.p[c.choisi].off else _defenseur(s, c.team)
	elif h != null and (s.auto or s.poss == c.team or qui < 0): n = h.id
	elif s.b.kind == Regles.K_PASSE and s.b.cible >= 0 and (s.auto or s.p[s.b.cible].team == c.team): n = s.b.cible # la vue part avec le ballon : elle est là quand il arrive
	return n if n >= 0 else 3

## Celui que l'aide désignera à la reprise : le plus proche du ballon. On n'en change pas pour quelques centimètres, pendant que tous se replacent.
func _defenseur(s: Simulation, e: int) -> int:
	var loin := func(i: int) -> float: return INF if s.p[i].off else Vector2(s.p[i].x - s.b.x, s.p[i].z - s.b.z).length()
	var n := e * 7 + 1
	for r in range(2, 7): if loin.call(e * 7 + r) < loin.call(n): n = e * 7 + r
	return qui if qui >= 0 and s.p[qui].team == e and s.p[qui].role != 0 and loin.call(qui) < loin.call(n) + 0.5 else n

func _place(f: PackedFloat32Array, g: PackedFloat32Array, a: float, n: int) -> Vector2:
	var o := n * I.N; var x := Vector2(f[o + I.X], f[o + I.Z]); var y := Vector2(g[o + I.X], g[o + I.Z])
	return y if x.distance_to(y) > SAUT else x.lerp(y, a) # replacé d'un coup : rien entre les deux
## Place du joueur et cap de la vue : vers le but, un peu rentré vers l'axe.
func _cible(ou: Vector2, d: float) -> Vector3:
	return Vector3(ou.x, atan2(-ou.y * 0.5, d * maxf(PRES, 20.0 - d * ou.x)), ou.y)

## La vue voulue passe d'un coup à un autre joueur ou à l'autre but : x et v, sa nouvelle place et sa nouvelle allure.
func _raccorder(x: Vector3, v: Vector3, en_jeu: bool) -> void:
	var r := _reste(); var e: Vector3 = _x + r[0] - x; var w: Vector3 = _v + r[1] - v
	e.y = wrapf(e.y, -PI, PI)
	if absf(e.y) > 2.6 and signf(e.y) * w.y > 1.0: e.y -= signf(e.y) * TAU # déjà lancée : elle ne repart pas dans l'autre sens
	_ecart = [e, w, r[2]]; _x = x; _v = v; _age = 0.0
	_retourne = absf(e.y) > 1.2
	_duree = clampf(maxf(0.6 + 0.035 * Vector2(e.x, e.z).length(), (0.9 if en_jeu else 1.4) * absf(e.y) / PI), 0.6, 1.6)
## Écart encore à résorber, sa vitesse et son accélération : polynôme de degré 5, nul avec ses deux dérivées au bout de la durée.
func _reste() -> Array:
	if _age >= _duree: return [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var p: Vector3 = _ecart[0]; var v: Vector3 = _ecart[1] * _duree; var a: Vector3 = _ecart[2] * _duree * _duree; var t := _age / _duree
	var c3 := p * -10.0 - v * 6.0 - a * 1.5; var c4 := p * 15.0 + v * 8.0 + a * 1.5; var c5 := p * -6.0 - v * 3.0 - a * 0.5
	return [p + (v + (a * 0.5 + (c3 + (c4 + c5 * t) * t) * t) * t) * t, (v + (a + (c3 * 3.0 + (c4 * 4.0 + c5 * 5.0 * t) * t) * t) * t) / _duree, (a + (c3 * 6.0 + (c4 * 12.0 + c5 * 20.0 * t) * t) * t) / (_duree * _duree)]

## Le ballon reste dans le cadre : la vue se décale vers lui, et recule s'il est derrière le joueur.
func _degager(f: PackedFloat32Array, g: PackedFloat32Array, a: float, c: Vector3, dt: float) -> void:
	var b := (Vector2(lerpf(f[I.BALLON], g[I.BALLON], a), lerpf(f[I.BALLON + 2], g[I.BALLON + 2], a)) - Vector2(c.x, c.z)).rotated(-c.y) # devant, puis à droite
	var m := Vector2(LATERAL * tanh(0.4 * b.y / LATERAL), clampf(4.0 - RECUL - b.x, 0.0, ELOIGNE))
	if dt < 0.0: _m = m; _mv = Vector2.ZERO; return
	var p := (_mv + (_m - m) * MARGE) * dt; var e := exp(-MARGE * dt); _m = m + (_m - m + p) * e; _mv = (_mv - p * MARGE) * e

func _poser(dt: float) -> void:
	var x: Vector3 = _x + _reste()[0]; var av := Vector3(cos(x.y), 0.0, sin(x.y)); var ici := Vector3(x.x - av.z * _m.x, 0.0, x.z + av.x * _m.x)
	pos = ici - av * (RECUL + _m.y); pos = Vector3(_retenir(pos.x, BORDS.x), HAUT, _retenir(pos.z, BORDS.y)); but = ici + av * AVANT + Vector3(0.0, VISE, 0.0); fov = FOV
	if _de.is_empty(): return
	_entre += dt; var k := minf(1.0, _entre / ENTREE); k = k * k * k * (10.0 + k * (6.0 * k - 15.0))
	pos = (_de[0] as Vector3).lerp(pos, k); but = (_de[1] as Vector3).lerp(but, k); fov = lerpf(_de[2], FOV, k)
	if k >= 1.0: _de = []
## Retenue de plus en plus près du bord, sans choc : intacte au milieu, jamais au-delà.
static func _retenir(x: float, bord: float) -> float:
	return x / pow(1.0 + pow(absf(x) / bord, 8.0), 0.125)

# ---------- commandes
## Cap que l'écran donne aux directions demandées. Pendant qu'elle se retourne, c'est déjà celui d'arrivée : il ne tourne pas avec elle.
func lacet(cam: Camera3D) -> float:
	var d := cam.global_transform.basis.z if not _retourne and _de.is_empty() else -Vector3(cos(_x.y), 0.0, sin(_x.y))
	return atan2(d.x, d.z)
var _lacet := 0.0
var _garde := 0.0
var _tenue := Vector2.ZERO
## Une direction tenue pendant que la vue se retourne garde son sens dans la salle, jusqu'à ce qu'on la relâche ou qu'on en change.
func tenir(c: Commande, l: float) -> void:
	var v := Vector2(c.mx, c.mz).rotated(l); var tourne := angle_difference(_lacet, l); _lacet = l
	if v.length() < 0.05 or _garde != 0.0 and absf(v.angle_to(_tenue)) > 1.05: _garde = 0.0
	elif absf(tourne) > 0.9: _tenue = v; _garde = angle_difference(0.0, _garde + tourne)
	if _garde != 0.0: var r := Vector2(c.mx, c.mz).rotated(_garde); c.mx = r.x; c.mz = r.y
