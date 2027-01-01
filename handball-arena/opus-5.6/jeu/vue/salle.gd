class_name Salle extends Node3D
## Terrain, buts, tribunes et éclairage. Cotes de la règle 1 du livret de l'arbitrage.

const POLICE := "BarlowCondensed-SemiBold"
const ENCRES := [Color("0a2a6e"), Color("f4c542"), Color("20242c"), Color("15181d")]
var public := Public.new()
var tableaux := []
var sol: ShaderMaterial
var lampes: Array[DirectionalLight3D] = [] ## rampe principale, rampe croisée, appoint
var monde: Environment
var filets := {}          ## côté (-1 ou 1) vers les panneaux du filet
var _choc := {-1: 0.0, 1: 0.0}

func _mat(c: Color, rug := 0.8, emi := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = rug; m.metallic_specular = 0.3
	if emi > 0.0:
		m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = emi
	return m

func _boite(t: Vector3, pos: Vector3, m: Material, ombre := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = t; mi.mesh = bm; mi.material_override = m; mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if ombre else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## Le terrain seul ; garnir() et abords() ajoutent le reste, pour que le chargement avance par étapes.
func _ready() -> void:
	add_child(public)
	_lumiere(); _sol(); _buts()

func _sol() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(48, 27.4)
	var m := ShaderMaterial.new()
	m.shader = load("res://vue/sol.gdshader"); m.set_shader_parameter("marques", load("res://assets/salle/marques.webp")); m.set_shader_parameter("bandeau", load("res://assets/salle/bandeau.webp"))
	m.set_shader_parameter("grains", _grains())
	mi.mesh = pm; mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	sol = m

## Grain du revêtement : un bruit qui se répète sans raccord.
func _grains() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 4; n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; n.frequency = 0.22; n.fractal_octaves = 2; n.fractal_gain = 0.6
	var im := n.get_seamless_image(512, 512)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

## Place et couleurs des joueurs, pour leur reflet dans le sol.
func refleter(gens: Array, visibles: Array, maillots: PackedColorArray, shorts: PackedColorArray) -> void:
	var l: Array[Vector4] = []
	for i in 16: l.append(Vector4(gens[i].position.x, gens[i].position.y, gens[i].position.z, gens[i].echelle if visibles[i] else 0.0))
	sol.set_shader_parameter("gens", l); sol.set_shader_parameter("maillots", maillots); sol.set_shader_parameter("shorts", shorts)

func _buts() -> void:
	var blanc := _mat(Color(0.94, 0.94, 0.94), 0.4)
	var rouge := _mat(Color(0.78, 0.07, 0.10), 0.4)
	var gris := _mat(Color(0.35, 0.37, 0.40), 0.5)
	for s in [-1, 1]:
		var x0: float = s * 19.96 # la face arrière des poteaux affleure le bord extérieur de la ligne de but
		for c in [-1, 1]:
			for i in 10: # montants de 8 cm, bandes alternées
				_boite(Vector3(0.08, 0.2, 0.08), Vector3(x0, 0.1 + i * 0.2, c * 1.54), rouge if i % 2 == 0 else blanc, true)
			_boite(Vector3(0.08, 0.08, 0.08), Vector3(x0, 2.04, c * 1.54), rouge)
			_boite(Vector3(0.84, 0.03, 0.03), Vector3(x0 + s * 0.44, 0.015, c * 1.52), gris)
			var h := _boite(Vector3(0.62, 0.03, 0.03), Vector3(x0 + s * 0.33, 2.03, c * 1.52), gris)
			h.rotation.z = -s * 0.03
		for i in 15:
			_boite(Vector3(0.08, 0.08, 0.2), Vector3(x0, 2.04, -1.4 + i * 0.2), blanc if i % 2 == 0 else rouge, true)
		_boite(Vector3(0.03, 0.03, 3.04), Vector3(x0 + s * 0.86, 0.015, 0), gris)
		var pan: Array[MeshInstance3D] = []
		var ar := Vector3(x0 + s * 0.86, 0, 0)
		var ha := Vector3(x0 + s * 0.64, 2.02, 0)
		pan.append(_filet([ar + Vector3(0, 0, -1.5), ar + Vector3(0, 0, 1.5), ha + Vector3(0, 0, 1.5), ha + Vector3(0, 0, -1.5)], Vector2(3, 2)))
		pan.append(_filet([ha + Vector3(0, 0, -1.5), ha + Vector3(0, 0, 1.5), Vector3(x0, 2.04, 1.5), Vector3(x0, 2.04, -1.5)], Vector2(3, 0.65)))
		for c in [-1.5, 1.5]:
			pan.append(_filet([Vector3(x0, 0, c), ar + Vector3(0, 0, c), ha + Vector3(0, 0, c), Vector3(x0, 2.04, c)], Vector2(0.86, 2)))
		filets[s] = pan

## Panneau de filet entre quatre points (bas gauche, bas droit, haut droit, haut gauche), assez subdivisé pour se déformer.
func _filet(c: Array, t: Vector2) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := maxi(2, int(t.x * 6))
	var ny := maxi(2, int(t.y * 6))
	for j in ny + 1:
		for i in nx + 1:
			var u := float(i) / nx
			var v := float(j) / ny
			st.set_uv(Vector2(u, v))
			st.add_vertex((c[0] as Vector3).lerp(c[1], u).lerp((c[3] as Vector3).lerp(c[2], u), v))
	for j in ny:
		for i in nx:
			var k := j * (nx + 1) + i
			for d in [0, 1, nx + 2, 0, nx + 2, nx + 1]:
				st.add_index(k + d)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://vue/filet.gdshader"); m.set_shader_parameter("taille", t)
	mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 0.6
	add_child(mi)
	return mi

## Gradins : marches, sièges, escaliers, garde-corps, et la liste des places pour le public.
func garnir() -> void:
	var beton := _mat(Color(0.12, 0.135, 0.165), 0.9)
	var sieges: Array[Transform3D] = []
	var places: Array[Dictionary] = []
	var marches: Array[Transform3D] = []
	var rampes: Array[Transform3D] = []
	var drap := []
	# grands côtés : le gradin proche reste sous le champ de la caméra
	for s in [-1, 1]:
		var rangs := 16 if s < 0 else 8
		for i in rangs:
			var y := 1.0 + i * 0.42
			var z: float = s * (14.6 + i * 0.85)
			_boite(Vector3(52, y, 0.85), Vector3(0, y * 0.5, z), beton)
			for e in [-19.5, -6.5, 6.5, 19.5]:
				marches.append(Transform3D(Basis(), Vector3(e, y + 0.105, z + s * 0.21)))
				if i % 2 == 0: rampes.append(Transform3D(Basis(), Vector3(e, y + 0.45, z)))
			for k in 92:
				var x := -25.3 + k * 0.555
				if absf(fposmod(x + 6.5, 13.0) - 6.5) > 5.9:
					continue
				var t := Transform3D(Basis(Vector3.UP, 0.0 if s < 0 else PI), Vector3(x, y, z))
				var n := sieges.size()
				var bloc := clampi(int((x + 32.5) / 13.0), 0, 4) + (i / 8) * 5 + (10 if s > 0 else 0)
				sieges.append(t)
				var v := Public.h(n * 13.7)
				places.append({ou = t, bloc = bloc, kop = false, camp = (1.0 if v < 0.60 else 0.5) if x > 19.5 else 0.0 if v < 0.55 else 1.0 if v < 0.63 else 0.5})
	for s in [-1, 1]:
		for i in 12:
			var y := 1.0 + i * 0.42
			var x: float = s * (25.4 + i * 0.85)
			_boite(Vector3(0.85, y, 28), Vector3(x, y * 0.5, 0), beton)
			marches.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x + s * 0.21, y + 0.105, 0)))
			if i % 2 == 0: rampes.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, y + 0.45, 0)))
			for k in 48:
				var z := -13.0 + k * 0.555
				if absf(z) < 0.6:
					continue
				var t := Transform3D(Basis(Vector3.UP, PI * 0.5 if s < 0 else -PI * 0.5), Vector3(x, y, z))
				var n := sieges.size()
				var kop: bool = s < 0 and i < 10 or s > 0 and z < 0.0 and i < 8 # supporters debout derrière les buts : tout un virage aux Hérons, un quart aux visiteurs
				var v := Public.h(n * 13.7)
				sieges.append(t)
				places.append({ou = t, bloc = 15 + (0 if z < 0.0 else 1) + (i / 6) * 2 + (4 if s > 0 else 0), kop = kop, camp = (0.0 if v < 0.94 else 0.5) if s < 0 else (1.0 if v < 0.92 else 0.5) if kop else 0.0 if v < 0.4 else 0.5})
				if kop and Public.h(n * 17.3) < (0.035 if s < 0 else 0.05):
					drap.append([t * Transform3D(Basis(), Vector3(0.18, 1.05, 0.30)), 0.0 if s < 0 else 1.0])
	_serie(sieges, [[Vector3(0.44, 0.06, 0.40), Vector3(0, 0.42, 0.0)], [Vector3(0.44, 0.42, 0.06), Vector3(0, 0.66, -0.20)]], Color(0.09, 0.17, 0.36), 0.55)
	_serie(marches, [[Vector3(1.15, 0.21, 0.43), Vector3.ZERO]], Color(0.17, 0.18, 0.21), 0.9)
	_serie(marches, [[Vector3(1.15, 0.012, 0.05), Vector3(0, 0.108, 0.19)]], Color(0.75, 0.62, 0.12), 0.7)
	_serie(rampes, [[Vector3(0.05, 0.9, 0.05), Vector3.ZERO], [Vector3(0.05, 0.05, 0.5), Vector3(0, 0.45, 0.0)]], Color(0.55, 0.57, 0.60), 0.4)
	public.placer(places); public.drapeaux(drap)
	# garde-corps devant le premier rang, avec les banderoles
	var gris := _mat(Color(0.055, 0.07, 0.11), 0.8)
	var tube := _mat(Color(0.55, 0.57, 0.60), 0.4)
	for s in [-1, 1]:
		_boite(Vector3(52, 1.45, 0.08), Vector3(0, 0.725, s * 13.96), gris); _boite(Vector3(52, 0.05, 0.05), Vector3(0, 1.62, s * 13.96), tube)
		_boite(Vector3(0.08, 1.45, 28), Vector3(s * 24.80, 0.725, 0), gris); _boite(Vector3(0.05, 0.05, 28), Vector3(s * 24.80, 1.62, 0), tube)
	for b in [[-21.0, 1], [-15.3, 0], [-1.9, 3], [15.3, 4], [21.0, 5]]:
		_banderole(b[1], Vector3(b[0], 1.06, -13.90), 0.0)
	for b in [[-1, -8.0, 0], [-1, 0.0, 1], [-1, 8.0, 2], [1, -9.0, 4], [1, -3.4, 6], [1, 7.0, 3]]:
		_banderole(b[2], Vector3(b[0] * 24.74, 1.06, b[1]), -b[0] * PI * 0.5)
	# murs, bandeaux lumineux au-dessus des gradins, portes éclairées et tableaux de score
	var mur := _mat(Color(0.045, 0.058, 0.09), 0.95)
	_boite(Vector3(76, 14, 0.4), Vector3(0, 7, -28.6), mur)
	for s in [-1, 1]:
		_boite(Vector3(0.4, 14, 60), Vector3(s * 36.0, 7, 0), mur)
	_bandeau(Vector3(0, 10.2, -28.3), 70.0, 0.9, 0.0, 0.55)
	var porte := _mat(Color(0.95, 0.80, 0.58), 0.6, 0.28)
	var sortie := _mat(Color(0.05, 0.75, 0.30), 0.6, 1.6)
	for x in [-19.5, -6.5, 6.5, 19.5]:
		_boite(Vector3(1.5, 1.6, 0.1), Vector3(x, 8.25, -28.36), porte); _boite(Vector3(0.7, 0.22, 0.1), Vector3(x, 9.45, -28.34), sortie)
	for s in [-1, 1]:
		_bandeau(Vector3(s * 35.7, 7.0, 0), 40.0, 0.9, -s * PI * 0.5, 0.55)
		_tableau(Vector3(s * 35.6, 9.75, 0), -s * PI * 0.5)

