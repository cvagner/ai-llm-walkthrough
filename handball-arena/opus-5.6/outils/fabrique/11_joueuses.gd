extends SceneTree
## Étape 11, dans l'atelier : corps de joueuse, tiré de celui des joueurs. Même maillage, mêmes tenues et mêmes numéros : seules les formes changent.
## Le rapport entre les deux corps nus de Rocketbox (Sports_Male_01, Sports_Female_01) est mesuré tout autour de chaque segment, lissé, puis appliqué au corps habillé :
## le maillot et le short gardent leur ampleur. Squelette : celui des joueurs, épaules moins larges, mains plus fines, os du visage féminins.
## Puis dix têtes féminines, mises à la taille de ce squelette et raccordées au col, avec deux os pour la queue de cheval.
## Usage : godot --headless --path atelier --script res://11_joueuses.gd -- <jeu/assets/personnages> <dossier des textures de tête>
const R0 := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)) ## du repère des maillages (z en haut) à celui du squelette (y en haut, z devant)
const EPAULE := 0.82             ## écart entre les épaules, par rapport aux hommes, à taille égale : 0,95 en moyenne (ANSUR II, 4 082 hommes et 1 986 femmes), resserré à l'œil
const MAIN := Vector3(0.97, 0.92, 0.93)
const DOSE := 0.85             ## part de l'écart mesuré : le modèle est mince, une joueuse de handball est plus musclée
## tête : [modèle, queue de cheval : racine et bout (hauteur, recul ; en mètres sur le modèle)]
const TETES := {f001 = ["Female_Adult_01", [1.650, -0.175, 1.37, -0.205]], f012 = ["Female_Adult_12", [1.60, -0.165, 1.30, -0.19]], f153 = ["Medical_Female_02", [1.625, -0.165, 1.42, -0.17]],
	f013 = ["Sports_Female_02", [1.515, -0.15, 1.31, -0.17]], f007 = ["Female_Adult_07", [1.66, -0.165, 1.50, -0.19]], f152 = ["Medical_Female_01"], f019 = ["Female_Adult_13"], f006 = ["Female_Adult_17"], f014 = ["Business_Female_01"], f021 = ["Sports_Female_01"]}
## volume de la poitrine, de 0 à 3 : il va avec la carrure habituelle de chacune (f013 joue pivot, f006 garde le but)
const POITRINES := {f007 = 0, f153 = 0, f021 = 0, f001 = 1, f019 = 1, f152 = 1, f006 = 2, f012 = 2, f014 = 2, f013 = 3}
const NT := 36
const NP := 48
var vis := {}                  ## maillages nus, par groupe d'os
var dossier := ""

static func lisse(a: float, b: float, x: float) -> float: return smoothstep(a, b, x)
static func groupe(n: String) -> String:
	var c := n.trim_prefix("Bip01").strip_edges()
	if c.begins_with("L ") or c.begins_with("R "):
		var m := c.substr(2)
		if m in ["UpperArm", "Epaule", "MiBras"]: return c[0] + " UpperArm"
		if m.begins_with("Finger") or m == "Hand": return c[0] + " Hand"
		if m in ["Foot", "Toe0"]: return c[0] + " Foot"
		if m in ["Forearm", "Thigh", "Calf"]: return c
	return "Tronc"

static func surface(f: String) -> Array: # [surfaces [[tableaux, habillage]], squelette]
	var n: Node = load("res://corps/%s.fbx" % f).instantiate(); var l := []
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for k in m.mesh.get_surface_count(): l.append([m.mesh.surface_get_arrays(k), m.skin, m.mesh.surface_get_material(k).resource_name])
	return [l, n.find_children("*", "Skeleton3D", true, false)[0]]

## Peau nue : un maillage d'intersection par groupe, avec les groupes voisins.
func _nu(f: String) -> Dictionary:
	var r := surface(f); var sk: Skeleton3D = r[1]; var tris := {}; var o := {}
	for b in sk.get_bone_count(): o[sk.get_bone_name(b)] = sk.get_bone_global_rest(b)
	for s in r[0]:
		if "opacity" in s[2]: continue
		var a: Array = s[0]; var v: PackedVector3Array = a[0]; var q: int = a[Mesh.ARRAY_BONES].size() / v.size(); var g := []
		for i in v.size():
			var m := 0
			for j in q: if a[Mesh.ARRAY_WEIGHTS][i * q + j] > a[Mesh.ARRAY_WEIGHTS][i * q + m]: m = j
			var b: int = a[Mesh.ARRAY_BONES][i * q + m]; var n := String((s[1] as Skin).get_bind_name(b)); g.append(groupe(n if n else sk.get_bone_name((s[1] as Skin).get_bind_bone(b))))
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, ix.size(), 3):
			var vus := {}
			for k in 3: vus[g[ix[t + k]]] = true
			for x: String in vus:
				if not tris.has(x): tris[x] = PackedVector3Array()
				for k in 3: tris[x].append(R0 * v[ix[t + k]])
	var m := {}
	for x in tris: var tm := TriangleMesh.new(); tm.create_from_faces(tris[x]); m[x] = tm
	return {os = o, m = m}

