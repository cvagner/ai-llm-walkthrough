class_name Contact extends RefCounted
## Le défenseur touche vraiment le corps affiché de celui qu'il pousse, tire ou ceinture. La simulation dit qui, quand, avec quel geste et de quel côté (Chocs) ;
## ici ses mains se lèvent à l'approche, se posent sur la surface de l'autre, l'accompagnent pendant qu'il part, puis le quittent. Il s'engage d'un pas quand ses bras seuls n'y arriveraient pas.
## Affichage seul. L'autre prend sa pose avant lui (ordre), sans quoi ses mains auraient une image de retard.
## Repère du squelette : +z vers l'avant, +x à gauche.

const I = preload("res://vue/instantane.gd")
## Rayon du tronc habillé (cm), sans les bras, autour de l'axe x = 0, z = -0,01 : une ligne par hauteur (HAUTS, squelette au repos), une colonne tous les 15 degrés, de devant à derrière.
## Relevé sur corps.res et corps_f.res ; à refaire si les corps changent (tests/contact.gd le verrait).
const HAUTS := [0.95, 1.05, 1.15, 1.25, 1.35, 1.45]
static var TRONC := [PackedFloat32Array([
	16.5, 16.3, 16.8, 16.9, 16.8, 16.8, 15.6, 14.7, 12.8, 11.8, 10.2, 9.5, 9.5,
	15.7, 15.7, 16.3, 16.1, 16.1, 15.7, 15.0, 14.4, 12.5, 11.6, 10.7, 10.2, 10.3,
	15.6, 15.4, 15.9, 15.4, 15.4, 15.2, 15.0, 14.1, 13.0, 12.0, 11.1, 10.5, 10.4,
	15.5, 15.3, 15.8, 15.6, 16.1, 16.0, 16.5, 15.8, 14.9, 13.4, 12.6, 11.5, 11.1,
	14.7, 14.8, 15.7, 16.6, 18.4, 18.4, 18.5, 18.6, 18.7, 16.0, 14.3, 13.0, 12.7,
	10.4, 10.7, 11.3, 12.2, 14.8, 15.3, 15.8, 16.3, 16.7, 13.9, 12.4, 11.2, 10.9,
]), PackedFloat32Array([
	14.4, 14.5, 15.3, 15.5, 15.7, 15.9, 15.1, 14.1, 12.2, 11.3, 9.6, 8.8, 8.8,
	12.7, 12.6, 13.3, 13.3, 13.9, 13.7, 13.6, 13.1, 11.7, 10.7, 9.9, 9.2, 9.2,
	11.9, 11.9, 12.1, 11.8, 12.0, 11.9, 12.3, 11.5, 10.9, 10.2, 9.6, 9.1, 9.1,
	15.0, 15.2, 14.8, 14.0, 13.7, 13.3, 13.7, 13.1, 12.6, 11.5, 11.1, 10.4, 10.1,
	13.9, 14.3, 14.8, 15.0, 15.9, 15.9, 15.8, 15.8, 15.8, 14.0, 13.0, 12.1, 12.0,
	9.0, 9.3, 9.7, 10.3, 12.6, 13.2, 13.8, 14.4, 15.0, 12.7, 11.3, 10.3, 10.0,
])]
const EPAULE := [0.080, 0.058] ## rayon de l'épaule, autour de sa jointure
const TIENT := [0.0, 0.24, 0.34, 0.40] ## durée du contact selon le geste (s)
const QUITTE := 0.20       ## puis le temps de ramener les mains
const PAS := 0.34          ## il s'avance d'autant, au plus (m)
const PENCHE := [0.16, 0.26, 0.22, 0.26] ## buste engagé (rad)
const PLI := [0.02, 0.03, 0.05, 0.15]
const PORTEE := [0.50, 0.48, 0.54, 0.45] ## de l'épaule à la paume, bras encore pliés (m)
const LONG := 0.60         ## au plus loin, et au plus près : en deçà, le coude n'a plus de place
const COURT := 0.34
const RECUL := 0.16
const SONDES := [Vector4(0.010, 0.005, 0.0, 0.026), Vector4(0.075, 0.012, 0.0, 0.020), Vector4(0.160, 0.008, 0.03, 0.010), Vector4(0.160, 0.008, -0.03, 0.010)] ## le long de la main, vers la paume, de côté, rayon
const GLISSE := 0.5        ## rad
const ANNONCE := 14       ## images
const LARGE := 0.30        ## poignet de l'autre tenu à cette distance de sa colonne : demi-épaisseur du buste, plus la main

