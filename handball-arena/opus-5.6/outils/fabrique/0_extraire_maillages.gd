extends SceneTree
# Exporte les maillages (positions, uv, poids) et les repos du squelette en JSON pour les outils Python.
func _init():
	for f in DirAccess.get_files_at("res://corps"):
		if not f.ends_with(".fbx"): continue
		var n: Node = load("res://corps/" + f).instantiate()
		var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
		var o := {os = [], surfaces = []}
		for b in sk.get_bone_count():
			var t := sk.get_bone_global_rest(b)
			o.os.append({n = sk.get_bone_name(b), p = sk.get_bone_parent(b), o = [t.origin.x, t.origin.y, t.origin.z]})
		for m in n.find_children("*", "MeshInstance3D", true, false):
			for k in m.mesh.get_surface_count():
				var a = m.mesh.surface_get_arrays(k)
				var v := []
				for p in a[Mesh.ARRAY_VERTEX]: v.append_array([p.x, p.y, p.z])
				var nn := []
				for p in a[Mesh.ARRAY_NORMAL]: nn.append_array([p.x, p.y, p.z])
				var uv := []
				for p in a[Mesh.ARRAY_TEX_UV]: uv.append_array([p.x, p.y])
				var bw: int = a[Mesh.ARRAY_BONES].size() / a[Mesh.ARRAY_VERTEX].size()
				var binds := []
				for i in m.skin.get_bind_count(): binds.append(m.skin.get_bind_name(i) if m.skin.get_bind_name(i) else sk.get_bone_name(m.skin.get_bind_bone(i)))
				var mt = m.mesh.surface_get_material(k)
				o.surfaces.append({n = mt.resource_name if mt else "", v = v, nn = nn, uv = uv, i = Array(a[Mesh.ARRAY_INDEX]), b = Array(a[Mesh.ARRAY_BONES]), w = Array(a[Mesh.ARRAY_WEIGHTS]), bw = bw, binds = binds, xf = str(m.transform)})
				print(f, " ", mt.resource_name if mt else "", " sommets ", v.size() / 3, " poids ", bw, " xf ", m.transform)
		FileAccess.open("res://" + f.get_basename() + ".json", FileAccess.WRITE).store_string(JSON.stringify(o))
	for f in DirAccess.get_files_at("res://anim"):
		if not f.ends_with(".fbx"): continue
		var n: Node = load("res://anim/" + f).instantiate()
		var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
		var l := ap.get_animation_list()
		var an := ap.get_animation(l[0])
		print(f, " ", l, " ", an.length, " s, pistes ", an.get_track_count(), " ", an.track_get_path(0))
	quit()
