extends RefCounted
## Volume des bras, des mains, de la tête et du tronc d'un personnage, lu sur son maillage : des suites de boules reliées, dont les centres et les rayons
## viennent des sommets que chaque os entraîne. Sert à mesurer de combien le bras de l'un entre dans le corps de l'autre.
const COTES := ["L ", "R "]
const MAIN := 8 ## à partir de ce segment d'un bras : paume et doigts
var p: Personnage
var boules: Array = []     ## [os, centre dans le repère de l'os, rayon (m)]
var bras := [[], []]       ## par côté : paires de boules reliées ; épaule, bras, avant-bras, poignet, puis paume et doigts
var tronc: Array = []
var tete: Array = []
var ou := PackedVector3Array()
var boites := [AABB(), AABB()] ## autour de chaque bras
var boite_tronc := AABB()
var boite_tete := AABB()
var _os := PackedInt32Array()

func _init(q: Personnage) -> void:
	p = q
	var par_os := {} # sommets de chaque os, dans la pose de repos du squelette
	for m in p.sk.get_children():
		if not m is MeshInstance3D or m.skin == null: continue
		for s: int in m.mesh.get_surface_count():
			var a: Array = m.mesh.surface_get_arrays(s); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var n := v.size(); var nb: int = a[Mesh.ARRAY_BONES].size() / n
			for i in n:
				var mieux := -1.0; var l := 0
				for k in nb: if a[Mesh.ARRAY_WEIGHTS][i * nb + k] > mieux: mieux = a[Mesh.ARRAY_WEIGHTS][i * nb + k]; l = a[Mesh.ARRAY_BONES][i * nb + k]
				var o := p.sk.find_bone(m.skin.get_bind_name(l)); var g: Vector3 = p.sk.get_bone_global_rest(o) * (m.skin.get_bind_pose(l) * v[i])
				if not par_os.has(o): par_os[o] = PackedVector3Array()
				par_os[o].append(g)
	for c in 2:
		var l: Array = bras[c]; var n: String = COTES[c]
		var h := _tranches(par_os, [n + "UpperArm", n + "Epaule", n + "MiBras"], n + "UpperArm", p.sk.get_bone_rest(_i(n + "Forearm")).origin.x, [0.12, 0.4, 0.7, 0.97])
		var f := _tranches(par_os, [n + "Forearm"], n + "Forearm", p.sk.get_bone_rest(_i(n + "Hand")).origin.x, [0.12, 0.5, 0.8])
		for x: Array in [[h[0], h[1]], [h[1], h[2]], [h[2], h[3]], [h[3], f[0]], [f[0], f[1]], [f[1], f[2]]]: l.append(x)
		var mg := p.sk.get_bone_global_rest(_i(n + "Hand")).affine_inverse(); var paume: PackedVector3Array = mg * (par_os[_i(n + "Hand")] as PackedVector3Array)
		var poignet: PackedVector3Array = mg * (par_os[_i(n + "Forearm")] as PackedVector3Array); poignet.append_array(paume); var zs := PackedFloat32Array(); var ys := PackedFloat32Array()
		for x in poignet: if absf(x.x) < 0.022: zs.append(x.z); ys.append(x.y)
		zs.sort(); ys.sort(); var ep := (ys[-1] - ys[0]) * 0.5; var cy := (ys[-1] + ys[0]) * 0.5 # plus large qu'épais
		for s in [0.0, 1.0]: boules.append([_i(n + "Hand"), Vector3(0.0, cy, lerpf(zs[0] + ep, zs[-1] - ep, s)), ep]); l.append([f[2], boules.size() - 1])
		for d in range(1, 5): # la paume : une bande par doigt
			var b := p.sk.get_bone_rest(_i(n + "Finger%d" % d)).origin; var avant := -1
			for u: float in [0.3, 0.9]:
				var y := PackedFloat32Array()
				for x in paume: if absf(x.x - b.x * u) < 0.02 and absf(x.z - b.z * u) < 0.014: y.append(x.y)
				y.sort(); var bas: float = y[int(y.size() * 0.05)]; var haut: float = y[int((y.size() - 1) * 0.95)]
				boules.append([_i(n + "Hand"), Vector3(b.x * u, (bas + haut) * 0.5, b.z * u), (haut - bas) * 0.5])
				if avant >= 0: l.append([avant, boules.size() - 1])
				avant = boules.size() - 1
			_doigt(par_os, l, n, d, avant)
		_doigt(par_os, l, n, 0, -1)
	var buste := [] # épaules comprises : elles ferment les côtés de la poitrine
	for n: String in ["Pelvis", "Spine", "Spine1", "Spine2", "L Clavicle", "R Clavicle", "L Epaule", "R Epaule"]: buste.append(_i(n))
	for x: Array in [["Pelvis", 0.0], ["Spine", 0.25], ["Spine1", 0.5], ["Spine2", 0.72], ["Spine2", 0.9]]: _galettes(par_os, x[0], buste, [x[1] * 0.8 + 0.12], tronc)
	_galettes(par_os, "Head", par_os.keys().filter(func(o: int) -> bool: return _sous(o, _i("Head"))), [0.12, 0.35, 0.6, 0.85], tete)
	ou.resize(boules.size())
	for x: Array in boules: if not _os.has(x[0]): _os.append(x[0])
