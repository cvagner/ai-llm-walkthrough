extends SceneTree
## Étape 1 : à lancer dans le projet atelier (corps/*.fbx et anim/*.fbx importés). Écrit repos.json (squelette) et clips.json (poses globales).
func poser(sk: Skeleton3D, an: Animation, t: float) -> void:
	for k in an.get_track_count():
		var b := sk.find_bone(an.track_get_path(k).get_concatenated_subnames())
		if b < 0: continue
		match an.track_get_type(k):
			Animation.TYPE_POSITION_3D: sk.set_bone_pose_position(b, an.position_track_interpolate(k, t))
			Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(b, an.rotation_track_interpolate(k, t))
func q4(q: Quaternion) -> Array: return [q.x, q.y, q.z, q.w]
func v3(v: Vector3) -> Array: return [v.x, v.y, v.z]
func _initialize() -> void:
	await process_frame
	var c: Node = load("res://corps/Sports_Male_02.fbx").instantiate(); root.add_child(c)
	var s0: Skeleton3D = c.find_children("*", "Skeleton3D", true, false)[0]
	var os := []
	for b in s0.get_bone_count():
		var g := s0.get_bone_global_rest(b); var l := s0.get_bone_rest(b)
		os.append({n = s0.get_bone_name(b), p = s0.get_bone_parent(b), go = v3(g.origin), gq = q4(g.basis.get_rotation_quaternion()), lo = v3(l.origin), lq = q4(l.basis.get_rotation_quaternion())})
	FileAccess.open("res://repos.json", FileAccess.WRITE).store_string(JSON.stringify(os))
	var noms := PackedStringArray(); for o in os: noms.append(o.n)
	var clips := {}
	for f in DirAccess.get_files_at("res://anim"):
		if not f.ends_with(".fbx"): continue
		var n: Node = load("res://anim/" + f).instantiate(); root.add_child(n)
		var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
		var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
		var an := ap.get_animation(ap.get_animation_list()[0])
		var L := minf(an.length, 12.0); var N := maxi(2, roundi(L * 60.0)) if an.length < 3.0 else roundi(L * 30.0)
		var idx := []; for x in noms: idx.append(sk.find_bone(x))
		var fr := []
		for i in N + 1:
			poser(sk, an, L * i / N)
			var qs := []
			for b in idx: qs.append_array(q4(sk.get_bone_pose_rotation(b)) if b >= 0 else [0, 0, 0, 1])
			fr.append({o = v3(sk.get_bone_pose_position(0)), q = qs})
		clips[f.get_slice(".", 0)] = {L = L, im = fr}
		n.free()
	FileAccess.open("res://clips.json", FileAccess.WRITE).store_string(JSON.stringify({noms = noms, clips = clips}))
	print("clips ", clips.size(), " os ", noms)
	quit()
