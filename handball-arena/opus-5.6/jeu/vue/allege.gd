class_name Allege
## Image « Très légère » : donne à la salle et aux joueurs des matériaux sans lampe du moteur (vue/leger/) et réunit le décor fixe, dessiné sinon boîte par boîte.
## Réversible : chaque objet retrouve ensuite son matériau d'origine, les autres images ne changent pas.

const PLEIN := "res://vue/"
const LEGER := "res://vue/leger/"
## Ordre de dessin : ce qui cache d'abord, le sol en dernier. Sans passe de profondeur, c'est lui qui évite de calculer des pixels pour rien.
const RANGS := {tenue = -9, tete = -8, meches = -7, tenue_banc = -6, tete_banc = -6, meches_banc = -6, public = -5, decor = -4, sol = -3, filet = 0}
const DETAIL_PUBLIC := 0.15 ## maillages du public : part du détail gardée ; à 0,1, des spectateurs perdent leur tête

var _caches: Array[GeometryInstance3D] = []    ## remplacés par un décor réuni, ou superflus
var _reunis: Array[MeshInstance3D] = []
var _series := {}                              ## gradins : objet vers son matériau d'origine
var _programmes := {}                          ## gardés : libérés, ils seraient à recompiler à chaque changement d'image
var _fins := {}                                ## public : objet vers son niveau de détail d'origine

## Peut être rappelé quand la salle s'est garnie : ne touche qu'aux nouveaux venus.
func appliquer(salle: Salle, gens: Array, oui: bool) -> void:
	if not oui: _rendre()
	Visage.permis = not oui; Appuis.permis = not oui
	for g in gens: for m: MeshInstance3D in g.sk.get_children(): _echanger(m.material_override, oui)
	for m: GeometryInstance3D in salle.find_children("*", "GeometryInstance3D", true, false):
		if not _series.has(m): _echanger(m.material_override, oui)
	if oui: _reunir(salle); _degarnir(salle)

## Même matériau, mêmes réglages : seul le programme change.
func _echanger(m: Material, oui: bool) -> void:
	if not m is ShaderMaterial: return
	var f: String = m.shader.resource_path.get_file()
	if not RANGS.has(f.get_basename()) or m.shader.resource_path.begins_with(LEGER) == oui: return
	var vers := (LEGER if oui else PLEIN) + f
	_programmes[m.shader.resource_path] = m.shader
	if not _programmes.has(vers): _programmes[vers] = load(vers)
	m.shader = _programmes[vers]; m.render_priority = RANGS[f.get_basename()] if oui else 0

static func _decor(image: Texture2D, gradins := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(LEGER + "decor.gdshader"); m.render_priority = RANGS.decor
	if image != null: m.set_shader_parameter("image", image)
	m.set_shader_parameter("gradins", gradins)
	return m

## Boîtes, panneaux et banderoles : un seul maillage par image, la teinte et la lumière émise dans les sommets.
func _reunir(salle: Node3D) -> void:
	var tas := {}
	for mi: MeshInstance3D in salle.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as StandardMaterial3D
		if m == null or not mi.visible or not (mi.mesh is BoxMesh or mi.mesh is QuadMesh): continue
		var emet := m.emission_enabled
		var image: Texture2D = m.emission_texture if emet and m.emission_texture != null else m.albedo_texture
		var eteint := emet and m.emission_texture != null # panneau lumineux : ne reçoit rien, il éclaire
		if not tas.has(image): tas[image] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedVector2Array(), PackedColorArray(), PackedInt32Array()]
		var t: Array = tas[image]; var a: Array = (mi.mesh as PrimitiveMesh).get_mesh_arrays(); var ou := salle.global_transform.affine_inverse() * mi.global_transform
		var debut: int = t[0].size(); var n: int = a[Mesh.ARRAY_VERTEX].size()
		t[0].append_array(ou * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)); t[1].append_array(Transform3D(ou.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		t[2].append_array(Transform2D(Vector2(m.uv1_scale.x, 0), Vector2(0, m.uv1_scale.y), Vector2(m.uv1_offset.x, m.uv1_offset.y)) * (a[Mesh.ARRAY_TEX_UV] as PackedVector2Array))
		var l := PackedVector2Array(); l.resize(n); l.fill(Vector2(1.0 if eteint else 0.0, m.emission_energy_multiplier if emet else 0.0)); t[3].append_array(l)
		var c := PackedColorArray(); c.resize(n); c.fill(Color.WHITE if eteint else m.albedo_color); t[4].append_array(c)
		for i in a[Mesh.ARRAY_INDEX]: t[5].append(debut + i)
		mi.visible = false; _caches.append(mi)
	for image in tas:
		var t: Array = tas[image]; var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = t[0]; a[Mesh.ARRAY_NORMAL] = t[1]; a[Mesh.ARRAY_TEX_UV] = t[2]; a[Mesh.ARRAY_TEX_UV2] = t[3]; a[Mesh.ARRAY_COLOR] = t[4]; a[Mesh.ARRAY_INDEX] = t[5]
		var mi := MeshInstance3D.new()
		mi.mesh = ArrayMesh.new(); mi.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mi.material_override = _decor(image); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		salle.add_child(mi); _reunis.append(mi)

## Gradins sans lampe, public moins détaillé, halos des lampes éteints.
func _degarnir(salle: Salle) -> void:
	for mi: MultiMeshInstance3D in salle.find_children("*", "MultiMeshInstance3D", true, false):
		var m := mi.material_override
		if m is StandardMaterial3D: _series[mi] = m; mi.material_override = _decor(null, true)
		elif m == salle.public._planche: # les gradins seuls : entraîneurs et officiels, plus près, gardent leurs détails
			if not _fins.has(mi): _fins[mi] = mi.lod_bias; mi.lod_bias *= DETAIL_PUBLIC
		elif m is ShaderMaterial and m.shader.resource_path.ends_with("/halo.gdshader") and mi.visible: mi.visible = false; _caches.append(mi)

func _rendre() -> void:
	for mi in _caches: mi.visible = true
	for mi in _reunis: mi.free()
	for mi in _series: mi.material_override = _series[mi]
	for mi in _fins: mi.lod_bias = _fins[mi]
	_caches.clear(); _reunis.clear(); _series.clear(); _fins.clear()