## Beaucoup de boîtes identiques en un seul appel de dessin.
func _serie(ou: Array[Transform3D], boites: Array, c: Color, rug: float) -> void:
	var st := SurfaceTool.new()
	for b in boites:
		var bo := BoxMesh.new()
		bo.size = b[0]
		st.append_from(bo, 0, Transform3D(Basis(), b[1]))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = st.commit(); mm.instance_count = ou.size()
	for i in ou.size():
		mm.set_instance_transform(i, ou[i])
		var v := 0.85 + 0.3 * Regles.hash1(i * 1.7)
		mm.set_instance_color(i, Color(c.r * v, c.g * v, c.b * v))
	var mi := MultiMeshInstance3D.new()
	var ms := _mat(Color.WHITE, rug)
	ms.vertex_color_use_as_albedo = true; ms.vertex_color_is_srgb = true
	mi.multimesh = mm; mi.material_override = ms; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _banderole(n: int, pos: Vector3, ry: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4.1, 0.77)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/salle/banderoles.webp"); m.uv1_scale = Vector3(1, 0.125, 1); m.uv1_offset = Vector3(0, n * 0.125, 0); m.roughness = 0.9; m.metallic_specular = 0.1; m.albedo_color = Color(0.8, 0.8, 0.8)
	mi.mesh = q; mi.material_override = m; mi.position = pos; mi.rotation.y = ry; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Tableau de score, un à chaque bout de la salle.