## Distance de l'axe à la peau, du plus loin : la dernière face traversée vers l'extérieur.
static func _rayon(ms: Array, o: Vector3, d: Vector3) -> float:
	var best := -1.0
	for m: TriangleMesh in ms:
		var h := m.intersect_ray(o + d * 0.45, -d) # depuis l'extérieur : la peau, pas un repli intérieur
		if not h.is_empty(): best = maxf(best, 0.45 - (h.position - (o + d * 0.45)).length())
	return best

## Lisse une carte (t, angle) à trous. rt, rp : rayons du flou, en cases.
static func _flou(c: Array, rt: int, rp: int) -> Array:
	var s := c
	for axe in 2:
		var e := []
		for i in NT:
			var l := PackedFloat32Array(); l.resize(NP)
			for j in NP:
				var tot := 0.0; var w := 0.0; var r := rt if axe == 0 else rp
				for d in range(-r * 2, r * 2 + 1):
					var v: float = s[clampi(i + d, 0, NT - 1)][j] if axe == 0 else s[i][posmod(j + d, NP)]
					if v > 0.0: var p := exp(-0.5 * (float(d) / maxf(0.5, r)) ** 2); tot += v * p; w += p
				l[j] = tot / w if w > 0.0 else -1.0
			e.append(l)
		s = e
	return s

const TRONC := ["", " Spine", " Spine1", " Spine2", " Neck", " Head"]
static func _axe(o: Dictionary, h: float) -> Vector3: # ligne des vertèbres ; h : 0 au bassin, 1 par os, au-delà extrapolée
	var i := clampi(floori(h), 0, 4); var a: Vector3 = o["Bip01" + TRONC[i]].origin; var b: Vector3 = o["Bip01" + TRONC[i + 1]].origin
	return a.lerp(b, h - i)
static func _hauteur(o: Dictionary, y: float) -> float:
	for i in 5:
		var a: float = o["Bip01" + TRONC[i]].origin.y; var b: float = o["Bip01" + TRONC[i + 1]].origin.y
		if y < b or i == 4: return i + (y - a) / (b - a)
	return 5.0

var cartes := {}
var centres := {} ## milieu de chaque section du corps des joueurs, par rapport à l'os, et son déplacement
const H0 := -1.6 ## tronc : du haut des cuisses au menton
const H1 := 5.4
const SUITE := {"L UpperArm": "L Forearm", "L Forearm": "L Hand", "L Thigh": "L Calf", "L Calf": "L Foot"}

## Une section : point de l'os, puis ses deux directions.
func _section(q: Dictionary, g: String, i: int) -> Array:
	if g == "Tronc": return [_axe(q.os, lerpf(H0, H1, i / (NT - 1.0))), Vector3(0, 0, 1), Vector3(1, 0, 0)]
	var t: Transform3D = q.os["Bip01 " + g]; var lo: float = (q.os["Bip01 " + SUITE[g]].origin - t.origin).length()
	return [t * Vector3(lerpf(-0.1, 1.1, i / (NT - 1.0)) * lo, 0, 0), t.basis.y, t.basis.z]
func _tour(q: Dictionary, g: String, i: int) -> Array: # [milieu (2 cotes), rayons]
	var se := _section(q, g, i); var ms: Array = [q.m[g]]
	if g != "Tronc": ms.append(q.m[SUITE[g]])
	elif i < NT * 0.3: ms.append(q.m["L Thigh"]); ms.append(q.m["R Thigh"])
	var c := Vector2.ZERO; var l := PackedFloat32Array(); l.resize(NP)
	for tour in 5:
		var o: Vector3 = se[0] + se[1] * c.x + se[2] * c.y; var bas := Vector2(9, 9); var haut := -bas
		for j in NP:
			var an := TAU * j / NP; l[j] = _rayon(ms, o, se[1] * cos(an) + se[2] * sin(an))
			if l[j] > 0.005: var x := c + Vector2(cos(an), sin(an)) * l[j]; bas = bas.min(x); haut = haut.max(x)
		if bas.x > 8.0: break
		if tour < 4: c = (bas + haut) * 0.5; if g == "Tronc": c.y = 0.0
	return [c, l]

func _mesurer(m: Dictionary, f: Dictionary, ech: float) -> void:
	for g in ["Tronc", "L UpperArm", "L Forearm", "L Thigh", "L Calf"]:
		var c := []; var ce := []; var km := []; var kf := []
		for i in NT:
			var a := _tour(m, g, i); var b := _tour(f, g, i); var l := PackedFloat32Array(); l.resize(NP)
			for j in NP: l[j] = b[1][j] * ech / a[1][j] if a[1][j] > 0.01 and b[1][j] > 0.01 else -1.0
			c.append(l); km.append(a[1]); kf.append(b[1]); ce.append([a[0], 0.0])
			if g == "Tronc" and a[1][NP / 2] > 0.0 and b[1][NP / 2] > 0.0: ce[i][1] = b[1][NP / 2] * ech - a[1][NP / 2] * 0.95 # le dos reste en place : la poitrine gagne sur l'avant
		cartes[g] = _flou(c, 2, 2 if g != "Tronc" else 3)
		var lis := [] # milieux lissés le long du segment
		for i in NT:
			var t := Vector3.ZERO
			for d in range(-3, 4): var x: Array = ce[clampi(i + d, 0, NT - 1)]; t += Vector3(x[0].x, x[0].y, x[1]) / 7.0
			lis.append(t)
		centres[g] = lis
		for i in range(0, NT, 5):
			var z := " (%3.0f %3.0f %3.0f)" % [lis[i].x * 1000, lis[i].y * 1000, lis[i].z * 1000]
			for j in range(0, NP, 6): z += " %4.0f/%4.0f=%.2f" % [km[i][j] * 1000, kf[i][j] * ech * 1000, cartes[g][i][j]]
			print(g, " ", i, z)

