extends SceneTree
## Étape 5, dans l'atelier : corps sans crampons, têtes raccordées et allures, enregistrés en ressources pour le jeu.
## Usage : godot --headless --path atelier --script res://5_assembler.gd -- <dossier de sortie> <allures.json>
func _maille(sc: Node, motif: String) -> Array:
	for m in sc.find_children("*", "MeshInstance3D", true, false):
		for k in m.mesh.get_surface_count():
			var mt: Material = m.mesh.surface_get_material(k)
			if mt and motif in mt.resource_name: return [m.mesh.surface_get_arrays(k), m.skin]
	return []
func _enregistrer(a: Array, skin: Skin, sk: Skeleton3D, vers: String) -> void:
	var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a); im.generate_lods(60.0, 25.0, []); var me := im.get_mesh()
	me.surface_set_material(0, null)
	ResourceSaver.save(me, vers + ".res", ResourceSaver.FLAG_COMPRESS)
	var s := Skin.new() # les os sont désignés par leur nom : le même habillage convient à tous les squelettes
	for i in skin.get_bind_count():
		var n := skin.get_bind_name(i)
		s.add_named_bind(n if n else sk.get_bone_name(skin.get_bind_bone(i)), skin.get_bind_pose(i))
	ResourceSaver.save(s, vers + "_peau.res", ResourceSaver.FLAG_COMPRESS)