func _tableau(pos: Vector3, ry: float) -> void:
	var n := Node3D.new()
	n.position = pos; n.rotation.y = ry
	add_child(n)
	var fond := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(9.4, 3.3, 0.2); fond.mesh = bm; fond.material_override = _mat(Color(0.008, 0.012, 0.025), 0.4); fond.position.z = -0.1; fond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(fond)
	var l := []
	for t in [[Vector3(-2.95, 0.95, 0.06), 150, Color(0.45, 0.95, 0.92), "HÉRONS"], [Vector3(2.95, 0.95, 0.06), 150, Color(1.0, 0.72, 0.30), "ATLAS"], [Vector3(-2.95, -0.45, 0.06), 330, Color.WHITE, "0"], [Vector3(2.95, -0.45, 0.06), 330, Color.WHITE, "0"], [Vector3(0, 0.05, 0.06), 210, Color(1.0, 0.92, 0.55), "00:00"], [Vector3(0, -1.05, 0.06), 90, Color(0.7, 0.8, 0.9), "1re mi-temps"]]:
		var e := Label3D.new()
		e.font = load("res://assets/polices/%s.ttf" % POLICE); e.font_size = t[1]; e.pixel_size = 0.0058; e.position = t[0]; e.modulate = t[2]; e.text = t[3]; e.outline_size = 0
		n.add_child(e)
		l.append(e)
	tableaux.append(l)