var k := 0.0                ## part du geste dans la pose
var avance := Vector3.ZERO  ## pas vers l'autre, dans la salle (m)
var _kv := 0.0              ## vitesses des deux : rien ne part ni ne s'arrête d'un coup
var _av := Vector3.ZERO
var _corps := Vector3.ZERO  ## tangage, lacet, pli
var _cv := Vector3.ZERO
var _poids := 0.0           ## ses bras ne sont plus à l'allure captée : vient avec le geste, s'efface plus lentement que lui
var _cran := 0.0            ## des mains levées (0) à la prise propre au geste (1)
var buste := Vector3.ZERO   ## tangage, lacet, roulis ajoutés (rad)
var pli := 0.0
var _v: Personnage          ## l'autre
var _mains := [[], []]      ## gauche, droite : point touché et normale, dans la salle ; vide : cette main ne touche pas
var _prise := [[], []]      ## les mêmes, sur son corps au repos
var _phi := 0.0             ## d'où il touche, autour de l'autre (rad)
var _serre := 0.0
var _lache := 0.0           ## les mains s'écartent avant de revenir
var _vu := [Vector3.ZERO, Vector3.ZERO]    ## le même point à l'image d'avant, et de combien il a bougé depuis : la main posée part avec lui
var _porte := [Vector3.ZERO, Vector3.ZERO]
var _main := [Vector3.ZERO, Vector3.ZERO]  ## poignets, dans la salle, et leur vitesse par rapport au corps touché
var _mv := [Vector3.ZERO, Vector3.ZERO]
var _libre := [Vector3.ZERO, Vector3.ZERO] ## où ils seraient sans ce geste, à l'image d'avant
var _avant := [Vector3.ZERO, Vector3.ZERO] ## direction des avant-bras, amortie : la main suit l'avant-bras qui suit la main, sans cela elle vibrerait
var _tronc: Array[Transform3D] = [] ## du corps au repos de l'autre à la salle, du ventre à la poitrine
var _inv: Array[Transform3D] = []
var _os := PackedVector3Array() ## ses bras et sa tête, dans la salle
var _vers := Vector3.ZERO
var _moule := [false, false]
var _doigts := [Vector3.ZERO, Vector3.ZERO]

## Ordre dans lequel les joueurs prennent leur pose : ceux qui vont toucher quelqu'un après les autres.
static func ordre(g: PackedFloat32Array) -> Array[int]:
	var r: Array[int] = []; var fin: Array[int] = []
	for i in I.JOUEURS:
		if g[i * I.N + I.GE_V] > 0.0: fin.append(i)
		else: r.append(i)
	r.append_array(fin)
	return r

## Un geste commence dans la dernière image du film : les précédentes l'annoncent. Au ralenti, ses mains sont là quand le choc arrive, même sur un joueur qui vient de recevoir le ballon.
static func annoncer(film: Array[PackedFloat32Array], k := -1) -> void:
	if k < 0: k = film.size() - 1
	for o in range(0, 14 * I.N, I.N):
		if film[k][o + I.GE_T] <= 0.0 or film[k][o + I.GE_T] > Regles.DT * 1.5: continue
		for j in range(maxi(0, k - ANNONCE), k):
			if film[j][o + I.GE_T] <= 0.0: for x in [I.GE, I.GE_V, I.GE_H]: film[j][o + x] = film[k][o + x]

# ---------- la surface de l'autre, squelette au repos

static func _rayon(fem: int, y: float, phi: float) -> float:
	var l: PackedFloat32Array = TRONC[fem]
	var h := clampf((y - HAUTS[0]) * 10.0, 0.0, 4.999); var c := minf(absf(wrapf(phi, -PI, PI)) * 12.0 / PI, 11.999)
	var n := int(h) * 13 + int(c); var u := c - int(c)
	return 0.01 * lerpf(lerpf(l[n], l[n + 1], u), lerpf(l[n + 13], l[n + 14], u), h - int(h))