func _lire(g: String, t: float, an: float) -> float: # carte lue entre ses cases
	var c: Array = cartes[g]; var x := clampf(t * (NT - 1), 0.0, NT - 1.001); var y := fposmod(an / TAU, 1.0) * NP; var i := int(x); var j := int(y) % NP
	var k := lerpf(lerpf(c[i][j], c[i][(j + 1) % NP], y - int(y)), lerpf(c[i + 1][j], c[i + 1][(j + 1) % NP], y - int(y)), x - i)
	return 1.0 + (clampf(k, 0.70, 1.22) - 1.0) * DOSE
func _milieu(g: String, t: float) -> Vector3:
	var x := clampf(t * (NT - 1), 0.0, NT - 1.001); return centres[g][int(x)].lerp(centres[g][int(x) + 1], x - int(x))

## Un point du corps des joueurs, vu comme appartenant à un groupe d'os, à sa place sur le corps des joueuses.
func _deformer(g: String, p: Vector3, o: Dictionary) -> Vector3:
	if g == "Tronc":
		var h := _hauteur(o, p.y); var t := (h - H0) / (H1 - H0); var m := _milieu(g, t); var c := _axe(o, h) + Vector3(0, 0, m.x); var d := p - c; d.y = 0.0
		return c + d * _lire(g, t, atan2(d.x, d.z)) + Vector3(0, p.y - c.y, m.z * DOSE)
	if g.ends_with("Foot"): return p
	var droite := g[0] == "R"
	if droite: p.x = -p.x
	var n := "L" + g.substr(1); var t: Transform3D = o["Bip01 " + n]; var l := t.affine_inverse() * p
	if n == "L Hand": l = l * MAIN
	else:
		var lo: float = (o["Bip01 " + SUITE[n]].origin - t.origin).length(); var u := (l.x / lo + 0.1) / 1.2; var m := _milieu(n, u); var d := Vector2(l.y - m.x, l.z - m.y)
		d *= _lire(n, u, d.angle()); l = Vector3(l.x, m.x + d.x, m.y + d.y)
	p = t * l
	if droite: p.x = -p.x
	return p

static func _globaux(os: Array) -> Array[Transform3D]:
	var g: Array[Transform3D] = []
	for o in os: g.append(o[2] if o[1] < 0 else g[o[1]] * o[2])
	return g

## Squelette : épaules rapprochées, mains plus fines, visage et yeux du modèle féminin (ech : sa taille ramenée à celle du squelette).
static func squelette(os: Array, fem: Skeleton3D, ech: float) -> Array:
	var r := os.duplicate(true); var noms := os.map(func(o): return o[0]); var g := _globaux(os); var tete := noms.find("Bip01 Head"); var tf := fem.get_bone_global_rest(fem.find_bone("Bip01 Head")).origin
	var gf := g.duplicate()
	for i in os.size():
		var n: String = os[i][0]; var t: Transform3D = os[i][2]; var p: int = os[i][1]
		if n.ends_with("UpperArm") or n.ends_with("Epaule") or n.ends_with("MiBras"):
			var l := g[i].origin; t.origin = g[p].affine_inverse() * Vector3(l.x * EPAULE, l.y, l.z)
		elif "Finger" in n: t.origin *= MAIN
		var x := i; while x >= 0 and x != tete: x = os[x][1]
		if x == tete and i != tete: # os du visage : même orientation dans la salle que sur le modèle, place relative à la tête
			var k := fem.get_bone_global_rest(fem.find_bone(n)); k.origin = g[tete].origin + (k.origin - tf) * ech; t = gf[p].affine_inverse() * k
		r[i] = [n, p, t.orthonormalized() if x == tete and i != tete else t]; gf[i] = t if p < 0 else gf[p] * r[i][2]
	return r

