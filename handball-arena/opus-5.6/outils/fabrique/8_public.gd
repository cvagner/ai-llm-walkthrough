extends SceneTree
## Étape 8, dans l'atelier : chaque spectateur allégé et enregistré dans cinq poses, que le nuanceur mélange (vue/foule.gdshaderinc).
## Sommet = assis ; CUSTOM0 et 1 = assis, mains écartées puis jointes ; CUSTOM2 et 3 = debout, bras levés puis à mi-hauteur. La normale de chaque pose est rangée dans la 4e composante.
## UV2 : hauteur dans le corps (0 à 1), puis part du haut du vêtement à teinter, divisée par sa clarté moyenne.
## Les remplaçants des bancs sont faits de la même façon avec les têtes et les mèches des joueurs ; leurs corps viennent de l'étape 13.
## Usage : godot --headless --path atelier --script res://8_public.gd -- <assets/salle> <dossier des .tga> <assets/personnages>
const ASSIS := [["m_sit_chair_breathe_01", 1.0], ["m_sit_chair_idle_nervous_01", 9.47], ["m_sit_chair_idle_neutral_01", 5.8]]
const HAUT := ["Spine", "Clavicle", "UpperArm", "Forearm", "Neck", "Head", "Hand", "Finger", "Ponytail"]
const FORMAT := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)
var clips := {}

func _clip(n: String) -> Animation:
	if not clips.has(n):
		var sc: Node = load("res://anim/%s.max.fbx" % n).instantiate()
		var ap: AnimationPlayer = sc.find_children("*", "AnimationPlayer", true, false)[0]
		clips[n] = ap.get_animation(ap.get_animation_list()[0])
	return clips[n]
func _poser(sk: Skeleton3D, clip: String, t: float, haut_seul := false) -> void:
	var an := _clip(clip)
	for k in an.get_track_count():
		var nom := String(an.track_get_path(k).get_concatenated_subnames()); var b := sk.find_bone(nom)
		if b < 0 or (haut_seul and not HAUT.any(func(h): return h in nom)): continue
		if an.track_get_type(k) == Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(b, an.rotation_track_interpolate(k, t))
		elif an.track_get_type(k) == Animation.TYPE_POSITION_3D and nom == "Bip01": sk.set_bone_pose_position(b, an.position_track_interpolate(k, t))
static func tasser(n: Vector3) -> float: # normale octaédrique sur 12 + 11 bits
	var p := Vector2(n.x, n.y) / (absf(n.x) + absf(n.y) + absf(n.z))
	if n.z < 0.0: p = Vector2((1.0 - absf(p.y)) * (1.0 if p.x >= 0.0 else -1.0), (1.0 - absf(p.x)) * (1.0 if p.y >= 0.0 else -1.0))
	return floorf(clampf(p.x * 0.5 + 0.5, 0.0, 1.0) * 4095.0) + clampf(p.y * 0.5 + 0.5, 0.0, 1.0) * 0.9995
## Positions et normales de tous les sommets dans la pose courante du squelette.
static func habiller(a: Array, skin: Skin, sk: Skeleton3D) -> Array:
	var m: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var n := skin.get_bind_name(i); var b := sk.find_bone(n) if n else skin.get_bind_bone(i)
		m.append(sk.get_bone_global_pose(b) * skin.get_bind_pose(i))
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var no: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var os = a[Mesh.ARRAY_BONES]; var po = a[Mesh.ARRAY_WEIGHTS]
	var q: int = os.size() / v.size(); var rv := PackedVector3Array(); var rn := PackedVector3Array(); rv.resize(v.size()); rn.resize(v.size())
	for i in v.size():
		var p := Vector3.ZERO; var n := Vector3.ZERO
		for j in q:
			var w: float = po[i * q + j]
			if w > 0.0: p += m[os[i * q + j]] * v[i] * w; n += m[os[i * q + j]].basis * no[i] * w
		rv[i] = p; rn[i] = n.normalized()
	return [rv, rn]
## Simplifie en gardant un sous-ensemble des sommets : les cinq poses restent valables.
static func alleger(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, ix: PackedInt32Array, tri: int) -> PackedInt32Array:
	if ix.size() / 3 <= tri: return ix
	var im := ImporterMesh.new(); var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_INDEX] = ix
	var st := SurfaceTool.new(); st.create_from_arrays(a); var r: PackedInt32Array = ix; var seuil := 0.001
	while seuil < 0.4:
		r = st.generate_lod(seuil, tri * 3)
		if r.size() <= tri * 3 * 1.15 and r.size() > 0: break
		seuil *= 1.5
	return r