func _i(n: String) -> int: return p._os_i(n)
func _sous(o: int, de: int) -> bool:
	while o >= 0 and o != de: o = p.sk.get_bone_parent(o)
	return o == de
## Boules le long d'un os, à ces fractions de sa longueur : centre et rayon de la tranche de peau ou de tissu.
func _tranches(par_os: Dictionary, noms: Array, os: String, long: float, parts: Array) -> Array:
	var inv := p.sk.get_bone_global_rest(_i(os)).affine_inverse(); var l := []; var v := PackedVector3Array()
	for n: String in noms: if par_os.has(_i(n)): v.append_array(inv * (par_os[_i(n)] as PackedVector3Array))
	for u: float in parts:
		var m := Vector3.ZERO; var n := 0; var proches := Array(v); proches.sort_custom(func(a: Vector3, b: Vector3) -> bool: return absf(a.x - u * long) < absf(b.x - u * long)); proches = proches.slice(0, 22)
		var bas := Vector3.INF; var haut := -Vector3.INF
		for x: Vector3 in proches: bas = bas.min(x); haut = haut.max(x)
		m = (bas + haut) * 0.5; m.x = u * long
		var r := []
		for x: Vector3 in proches: r.append(Vector2(x.y - m.y, x.z - m.z).length())
		r.sort(); boules.append([_i(os), m, r[int(r.size() * 0.75)]]); l.append(boules.size() - 1)
	return l
func _doigt(par_os: Dictionary, l: Array, n: String, d: int, avant: int) -> void:
	for ph: String in ["", "1", "2"]:
		var o := _i(n + "Finger%d" % d + ph); var v: PackedVector3Array = p.sk.get_bone_global_rest(o).affine_inverse() * (par_os[o] as PackedVector3Array); var bas := Vector3.INF; var haut := -Vector3.INF
		for x in v: bas = bas.min(x); haut = haut.max(x)
		var m := (bas + haut) * 0.5; var r := []
		for x in v: r.append(Vector2(x.y - m.y, x.z - m.z).length())
		r.sort(); var ray: float = r[int(r.size() * 0.7)]; var long := p.sk.get_bone_rest(_i(n + "Finger%d" % d + ("1" if ph == "" else "2"))).origin.x if ph != "2" else haut.x - ray
		boules.append([o, Vector3(0.0, m.y * 0.5, m.z * 0.5), ray])
		if avant >= 0: l.append([avant, boules.size() - 1])
		avant = boules.size() - 1
		if ph == "2": boules.append([o, Vector3(long, m.y, m.z), ray * 0.9]); l.append([avant, boules.size() - 1])
## Tranches à plat d'une tête ou d'un tronc : deux boules côte à côte, aussi larges et épaisses que la tranche.
func _galettes(par_os: Dictionary, os: String, liste: Array, parts: Array, vers: Array) -> void:
	var v := PackedVector3Array(); var inv := p.sk.get_bone_global_rest(_i(os)).affine_inverse()
	for o: int in liste: if par_os.has(o): v.append_array(par_os[o])
	var ys := PackedFloat32Array()
	for x in v: ys.append(x.y)
	ys.sort(); var y0 := ys[int(ys.size() * 0.01)]; var y1 := ys[int((ys.size() - 1) * 0.99)]
	for u: float in parts:
		var y := lerpf(y0, y1, u); var xs := PackedFloat32Array(); var zs := PackedFloat32Array(); var pas := maxf(0.03, (y1 - y0) * 0.14)
		for x in v: if absf(x.y - y) < pas: xs.append(x.x); zs.append(x.z)
		xs.sort(); zs.sort(); var n := xs.size() - 1
		if n < 6: continue
		var a := Vector2(xs[int(n * 0.04)], xs[int(n * 0.96)]); var b := Vector2(zs[int(n * 0.04)], zs[int(n * 0.96)]); var c := Vector3((a.x + a.y) * 0.5, y, (b.x + b.y) * 0.5); var hx := (a.y - a.x) * 0.5; var hz := (b.y - b.x) * 0.5; var r := minf(hx, hz)
		var e := Vector3(hx - r, 0.0, 0.0) if hx > hz else Vector3(0.0, 0.0, hz - r)
		for s in [-1.0, 1.0]: boules.append([_i(os), inv * (c + e * s), r])
		vers.append([boules.size() - 2, boules.size() - 1])