func _initialize() -> void:
	await process_frame
	dossier = OS.get_cmdline_user_args()[0]; var os: Array = FileAccess.open(dossier + "/squelette.var", FileAccess.READ).get_var(); var noms := os.map(func(o): return o[0])
	var m := _nu("Sports_Male_01"); var f := _nu("Sports_Female_01"); var ech := 1.805 / 1.7322
	_mesurer(m, f, ech)
	var fem: Skeleton3D = surface("Sports_Female_01")[1]; var osf := squelette(os, fem, ech); var g := _globaux(os); var gf := _globaux(osf); var o := {}
	for i in os.size(): o[os[i][0]] = g[i]
	var me: ArrayMesh = load(dossier + "/corps.res"); var peau: Skin = load(dossier + "/corps_peau.res"); var a := me.surface_get_arrays(0)
	var v: PackedVector3Array = a[0]; var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var ta: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]; var q: int = a[Mesh.ARRAY_BONES].size() / v.size(); var w := PackedVector3Array(); w.resize(v.size())
	var lies := []; for i in peau.get_bind_count(): lies.append(noms.find(String(peau.get_bind_name(i))))
	for i in v.size():
		var p := R0 * v[i]; var gr := {}
		for j in q:
			var po: float = a[Mesh.ARRAY_WEIGHTS][i * q + j]
			if po > 0.0: var x := groupe(noms[lies[a[Mesh.ARRAY_BONES][i * q + j]]]); gr[x] = gr.get(x, 0.0) + po
		var p2 := Vector3.ZERO; var s := 0.0
		for x: String in gr: p2 += _deformer(x, p, o) * gr[x]; s += gr[x]
		p2 /= s; var p3 := Vector3.ZERO; s = 0.0 # puis porté par le squelette de la joueuse
		for j in q:
			var po: float = a[Mesh.ARRAY_WEIGHTS][i * q + j]
			if po > 0.0: var b: int = lies[a[Mesh.ARRAY_BONES][i * q + j]]; b = noms.find(noms[b].substr(0, 8) + "Hand") if "Finger" in noms[b] else b; p3 += gf[b] * (g[b].affine_inverse() * p2) * po; s += po
		w[i] = R0.transposed() * (p3 / s)
	_ajuster_col(w, a[Mesh.ARRAY_INDEX], gf[noms.find("Bip01 Head")].origin, ech)
	_normales(v, w, n, ta, a[Mesh.ARRAY_INDEX]); a[0] = w; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TANGENT] = ta
	enregistrer(a, peau, noms, gf, dossier + "/corps_f")
	# queue de cheval : deux os à la suite de la tête, dont la place dépend de chaque tête (personnage.gd)
	var tete := noms.find("Bip01 Head")
	for n2 in ["Queue", "Queue1"]: osf.append(["Bip01 " + n2, tete if n2 == "Queue" else osf.size() - 1, Transform3D.IDENTITY]); noms.append("Bip01 " + n2)
	gf = _globaux(osf)
	var s := FileAccess.open(dossier + "/squelette_f.var", FileAccess.WRITE); s.store_var(osf); s.close()
	var rw := PackedVector3Array(); for x in w: rw.append(R0 * x)
	corps = a; for i in peau.get_bind_count(): corps_os.append(String(peau.get_bind_name(i)))
	maillot = _trame(rw, a[Mesh.ARRAY_INDEX]); var col := _col(w, a[Mesh.ARRAY_INDEX]); var infos := {}; var ref := _peau(load(dossier + "/tete_m301.res").surface_get_arrays(0), _lire_image(dossier + "/tete_m301.webp"))
	for t: String in TETES: infos[t] = _tete(t, col, noms, gf, ech, ref)
	var cj := FileAccess.open(OS.get_cmdline_user_args()[1] + "/cous.json", FileAccess.WRITE); cj.store_string(JSON.stringify(cous)); cj.close()
	var j := FileAccess.open(dossier + "/joueuses.json", FileAccess.WRITE); j.store_string(JSON.stringify(infos, "\t")); j.close()
	quit()

# ---------- têtes
static func _lire_image(f: String) -> Image: return Image.load_from_file(f)
## Teinte du cou, devant, en lumière linéaire : elle donne celle du corps.
static func _peau(a: Array, im: Image) -> Vector3:
	var l := [[], [], []]; var v: PackedVector3Array = a[0]
	for i in v.size():
		var p := v[i]
		if p.z > 1.52 and p.z < 1.60 and p.y < 0.02 and absf(p.x) < 0.08:
			var u: Vector2 = a[Mesh.ARRAY_TEX_UV][i]; var c := im.get_pixel(clampi(int(fposmod(u.x, 1.0) * im.get_width()), 0, im.get_width() - 1), clampi(int(fposmod(u.y, 1.0) * im.get_height()), 0, im.get_height() - 1)).srgb_to_linear()
			for k in 3: l[k].append(c[k])
	for k in 3: l[k].sort()
	return Vector3(l[0][l[0].size() / 2], l[1][l[1].size() / 2], l[2][l[2].size() / 2])

## Bord du col : points du contour libre, rangés par angle autour de son milieu.
static func _col(w: PackedVector3Array, ix: PackedInt32Array) -> Dictionary:
	var rang := {}; var gr := PackedInt32Array(); var ar := {}; var pt := {}
	for p in w:
		var c := Vector3i((p * 4000.0).round())
		if not rang.has(c): rang[c] = rang.size()
		gr.append(rang[c]); pt[rang[c]] = R0 * p
	for t in range(0, ix.size(), 3):
		for k in 3: var x := gr[ix[t + k]]; var y := gr[ix[t + (k + 1) % 3]]; var c := Vector2i(mini(x, y), maxi(x, y)); ar[c] = ar.get(c, 0) + 1
	var b := {}
	for c: Vector2i in ar:
		if ar[c] == 1:
			for x in [c.x, c.y]: if pt[x].y > 1.40: b[x] = pt[x]
	var m := Vector3.ZERO
	for x in b: m += b[x] / b.size()
	var l: Array = b.values().map(func(p: Vector3) -> Array: return [fposmod(atan2(p.x - m.x, p.z - m.z), TAU), p]); l.sort_custom(func(x, y): return x[0] < y[0])
	print("col : ", l.size(), " points, milieu ", m); return {m = m, l = l}
static func _sur_col(c: Dictionary, an: float) -> Vector3:
	var l: Array = c.l; var x := fposmod(an, TAU); var k := l.size() - 1
	for i in l.size():
		if l[i][0] > x: k = i - 1; break
	var a: Array = l[posmod(k, l.size())]; var b: Array = l[(k + 1) % l.size()]; var e := fposmod(b[0] - a[0], TAU)
	return (a[1] as Vector3).lerp(b[1], fposmod(x - a[0], TAU) / maxf(e, 0.001))