## Où touche une main qui vient de l'azimut phi (0 : de face, positif : de sa gauche), décalée de lat vers la gauche de celui qui vient, à la hauteur y : [point, normale].
static func surface(fem: int, phi: float, lat: float, y: float) -> Array[Vector3]:
	var u := Vector3(sin(phi), 0.0, cos(phi)); var s := Vector3.UP.cross(-u); var axe := Vector3(0.0, y, -0.01)
	var x := 0.14
	for i in 5: x = sqrt(maxf(0.0009, pow(_rayon(fem, y, phi - atan2(lat, x)), 2.0) - lat * lat))
	var p := axe + u * x + s * lat
	var a := atan2(p.x, p.z + 0.01); var r := _rayon(fem, y, a)
	var n := (Vector3(sin(a), 0.0, cos(a)) - Vector3(cos(a), 0.0, -sin(a)) * ((_rayon(fem, y, a + 0.12) - _rayon(fem, y, a - 0.12)) / (0.24 * r)) - Vector3.UP * ((_rayon(fem, y + 0.04, a) - _rayon(fem, y - 0.04, a)) / 0.08)).normalized()
	for c in [-1.0, 1.0]: # l'épaule dépasse du tronc
		var e := Vector3(c * (0.173 if fem else 0.210), 1.428, -0.025) - axe; var v := lat - e.dot(s); var h: float = EPAULE[fem] * EPAULE[fem] - v * v - e.y * e.y
		if h > 0.0 and e.dot(u) + sqrt(h) > x: x = e.dot(u) + sqrt(h); p = axe + u * x + s * lat; n = (p - axe - e) / EPAULE[fem]
	return [p, n]
## Relève où est affiché le corps de l'autre : ses trois étages du tronc (Spine porte le ventre, Spine1 les côtes, Spine2 la poitrine), ses bras, sa tête.
func _relever() -> void:
	var t := _v.sk.global_transform; _tronc.clear(); _inv.clear(); _os.clear()
	for n in ["Spine", "Spine1", "Spine2"]: _tronc.append(t * _v.sk.get_bone_global_pose(_v.b[n]) * _v.sk.get_bone_global_rest(_v.b[n]).affine_inverse()); _inv.append(_tronc[-1].affine_inverse())
	for n in ["L UpperArm", "L Forearm", "L Hand", "R UpperArm", "R Forearm", "R Hand", "Head"]: _os.append(t * _v.sk.get_bone_global_pose(_v.b[n]).origin)
## Un point du corps au repos, là où il est affiché.
func _sur(l: Array[Vector3]) -> Array[Vector3]:
	var u := clampf((l[0].y - 1.12) / 0.12, 0.0, 1.999); var m := _tronc[int(u)].interpolate_with(_tronc[int(u) + 1], u - int(u))
	return [m * l[0], (m.basis * l[1]).normalized()]
## Distance d'un point au corps affiché (négative : dedans) ; _vers : par où en sortir.
func _vide(pt: Vector3) -> float:
	var fem := 1 if _v.femme else 0; var d := INF
	var q := _inv[1] * pt; var u := clampf((q.y - 1.12) / 0.12, 0.0, 1.999); q = (_inv[int(u)] * pt).lerp(_inv[int(u) + 1] * pt, u - int(u))
	if q.y > 0.80 and q.y < 1.53:
		d = (Vector2(q.x, q.z + 0.01).length() - _rayon(fem, q.y, atan2(q.x, q.z + 0.01))) * _v.scale.x
		_vers = (_tronc[1].basis * Vector3(q.x, 0.0, q.z + 0.01)).normalized()
	for i in 5:
		if i == 2: continue
		var e := pt - Geometry3D.get_closest_point_to_segment(pt, _os[i], _os[i + 1]); var n := e.length(); var x := n - (0.055 if i % 3 == 0 else 0.042) + 0.007 * fem
		if x < d: d = x; _vers = e / maxf(n, 0.001)
	var t := pt - _os[6] - Vector3(0.0, 0.07, 0.0); var h := t.length() - 0.115
	if h < d: d = h; _vers = t / maxf(h + 0.115, 0.001)
	return d

