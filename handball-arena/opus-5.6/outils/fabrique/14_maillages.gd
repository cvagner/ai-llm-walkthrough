extends SceneTree
## Étape 14, dans le jeu : lit les corps pour 14_coupes.py, puis enregistre ce qu'il a taillé.
## Usage : godot --headless --path jeu --script <ce fichier> -- lire <corps.json> [dossier des corps d'origine] | ecrire <coupes.json>
const DOS := "res://assets/personnages/"
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a[0] == "lire": _lire(a[1], a[2] if a.size() > 2 else DOS)
	else: _ecrire(a[1])
	quit()
func _lire(vers: String, dos: String) -> void:
	var d := {}
	for n in ["corps", "corps_f"]:
		var t: Array = (load(dos.path_join(n + ".res")) as Mesh).surface_get_arrays(0); var s: Skin = load(dos.path_join(n + "_peau.res")); var e := {v = [], n = [], uv = [], noms = [], poses = []}
		for p: Vector3 in t[Mesh.ARRAY_VERTEX]: e.v.append_array([p.x, p.y, p.z])
		for p: Vector3 in t[Mesh.ARRAY_NORMAL]: e.n.append_array([p.x, p.y, p.z])
		for p: Vector2 in t[Mesh.ARRAY_TEX_UV]: e.uv.append_array([p.x, p.y])
		e.ta = Array(t[Mesh.ARRAY_TANGENT]); e.i = Array(t[Mesh.ARRAY_INDEX]); e.os = Array(t[Mesh.ARRAY_BONES]); e.po = Array(t[Mesh.ARRAY_WEIGHTS])
		for i in s.get_bind_count():
			var b := s.get_bind_pose(i); e.noms.append(String(s.get_bind_name(i)))
			e.poses.append([b.basis.x.x, b.basis.x.y, b.basis.x.z, b.basis.y.x, b.basis.y.y, b.basis.y.z, b.basis.z.x, b.basis.z.y, b.basis.z.z, b.origin.x, b.origin.y, b.origin.z])
		d[n] = e
	FileAccess.open(vers, FileAccess.WRITE).store_string(JSON.stringify(d))
func _ecrire(de: String) -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(de))
	for n: String in d:
		var e: Dictionary = d[n]; var a := []; a.resize(Mesh.ARRAY_MAX); var v := PackedVector3Array(); var no := PackedVector3Array(); var uv := PackedVector2Array(); var co := PackedColorArray()
		for i in e.zone.size():
			v.append(Vector3(e.v[i * 3], e.v[i * 3 + 1], e.v[i * 3 + 2])); no.append(Vector3(e.n[i * 3], e.n[i * 3 + 1], e.n[i * 3 + 2])); uv.append(Vector2(e.uv[i * 2], e.uv[i * 2 + 1]))
			co.append(Color(e.couleur[i * 4], e.couleur[i * 4 + 1], e.couleur[i * 4 + 2], e.couleur[i * 4 + 3]))
		a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = no; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_COLOR] = co; a[Mesh.ARRAY_TANGENT] = PackedFloat32Array(e.ta)
		if e.has("uv2"): # volume de la poitrine (vue/buste.gdshaderinc)
			var u := PackedVector2Array(); for i in e.zone.size(): u.append(Vector2(e.uv2[i * 2], e.uv2[i * 2 + 1]))
			a[Mesh.ARRAY_TEX_UV2] = u
		a[Mesh.ARRAY_BONES] = PackedInt32Array(e.os); a[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array(e.po); a[Mesh.ARRAY_INDEX] = PackedInt32Array(e.i)
		var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a); im.generate_lods(60.0, 25.0, []); var l := []
		for k in im.get_surface_lod_count(0): l.append(im.get_surface_lod_indices(0, k).size() / 3)
		ResourceSaver.save(im.get_mesh(), DOS + n + ".res", ResourceSaver.FLAG_COMPRESS); print(n, " : ", v.size(), " sommets, ", e.i.size() / 3, " triangles, niveaux ", l)
