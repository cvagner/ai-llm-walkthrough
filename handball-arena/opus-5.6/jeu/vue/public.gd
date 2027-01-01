class_name Public extends Node3D
## Spectateurs, drapeaux, remplaçants et encadrement. Tout est animé par la carte graphique (foule.gdshaderinc) : aucun squelette, presque rien à calculer ici.

const GENS := ["f001", "m006", "f005", "m011", "f008", "m014", "f017", "m024", "f018", "m019", "f006", "m022"]
const HERONS := [Color(0.90, 0.93, 0.95), Color(0.0, 0.52, 0.50), Color(0.04, 0.13, 0.40), Color(0.0, 0.42, 0.42), Color(0.90, 0.93, 0.95), Color(0.30, 0.62, 0.72)]
const ATLAS := [Color(0.62, 0.04, 0.07), Color(0.42, 0.02, 0.05), Color(0.85, 0.55, 0.05), Color(0.62, 0.04, 0.07), Color(0.03, 0.03, 0.04)]
const VILLE := [Color(0.16, 0.17, 0.20), Color(0.42, 0.40, 0.37), Color(0.07, 0.10, 0.20), Color(0.25, 0.10, 0.11), Color(0.20, 0.24, 0.16), Color(0.55, 0.52, 0.48), Color(0.10, 0.19, 0.30), Color(0.30, 0.22, 0.14)]
const DOS := "res://assets/personnages/"
const REMPLACANTS := [[12, 2, 5, 14, 17, 20, 22, 27], [1, 2, 6, 9, 14, 19, 24, 33]]
const TETES_BANC := [["m026", "m003", "m301", "m014", "m019", "m300", "m013", "m009"], ["m019", "m017", "m014", "m301", "m011", "m026", "m003", "m009"]]
const ASSISES := ["f001", "f012", "f153", "f013", "f007", "f152", "f019", "f014"] ## leur rang, modulo 3, donne la façon d'être assise (étape 13 de la fabrique)
const TETES_BANC_F := [["f019", "f007", "f152", "f001", "f014", "f012", "f013", "f153"], ["f152", "f013", "f001", "f014", "f153", "f007", "f019", "f012"]]

var groupes: Array[MultiMesh] = []
var temps := 0.0
var _planche: ShaderMaterial

static func h(n: float) -> float:
	return Regles.hash1(n)