func _tete(t: String, col: Dictionary, noms: Array, g: Array[Transform3D], ech: float, ref: Vector3) -> Dictionary:
	var r := surface(TETES[t][0]); var fem: Skeleton3D = r[1]; var tf := fem.get_bone_global_rest(fem.find_bone("Bip01 Head")).origin; var ou := g[noms.find("Bip01 Head")].origin; var info := {cheveux = false, poitrine = POITRINES[t]}
	var q: Array = TETES[t][1] if TETES[t].size() > 1 else []; var rac := Vector3.ZERO; var bout := Vector3.ZERO; var gq := g.duplicate()
	if not q.is_empty():
		rac = ou + (Vector3(0, q[0], q[1]) - tf) * ech; bout = ou + (Vector3(0, q[2], q[3]) - tf) * ech
		var h := g[noms.find("Bip01 Head")]; gq[noms.find("Bip01 Queue")] = Transform3D(h.basis, rac); gq[noms.find("Bip01 Queue1")] = Transform3D(h.basis, rac.lerp(bout, 0.45))
		var ecrire := func(y: Vector3) -> Array: return [snappedf(y.x, 0.0001), snappedf(y.y, 0.0001), snappedf(y.z, 0.0001)]
		info.queue = [ecrire.call(h.affine_inverse() * rac), ecrire.call(h.basis.inverse() * (rac.lerp(bout, 0.45) - rac)), ecrire.call(h.basis.inverse() * (bout - rac.lerp(bout, 0.45)))]
	for s in r[0]:
		var genre := "tete" if "head" in s[2] else "cheveux" if "opacity" in s[2] else ""
		if genre == "": continue
		var a: Array = s[0]; var v: PackedVector3Array = a[0]; var w := PackedVector3Array(); w.resize(v.size())
		for k in Mesh.ARRAY_MAX: if k in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV2] or k >= Mesh.ARRAY_CUSTOM0 and k <= Mesh.ARRAY_CUSTOM3: a[k] = null
		for i in v.size(): w[i] = ou + (R0 * v[i] - tf) * ech
		if genre == "tete":
			var avant := w.duplicate(); _cou(w, a, col)
			var w2 := PackedVector3Array(); var v2 := PackedVector3Array(); var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var ta: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			for i in w.size(): w2.append(R0.transposed() * w[i]); v2.append(R0.transposed() * avant[i])
			_normales(v2, w2, nn, ta, a[Mesh.ARRAY_INDEX]); a[0] = w2; a[Mesh.ARRAY_NORMAL] = nn; a[Mesh.ARRAY_TANGENT] = ta
			_raccourcir(a, w, col)
			cous[t] = _cou_peint(a, w2y(a[0]), col)
			var p := _peau(a, _lire_image(OS.get_cmdline_user_args()[1] + "/%s_head_color.png" % t)); info.teinte = [snappedf(p.x / ref.x, 0.001), snappedf(p.y / ref.y, 0.001), snappedf(p.z / ref.z, 0.001)]
		else:
			for i in w.size(): w[i] = R0.transposed() * w[i]
			a[0] = w; _coiffer(a); info.cheveux = true
		var peau := Skin.new() # mêmes os que le modèle, plus ceux de la queue
		for i in (s[1] as Skin).get_bind_count(): var n := String((s[1] as Skin).get_bind_name(i)); peau.add_named_bind(n if n else fem.get_bone_name((s[1] as Skin).get_bind_bone(i)), Transform3D.IDENTITY)
		if not q.is_empty():
			for n in ["Bip01 Queue", "Bip01 Queue1"]: peau.add_named_bind(n, Transform3D.IDENTITY)
			_attacher(a, peau.get_bind_count() - 2, rac, bout)
		if genre == "tete": _fermer(a, w2y(a[0]), col, peau)
		enregistrer(a, peau, noms, gq, dossier + "/%s_%s" % [genre, t])
	print(t, " ", JSON.stringify(info)); return info

var cous := {}
static func w2y(v: PackedVector3Array) -> PackedVector3Array: # repère du maillage vers celui du squelette
	var l := PackedVector3Array(); for p in v: l.append(R0 * p)
	return l
static func _distance(tm: TriangleMesh, col: Dictionary, c: Vector3) -> float: # du milieu du col à la peau du cou, vers le point c
	var o := Vector3(col.m.x, c.y, col.m.z); var h := tm.intersect_ray(o, (c - o).normalized()); return (h.position - o).length() if not h.is_empty() else -1.0
static func _trame(w: PackedVector3Array, ix: PackedInt32Array) -> TriangleMesh:
	var f := PackedVector3Array(); for i in ix: f.append(w[i])
	var tm := TriangleMesh.new(); tm.create_from_faces(f); return tm