# ---------- celui qui est touché
## Ses mains, qui cherchent l'équilibre, n'entrent pas dans la poitrine ni la tête de celui qui le tient : celles-ci sont plus près depuis qu'il touche vraiment. Cible d'un poignet, squelette.
static func ecarter(p: Personnage, g: PackedFloat32Array, o: int, cible: Vector3) -> Vector3:
	var moi := float(o / I.N + 1)
	for i in mini(14, p.autres.size()):
		if g[i * I.N + I.GE_V] != moi: continue
		var q: Personnage = p.autres[i]; var t := q.sk.global_transform; var pt := p.to_global(cible)
		var s := t * q.sk.get_bone_global_pose(q.b["Spine2"]).origin; var tete := t * q.sk.get_bone_global_pose(q.b["Head"]).origin + Vector3(0.0, 0.10, 0.0)
		var e := pt - Geometry3D.get_closest_point_to_segment(pt, s - Vector3(0.0, 0.25, 0.0), s); var haut := pt - Geometry3D.get_closest_point_to_segment(pt, s, tete)
		if haut.length() < e.length(): e = haut
		e.y = 0.0; var d := e.length(); var vers := ((p.global_position - q.global_position) * Vector3(1, 0, 1)).normalized()
		if d < LARGE: cible += p.global_transform.basis.inverse() * ((e / maxf(d, 0.01) + vers * 0.6).normalized() * (LARGE - d)) # du côté de son propre corps
	return cible

# ---------- le geste

## Rejoint sa cible au plus vite sans la dépasser, d'une vitesse continue : [position, vitesse]. Exact, donc stable quelle que soit la durée de l'image.
static func _ressort(x: Variant, v: Variant, but: Variant, w: float, dt: float) -> Array:
	var e: Variant = x - but; var u: Variant = v + e * w; var f := exp(-w * dt)
	return [but + (e + u * dt) * f, (v - u * w * dt) * f]

func oublier() -> void:
	k = 0.0; _kv = 0.0; avance = Vector3.ZERO; _av = Vector3.ZERO; buste = Vector3.ZERO; pli = 0.0; _corps = Vector3.ZERO; _cv = Vector3.ZERO; _cran = 0.0; _v = null; _prise = [[], []]; _poids = 0.0
## Avant la pose : ce qu'il touche, de combien il s'avance et se penche. p est déjà à sa place dans la salle.
func avancer(p: Personnage, f: PackedFloat32Array, g: PackedFloat32Array, o: int, a: float, dt: float) -> void:
	var v := int(g[o + I.GE_V]) - 1
	if v < 0 and _v == null: return # presque toujours : il ne touche personne
	var but := 0.0; var ge := int(g[o + I.GE]); var t := 0.0; var fait := g[o + I.GE_T] > 0.0
	if v >= 0 and v < p.autres.size() and int(g[o + I.ACTION]) in [Joueur.RIEN, Joueur.CONTRE]:
		if _v != p.autres[v]: _v = p.autres[v]; _prise = [[], []]
		var e := _v.global_position - p.global_position; e.y = 0.0
		var loin := e.length(); var de_face := (e / maxf(loin, 0.01)).dot(p.global_transform.basis.z.normalized())
		var guette := smoothstep(1.60, 1.05, loin) * smoothstep(0.1, 0.5, de_face) * 0.9
		if not fait: but = guette
		else:
			t = lerpf(f[o + I.GE_T], g[o + I.GE_T], a) if f[o + I.GE_T] > 0.0 else g[o + I.GE_T] * a
			but = maxf(guette if t < 0.1 else 0.0, smoothstep(0.0, 0.05, t)) * (1.0 - smoothstep(TIENT[ge], TIENT[ge] + QUITTE, t))
	var r := _ressort(k, _kv, but, 36.0, dt); k = clampf(r[0], 0.0, 1.0); _kv = r[1]
	_poids = maxf(smoothstep(0.0, 0.4, k), _poids - dt * 5.0)
	if but <= 0.0 and _poids <= 0.01 and avance.length_squared() + _corps.length_squared() < 1e-5: oublier(); return
	_cran = move_toward(_cran, 1.0 if ge != Chocs.RIEN else 0.0, dt / 0.14); var cran := smoothstep(0.0, 1.0, _cran)
	var va := Vector3.ZERO; var penche := Vector3(PENCHE[ge], 0.0, PLI[ge]) * but
	if _v != null:
		var l0 := _v.to_local(p.global_position); var phi := atan2(l0.x, l0.z) # ses mains restent où elles se sont posées ; si l'autre pivote, elles glissent pour rester du côté d'où il vient
		_phi = phi + clampf(angle_difference(phi, _phi), -GLISSE, GLISSE) if not _prise[0].is_empty() else phi
		_lache = smoothstep(TIENT[ge], TIENT[ge] + 0.10, t) * 0.12 if fait else 0.0; _relever()
		_viser(p, ge, _phi, g[o + I.GE_H], cran, 0.05 * (1.0 - smoothstep(0.0, 0.05, t)), dt)
		var m := Vector3.ZERO; var n := 0; var pres := INF; var loin := 0.0
		for l in _mains:
			if l.is_empty(): continue
			var e: Vector3 = (l[0] - p.global_position) * Vector3(1, 0, 1); m += e; n += 1; pres = minf(pres, e.length()); loin = maxf(loin, e.length())
		if n > 0:
			m = m / n
			var tend: float = PORTEE[ge] + (0.14 * smoothstep(0.02, 0.22, t) if ge == Chocs.POUSSE else 0.0) # les bras se tendent en poussant
			var epaules := 0.05 + 0.5 * sin(PENCHE[ge])
			va = m.normalized() * clampf(minf(maxf(m.length() - (tend + epaules) * p.scale.x, loin - (LONG + epaules) * p.scale.x), pres - (COURT + epaules) * p.scale.x), -RECUL, PAS * (1.3 if g[o + I.GE_F] >= Chocs.FORT else 1.0)) # assez près pour la main la plus loin, sans écraser l'autre bras
			va *= maxf(but, 1.0 - smoothstep(TIENT[ge], TIENT[ge] + 0.45, t)) if fait else but # il ne recule pas d'un coup quand ses mains lâchent
			var l := p.global_transform.basis.inverse() * m
			penche.y = clampf(atan2(l.x, l.z), -1.0, 1.0) * 0.8 * but # les épaules font face
	r = _ressort(avance, _av, va, 17.0, dt); avance = r[0]; _av = r[1]
	r = _ressort(_corps, _cv, penche, 18.0, dt); _corps = r[0]; _cv = r[1]; buste = Vector3(_corps.x, _corps.y, 0.0); pli = _corps.z