func _initialize() -> void:
	await process_frame
	var ar := OS.get_cmdline_user_args(); var out: String = ar[0]; var tga: String = ar[1]
	var gens: Array = JSON.parse_string(FileAccess.get_file_as_string("res://public.json"))
	for g in gens:
		var sc: Node = load("res://corps/%s.fbx" % g.fichier).instantiate(); root.add_child(sc)
		var sk: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]
		var pro: bool = String(g.fichier).begins_with("Business"); var parts := []
		for mi in sc.find_children("*", "MeshInstance3D", true, false):
			for k in mi.mesh.get_surface_count():
				var nom: String = mi.mesh.surface_get_material(k).resource_name; var a: Array = mi.mesh.surface_get_arrays(k)
				var type := "corps" if "body" in nom else "tete" if "head" in nom else "meches"
				var cible: int = {corps = 2600, tete = 1300, meches = 500}[type] if pro else {corps = 620, tete = 300, meches = 190}[type]
				var skin: Skin = mi.skin; var ix := alleger(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_INDEX], cible)
				parts.append({a = a, skin = skin, ix = ix, type = type})
		var poses := _cinq(sk, parts, ASSIS[0], pro)
		var peau := Vector3.ZERO; var np := 0; var img := Image.load_from_file("%s/%s_body_color.tga" % [tga, g.m]) # couleur de la peau : moyenne sur les mains
		for q in parts:
			if q.type != "corps": continue
			for i in q.a[Mesh.ARRAY_VERTEX].size():
				if "Finger" in _os(q, i, sk): peau += _px(img, q.a[Mesh.ARRAY_TEX_UV][i]); np += 1
		peau /= maxi(1, np)
		var o := []; o.resize(Mesh.ARRAY_MAX); var sv := PackedVector3Array(); var sn := PackedVector3Array(); var su := PackedVector2Array(); var sc_ := PackedVector2Array(); var si := PackedInt32Array(); var cu := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
		var clair := 0.0; var nc := 0
		for x in parts.size():
			var q: Dictionary = parts[x]; var vus := {}; var c: Array = g[q.type]
			for i in q.ix:
				if not vus.has(i):
					vus[i] = sv.size(); sv.append(poses[0][x][0][i]); sn.append(poses[0][x][1][i])
					var u: Vector2 = q.a[Mesh.ARRAY_TEX_UV][i]; su.append(Vector2(c[0] + clampf(u.x, 0.002, 0.998) * c[2], c[1] + clampf(u.y, 0.002, 0.998) * c[3]))
					var haut := 0.0
					if q.type == "corps":
						var os := _os(q, i, sk); var px := _px(img, u)
						if ["Spine", "Clavicle", "UpperArm", "Forearm", "Neck"].any(func(h): return h in os) and (px - peau).length() > 0.16: haut = 1.0; clair += px.dot(Vector3(0.3, 0.59, 0.11)); nc += 1
					sc_.append(Vector2(clampf(poses[3][x][0][i].y / 1.8, 0.0, 1.0), haut))
					for k in 4:
						var p3: Vector3 = poses[k + 1][x][0][i]; cu[k].append_array([p3.x, p3.y, p3.z, tasser(poses[k + 1][x][1][i])])
				si.append(vus[i])
		clair /= maxi(1, nc)
		for i in sc_.size(): sc_[i].y /= maxf(clair, 0.1)
		o[Mesh.ARRAY_VERTEX] = sv; o[Mesh.ARRAY_NORMAL] = sn; o[Mesh.ARRAY_TEX_UV] = su; o[Mesh.ARRAY_TEX_UV2] = sc_; o[Mesh.ARRAY_INDEX] = si
		for k in 4: o[Mesh.ARRAY_CUSTOM0 + k] = cu[k]
		var lods := _ecrire(o, "%s/personne_%s.res" % [out, g.m])
		print("%s %s : %d sommets, %d triangles, niveaux %s, vêtement %.2f, tête assise %.2f m, debout %.2f m" % [g.fichier, g.m, sv.size(), si.size() / 3, lods, clair, poses[0].map(func(r): return Array(r[0]).reduce(func(m, v): return maxf(m, v.y), 0.0)).max(), poses[4].map(func(r): return Array(r[0]).reduce(func(m, v): return maxf(m, v.y), 0.0)).max()])
		sc.free()
	_bancs(ar[2])
	quit()
func _ecrire(o: Array, vers: String) -> Array:
	var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, o, [], {}, null, "", FORMAT); im.generate_lods(60.0, 25.0, [])
	var lods := []
	for k in im.get_surface_lod_count(0): lods.append(im.get_surface_lod_indices(0, k).size() / 3)
	var me := im.get_mesh(); me.custom_aabb = AABB(Vector3(-0.7, 0, -0.6), Vector3(1.4, 2.4, 1.5)); ResourceSaver.save(me, vers, ResourceSaver.FLAG_COMPRESS)
	return lods