## Le bord du col se cale sur le cou médian des dix têtes, à 5 mm ; le haut du maillot suit.
func _ajuster_col(w: PackedVector3Array, ix: PackedInt32Array, ou: Vector3, ech: float) -> void:
	var col := _col(w, ix); var large := []; for k in 72: large.append([])
	for t: String in TETES:
		var r := surface(TETES[t][0]); var fem: Skeleton3D = r[1]; var tf := fem.get_bone_global_rest(fem.find_bone("Bip01 Head")).origin
		for s in r[0]:
			if not "head" in s[2]: continue
			var p := PackedVector3Array(); for x: Vector3 in s[0][0]: p.append(ou + (R0 * x - tf) * ech)
			var tm := _trame(p, s[0][Mesh.ARRAY_INDEX])
			for k in 72: large[k].append(_distance(tm, col, _sur_col(col, TAU * k / 72)))
	for l in large: l.sort()
	var dep := []; var txt := ""
	for k in 72:
		var c := _sur_col(col, TAU * k / 72); var m := 0.0
		for d in range(-3, 4): m += large[posmod(k + d, 72)][5] / 7.0
		dep.append(clampf(m + 0.005 - Vector2(c.x - col.m.x, c.z - col.m.z).length(), -0.012, 0.012))
		if k % 9 == 0: txt += " %.0f" % (dep[k] * 1000)
	for i in w.size():
		var p := R0 * w[i]; var d := Vector3(p.x - col.m.x, 0, p.z - col.m.z); var an := atan2(d.x, d.z); var c := _sur_col(col, an); var h := p.y - c.y
		if h < -0.12: continue
		var x := fposmod(an / TAU, 1.0) * 72.0; var e := lerpf(dep[int(x) % 72], dep[(int(x) + 1) % 72], x - int(x)); var rc := Vector2(c.x - col.m.x, c.z - col.m.z).length()
		w[i] = R0.transposed() * (p + d.normalized() * e * (1.0 - smoothstep(0.0, 0.07, Vector2(h, d.length() - rc).length())))
	print("col ajusté (mm) :", txt)
## Le cou de chaque tête rejoint le bord du col ; dessous, la peau rentre dans le maillot sur trois centimètres : aucun jour entre les deux.
var maillot: TriangleMesh
var corps := []
var corps_os := []
func _cou(w: PackedVector3Array, a: Array, col: Dictionary) -> void:
	var bas := PackedByteArray(); bas.resize(w.size()); var pire := 0.0 # 1 : cou ; 2 : sous le col
	for i in w.size():
		var d := Vector3(w[i].x - col.m.x, 0, w[i].z - col.m.z); var c := _sur_col(col, atan2(d.x, d.z)); var h := w[i].y - c.y; var rc := Vector2(c.x - col.m.x, c.z - col.m.z).length()
		if h > 0.06 or d.z < -0.05 and absf(d.x) < 0.09 and d.length() > rc + 0.022: continue # au-dessus du cou, ou queue de cheval
		bas[i] = 1 if h > 0.0 else 2; w[i].y = maxf(w[i].y, c.y - 0.035)
	var gr := PackedInt32Array(); var rang := {}; var voisins := {}; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] # points confondus, et leurs voisins
	for p in w:
		var c := Vector3i((p * 5000.0).round())
		if not rang.has(c): rang[c] = rang.size()
		gr.append(rang[c])
	for t in range(0, ix.size(), 3):
		for k in 3:
			for x in [gr[ix[t + k]], gr[ix[t + (k + 1) % 3]]]:
				if not voisins.has(x): voisins[x] = {}
			voisins[gr[ix[t + k]]][gr[ix[t + (k + 1) % 3]]] = true; voisins[gr[ix[t + (k + 1) % 3]]][gr[ix[t + k]]] = true
	for tour in 6: # les faces sont larges : quelques passes pour que la peau touche vraiment le bord
		if tour < 5: # plis adoucis
			var place := {}
			for i in w.size(): place[gr[i]] = w[i]
			for i in w.size():
				if not bas[i] or not voisins.has(gr[i]): continue
				var m := Vector3.ZERO; for x in voisins[gr[i]]: m += place[x] / voisins[gr[i]].size()
				var c := _sur_col(col, atan2(w[i].x - col.m.x, w[i].z - col.m.z)); var f := 0.6 * (1.0 - smoothstep(0.02, 0.06, w[i].y - c.y)); w[i].x = lerpf(w[i].x, m.x, f); w[i].z = lerpf(w[i].z, m.z, f)
		var tm := _trame(w, a[Mesh.ARRAY_INDEX]); var brut := []; var dep := []; pire = 0.0
		for k in 72:
			var c := _sur_col(col, TAU * k / 72); var n := _distance(tm, col, c); brut.append(clampf(Vector2(c.x - col.m.x, c.z - col.m.z).length() - 0.003 - n, -0.03, 0.03) if n > 0.0 else 0.0)
		for k in 72: dep.append(brut[k] * 0.5 + (brut[posmod(k - 1, 72)] + brut[posmod(k + 1, 72)]) * 0.25); pire = maxf(pire, absf(dep[k]))
		for i in w.size():
			if not bas[i]: continue
			var p := w[i]; var d := Vector3(p.x - col.m.x, 0, p.z - col.m.z); var an := atan2(d.x, d.z); var c := _sur_col(col, an); var h := p.y - c.y; var rc := Vector2(c.x - col.m.x, c.z - col.m.z).length()
			var x := fposmod(an / TAU, 1.0) * 72.0; var n := d.length() + lerpf(dep[int(x) % 72], dep[(int(x) + 1) % 72], x - int(x)) * (1.0 - smoothstep(0.02, 0.06, h))
			if h < 0.045: n = minf(n, rc - 0.002)
			if h < -0.012: var o := Vector3(col.m.x, p.y, col.m.z); var t := maillot.intersect_ray(o + d.normalized() * 0.5, -d.normalized()); n = minf(n, (t.position - o).length() - 0.004 if not t.is_empty() else rc)
			w[i] = Vector3(col.m.x, p.y, col.m.z) + d.normalized() * n
	print("  cou : reste %.0f mm au plus" % (pire * 1000))