func _viser(p: Personnage, ge: int, phi: float, haut: float, cran: float, ecart: float, dt: float) -> void:
	var fem := 1 if _v.femme else 0
	var y := clampf(lerpf(1.34, 1.40, absf(sin(phi))) - haut, 0.98, 1.41)
	_serre = 0.0; var suit := 1.0 - exp(-dt * 22.0); var tour := lerpf(1.45, 0.80, smoothstep(0.55, 0.85, (_v.global_position - p.global_position).slide(Vector3.UP).length() - PAS)) # de trop loin, il ne fait pas le tour de la taille
	for i in 2:
		var cote := 1.0 if i == 0 else -1.0
		var l: Array[Vector3] = surface(fem, phi, 0.13 * cote, y)
		if ge == Chocs.CEINTURE: # les mains prennent la taille, une de chaque côté
			var w := surface(fem, phi - cote * tour, 0.0, clampf(1.06 - haut, 0.96, 1.30))
			l = [l[0].lerp(w[0], cran) + l[1].lerp(w[1], cran) * 0.08 * sin(PI * cran), l[1].slerp(w[1], cran)]
		if not _prise[i].is_empty(): l = [(_prise[i][0] as Vector3).lerp(l[0], suit), ((_prise[i][1] as Vector3).lerp(l[1], suit)).normalized()] # la main glisse d'un endroit à l'autre du corps, elle n'y saute pas
		_porte[i] = _sur(_prise[i])[0] - _vu[i] if not _prise[i].is_empty() else Vector3.ZERO
		_prise[i] = l; l = _sur(l); _vu[i] = l[0]
		_mains[i] = [l[0] + l[1] * (ecart + _lache + 0.003), l[1]]
	if ge == Chocs.TIRE: # une seule main accroche l'épaule
		var d := p.to_local(_v.global_position); _mains[1 if d.x > 0.0 else 0] = []; _serre = 0.8 * cran