## Place les boules d'après la pose du moment.
func suivre() -> void:
	var t := {}; var g := p.sk.global_transform
	for o in _os: t[o] = g * p.sk.get_bone_global_pose(o)
	for i in boules.size(): ou[i] = (t[boules[i][0]] as Transform3D) * (boules[i][1] as Vector3)
	for c in 2: boites[c] = _boite(bras[c])
	boite_tronc = _boite(tronc); boite_tete = _boite(tete)
func rayon(i: int) -> float: return boules[i][2] * p.scale.x
func _boite(l: Array) -> AABB:
	var b := AABB(ou[l[0][0]], Vector3.ZERO)
	for x: Array in l: for i: int in x: var r := rayon(i); b = b.merge(AABB(ou[i] - Vector3.ONE * r, Vector3.ONE * r * 2.0))
	return b
## De combien deux suites de boules se recouvrent (m ; négatif : écart), et les deux segments en cause.
static func recouvrir(a: RefCounted, la: Array, b: RefCounted, lb: Array) -> Array:
	var pire := [-INF, 0, 0]
	for i in la.size():
		var a0: Vector3 = a.ou[la[i][0]]; var a1: Vector3 = a.ou[la[i][1]]; var ra0: float = a.rayon(la[i][0]); var ra1: float = a.rayon(la[i][1])
		for j in lb.size():
			var b0: Vector3 = b.ou[lb[j][0]]; var b1: Vector3 = b.ou[lb[j][1]]; var rb0: float = b.rayon(lb[j][0]); var rb1: float = b.rayon(lb[j][1])
			if ((a0 + a1) - (b0 + b1)).length() * 0.5 > (a0.distance_to(a1) + b0.distance_to(b1)) * 0.5 + maxf(ra0, ra1) + maxf(rb0, rb1) + 0.02: continue
			var q := Geometry3D.get_closest_points_between_segments(a0, a1, b0, b1)
			var d := lerpf(ra0, ra1, a0.distance_to(q[0]) / maxf(0.0001, a0.distance_to(a1))) + lerpf(rb0, rb1, b0.distance_to(q[1]) / maxf(0.0001, b0.distance_to(b1))) - q[0].distance_to(q[1])
			if d > pire[0]: pire = [d, i, j]
	return pire
static func partie(i: int) -> String:
	return "bras" if i < 3 else "coude" if i == 3 else "avant-bras" if i < MAIN else "main"

## Tout ce qui se traverse à un instant, d'une personne à une autre : [qui, chez qui, quoi, dans quoi, profondeur (m), mains qui se tapent]. tapes : [instant, i, o, côté] ; juste : durée du contact permis, de part et d'autre (s).
static func fouiller(l: Array, tapes: Array, t: float, juste: float) -> Array:
	var res := []; var a_moi := tapes.filter(func(x: Array) -> bool: return absf(x[0] - t) <= juste)
	for v: RefCounted in l: v.suivre()
	for i in l.size():
		for o in l.size():
			if i == o or (l[i].p.position as Vector3).distance_to(l[o].p.position) > 2.2: continue
			for c in 2:
				var moi: Array = l[i].bras[c]; var b: AABB = l[i].boites[c]
				if b.intersects(l[o].boite_tete): _ajouter(res, recouvrir(l[i], moi, l[o], l[o].tete), i, o, "tête", false)
				if b.intersects(l[o].boite_tronc): _ajouter(res, recouvrir(l[i], moi, l[o], l[o].tronc), i, o, "tronc", false)
				if i > o: continue
				for d in 2:
					if not b.intersects(l[o].boites[d]): continue
					var permis := c == d and a_moi.any(func(x: Array) -> bool: return x[3] == c and (x[1] == i and x[2] == o or x[1] == o and x[2] == i))
					if not permis: _ajouter(res, recouvrir(l[i], moi, l[o], l[o].bras[d]), i, o, "", false); continue
					_ajouter(res, recouvrir(l[i], moi.slice(MAIN), l[o], l[o].bras[d].slice(MAIN)), i, o, "main", true)
					_ajouter(res, recouvrir(l[i], moi.slice(0, MAIN), l[o], l[o].bras[d]), i, o, "", false); _ajouter(res, recouvrir(l[o], l[o].bras[d].slice(0, MAIN), l[i], moi.slice(MAIN)), o, i, "main", false)
	return res
static func _ajouter(res: Array, r: Array, i: int, o: int, dans: String, permis: bool) -> void:
	if r[0] > 0.0: res.append([i, o, "main" if permis else partie(r[1]), dans if dans != "" else partie(r[2]), r[0], permis])