## Du bord libre du cou, une bande de peau rejoint le col : on ne voit jamais l'intérieur du maillot. Elle suit le cou d'un côté, le maillot de l'autre.
func _fermer(a: Array, w: PackedVector3Array, col: Dictionary, peau: Skin) -> void:
	var nb := w.size(); var q: int = a[Mesh.ARRAY_BONES].size() / nb; var os := {}; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var gr := []; var ar := {}; var jumeau := {}; var bord := 0
	for i in peau.get_bind_count(): os[String(peau.get_bind_name(i))] = i
	for p in w: gr.append(Vector3i((p * 5000.0).round()))
	for t in range(0, ix.size(), 3):
		for k in 3: var x = gr[ix[t + k]]; var y = gr[ix[t + (k + 1) % 3]]; var c := [x, y] if x < y else [y, x]; ar[c] = ar.get(c, 0) + 1
	var v: PackedVector3Array = corps[0]; var qc: int = corps[Mesh.ARRAY_BONES].size() / v.size()
	for t in range(0, ix.size(), 3):
		for k in 3:
			var e := [ix[t + k], ix[t + (k + 1) % 3]]; var x = gr[e[0]]; var y = gr[e[1]]; var oui: bool = ar[[x, y] if x < y else [y, x]] == 1
			for i: int in e:
				var d := Vector2(w[i].x - col.m.x, w[i].z - col.m.z); var c := _sur_col(col, atan2(d.x, d.y)); var rc := Vector2(c.x - col.m.x, c.z - col.m.z).length()
				if w[i].y - c.y > 0.06 or d.length() > rc + 0.03 or d.y < -0.05 and absf(d.x) < 0.09 and d.length() > rc + 0.022: oui = false
			if not oui: continue
			bord += 1
			for i: int in e:
				if jumeau.has(i): continue
				jumeau[i] = a[0].size(); var d := Vector3(w[i].x - col.m.x, 0, w[i].z - col.m.z); var c := _sur_col(col, atan2(d.x, d.z)); var dc := Vector3(c.x - col.m.x, 0, c.z - col.m.z)
				a[0].append(R0.transposed() * (c + dc.normalized() * 0.0005 - Vector3(0, 0.003, 0))); a[Mesh.ARRAY_NORMAL].append(R0.transposed() * (dc.normalized() * 0.6 + Vector3.UP * 0.8).normalized()); a[Mesh.ARRAY_TEX_UV].append(a[Mesh.ARRAY_TEX_UV][i])
				for j in 4: a[Mesh.ARRAY_TANGENT].append(a[Mesh.ARRAY_TANGENT][i * 4 + j])
				var pr := 0; var de := 1e9; var pm := R0.transposed() * c # poids du point du maillot le plus proche
				for m in v.size():
					var f := v[m].distance_squared_to(pm)
					if f < de: de = f; pr = m
				for j in q:
					var n: String = corps_os[corps[Mesh.ARRAY_BONES][pr * qc + j]] if j < qc else ""; var po: float = corps[Mesh.ARRAY_WEIGHTS][pr * qc + j] if j < qc else 0.0
					if po > 0.0 and not os.has(n): os[n] = peau.get_bind_count(); peau.add_named_bind(n, Transform3D.IDENTITY)
					a[Mesh.ARRAY_BONES].append(os.get(n, 0)); a[Mesh.ARRAY_WEIGHTS].append(po)
			a[Mesh.ARRAY_INDEX].append_array([e[1], e[0], jumeau[e[0]], e[1], jumeau[e[0]], jumeau[e[1]]])
	print("  bande : ", bord, " côtés")
## Faces du cou dans l'image : ce qui n'y a pas la couleur de la peau (collier, mèches, vide) sera repeint par l'étape 12.
static func _cou_peint(a: Array, w: PackedVector3Array, col: Dictionary) -> Array:
	var l := []; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for t in range(0, ix.size(), 3):
		var oui := true
		for k in 3:
			var p := w[ix[t + k]]; var d := Vector2(p.x - col.m.x, p.z - col.m.z); var c := _sur_col(col, atan2(d.x, d.y))
			if p.y - c.y > 0.045 or d.length() > Vector2(c.x - col.m.x, c.z - col.m.z).length() + 0.012: oui = false
		if oui: for k in 3: var u: Vector2 = a[Mesh.ARRAY_TEX_UV][ix[t + k]]; l.append_array([snappedf(u.x, 0.0001), snappedf(u.y, 0.0001)])
	return l