func afficher_score(s: Regles) -> void:
	var c := int(s.clock) + (0 if s.half == 0 else int(s.half_len))
	var t := ["HÉRONS", "ATLAS", str(s.score[0]), str(s.score[1]), "%02d:%02d" % [c / 60, c % 60], "2e mi-temps" if s.half == 1 else "1re mi-temps"]
	for l in tableaux:
		for i in t.size():
			if l[i].text != t[i]: l[i].text = t[i]

func abords() -> void:
	# panneaux lumineux au bord du terrain : derrière les buts et côté bancs
	var noir := _mat(Color(0.02, 0.025, 0.035), 0.6)
	for s in [-1, 1]:
		_bandeau(Vector3(s * 23.4, 0.45, 0), 24.0, 0.9, -s * PI * 0.5, 0.9)
		_boite(Vector3(0.12, 0.92, 24.1), Vector3(s * 23.48, 0.46, 0), noir)
	_bandeau(Vector3(0, 0.45, -13.0), 44.0, 0.9, 0.0, 0.9)
	_boite(Vector3(44.1, 0.92, 0.12), Vector3(0, 0.46, -13.08), noir)
	# table de marque : nappe, écrans, trois officiels
	var nappe := _mat(Color(0.05, 0.14, 0.36), 0.8)
	var blanc := _mat(Color(0.85, 0.87, 0.9), 0.6)
	_boite(Vector3(4.2, 0.74, 0.7), Vector3(0, 0.37, -11.75), nappe, true); _boite(Vector3(4.24, 0.03, 0.74), Vector3(0, 0.755, -11.75), blanc)
	for x in [-1.1, 0.15, 1.3]:
		_boite(Vector3(0.36, 0.23, 0.02), Vector3(x, 0.89, -11.72), noir).rotation.x = 0.25; _boite(Vector3(0.36, 0.02, 0.24), Vector3(x, 0.78, -11.86), noir)
	for q in [["f020", -1.1], ["m025", 0.15], ["m008", 1.3]]:
		public.encadrement(q[0], Transform3D(Basis(), Vector3(q[1], 0.0, -12.42)), Color(Regles.hash1(q[1]), 1.4, 0.5, 0.0)) # impassibles
		_boite(Vector3(0.44, 0.05, 0.42), Vector3(q[1], 0.43, -12.42), noir); _boite(Vector3(0.44, 0.45, 0.05), Vector3(q[1], 0.70, -12.64), noir)
	# bancs : assise à lattes, dossier, bouteilles et sacs
	var assise := _mat(Color(0.62, 0.45, 0.27), 0.55)
	var bleu := _mat(Color(0.05, 0.14, 0.36), 0.5)
	var rouge := _mat(Color(0.42, 0.04, 0.07), 0.5)
	var eau := _mat(Color(0.55, 0.75, 0.85), 0.2)
	for s in [-1, 1]:
		var c := bleu if s < 0 else rouge
		for z in [-11.76, -11.90, -12.04]: _boite(Vector3(8.0, 0.045, 0.11), Vector3(s * 8.4, 0.445, z), assise, true)
		for k in 5: _boite(Vector3(0.06, 0.42, 0.38), Vector3(s * 8.4 + (k - 2) * 1.9, 0.21, -11.9), noir)
		for k in 9:
			if k % 2 == 0: _boite(Vector3(0.50, 0.28, 0.26), Vector3(s * 8.4 - 3.6 + k * 0.9, 0.14, -12.45), c)
			_boite(Vector3(0.07, 0.22, 0.07), Vector3(s * 8.4 - 3.2 + k * 0.86, 0.11, -11.52 - 0.05 * (k % 3)), eau)
		for z in [-11.76, -11.90, -12.04]: _boite(Vector3(2.5, 0.045, 0.11), Vector3(s * 13.72, 0.445, z), assise, true) # pour les exclus
		for k in 2: _boite(Vector3(0.06, 0.42, 0.38), Vector3(s * (12.72 + 2.0 * k), 0.21, -11.9), noir)
		public.banc(s * 8.4, 0 if s < 0 else 1, ENCRES)
	# rampes d'éclairage et charpente
	var lampe := _mat(Color(1.0, 0.98, 0.94), 0.5, 5.0)
	for z in [-9.5, 9.5]:
		for i in 7:
			_boite(Vector3(1.7, 0.08, 0.5), Vector3(-21 + i * 7, 13.6, z), lampe)
		_boite(Vector3(50, 0.25, 0.25), Vector3(0, 13.95, z), noir)
	_halos()
	for i in 7:
		_boite(Vector3(0.25, 0.25, 40), Vector3(-21 + i * 7, 14.4, 0), noir)