func _matiere(f: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://vue/%s.gdshader" % f)
	return m

func _ready() -> void:
	_planche = _matiere("public")
	_planche.set_shader_parameter("planche", load("res://assets/salle/public.webp"))

## places : {ou: Transform3D, camp: 0 Hérons, 1 Atlas, 0.5 neutre, kop: bool, bloc: int}
func placer(places: Array[Dictionary]) -> void:
	var tas := {}
	for i in places.size():
		var p: Dictionary = places[i]
		if h(i * 3.1 + 0.7) > (0.985 if p.kop else 0.93): # quelques sièges vides
			continue
		var g: int = (int(p.bloc) * 5 + [0, 1, 4, 5, 8, 9][int(h(i * 1.3 + 9.0) * 6.0)]) % 12 # six personnes par bloc : moins d'appels de dessin
		var cle := int(p.bloc) * 12 + g
		if not tas.has(cle): tas[cle] = []
		var tourne := (h(i * 2.9) - 0.5) * 0.45
		var e := 0.94 + 0.12 * h(i * 4.3)
		var ou: Transform3D = p.ou * Transform3D(Basis(Vector3.UP, tourne).scaled(Vector3(e * (0.96 + 0.14 * h(i * 6.1)), e, e)), Vector3((h(i * 5.7) - 0.5) * 0.07, 0, 0))
		var pal: Array = VILLE; var force := 0.85 if h(i * 7.9) < (1.0 if GENS[g] in ["f001", "f005"] else 0.5) else 0.0 # le rose d'origine reviendrait trop souvent
		if p.camp != 0.5:
			pal = HERONS if p.camp == 0.0 else ATLAS
			force = 0.95 if h(i * 7.9) < (0.92 if p.kop else 0.55) else 0.0
		var c: Color = pal[int(h(i * 8.3) * pal.size()) % pal.size()] * (0.85 + 0.3 * h(i * 9.1))
		c.a = force
		# dans le désordre : sur une machine lente, les places qui se vident (alleger) sont éparpillées au lieu de former des rangs déserts
		tas[cle].insert(int(h(i * 6.7) * (tas[cle].size() + 1)), [ou, c, Color(h(i * 11.3), h(i * 12.7) * (0.7 if p.kop else 1.0), p.camp, 0.3 if p.kop and h(i * 14.9) < 0.35 else 0.0)])
	for cle in tas:
		var l: Array = tas[cle]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true
		mm.mesh = load("res://assets/salle/personne_%s.res" % GENS[cle % 12]); mm.instance_count = l.size()
		for i in l.size():
			mm.set_instance_transform(i, l[i][0]); mm.set_instance_color(i, l[i][1]); mm.set_instance_custom_data(i, l[i][2])
		groupes.append(mm)
		_montrer(mm, _planche)

func _montrer(mm: MultiMesh, m: Material) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm; mi.material_override = m; mi.lod_bias = 0.35; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func drapeaux(ou: Array) -> void: # [Transform3D, camp]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for q in [[Vector2(-0.014, 0.0), Vector2(0.028, 2.35), 1, 1, 0.0], [Vector2(0.0, 1.42), Vector2(1.35, 0.90), 12, 3, 1.0]]:
		for j in int(q[3]) + 1:
			for i in int(q[2]) + 1:
				var u := Vector2(float(i) / q[2], float(j) / q[3])
				st.set_normal(Vector3(0, 0.25, 1).normalized()); st.set_uv(Vector2(u.x, 1.0 - u.y)); st.set_uv2(Vector2(q[4], 0))
				st.add_vertex(Vector3(q[0].x + q[1].x * u.x, q[0].y + q[1].y * u.y, 0.0))
		var l := int(q[2]) + 1
		for j in int(q[3]):
			for i in int(q[2]):
				for d in [0, l, 1, 1, l, l + 1]: st.add_index(n + j * l + i + d)
		n += l * (int(q[3]) + 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = st.commit(); mm.instance_count = ou.size()
	for i in ou.size():
		mm.set_instance_transform(i, ou[i][0]); mm.set_instance_custom_data(i, Color(h(i * 3.3), h(i * 5.9), ou[i][1], 0))
	_montrer(mm, _matiere("drapeau"))

## Banc d'une équipe : huit remplaçants, un adjoint assis, l'entraîneur debout devant.
func banc(x: float, equipe: int, noms: Array, feminin: bool) -> void:
	remplacants(x, equipe, noms, feminin)
	var cx := signf(x) * -1.0 # l'entraîneur se tient du côté de la table
	encadrement("m008" if equipe == 0 else "m025", Transform3D(Basis(Vector3.UP, 0.25 * cx), Vector3(x + cx * 5.0, 0.0, -11.35)), Color(0.31, 0.5, equipe, 1.0))
	encadrement("m025" if equipe == 0 else "m008", Transform3D(Basis(), Vector3(x + 3.55, 0.02, -11.9)), Color(0.77, 0.7, equipe, 0.0))

var _assis := [null, null] ## remplaçants de chaque équipe
var _tenues := [[], []]    ## et leurs tenues
## Peut être rappelé : hommes et femmes se remplacent, l'encadrement reste.
func remplacants(x: float, equipe: int, noms: Array, feminin: bool) -> void:
	var assis := Node3D.new()
	if _assis[equipe] != null: _assis[equipe].free()
	_assis[equipe] = assis; _tenues[equipe].clear(); add_child(assis)
	Personnage.charger()
	for i in 8:
		var tete: String = (TETES_BANC_F if feminin else TETES_BANC)[equipe][i]
		var liste: Array = JSON.parse_string(FileAccess.get_file_as_string(DOS + "bancs.json"))
		var gardien := i == 0
		var n := Node3D.new()
		n.position = Vector3(x - 3.55 + i * 0.86, 0.02, -11.9); n.rotation.y = (h(i * 3.7 + equipe) - 0.5) * 0.35
		var e := ((1.68 + 0.13 * h(i * 2.3 + equipe * 5.0)) if feminin else 1.80 + 0.14 * h(i * 2.3 + equipe * 5.0)) / Personnage.TAILLE_REPOS
		n.scale = Vector3(e, e, e)
		assis.add_child(n)
		var perso := Vector4(h(i * 4.7 + equipe), fposmod(i * 0.618 + equipe * 0.31, 1.0), equipe, 0.0) # seuils bien répartis : ils ne réagissent pas tous, ni ensemble
		var t: Dictionary = Personnage._infos.tetes[tete]
		var corps := _matiere("tenue_banc")
		Personnage.habiller(corps, noms, equipe + (2 if gardien else 0), REMPLACANTS[equipe][i], t); _tenues[equipe].append(corps)
		var tt := _matiere("tete_banc")
		tt.set_shader_parameter("couleur", load(DOS + "tete_%s.webp" % tete)); tt.set_shader_parameter("relief", load(DOS + "tete_%s_relief.webp" % tete))
		var parts := [[("corps_f_gardienne_%d" if gardien else "corps_f_%d") % (ASSISES.find(tete) % 3) if feminin else "corps_%d" % (liste.find(tete) % 3), corps], ["tete_" + tete, tt]]
		if t.cheveux:
			var mc := _matiere("meches_banc")
			mc.set_shader_parameter("couleur", load(DOS + "cheveux_%s.webp" % tete)); parts.append(["cheveux_" + tete, mc])
		for p in parts:
			var mi := MeshInstance3D.new()
			mi.mesh = load(DOS + "banc_%s.res" % p[0]); mi.material_override = p[1]; p[1].set_shader_parameter("perso", perso)
			n.add_child(mi)

func teindre(noms: Array, feminin: bool) -> void:
	for e in 2:
		for i in _tenues[e].size(): _tenues[e][i].set_shader_parameter("couleurs", Tenues.palette(noms, e + (2 if i == 0 else 0), feminin))

func encadrement(qui: String, ou: Transform3D, perso: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true
	mm.mesh = load("res://assets/salle/personne_%s.res" % qui); mm.instance_count = 1
	mm.set_instance_transform(0, ou); mm.set_instance_color(0, Color(0, 0, 0, 0)); mm.set_instance_custom_data(0, perso)
	var m := _matiere("public")
	m.set_shader_parameter("planche", load("res://assets/salle/public.webp")); m.set_shader_parameter("eclairage", 1.0)
	_montrer(mm, m)

var vagues := [0.0, 0.0] ## phase des drapeaux de chaque camp, en radians
func maj(dt: float, a: Ambiance) -> void:
	temps = fposmod(temps + dt, 1000.0)
	var l := Vector4(a.debout[0], a.debout[1], a.claque[0], a.claque[1])
	var c := a.cadence()
	for k in 2: # phase cumulée : quand le camp s'anime, les drapeaux accélèrent un peu, sans rattraper le temps passé
		vagues[k] = fposmod(vagues[k] + dt * lerpf(1.5, 2.4, a.debout[k]), TAU * 100.0)
	RenderingServer.global_shader_parameter_set("salle_vagues", Vector2(vagues[0], vagues[1]))
	RenderingServer.global_shader_parameter_set("salle_temps", temps)
	RenderingServer.global_shader_parameter_set("salle_liesse", l)
	RenderingServer.global_shader_parameter_set("salle_cadence", c)

## Machine lente : une place sur trois se vide.
func alleger(oui: bool) -> void:
	for mm in groupes:
		mm.visible_instance_count = int(mm.instance_count * 0.66) if oui else -1