## Les cinq poses de toutes les parties, bassin à sa place et pieds au sol.
func _cinq(sk: Skeleton3D, parts: Array, assis: Array, pro := false) -> Array:
	var poses := []
	for p in 5:
		sk.reset_bone_poses()
		if p < 3: _poser(sk, assis[0], assis[1])
		match p:
			1: _poser(sk, "m_claphands_02", 0.58, true)
			2: _poser(sk, "m_claphands_01", 1.30, true)
			3: _poser(sk, "m_cheer_01" if pro else "m_cheer_04", 0.5 if pro else 1.8) # entraîneurs et table : bras le long du corps,
			4: _poser(sk, "m_cheer_01" if pro else "m_cheer_05", 3.6 if pro else 5.02) # puis geste d'encouragement ; public : poings serrés
		var l := []
		for q in parts: l.append(habiller(q.a, q.skin, sk))
		# assis : bassin au-dessus de l'assise ; debout : pieds devant le siège
		var h := sk.get_bone_global_pose(sk.find_bone("Bip01 Pelvis")).origin; var d := Vector3(-h.x, 0, -h.z + (-0.02 if p < 3 else 0.22)); var y0 := 9.0
		for r in l:
			for v in r[0]: y0 = minf(y0, v.y)
		d.y = -y0
		for r in l:
			for i in r[0].size(): r[0][i] += d
		poses.append(l)
	return poses
func _bancs(dos: String) -> void:
	var sc: Node = load("res://corps/Sports_Male_02.fbx").instantiate(); root.add_child(sc)
	var sk: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]; var tetes := []
	for f in DirAccess.get_files_at(dos):
		if f.begins_with("tete_m") and f.ends_with("_peau.res"): tetes.append(f.trim_prefix("tete_").trim_suffix("_peau.res"))
	for v in 3: # chaque tête garde une seule façon d'être assise
		var noms := ["corps"]
		for k in tetes.size():
			if k % 3 == v:
				noms.append("tete_" + tetes[k])
				if FileAccess.file_exists("%s/cheveux_%s.res" % [dos, tetes[k]]): noms.append("cheveux_" + tetes[k])
		var parts := []
		for n in noms:
			var a: Array = (load("%s/%s.res" % [dos, n]) as Mesh).surface_get_arrays(0)
			parts.append({a = a, skin = load("%s/%s_peau.res" % [dos, n]), ix = a[Mesh.ARRAY_INDEX]})
		var poses := _cinq(sk, parts, ASSIS[v])
		for x in parts.size():
			if noms[x] == "corps": continue # il pose les pieds au sol ; sa tenue vient de l'étape 13
			var a: Array = parts[x].a; var o := []; o.resize(Mesh.ARRAY_MAX); var u2 := PackedVector2Array(); var pose0: Array = poses[0][x]
			for i in a[Mesh.ARRAY_VERTEX].size(): u2.append(Vector2(clampf(poses[3][x][0][i].y / 1.8, 0.0, 1.0), 0.0))
			o[Mesh.ARRAY_VERTEX] = pose0[0]; o[Mesh.ARRAY_NORMAL] = pose0[1]; o[Mesh.ARRAY_TEX_UV] = a[Mesh.ARRAY_TEX_UV]; o[Mesh.ARRAY_TEX_UV2] = u2; o[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
			for k in 4:
				var c := PackedFloat32Array()
				for i in u2.size():
					var p3: Vector3 = poses[k + 1][x][0][i]; c.append_array([p3.x, p3.y, p3.z, tasser(poses[k + 1][x][1][i])])
				o[Mesh.ARRAY_CUSTOM0 + k] = c
			var st := SurfaceTool.new(); st.create_from_arrays(o); st.generate_tangents(); o[Mesh.ARRAY_TANGENT] = st.commit_to_arrays()[Mesh.ARRAY_TANGENT]
			var nom: String = noms[x]
			var l := _ecrire(o, "%s/banc_%s.res" % [dos, nom])
			print("banc_", nom, " : ", u2.size(), " sommets, niveaux ", l)
	FileAccess.open(dos + "/bancs.json", FileAccess.WRITE).store_string(JSON.stringify(tetes)); sc.free()
func _os(q: Dictionary, i: int, sk: Skeleton3D) -> String: # os le plus influent
	var n: int = q.a[Mesh.ARRAY_BONES].size() / q.a[Mesh.ARRAY_VERTEX].size(); var m := 0
	for j in n:
		if q.a[Mesh.ARRAY_WEIGHTS][i * n + j] > q.a[Mesh.ARRAY_WEIGHTS][i * n + m]: m = j
	var b: int = q.a[Mesh.ARRAY_BONES][i * n + m]; var s: String = q.skin.get_bind_name(b)
	return s if s else sk.get_bone_name(q.skin.get_bind_bone(b))
func _px(img: Image, u: Vector2) -> Vector3:
	var c := img.get_pixel(clampi(int(u.x * img.get_width()), 0, img.get_width() - 1), clampi(int(u.y * img.get_height()), 0, img.get_height() - 1)); return Vector3(c.r, c.g, c.b)