## La chaussette montante d'origine laisse un bourrelet sous le genou : la bande est lissée entre les deux anneaux voisins, puis ses normales recalculées.
## Le maillage a son axe z vers le haut.
func _raccorder_mollets(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var rang := {}; var gr := PackedInt32Array(); var pos: Array[Vector3] = []; var vois: Array[Dictionary] = []
	for p in v: # sommets confondus réunis (coutures de texture)
		var c := Vector3i((p * 10000.0).round())
		if not rang.has(c): rang[c] = pos.size(); pos.append(p); vois.append({})
		gr.append(rang[c])
	for i in range(0, ix.size(), 3):
		for k in 3:
			var x := gr[ix[i + k]]; var y := gr[ix[i + (k + 1) % 3]]
			if x != y: vois[x][y] = true; vois[y][x] = true
	var bande: Array[int] = []
	for i in pos.size():
		if pos[i].z > 0.405 and pos[i].z < 0.478 and absf(pos[i].x) < 0.3: bande.append(i)
	for tour in 24: # lissage de Taubin : une passe qui resserre, une qui rend le volume
		var neuf := {}
		for i in bande:
			var m := Vector3.ZERO
			for j in vois[i]: m += pos[j]
			neuf[i] = pos[i].lerp(m / vois[i].size(), 0.5 if tour % 2 == 0 else -0.52)
		for i in bande: pos[i] = neuf[i]
	var som: Array[Vector3] = []
	som.resize(pos.size()); som.fill(Vector3.ZERO)
	for i in range(0, ix.size(), 3):
		var x := gr[ix[i]]; var y := gr[ix[i + 1]]; var z := gr[ix[i + 2]]
		var n := (pos[z] - pos[x]).cross(pos[y] - pos[x]) # faces dans le sens horaire
		som[x] += n; som[y] += n; som[z] += n
	for i in v.size():
		var g := gr[i]
		if pos[g].z > 0.34 and pos[g].z < 0.54 and absf(pos[g].x) < 0.3:
			v[i] = pos[g]
			nn[i] = nn[i].slerp(som[g].normalized(), smoothstep(0.34, 0.40, pos[g].z) * (1.0 - smoothstep(0.48, 0.54, pos[g].z))).normalized()
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = nn; print("mollets raccordés : ", bande.size(), " sommets")
func _manche(p: Vector3) -> float: return Vector2(absf(p.x) - 0.17, p.z - 1.46).length() # distance à l'épaule, comme dans 3_peindre.py
var bras := Vector3(1, 0, 0) # direction du bras gauche au repos
## Coupe en deux les arêtes d'une zone et pousse leur milieu vers l'extérieur, perpendiculairement à l'axe du membre : l'ourlet devient rond au lieu d'être un polygone.
func _arrondir(a: Array, dans: Callable, axe: Callable) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var ta: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]; var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var os := Array(a[Mesh.ARRAY_BONES]); var po := Array(a[Mesh.ARRAY_WEIGHTS]); var q := os.size() / v.size(); var g := {}; var gr := PackedInt32Array(); var nm := {}
	for i in v.size(): # sommets confondus : une seule normale, celle des faces voisines
		var c := Vector3i((v[i] * 5000.0).round()); if not g.has(c): g[c] = g.size()
		gr.append(g[c])
	for t in range(0, ix.size(), 3):
		var f := (v[ix[t + 2]] - v[ix[t]]).cross(v[ix[t + 1]] - v[ix[t]])
		for k in 3: nm[gr[ix[t + k]]] = nm.get(gr[ix[t + k]], Vector3.ZERO) + f
	var neufs := {}; var place := {}; var out := PackedInt32Array(); var avant := v.size()
	var milieu := func(i: int, j: int) -> int:
		if not (dans.call(v[i]) and dans.call(v[j])): return -1
		var cle := Vector2i(mini(i, j), maxi(i, j))
		if neufs.has(cle): return neufs[cle]
		var cp := Vector2i(mini(gr[i], gr[j]), maxi(gr[i], gr[j]))
		if not place.has(cp):
			var m := (v[i] + v[j]) * 0.5; var x: Vector3 = axe.call(m); var dep := Vector3.ZERO
			for e in [i, j]:
				var ne: Vector3 = nm[gr[e]]; ne = (ne - x * ne.dot(x)).normalized(); dep -= ne * (m - v[e]).dot(ne) * 0.5
			place[cp] = m + dep * 0.8
		var k := v.size(); v.append(place[cp]); n.append((n[i] + n[j]).normalized()); uv.append((uv[i] + uv[j]) * 0.5)
		var tg := (Vector3(ta[i * 4], ta[i * 4 + 1], ta[i * 4 + 2]) + Vector3(ta[j * 4], ta[j * 4 + 1], ta[j * 4 + 2])).normalized(); ta.append_array([tg.x, tg.y, tg.z, ta[i * 4 + 3]])
		var w := {}
		for e in [i, j]:
			for b in q: w[os[e * q + b]] = w.get(os[e * q + b], 0.0) + po[e * q + b] * 0.5
		var l := w.keys(); l.sort_custom(func(y, z): return w[y] > w[z]); var tot := 0.0
		for b in q: tot += w[l[b]] if b < l.size() else 0.0
		for b in q: os.append(l[b] if b < l.size() else 0); po.append(w[l[b]] / tot if b < l.size() else 0.0)
		neufs[cle] = k; return k
	for t in range(0, ix.size(), 3):
		var s := [ix[t], ix[t + 1], ix[t + 2]]; var m := [milieu.call(s[0], s[1]), milieu.call(s[1], s[2]), milieu.call(s[2], s[0])]; var nb := 0
		for x in m: nb += 1 if x >= 0 else 0
		match nb:
			0: out.append_array(s)
			3: out.append_array([s[0], m[0], m[2], m[0], s[1], m[1], m[2], m[1], s[2], m[0], m[1], m[2]])
			1:
				var k := 0
				while m[k] < 0: k += 1
				out.append_array([s[k], m[k], s[(k + 2) % 3], m[k], s[(k + 1) % 3], s[(k + 2) % 3]])
			2:
				var k := 0
				while m[k] >= 0: k += 1 # l'arête intacte va de s[k] à s[k + 1]
				var p: int = s[k]; var r: int = s[(k + 1) % 3]; var h: int = s[(k + 2) % 3]; var mr: int = m[(k + 1) % 3]; var mp: int = m[(k + 2) % 3]
				out.append_array([h, mp, mr, p, r, mr, p, mr, mp])
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TANGENT] = ta; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_BONES] = PackedInt32Array(os); a[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array(po); a[Mesh.ARRAY_INDEX] = out
	print("ourlet : ", avant, " -> ", v.size(), " sommets")
## Mèches : normales rayonnant depuis le centre du crâne, pour que toutes prennent la lumière comme une seule chevelure.
func _coiffer(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var bo := AABB(v[0], Vector3.ZERO)
	for p in v: bo = bo.expand(p)
	var c := bo.get_center(); c.z = bo.end.z - 0.14
	for i in v.size():
		var r := (v[i] - c).normalized(); n[i] = (r + (n[i] if n[i].dot(r) > 0.0 else -n[i]) * 0.2).normalized()
	a[Mesh.ARRAY_NORMAL] = n
func _initialize() -> void:
	await process_frame
	var ar := OS.get_cmdline_user_args(); var out: String = ar[0]
	var c: Node = load("res://corps/Sports_Male_02.fbx").instantiate(); root.add_child(c)
	var sk: Skeleton3D = c.find_children("*", "Skeleton3D", true, false)[0]
	bras = (sk.get_bone_global_rest(sk.find_bone("Bip01 L Forearm")).origin - sk.get_bone_global_rest(sk.find_bone("Bip01 L UpperArm")).origin); bras = Vector3(absf(bras.x), 0.0, bras.y).normalized() # maillage : z vers le haut
	var r := _maille(c, "body"); var a: Array = r[0]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var garde := PackedInt32Array()
	for i in range(0, ix.size(), 3): # crampons : petits îlots en bas de la texture
		var u := uv[ix[i]]
		if u.y > 0.9675 and ((u.x > 0.284 and u.x < 0.316) or (u.x > 0.684 and u.x < 0.716)): continue
		garde.append_array([ix[i], ix[i + 1], ix[i + 2]])
	a[Mesh.ARRAY_INDEX] = garde; _raccorder_mollets(a)
	for tour in 2: # bas du short (deux subdivisions arrondies) et bas des manches (une seule)
		_arrondir(a, func(p: Vector3): return p.z > (0.545 if tour == 0 else 0.566) and p.z < (0.665 if tour == 0 else 0.612) and absf(p.x) < 0.32, func(_p: Vector3): return Vector3(0, 0, 1))
		if tour == 0: _arrondir(a, func(p: Vector3): return absf(p.x) > 0.26 and p.z > 1.05 and _manche(p) > 0.13 and _manche(p) < 0.25, func(p: Vector3): return bras * Vector3(signf(p.x), 1, 1))
	print("corps : ", ix.size() / 3, " -> ", garde.size() / 3, " triangles")
	_enregistrer(a, r[1], sk, out + "/corps")
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tetes.json")); var infos := {}
	for m in t:
		var n: Node = load("res://corps/%s.fbx" % t[m].fichier).instantiate(); root.add_child(n)
		var s2: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
		var q := _maille(n, "head"); var v := PackedVector3Array(); var l: Array = t[m].tete
		for i in range(0, l.size(), 3): v.append(Vector3(l[i], l[i + 1], l[i + 2]))
		q[0][Mesh.ARRAY_VERTEX] = v; _enregistrer(q[0], q[1], s2, out + "/tete_" + m)
		if t[m].cheveux:
			var o := _maille(n, "opacity"); _coiffer(o[0]); _enregistrer(o[0], o[1], s2, out + "/cheveux_" + m)
		infos[m] = {teinte = t[m].teinte, cheveux = t[m].cheveux}
		n.free()
	# squelette de repos
	var os := []
	for b in sk.get_bone_count():
		os.append([sk.get_bone_name(b), sk.get_bone_parent(b), sk.get_bone_rest(b)])
	var al: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ar[1])); var lib := AnimationLibrary.new(); var mes := {}
	for nom in al.clips:
		var cl: Dictionary = al.clips[nom]; var an := Animation.new(); var n: int = cl.q.size(); var cycle: bool = cl.has("foulee")
		an.length = 1.0 if cycle else cl.duree; an.loop_mode = Animation.LOOP_LINEAR
		var tp := an.add_track(Animation.TYPE_POSITION_3D); an.track_set_path(tp, "Squelette:Bip01"); an.track_set_interpolation_loop_wrap(tp, true)
		for i in n: an.position_track_insert_key(tp, an.length * i / n, Vector3(cl.o[i][0], cl.o[i][1], cl.o[i][2]))
		for j in al.os.size():
			var tr := an.add_track(Animation.TYPE_ROTATION_3D); an.track_set_path(tr, "Squelette:" + al.os[j]); an.track_set_interpolation_loop_wrap(tr, true)
			for i in n: an.rotation_track_insert_key(tr, an.length * i / n, Quaternion(cl.q[i][j][0], cl.q[i][j][1], cl.q[i][j][2], cl.q[i][j][3]).normalized())
		lib.add_animation(nom, an)
		if cycle: mes[nom] = {avant = cl.avant, droite = cl.droite, foulee = cl.foulee}
	ResourceSaver.save(lib, out + "/allures.res", ResourceSaver.FLAG_COMPRESS)
	var f := FileAccess.open(out + "/personnages.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({tetes = infos, allures = mes, numeros = JSON.parse_string(FileAccess.get_file_as_string("res://numeros.json"))}, "\t")); f.close()
	var g := FileAccess.open(out + "/squelette.var", FileAccess.WRITE); g.store_var(os); g.close()
	print("terminé : ", DirAccess.get_files_at(out).size(), " fichiers"); quit()