## Retire les faces et les sommets cachés sous le maillot.
static func _raccourcir(a: Array, w: PackedVector3Array, col: Dictionary) -> void:
	var bas := PackedByteArray(); bas.resize(w.size()); var nb := w.size()
	for i in nb: var d := Vector2(w[i].x - col.m.x, w[i].z - col.m.z); var c := _sur_col(col, atan2(d.x, d.y)); bas[i] = 1 if w[i].y < c.y - 0.034 and (d.y > 0.0 or d.length() < Vector2(c.x - col.m.x, c.z - col.m.z).length() + 0.03) else 0
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var neuf := PackedInt32Array(); var place := {}; var l := PackedInt32Array()
	for t in range(0, ix.size(), 3):
		if bas[ix[t]] + bas[ix[t + 1]] + bas[ix[t + 2]] == 3: continue
		for k in 3:
			if not place.has(ix[t + k]): place[ix[t + k]] = l.size(); l.append(ix[t + k])
			neuf.append(place[ix[t + k]])
	for k in Mesh.ARRAY_MAX:
		if a[k] == null or k == Mesh.ARRAY_INDEX: continue
		var q: int = a[k].size() / nb; var z = a[k].duplicate(); z.resize(l.size() * q)
		for i in l.size():
			for j in q: z[i * q + j] = a[k][l[i] * q + j]
		a[k] = z
	a[Mesh.ARRAY_INDEX] = neuf

## La queue de cheval suit deux os : rien à la racine, tout au-delà de trois centimètres.
static func _attacher(a: Array, os: int, rac: Vector3, bout: Vector3) -> void:
	var v: PackedVector3Array = a[0]; var q: int = a[Mesh.ARRAY_BONES].size() / v.size(); var b: PackedInt32Array = a[Mesh.ARRAY_BONES]; var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]; var lo := (bout - rac).length(); var x := (bout - rac) / lo; var nb := 0
	for i in v.size():
		var p := R0 * v[i]; var d := p - rac; var t := d.dot(x)
		var ligne := rac + x * clampf(t, 0.0, lo)
		if p.z > ligne.z + 0.045 or t < -0.06: continue
		var k := smoothstep(-0.01, 0.04, t) * smoothstep(0.045, 0.030, p.z - ligne.z)
		if k <= 0.0: continue
		nb += 1
		for j in range(2, q): w[i * q + j] = 0.0
		var s := w[i * q] + w[i * q + 1]
		# quatre poids : les deux plus forts d'origine, puis les deux os de la queue
		var k2 := smoothstep(0.30, 0.60, t / lo)
		w[i * q] *= (1.0 - k) / s; w[i * q + 1] *= (1.0 - k) / s; b[i * q + 2] = os; w[i * q + 2] = k * (1.0 - k2); b[i * q + 3] = os + 1; w[i * q + 3] = k * k2
	a[Mesh.ARRAY_BONES] = b; a[Mesh.ARRAY_WEIGHTS] = w; print("  queue : ", nb, " sommets")
## Mèches : normales rayonnant depuis le centre du crâne (voir 5_assembler.gd).
static func _coiffer(a: Array) -> void:
	var v: PackedVector3Array = a[0]; var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var bo := AABB(v[0], Vector3.ZERO)
	for p in v: bo = bo.expand(p)
	var c := bo.get_center(); c.z = bo.end.z - 0.14
	for i in v.size(): var r := (v[i] - c).normalized(); n[i] = (r + (n[i] if n[i].dot(r) > 0.0 else -n[i]) * 0.2).normalized()
	a[Mesh.ARRAY_NORMAL] = n

## Chaque normale suit la rotation de la surface autour d'elle : les arêtes vives d'origine restent vives.
static func _normales(v: PackedVector3Array, w: PackedVector3Array, n: PackedVector3Array, ta: PackedFloat32Array, ix: PackedInt32Array) -> void:
	var rang := {}; var gr := PackedInt32Array(); var som := [[], []]
	for p in v: var c := Vector3i((p * 5000.0).round()); if not rang.has(c): rang[c] = rang.size(); for k in 2: som[k].append(Vector3.ZERO)
	for p in v: gr.append(rang[Vector3i((p * 5000.0).round())])
	for t in range(0, ix.size(), 3):
		for k in 2:
			var z := v if k == 0 else w; var c := (z[ix[t + 2]] - z[ix[t]]).cross(z[ix[t + 1]] - z[ix[t]])
			for j in 3: som[k][gr[ix[t + j]]] += c
	for i in v.size():
		var a: Vector3 = som[0][gr[i]].normalized(); var b: Vector3 = som[1][gr[i]].normalized()
		if a.length() < 0.5 or b.length() < 0.5 or a.dot(b) < -0.9: continue
		var r := Quaternion(a, b); n[i] = (r * n[i]).normalized(); var x := r * Vector3(ta[i * 4], ta[i * 4 + 1], ta[i * 4 + 2])
		ta[i * 4] = x.x; ta[i * 4 + 1] = x.y; ta[i * 4 + 2] = x.z

static func enregistrer(a: Array, peau: Skin, noms: Array, g: Array[Transform3D], vers: String) -> void:
	var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a); im.generate_lods(60.0, 25.0, []); var me := im.get_mesh(); me.surface_set_material(0, null)
	ResourceSaver.save(me, vers + ".res", ResourceSaver.FLAG_COMPRESS)
	var s := Skin.new()
	for i in peau.get_bind_count(): var n := String(peau.get_bind_name(i)); s.add_named_bind(n, g[noms.find(n)].affine_inverse() * Transform3D(R0, Vector3.ZERO))
	ResourceSaver.save(s, vers + "_peau.res", ResourceSaver.FLAG_COMPRESS)
	print(vers.get_file(), " : ", a[0].size(), " sommets")