## Halo de chaque lampe dans l'air de la salle.
func _halos() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(7.5, 5.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = q; mm.instance_count = 14
	for i in 14: mm.set_instance_transform(i, Transform3D(Basis(), Vector3(-21 + (i % 7) * 7, 13.5, -9.5 if i < 7 else 9.5)))
	var m := ShaderMaterial.new()
	m.shader = load("res://vue/halo.gdshader")
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm; mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _bandeau(pos: Vector3, larg: float, haut: float, ry: float, force: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(larg, haut)
	var m := StandardMaterial3D.new()
	var t: Texture2D = load("res://assets/salle/bandeau.webp")
	m.albedo_color = Color.BLACK; m.emission_enabled = true; m.emission_texture = t; m.emission_energy_multiplier = force
	m.uv1_scale = Vector3(maxf(1.0, roundf(larg / (haut * 16.0))), 1, 1); m.roughness = 0.5
	mi.mesh = q; mi.material_override = m; mi.position = pos; mi.rotation.y = ry; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _lumiere() -> void:
	# éclairage de retransmission : deux rampes croisées, donc deux ombres douces par joueur, et un appoint bas depuis les caméras pour les visages
	for l in [[Vector3(-60, 24, 0), 0.95, true], [Vector3(-58, 200, 0), 0.80, true], [Vector3(-22, 0, 0), 0.30, false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]; d.light_energy = l[1]; d.light_color = Color(1.0, 0.985, 0.96); d.shadow_enabled = l[2]
		d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; d.directional_shadow_max_distance = 55.0; d.directional_shadow_split_1 = 0.45
		d.shadow_blur = 2.6; d.shadow_opacity = 0.85; d.light_specular = 0.6; d.light_angular_distance = 0.0
		add_child(d); lampes.append(d)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.012, 0.016, 0.028)
	var ciel := Sky.new()
	var cm := ShaderMaterial.new()
	cm.shader = load("res://vue/ciel.gdshader")
	ciel.sky_material = cm; ciel.radiance_size = Sky.RADIANCE_SIZE_256; ciel.process_mode = Sky.PROCESS_MODE_QUALITY
	e.sky = ciel
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.55 # le plafond et les gradins éclairent les corps par-dessus et de côté
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.05
	e.adjustment_enabled = true; e.adjustment_contrast = 1.08; e.adjustment_saturation = 1.10
	e.glow_enabled = true; e.glow_intensity = 0.45; e.glow_bloom = 0.0; e.glow_hdr_threshold = 1.05
	if RenderingServer.get_current_rendering_method() == "gl_compatibility": # ce moteur de rendu ressort plus clair
		e.tonemap_exposure = 0.76; e.ambient_light_energy = 1.30; e.adjustment_saturation = 1.02; e.adjustment_contrast = 0.97
		for i in 3: # et ses lampes à ombre s'ajoutent plus fort : réglées sur les couleurs de la version native
			lampes[i].light_energy = [0.66, 0.36, 0.40][i]; lampes[i].shadow_opacity = 0.50; lampes[i].shadow_blur = 3.4
	var we := WorldEnvironment.new()
	we.environment = e; monde = e
	add_child(we)

## Le ballon creuse le filet : appelé au moment du but.
func secouer(cote: float, y: float, z: float) -> void:
	var c := 1 if cote > 0.0 else -1
	_choc[c] = 1.0
	(filets[c][0].material_override as ShaderMaterial).set_shader_parameter("impact", Vector2(clampf(z / 3.0 + 0.5, 0.05, 0.95), clampf(y / 2.0, 0.05, 0.95)))

func maj(dt: float, a: Ambiance) -> void:
	public.maj(dt, a)
	for c in _choc:
		if _choc[c] > 0.0:
			_choc[c] = maxf(0.0, _choc[c] - dt * 1.3)
			var k: float = _choc[c]
			(filets[c][0].material_override as ShaderMaterial).set_shader_parameter("choc", float(c) * k * absf(cos((1.0 - k) * 9.0)))