## Pose le bras c. cible : où la simulation met le poignet ; face : où regarde la paume sans ce geste. Faux : ce bras ne touche personne.
func poser(p: Personnage, c: String, cou0: Transform3D, cou1: Transform3D, cible: Vector3, face: Vector3, cote: float, w: float, tronc: Quaternion) -> bool:
	var i := 0 if cote > 0.0 else 1; var l: Array = _mains[i]
	if _poids <= 0.0 or l.is_empty():
		if _moule[i]: _moule[i] = false; p._plier_doigts(c)
		return false
	var ou: Vector3 = p.to_local(l[0]); var n: Vector3 = (p.global_transform.basis.inverse() * (l[1] as Vector3)).normalized()
	var qc := cou0.basis.get_rotation_quaternion() * p._pose(c + "Clavicle"); var vu: Array = p.dernier.get(c, []); var ep: Vector3 = cou0 * p._base(c + "Clavicle") + qc * p._base(c + "UpperArm")
	var q1 := qc * p._pose(c + "UpperArm"); cible = (ep + q1 * p._base(c + "Forearm") + q1 * p._pose(c + "Forearm") * p._base(c + "Hand")).lerp(cible, w) # où serait sa main sans ce geste
	var libre := p.to_global(cible)
	var av: Vector3 = vu[1] if vu.size() == 4 else (ou - ep).normalized()
	if _moule[i]: av = (_avant[i] as Vector3).lerp(av, 1.0 - exp(-p.duree * 15.0)).normalized()
	_avant[i] = av
	var regarde := face.slerp(-n, k) if face.dot(-n) > -0.99 else -n
	var doigts := Personnage._doigts(av, regarde, -0.6 * k); var paume := (regarde - doigts * regarde.dot(doigts)).normalized()
	# la main à plat, le creux de la paume sur le point ; hors de portée, elle lâche
	var touche := ou - doigts * 0.065 - paume * 0.032
	var long: float = p.lon[c + "bras"] + p.lon[c + "avant"]; var d := ep.distance_to(touche) / long
	var tient := k * (1.0 - smoothstep(1.0, 1.25, d))
	cible = ep + (cible.lerp(touche, tient) - ep).limit_length(0.97 * long); regarde = face.slerp(-n, tient) if face.dot(-n) > -0.99 else -n
	# elle contourne ce qu'elle traverserait (talon, paume, deux côtés du bout des doigts), toujours de son côté à lui : sinon, prise entre un bras et le buste, elle n'en sortirait pas
	var base := p.global_transform.basis.orthonormalized(); var la := base * doigts; var bas := base * paume; var lat := la.cross(bas); var ici := p.to_global(cible); var sort := Vector3.ZERO
	var vers_lui: Vector3 = ((l[1] as Vector3) + (p.to_global(ep) - l[0]).normalized()).normalized()
	for tour in 3:
		for x: Vector4 in SONDES:
			var e := x.w - _vide(ici + sort + la * x.x + bas * x.y + lat * x.z)
			if e > 0.0: var u: Vector3 = (_vers + vers_lui).normalized(); sort += u * minf(e / maxf(u.dot(_vers), 0.35), 0.10)
	ici += sort
	if not _moule[i]: _main[i] = libre; _mv[i] = Vector3.ZERO; _libre[i] = libre
	var r := _ressort(_main[i] + (libre - _libre[i]).lerp(_porte[i], tient), _mv[i], ici, 32.0, p.duree); _mv[i] = r[1]; ici = r[0]; _libre[i] = libre
	for x: Vector4 in SONDES: # en chemin aussi, elle glisse sur le corps au lieu de le traverser
		var e := x.w - _vide(ici + la * x.x + bas * x.y + lat * x.z)
		if e > 0.0: ici += _vers * minf(e, 0.04)
	_main[i] = ici
	# et ses doigts suivent la rondeur du corps, chacun selon ce qu'il a sous lui : index à annulaire, auriculaire, pouce
	var sous := Vector3(_vide(ici + la * 0.162 + bas * 0.020), _vide(ici + la * 0.131 + bas * 0.044 + lat * 0.037 * cote), _vide(ici + la * 0.096 + bas * 0.042 - lat * 0.060 * cote)) - Vector3.ONE * 0.007
	sous = Vector3(maxf(clampf(sous.x * 5.5, -0.25, 0.5), _serre), maxf(clampf(sous.y * 5.5, -0.35, 0.5), _serre), clampf(-sous.z / 0.06, 0.0, 0.7))
	_doigts[i] = (_doigts[i] as Vector3).lerp(sous, 1.0 - exp(-p.duree * 25.0)) if _moule[i] else Vector3(0.30, 0.30, 0.0)
	p._mouler(c, _doigts[i], cote); _moule[i] = true
	cible = p.to_local(ici); d = ep.distance_to(cible) / long
	if d > 0.9: cible = ep + (cible - ep) * (0.9 - 0.085 * log(maxf(0.06, 1.0 - (d - 0.9) / 0.085))) / d # _plier raccourcit un bras presque tendu : on vise d'autant plus loin
	p.paumes[c] = regarde
	p._bras(c, cou0, cou1, cible, maxf(w, _poids), cote, regarde, tronc, false, -0.6 * k)
	return true
