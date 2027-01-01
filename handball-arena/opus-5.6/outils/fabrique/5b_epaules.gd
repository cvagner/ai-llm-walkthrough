extends SceneTree
## Étape 5b : deux os de plus par bras, pour que l'épaule ne s'écrase pas quand le bras tourne sur lui-même (armé du tir).
## « Epaule » suit la direction du bras sans tourner avec lui, « MiBras » fait la moitié du tour, « UpperArm » le tour entier : la torsion se répartit le long du bras.
## Le jeu les oriente à chaque image (personnage.gd, _epaules). Sans effet si les os y sont déjà.
## Usage : godot --headless --path jeu --script <chemin absolu>/outils/fabrique/5b_epaules.gd
const DOS := "res://assets/personnages/"
const PALIERS := [0.12, 0.50, 0.88] ## part de la longueur du bras où chaque os commande seul

func _initialize() -> void:
	var os: Array = FileAccess.open(DOS + "squelette.var", FileAccess.READ).get_var(); var noms := os.map(func(o): return o[0])
	if noms.has("Bip01 L Epaule"): print("épaules : déjà faites"); quit(); return
	var me: ArrayMesh = load(DOS + "corps.res"); var peau: Skin = load(DOS + "corps_peau.res")
	var surf: Array = me.get("_surfaces"); var d: Dictionary = surf[0]; var oct: PackedByteArray = d.skin_data; var nb: int = d.vertex_count
	assert(oct.size() == nb * 16) # quatre os puis quatre poids, sur 16 bits
	var v: PackedVector3Array = me.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]; var lies := {}
	for i in peau.get_bind_count(): lies[String(peau.get_bind_name(i))] = i
	var boites: Array = d.bone_aabbs; var touches := 0; var perdu := 0.0
	for c in ["L", "R"]:
		var bras: int = lies["Bip01 %s UpperArm" % c]; var inv := peau.get_bind_pose(bras); var k := noms.find("Bip01 %s UpperArm" % c)
		var long: float = (os[noms.find("Bip01 %s Forearm" % c)][2] as Transform3D).origin.length(); var ids := []
		for n in ["Epaule", "MiBras"]:
			os.append(["Bip01 %s %s" % [c, n], os[k][1], os[k][2]])
			ids.append(peau.get_bind_count()); peau.add_named_bind("Bip01 %s %s" % [c, n], inv)
			while boites.size() < peau.get_bind_count(): boites.append(AABB(Vector3.ZERO, Vector3(-1, -1, -1)))
			boites[ids[-1]] = boites[bras]
		ids.append(bras)
		for i in nb:
			var w := {}
			for j in 4:
				var p := oct.decode_u16(i * 16 + 8 + j * 2) / 65535.0
				if p > 0.0: var o := oct.decode_u16(i * 16 + j * 2); w[o] = w.get(o, 0.0) + p
			if not w.has(bras): continue
			var t := (inv * v[i]).x / long; var p: float = w[bras]; w.erase(bras); touches += 1
			var a := clampf((t - PALIERS[0]) / (PALIERS[1] - PALIERS[0]), 0.0, 1.0); var b := clampf((t - PALIERS[1]) / (PALIERS[2] - PALIERS[1]), 0.0, 1.0)
			for x in [[ids[0], 1.0 - a], [ids[1], a * (1.0 - b)], [ids[2], b]]: if x[1] > 0.0: w[x[0]] = x[1] * p
			var l := w.keys(); l.sort_custom(func(x, y): return w[x] > w[y]); var tot := 0.0
			for j in mini(4, l.size()): tot += w[l[j]]
			perdu = maxf(perdu, 1.0 - tot)
			for j in 4:
				oct.encode_u16(i * 16 + j * 2, l[j] if j < l.size() else 0)
				oct.encode_u16(i * 16 + 8 + j * 2, roundi(w[l[j]] / tot * 65535.0) if j < l.size() else 0)
	d.skin_data = oct; d.bone_aabbs = boites
	var neuf := ArrayMesh.new(); neuf.set("_surfaces", [d]); neuf.surface_set_material(0, null)
	ResourceSaver.save(neuf, DOS + "corps.res", ResourceSaver.FLAG_COMPRESS); ResourceSaver.save(peau, DOS + "corps_peau.res", ResourceSaver.FLAG_COMPRESS)
	var f := FileAccess.open(DOS + "squelette.var", FileAccess.WRITE); f.store_var(os); f.close()
	print("épaules : %d sommets répartis, %d os, poids perdu %.3f au plus" % [touches, os.size(), perdu]); quit()
