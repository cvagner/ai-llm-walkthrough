extends "res://8_public.gd"
## Étape 13, dans l'atelier : remplaçantes assises, dans les cinq poses de l'étape 8 (qui doit être dans l'atelier, avec ses animations). Maillages allégés : personne n'est vu de près sur un banc.
## Usage : godot --headless --path atelier --script res://13_bancs_joueuses.gd -- <jeu/assets/personnages>
const TETES := ["f001", "f012", "f153", "f013", "f007", "f152", "f019", "f014"]
func _initialize() -> void:
	await process_frame
	var dos: String = OS.get_cmdline_user_args()[0]; var os: Array = FileAccess.open(dos + "/squelette_f.var", FileAccess.READ).get_var(); var infos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dos + "/joueuses.json"))
	for v in 3: # chaque tête garde une seule façon d'être assise
		var l := ["corps_f"]
		for k in TETES.size(): if k % 3 == v: l.append_array(["tete_" + TETES[k]] + (["cheveux_" + TETES[k]] if infos[TETES[k]].cheveux else []))
		for n: String in l:
			var sk := Skeleton3D.new(); root.add_child(sk)
			for o in os: sk.add_bone(o[0])
			for i in os.size(): sk.set_bone_parent(i, os[i][1]); sk.set_bone_rest(i, os[i][2])
			var q: Array = infos.get(n.get_slice("_", 1), {}).get("queue", [])
			for k in mini(2, q.size()): sk.set_bone_rest(os.size() - 2 + k, Transform3D(Basis(), Vector3(q[k][0], q[k][1], q[k][2])))
			sk.reset_bone_poses()
			# le corps d'abord : c'est lui qui pose les pieds au sol
			var parts := []
			for x: String in (["corps_f"] if n == "corps_f" else ["corps_f", n]):
				var a: Array = (load("%s/%s.res" % [dos, x]) as Mesh).surface_get_arrays(0); parts.append({a = a, skin = load("%s/%s_peau.res" % [dos, x]), ix = a[Mesh.ARRAY_INDEX]})
			var poses := _cinq(sk, parts, ASSIS[v]); var x := parts.size() - 1; var a: Array = parts[x].a
			var ix := alleger(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_INDEX], 3400 if n == "corps_f" else 1500 if n.begins_with("tete") else 700)
			var o := []; o.resize(Mesh.ARRAY_MAX); var rang := {}; var s := [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]; var cu := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
			for i in ix:
				if not rang.has(i):
					rang[i] = s[0].size(); s[0].append(poses[0][x][0][i]); s[1].append(poses[0][x][1][i]); s[2].append(a[Mesh.ARRAY_TEX_UV][i]); s[3].append(Vector2(clampf(poses[3][x][0][i].y / 1.8, 0.0, 1.0), 0.0))
					for k in 4: var p: Vector3 = poses[k + 1][x][0][i]; cu[k].append_array([p.x, p.y, p.z, tasser(poses[k + 1][x][1][i])])
				s[4].append(rang[i])
			o[Mesh.ARRAY_VERTEX] = s[0]; o[Mesh.ARRAY_NORMAL] = s[1]; o[Mesh.ARRAY_TEX_UV] = s[2]; o[Mesh.ARRAY_TEX_UV2] = s[3]; o[Mesh.ARRAY_INDEX] = s[4]
			for k in 4: o[Mesh.ARRAY_CUSTOM0 + k] = cu[k]
			var st := SurfaceTool.new(); st.create_from_arrays(o); st.generate_tangents(); o[Mesh.ARRAY_TANGENT] = st.commit_to_arrays()[Mesh.ARRAY_TANGENT]
			var nom := n if n != "corps_f" else "corps_f_%d" % v
			print("banc_", nom, " : ", s[0].size(), " sommets, ", s[4].size() / 3, " triangles, niveaux ", _ecrire(o, "%s/banc_%s.res" % [dos, nom])); sk.free()
	quit()
