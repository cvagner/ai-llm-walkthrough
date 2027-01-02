class_name Personnage extends Node3D
## Un joueur ou un arbitre à l'écran : maillage habillé, allures captées, puis bras, buste et regard ajustés sur la simulation.
## Repère du squelette : +z vers l'avant, +x à gauche, +y vers le haut.

const DOS := "res://assets/personnages/"
const TAILLE_REPOS := 1.805
const TETES := ["m301", "m026", "m300", "m003", "m013", "m014", "m017", "m019", "m011", "m009"]
const TETES_F := ["f001", "f014", "f012", "f152", "f153", "f019", "f013", "f006", "f007", "f021"]
const I = preload("res://vue/instantane.gd")

static var _infos: Dictionary
static var _os: Array
static var _os_f: Array       ## squelette des joueuses : les mêmes os, épaules moins larges, et deux de plus pour la queue de cheval
static var _noms := {}
static var _allures: AnimationLibrary

var sk: Skeleton3D
var arbre: AnimationTree
var lefty := false
var gardien := false
var arbitre := false
var corps: ShaderMaterial        ## seules ses couleurs changent d'un match à l'autre
var femme := false
var queue: QueueCheval         ## nulle : cheveux courts ou relevés
var echelle := 1.0
var w_bras := 0.0
var w_air := 0.0
var w_garde := 0.0
var w_assis := 0.0
var w_crie := 0.0
var w_signe := 0.0          ## geste d'arbitre : part du bras qui montre
var signe_lent := false
var w_signe_g := 0.0        ## la même, pour la main gauche : libre pendant un avertissement de jeu passif
var geste := [Vector3.ZERO, Vector3.ZERO] ## mains gauche et droite de ce geste
var carton: MeshInstance3D    ## dans la main droite d'un arbitre
var vrille := {"L ": 0.0, "R ": 0.0} ## rotation de chaque avant-bras autour de lui-même : suivie d'une image à l'autre, sans saut d'un demi-tour
var chaine := {"L ": false, "R ": false} ## bras conduit par la chaîne du tir classique
var tombe := {"L ": false, "R ": false} ## bras d'un joueur qui chute
var fondu := {"L ": 1.0, "R ": 1.0} ## passage d'une conduite à l'autre, 0 à 1
var bras_vu := {"L ": [], "R ": []} ## directions affichées au moment du passage : bras, avant-bras, doigts, paume
var dernier := {}
var vrille_vue := {"L ": 0.0, "R ": 0.0}
var coude_vu := {"L ": 0.0, "R ": 0.0} ## angle du coude autour de la ligne épaule-main, depuis sa place naturelle
var ecart_vu := {"L ": 0.0, "R ": 0.0} ## main écartée du buste pour laisser une place au coude (m)
var appuis := Appuis.new()
var posture := Posture.new()
var allant := {}                       ## balancement des bras en courant, lissé
var duree := 0.0                       ## temps depuis l'image précédente (s)
var elan_bras := {"L ": PackedFloat32Array([0, 0, 0, 0]), "R ": PackedFloat32Array([0, 0, 0, 0])}
var elan_w := 0.0                      ## vitesse à laquelle w_bras change : le bras part et s'arrête en douceur
var retenu := Vector3.ZERO             ## avant du buste, que l'avant-bras ne quitte pas ; nul : bras qui lance ou joueur allongé
var vite_bras := INF                   ## vitesse à laquelle un bras peut changer de direction (rad/s)
var w_repos := 1.0
var incl := Vector3.ZERO      ## buste : tangage, lacet, roulis (rad)
var vl := Vector2.ZERO        ## vitesse locale lissée (droite, avant)
var regard := Vector2.ZERO
var bascule := Basis.IDENTITY ## corps entier incliné vers l'avant : plongeon du pivot, puis relevé
var tir_vu := -1
var paumes := {"L ": Vector3(0, 0, 1), "R ": Vector3(0, 0, 1)}
var w_dehors := 0.0          ## pieds gardés devant la ligne des 6 m
var w_pas := [0.0, 0.0]       ## pied guidé par un duel, gauche puis droit
var pas_vus := [Transform3D.IDENTITY, Transform3D.IDENTITY] ## dernière place de ces pieds, dans la salle
var b := {}                   ## indices des os utiles
var lon := {}                 ## longueurs des segments
var creux := {"L ": Vector3.ZERO, "R ": Vector3.ZERO} ## centre d'un ballon tenu dans chaque main, repère du squelette
var droit := {}               ## orientation du cou et de la tête quand le regard est horizontal, droit devant
var repos := {}               ## position au repos de chaque os dans son parent
var visage := Visage.new()
var contact := Contact.new()
var au_sol := Vector3.ZERO     ## où le corps est dessiné : sa place dans la simulation, plus le pas qu'il fait vers celui qu'il touche
var autres: Array = []         ## tous les personnages, dans l'ordre de la simulation : celui qu'il touche en fait partie
var sens := {"L ": 1.0, "R ": 1.0} ## côté de la paume sur l'axe y de la main

static func charger() -> void:
	if not _infos.is_empty():
		return
	_infos = JSON.parse_string(FileAccess.get_file_as_string(DOS + "personnages.json"))
	_os = FileAccess.open(DOS + "squelette.var", FileAccess.READ).get_var()
	_os_f = FileAccess.open(DOS + "squelette_f.var", FileAccess.READ).get_var()
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DOS + "joueuses.json"))
	for m in f: f[m].femme = true
	_infos.tetes.merge(f)
	_allures = load(DOS + "allures.res")
	for i in _os_f.size():
		_noms[_os_f[i][0]] = i

func _os_i(n: String) -> int:
	return _noms["Bip01" + ("" if n == "" else " " + n)]

func construire(q: Joueur, noms: Array, tete: int) -> void:
	charger()
	lefty = q.lefty; gardien = q.role == 0 and not q.arbitre; arbitre = q.arbitre; femme = q.femme
	echelle = q.h * 1.88 / TAILLE_REPOS
	var large := echelle * lerpf(0.94, 1.12, clampf((q.build - 0.88) / 0.4, 0.0, 1.0))
	scale = Vector3(large, echelle, large)
	sk = Skeleton3D.new()
	sk.name = "Squelette"
	var os := _os_f if femme else _os
	for o in os:
		sk.add_bone(o[0])
	for i in os.size():
		sk.set_bone_parent(i, os[i][1]); sk.set_bone_rest(i, os[i][2])
	sk.reset_bone_poses()
	add_child(sk)
	for n in ["", "Pelvis", "Spine", "Spine1", "Spine2", "Neck", "Head"]:
		b[n] = _os_i(n)
	for c in ["L ", "R "]:
		for n in ["Clavicle", "UpperArm", "Epaule", "MiBras", "Forearm", "Hand", "Thigh", "Calf", "Foot", "Toe0", "Finger2"]:
			b[c + n] = _os_i(c + n)
		_plier_doigts(c)
		lon[c + "bras"] = sk.get_bone_rest(b[c + "Forearm"]).origin.length(); lon[c + "avant"] = sk.get_bone_rest(b[c + "Hand"]).origin.length()
		lon[c + "cuisse"] = sk.get_bone_rest(b[c + "Calf"]).origin.length(); lon[c + "jambe"] = sk.get_bone_rest(b[c + "Foot"]).origin.length()
	for n in b:
		repos[n] = sk.get_bone_rest(b[n]).origin
	for n in ["Neck", "Head", "Spine", "Spine1", "Spine2"]:
		droit[n] = sk.get_bone_global_rest(b[n]).basis.get_rotation_quaternion()
	var l := TETES_F if femme else TETES
	var m: String = l[tete % l.size()]
	var t: Dictionary = _infos.tetes[m]
	corps = ShaderMaterial.new()
	corps.shader = load("res://vue/tenue.gdshader")
	posture = Posture.new(q.num * 7 + (3 if q.arbitre else q.team))
	habiller(corps, noms, Tenues.rang(q), q.num, t)
	_mailler("corps_f_gardienne" if femme and gardien else "corps_f" if femme else "corps", corps)
	var mt := ShaderMaterial.new()
	mt.shader = load("res://vue/tete.gdshader")
	mt.set_shader_parameter("couleur", load(DOS + "tete_%s.webp" % m)); mt.set_shader_parameter("relief", load(DOS + "tete_%s_relief.webp" % m))
	_mailler("tete_" + m, mt)
	if t.cheveux:
		var mc := ShaderMaterial.new()
		mc.shader = load("res://vue/meches.gdshader")
		mc.set_shader_parameter("couleur", load(DOS + "cheveux_%s.webp" % m))
		_mailler("cheveux_" + m, mc)
	if t.has("queue"): queue = QueueCheval.new(); queue.construire(sk, _noms, t.queue)
	visage.construire(sk, _noms, q.id, q.role)
	_animer()

## Tenue, teinte de peau et numéro ; sert aussi aux remplaçants. noms : palettes du match ; qui : voir Tenues.palette.
static func habiller(corps: ShaderMaterial, noms: Array, qui: int, num: int, t: Dictionary) -> void:
	var f := t.has("femme")
	corps.set_shader_parameter("motif", load(DOS + Tenues.motif(qui, f) + ".webp")); corps.set_shader_parameter("longue", qui in [2, 3]); corps.set_shader_parameter("couleurs", Tenues.palette(noms, qui, f))
	corps.set_shader_parameter("tissu", load(DOS + ("corps_f_tissu.webp" if f else "corps_tissu.webp"))); corps.set_shader_parameter("relief", load(DOS + "corps_relief.webp")); corps.set_shader_parameter("doux", 0.6 if f else 0.0); corps.set_shader_parameter("buste", t.get("poitrine", 0) / 3.0)
	corps.set_shader_parameter("chiffres", load(DOS + "chiffres.webp"))
	corps.set_shader_parameter("teinte", Vector3(t.teinte[0], t.teinte[1], t.teinte[2]))
	corps.set_shader_parameter("numero", num)
	for n in ["dos", "torse"]:
		for k in 2:
			var l: Array = _infos.numeros[n][k]
			corps.set_shader_parameter(n + ("_x" if k == 0 else "_y"), Vector3(l[0], l[1], l[2]))

func _mailler(f: String, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = load(DOS + f + ".res"); mi.skin = load(DOS + f.trim_suffix("_gardienne") + "_peau.res"); mi.material_override = mat
	sk.add_child(mi)
	mi.skeleton = mi.get_path_to(sk)
	mi.custom_aabb = AABB(Vector3(-1.6, -0.6, -1.6), Vector3(3.2, 3.2, 3.2))

func _animer() -> void:
	var ap := AnimationPlayer.new()
	ap.name = "Allures"
	add_child(ap)
	ap.add_animation_library("", _allures)
	var esp := AnimationNodeBlendSpace2D.new()
	esp.min_space = Vector2(-9, -9); esp.max_space = Vector2(9, 9); esp.sync = false
	var pts := {debout = Vector2.ZERO}
	for n in _infos.allures:
		pts[n] = Vector2(_infos.allures[n].droite, _infos.allures[n].avant)
	for n in pts:
		var an := AnimationNodeAnimation.new()
		an.animation = "attente" if n == "debout" else n
		esp.add_blend_point(an, Vector2(0.0, pts[n].y) if absf(pts[n].x) < 0.1 else pts[n], -1, n)
	var ar := AnimationNodeBlendTree.new()
	ar.add_node("allures", esp); ar.add_node("caler", AnimationNodeTimeSeek.new())
	var rep := AnimationNodeAnimation.new()
	rep.animation = "attente2" if arbitre else "attente"
	ar.add_node("repos", rep); ar.add_node("melange", AnimationNodeBlend2.new())
	ar.connect_node("caler", 0, "allures"); ar.connect_node("melange", 0, "caler"); ar.connect_node("melange", 1, "repos"); ar.connect_node("output", 0, "melange")
	arbre = AnimationTree.new()
	arbre.tree_root = ar; arbre.name = "Arbre"
	add_child(arbre)
	arbre.root_node = arbre.get_path_to(self); arbre.anim_player = arbre.get_path_to(ap)
	arbre.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	arbre.active = true

## Deux segments vers une cible : renvoie la position de l'articulation (coude ou genou) et celle de l'extrémité.
static func _plier(ep: Vector3, cible: Vector3, l1: float, l2: float, pole: Vector3) -> Array[Vector3]:
	var v := cible - ep
	var d := maxf(v.length(), 0.05) / (l1 + l2)
	if d > 0.9: # près de l'extension, le coude ralentit au lieu de se bloquer
		d = 0.9 + 0.085 * (1.0 - exp((0.9 - d) / 0.085))
	d *= l1 + l2
	var n := v.normalized()
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(0.0, l1 * l1 - a * a))
	var lat := (pole - n * pole.dot(n)).normalized()
	return [ep + n * a + lat * h, ep + n * d]

## Bras orienté pour que le coude plie dans son axe : l'avant-bras se referme vers le creux du bras (axe -y de l'os, légèrement
## de biais, relevé sur les allures capturées), jamais de côté ni à l'envers.
static func _charniere(c: String, bras: Vector3, avant: Vector3, pole: Vector3) -> Quaternion:
	var pli := avant - bras * avant.dot(bras)
	if pli.length() < 0.08: # bras presque tendu : le creux du coude est à l'opposé du coude
		pli = bras * pole.dot(bras) - pole
	pli = pli.normalized()
	var l := Vector3(0, -0.995, 0.105 if c == "L " else -0.105)
	return (Basis(bras, pli, bras.cross(pli)) * Basis(Vector3.RIGHT, l, Vector3.RIGHT.cross(l)).transposed()).get_rotation_quaternion()

## Oriente un os (son axe x local va vers son enfant) le long de dir, au plus près de sa rotation actuelle.
static func _viser(actuelle: Quaternion, dir: Vector3) -> Quaternion:
	var x := (actuelle * Vector3.RIGHT).normalized()
	if x.dot(dir) < -0.9999:
		return Quaternion(Vector3.UP, PI) * actuelle
	return Quaternion(x, dir) * actuelle

static func _lire(f: PackedFloat32Array, g: PackedFloat32Array, k: int, a: float) -> float:
	return lerpf(f[k], g[k], a)

func _pose(n: String) -> Quaternion:
	return sk.get_bone_pose_rotation(b[n])
func _poser(n: String, q: Quaternion) -> void:
	sk.set_bone_pose_rotation(b[n], q)
func _base(n: String) -> Vector3:
	return repos[n]
## Doigts à demi fermés, comme une main au repos ou autour d'un ballon. L'axe z de chaque phalange est son axe de flexion.
## deux : index et majeur tendus et écartés, les autres repliés dans la paume (geste n° 14) ; pince : ils serrent un carton.
var forme := {"L ": "", "R ": ""}
func _former(c: String, quoi: String) -> void:
	if forme[c] == quoi:
		return
	forme[c] = quoi
	_plier_doigts(c)
	if quoi != "deux":
		return
	for d in ["0", "1", "2", "3", "4"]:
		for ph in ["", "1", "2"]:
			var i := _os_i(c + "Finger" + d + ph)
			var r := sk.get_bone_rest(i).basis.get_rotation_quaternion()
			if d == "0": # le pouce se rabat sur les doigts pliés
				r *= Quaternion(Vector3(0, 0, 1), (0.25 if ph == "" else 0.7) * sens[c])
			elif d in ["1", "2"]:
				if ph == "": r *= Quaternion(Vector3(0, 1, 0), (-0.22 if d == "1" else 0.16) * sens[c])
			else:
				r *= Quaternion(Vector3(0, 0, 1), (1.35 if ph == "" else 1.5) * sens[c])
			sk.set_bone_pose_rotation(i, r)
func _plier_doigts(c: String) -> void:
	var y := sk.get_bone_global_rest(b[c + "Hand"]).basis.y
	sens[c] = 1.0 if y.x * (1.0 if c == "L " else -1.0) < 0.0 else -1.0 # la paume regarde le corps
	for d in ["1", "2", "3", "4"]:
		for ph in ["", "1", "2"]:
			var i := _os_i(c + "Finger" + d + ph)
			sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3(0, 0, 1), (0.22 if ph == "" else 0.38) * sens[c]))

## Met le personnage à l'image : f et g sont deux instantanés, a la position entre les deux.
## Met le personnage à sa place, sans toucher à sa pose. Suffit pour un joueur hors du cadre.
func placer(f: PackedFloat32Array, g: PackedFloat32Array, o: int, a: float) -> void:
	position = Vector3(_lire(f, g, o + I.X, a), _lire(f, g, o + I.Y, a), _lire(f, g, o + I.Z, a))
	rotation = Vector3(0.0, PI * 0.5 - lerp_angle(f[o + I.CAP], g[o + I.CAP], a), 0.0); au_sol = position
	if sk.position != Vector3.ZERO: sk.position = Vector3.ZERO

func maj(f: PackedFloat32Array, g: PackedFloat32Array, o: int, a: float, dt: float, ballon: Vector3) -> void:
	placer(f, g, o, a)
	contact.avancer(self, f, g, o, a, dt); position += contact.avance
	var cap := lerp_angle(f[o + I.CAP], g[o + I.CAP], a)
	var act := int(g[o + I.ACTION])
	var tir := int(g[o + I.TIR]) if act == Joueur.TIR else -1
	var q := (_lire(f, g, o + I.AT, a) if int(f[o + I.ACTION]) == act else g[o + I.AT]) / maxf(0.01, g[o + I.AD])
	# allure captée, calée sur la foulée de la simulation : les pieds ne glissent pas
	var vx := _lire(f, g, o + I.VX, a)
	var vz := _lire(f, g, o + I.VZ, a)
	var c := cos(cap)
	var s := sin(cap)
	var cible := Vector2(-vx * s + vz * c, vx * c + vz * s) / echelle
	if arbitre: cible.x = clampf(cible.x + angle_difference(f[o + I.CAP], g[o + I.CAP]) / Regles.DT * Regles.PAS_PIVOT, -1.6, 1.6) if absf(cible.x) < 1.6 else cible.x # il se tourne à petits pas, sans glisser sur ses semelles
	vl += (cible - vl) * (1.0 - exp(-dt * 11.0))
	var ph := f[o + I.PHASE]
	var ph2 := g[o + I.PHASE]
	if ph2 < ph - 0.5:
		ph2 += 1.0
	w_repos += ((1.0 if cible.length() < 0.25 else 0.0) - w_repos) * (1.0 - exp(-dt * 9.0))
	if gardien: w_repos = maxf(w_repos, _lire(f, g, o + I.P_J, a)) # pose de parade : le balancement de la course ne s'y ajoute pas
	var vole := position.y > 0.03
	var tourne := 0.0 if vole or act in [Joueur.TIR, Joueur.DUEL, Joueur.PARADE, Joueur.RELEVE, Joueur.CHUTE] else 0.6 if act != 0 else 1.0 # un geste compte sur un bassin face au jeu
	arbre.set("parameters/allures/blend_position", appuis.avancer(vl, cible.length() * Regles.DT / (ph2 - ph) if ph2 - ph > 0.0005 else 0.0, tourne, dt))
	arbre.set("parameters/melange/blend_amount", w_repos)
	arbre.set("parameters/caler/seek_request", fposmod(lerpf(ph, ph2, a), 1.0))
	arbre.advance(dt)
	_ajuster(f, g, o, a, dt, ballon, act, tir, q, vole)
	_epaules()
	visage.maj(self, f, g, o, a)
	if queue != null: queue.maj(self, dt)
	if arbitre: _montrer_carton(int(g[o + I.SIGNE]))
	if contact.avance != Vector3.ZERO: au_sol = position; position -= contact.avance; sk.position = basis.inverse() * contact.avance # le pas n'est qu'une pose : il garde sa place dans le match

## Répartit la torsion du bras de l'épaule au coude : d'un bloc, elle écrasait la manche à l'armé du tir. L'épaule suit la direction du bras sans tourner.
## La torsion est suivie d'une image à l'autre : au-delà d'un demi-tour, le milieu du bras ne passe pas d'un coup de l'autre côté.
var torsion := {"L ": 0.0, "R ": 0.0}
func _epaules() -> void:
	for c: String in ["L ", "R "]:
		var q := _pose(c + "UpperArm")
		var s := _viser(sk.get_bone_rest(b[c + "UpperArm"]).basis.get_rotation_quaternion(), q * Vector3.RIGHT)
		var d := s.inverse() * q
		var t: float = torsion[c] + wrapf(2.0 * atan2(d.x, d.w) - torsion[c], -PI, PI)
		if absf(t) > 4.2: t -= TAU * signf(t)
		torsion[c] = t
		_poser(c + "Epaule", s); _poser(c + "MiBras", s * Quaternion(Vector3.RIGHT, t * 0.5))

func _montrer_carton(sig: int) -> void:
	var jaune := sig == Regles.JAUNE
	var visible_: bool = jaune or sig == Regles.ROUGE_JOUEUR or sig == Regles.ROUGE_TABLE
	if carton == null:
		carton = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.078, 0.112, 0.003); carton.mesh = bm
		var m := StandardMaterial3D.new()
		m.roughness = 0.5; carton.material_override = m
		add_child(carton)
	carton.visible = visible_
	if not visible_ or not dernier.has("R "):
		return
	(carton.material_override as StandardMaterial3D).albedo_color = Color(0.98, 0.80, 0.05) if jaune else Color(0.80, 0.03, 0.05)
	var doigts: Vector3 = dernier["R "][2]
	var paume: Vector3 = dernier["R "][3]
	carton.transform = Transform3D(Basis(doigts.cross(paume), doigts, paume), sk.get_bone_global_pose(b["R Hand"]).origin + doigts * 0.175 + paume * 0.030)

func _ajuster(f: PackedFloat32Array, g: PackedFloat32Array, o: int, a: float, dt: float, ballon: Vector3, act: int, tir: int, q: float, air: bool) -> void:
	duree = dt
	var post := int(g[o + I.POSTURE])
	var duel := int(g[o + I.TIR]) if act == Joueur.DUEL else -1
	var td := q * g[o + I.AD]
	var k7 := -1.0 # jet de 7 m, feinté ou non : où en est le corps (Gestes.PENCHE)
	if tir == Gestes.SEPT_M:
		var k0 := f[o + I.FE_K]; var k1 := g[o + I.FE_K]
		if k1 <= 0.0 and k0 > 0.0:
			if k0 > 3.0: k1 = 4.0 # la boucle se referme, bras armé
			else: k0 = 0.0; q = g[o + I.AT] / maxf(0.01, g[o + I.AD]) # la feinte qui partait devient le tir
		k7 = lerpf(k0, k1, a) if k0 > 0.0 or k1 > 0.0 else -1.0
	feinte_k = k7
	if tir == Gestes.SEPT_M and k7 < 0.0: k7 = Gestes.k_sept(q)
	var qj := q - _lire(f, g, o + I.FE_AV, a) / maxf(0.01, g[o + I.AD]) if tir >= 0 else q # feinte de tir : le bras et le buste seulement, les appuis ne bougent pas
	var sm := g[o + I.DU_M]
	var plat := [] # corps du pivot qui plonge puis se relève
	if tir == Gestes.PLONGEANT:
		plat = Gestes.corps_plongeon(td)
	elif act == Joueur.RELEVE:
		plat = Gestes.corps_relever(q)
	elif act == Joueur.CHUTE: # bousculé, il tombe puis se relève
		plat = Chocs.corps(int(g[o + I.TIR]), td); plat[0] *= Desequilibre.poids(td)
	var des := Desequilibre.etat(f, g, o, a, lerp_angle(f[o + I.CAP], g[o + I.CAP], a), contact) if plat.is_empty() or act == Joueur.CHUTE else null # déjà couché par son tir : rien à ajouter
	var sg := -1.0 if lefty else 1.0 # +1 : bras droit fort
	var kv := 1.0 - exp(-dt * 16.0)
	if gardien: w_bras += (g[o + I.BRAS] - w_bras) * (kv if g[o + I.BRAS] > w_bras else 1.0 - exp(-dt * 5.0)) # les bras retombent sans hâte
	else:
		var k := 24.0 if g[o + I.BRAS] > 0.5 else 13.0 # il les lève vite, il les laisse retomber
		var h := minf(dt, 0.033)
		elan_w += (((1.0 if g[o + I.BRAS] > 0.5 else 0.0) - w_bras) * k * k - 2.0 * k * elan_w) * h
		w_bras = clampf(w_bras + elan_w * h, 0.0, 1.0)
	vite_bras = INF if act in [Joueur.TIR, Joueur.PASSE, Joueur.DUEL, Joueur.RELEVE, Joueur.CHUTE] or dt > 0.1 else 40.0 if act == Joueur.PARADE or int(g[o + I.PORTE]) == 2 else 15.0 + (30.0 * contact.k if contact._kv > -0.5 else 0.0)
	w_air += ((1.0 if air and not (gardien and g[o + I.P_T] > 0.0) else 0.0) - w_air) * kv # le gardien qui pare a sa propre pose en l'air
	w_garde += ((1.0 if post > 0 else g[o + I.VEILLE] if gardien else 0.0) * (1.0 - w_air) - w_garde) * (1.0 - exp(-dt * 7.0))
	# buste : armé (torsion vers le bras fort), lâcher, contre, parade
	var vise := Vector3.ZERO
	var penche := 0.0
	var flex := 0.0
	if tir >= 0:
		var gt := Gestes.TIRS[tir]
		var arme := smoothstep(0.0, gt.rel * 0.5, q) * (1.0 - smoothstep(gt.rel * 0.72, gt.rel * 1.05, q))
		var suite := smoothstep(gt.rel * 0.8, gt.rel * 1.15, q) * (1.0 - smoothstep(0.92, 1.0, q) * 0.4)
		if Gestes.classique(gt): # le buste tourne avant le bras
			var tc := Gestes.temps_chaine(gt, q)
			arme = smoothstep(-0.40, -0.20, tc) * (1.0 - smoothstep(-0.16, -0.02, tc)); suite = smoothstep(-0.12, 0.03, tc) * (1.0 - smoothstep(0.12, 0.26, tc) * 0.4)
		if k7 >= 0.0:
			var co := Gestes.penche(k7)
			vise = Vector3(co[0], co[1] * sg, 0.0)
		elif tir == Gestes.PLONGEANT: # le corps bascule en entier ; le buste ne fait que s'enrouler autour du lâcher, puis se cambrer
			vise = Vector3(0.10 * suite - 0.22 * smoothstep(0.45, 0.75, td), (-0.70 * (1.0 - smoothstep(0.12, 0.28, td)) + 0.45 * smoothstep(0.14, 0.30, td) * (1.0 - smoothstep(0.42, 0.6, td))) * sg, 0.0)
		else:
			vise = Vector3(-0.16 * arme + minf(gt.pitch, 0.55) * suite, (-0.75 * arme + 0.55 * suite) * sg, gt.roll * 0.45 * smoothstep(0.1, gt.rel, q) * sg)
	elif duel >= 0:
		var k := Duels.corps(duel, td)
		vise = Vector3(deg_to_rad(k[5]), -deg_to_rad(k[6]) * sg, deg_to_rad(k[7]) * sm)
		flex = maxf(0.0, k[4])
	elif act == Joueur.PASSE:
		vise = Vector3(0.05, lerpf(-0.4, 0.3, smoothstep(0.2, 0.7, q)) * sg, 0.0)
	elif act == Joueur.RAMASSE: # se penche et plie les genoux, puis se relève avec le ballon
		penche = smoothstep(0.0, 0.42, q) * (1.0 - smoothstep(0.55, 1.0, q))
		vise = Vector3(0.95 * penche, 0.0, 0.0)
	elif act == Joueur.CONTRE:
		vise = Vector3(0.06, 0.0, 0.0)
	elif w_garde > 0.1:
		vise = Vector3(0.14 if gardien else 0.20, 0.0, 0.0)
	elif w_assis > 0.02: # le dos rond, dépité
		vise = Vector3(0.34 * w_assis, 0.0, 0.0)
	if int(g[o + I.PORTE]) == 2:
		vise.x += 0.14
	var pt := _lire(f, g, o + I.P_T, a) if gardien else 0.0 # parade : la simulation donne le buste et les pieds (Parades), l'affichage les suit sans retard
	incl += (vise - incl) * (1.0 - exp(-dt * (30.0 if act != 0 else 9.0)))
	if pt > 0.0:
		var av := f if f[o + I.P_T] > 0.0 else g
		incl = incl.lerp(Vector3(_lire(av, g, o + I.T_X, a), -_lire(av, g, o + I.T_Y, a), _lire(av, g, o + I.T_Z, a) * (1.0 - Parades.BASSIN)), pt)
		flex = _lire(av, g, o + I.P_B, a) * pt / echelle
	w_assis += ((1.0 if g[o + I.HORS] > 1.5 else 0.0) - w_assis) * (1.0 - exp(-dt * 7.0))
	# bassin et jambes : garde fléchie, suspension, parade du pied
	var racine := Transform3D(Basis(Vector3.UP, appuis.bassin), Vector3.ZERO) * Transform3D(Basis(_pose("")), sk.get_bone_pose_position(0)) # le bassin fait face à la course, le buste reste face au jeu
	_poser("", racine.basis.get_rotation_quaternion()); sk.set_bone_pose_position(0, racine.origin)
	bascule = Basis.IDENTITY
	if not plat.is_empty():
		bascule = Basis(Vector3.RIGHT, plat[0])
		var bas := Vector3(0.0, (plat[1] * echelle * TAILLE_REPOS / 1.88 - position.y) / echelle, 0.0)
		racine = Transform3D(bascule * racine.basis, racine.origin.lerp(bas, Desequilibre.poids(td) if act == Joueur.CHUTE else smoothstep(0.0, 0.1, td) if act == Joueur.TIR else 1.0 - smoothstep(0.85, 1.0, q)))
		_poser("", racine.basis.get_rotation_quaternion()); sk.set_bone_pose_position(0, racine.origin)
	if pt > 0.0: # le bassin prend sa part de l'inclinaison
		racine.basis = Basis(Vector3(0, 0, 1), incl.z / (1.0 - Parades.BASSIN) * Parades.BASSIN * pt) * racine.basis
		_poser("", racine.basis.get_rotation_quaternion())
	var pb := racine * Transform3D(Basis(_pose("Pelvis")), _base("Pelvis"))
	var sp0 := pb * Transform3D(Basis(_pose("Spine")), _base("Spine"))
	var jambes := _cibles_pieds(sp0, tir, qj, g[o + I.VY], sg)
	if act == Joueur.CHUTE: Desequilibre.pieds(self, plat, jambes, Desequilibre.poids(td))
	elif not plat.is_empty():
		_pieds_plongeon(plat, jambes, smoothstep(0.0, 0.08, td) if act == Joueur.TIR else 1.0 - smoothstep(0.88, 1.0, q))
	if w_assis > 0.02: # les fesses sur le banc, les pieds devant
		flex = maxf(flex, (sp0 * _base("L Thigh")).y - 0.555 / echelle) * w_assis
		for i in 2:
			var rep := sk.get_bone_global_rest(b["L Foot" if i == 0 else "R Foot"])
			var cap := Quaternion(Vector3.UP, 0.22 if i == 0 else -0.22)
			jambes[i][0] = (jambes[i][0] as Vector3).lerp(Vector3(0.19 if i == 0 else -0.19, rep.origin.y, 0.44), w_assis)
			jambes[i][1] = (jambes[i][1] as Quaternion).slerp(cap * rep.basis.get_rotation_quaternion(), w_assis)
	var fente: bool = tir >= 0 and Gestes.TIRS[tir].lunge
	_appui_jet(g[o + I.JET] > 0.5, sg, jambes, dt)
	if fente:
		_fente(qj / Gestes.TIRS[tir].rel, Vector2(g[o + I.VX], g[o + I.VZ]), sg, tir == Gestes.SEPT_M)
		flex = 0.10 * smoothstep(0.1, 0.6, qj)
		if tir == Gestes.SEPT_M: _sur_la_jambe_avant(maxf(0.0, k7), sg, dt)
	tir_vu = tir
	if tir != Gestes.SEPT_M: _finir_penche(dt)
	if corps7[1] != 0.0 or corps7[0] != 0.0: # le poids passe sur la jambe avant, le bassin bascule avec le buste
		racine = Transform3D(Basis(Vector3.RIGHT, corps7[0]) * racine.basis, racine.origin + Vector3(0.0, 0.0, corps7[1] / echelle))
		_poser("", racine.basis.get_rotation_quaternion()); sk.set_bone_pose_position(0, racine.origin)
		pb = racine * Transform3D(Basis(_pose("Pelvis")), _base("Pelvis")); sp0 = pb * Transform3D(Basis(_pose("Spine")), _base("Spine"))
		flex += corps7[2]
	var zt := _lire(f, g, o + I.ZERO, a) if g[o + I.ZERO] > f[o + I.ZERO] else g[o + I.ZERO]
	if zt > 0.0 and duel < 0: # appui zéro : les genoux amortissent la réception
		flex = 0.07 * smoothstep(0.12, 0.26, zt) * (1.0 - smoothstep(0.28, 0.46, zt))
	_pieds_zero(zt if act == 0 else 0.0, sg)
	_pieds_duel(duel, fente, td, Vector3(g[o + I.DU_X], g[o + I.DU_CAP], g[o + I.DU_Z]), sm, dt, jambes)
	w_fente = 1.0 if fente else move_toward(w_fente, 0.0, dt * 6.0)
	if w_fente > 0.0 and not air: flex = maxf(flex, _descendre(sp0, jambes, 0 if sg > 0.0 else 1) * w_fente) # tir en appui : le bassin descend assez pour que le pied avant touche le sol
	if jet_pied >= 0: jet_flex = _descendre(sp0, jambes, jet_pied) # de même pour le pied d'appui d'un lanceur
	else: jet_flex *= exp(-dt * 12.0)
	if jet_flex > 0.001 and not air: flex = maxf(flex, jet_flex)
	if Appuis.permis: appuis.placer(self, jambes, vl, air or duel >= 0 or tir >= 0 or not plat.is_empty() or pt > 0.05 or w_assis > 0.02 or zt > 0.0 or w_pas[0] > 0.02 or w_pas[1] > 0.02, dt)
	w_dehors = move_toward(w_dehors, g[o + I.DEHORS], dt * 8.0)
	if w_dehors > 0.0:
		_pieds_dehors(jambes, w_dehors)
	if pt > 0.0: _pieds_parade(f, g, o, a, jambes)
	if des != null: # bousculé, ou engagé dans un geste de défenseur
		flex += des.pli
		if air: des.bascule = 0.0
		else: Desequilibre.rattraper(des, jambes); _pieds_au_sol(jambes)
		var tr := Desequilibre.rotation(des)
		racine = tr * racine; pb = tr * pb; sp0 = tr * sp0
		_poser("", racine.basis.get_rotation_quaternion()); sk.set_bone_pose_position(0, racine.origin)
	var libre := plat.is_empty() and des == null and duel < 0 and tir < 0 and pt <= 0.0 and w_assis < 0.02 and not air # un geste réglé garde le corps tel quel
	var dv := Vector2(g[o + I.VX] - f[o + I.VX], g[o + I.VZ] - f[o + I.VZ]) / Regles.DT
	var cap0 := lerp_angle(f[o + I.CAP], g[o + I.CAP], a)
	var part := (0.0 if not libre else 0.4 if act != 0 else 0.5 if int(g[o + I.PORTE]) > 0 or gardien else 1.0) # le ballon tenu suit la main de la simulation : le buste ne s'en éloigne pas trop
	posture.avancer(Vector2(dv.x * sin(cap0) - dv.y * cos(cap0), dv.x * cos(cap0) + dv.y * sin(cap0)), part, air, g[o + I.VY], plat.is_empty() and pt <= 0.0, w_repos * (1.0 - w_garde) if libre and act == 0 else 0.0, dt)
	var pose := posture.rotation()
	racine = pose * racine; pb = pose * pb; sp0 = pose * sp0
	_poser("", racine.basis.get_rotation_quaternion()); sk.set_bone_pose_position(0, racine.origin)
	flex += posture.baisse()
	var baisse := Vector3(0, 0.075 * w_garde + 0.30 * penche + flex, 0)
	if baisse.y != 0.0:
		racine.origin -= baisse; pb.origin -= baisse; sp0.origin -= baisse
		sk.set_bone_pose_position(0, racine.origin)
	# tronc
	var par := Quaternion.from_euler(((incl if des == null else incl + des.buste) + posture.buste - Vector3(0.0, appuis.bassin, 0.0)) / 3.0)
	var tronc := pb
	var sp1 := sp0
	var seul := pt * (1.0 - w_repos) # lobé, il recule en courant : la foulée ne balance pas le buste, sa main reste sur le ballon
	var cumul := Quaternion(Vector3(0, 0, 1), incl.z / (1.0 - Parades.BASSIN) * Parades.BASSIN * pt)
	for n in ["Spine", "Spine1", "Spine2"]:
		var gl := tronc * Transform3D(Basis(_pose(n)), _base(n))
		var rq := par * gl.basis.get_rotation_quaternion()
		if seul > 0.0: cumul = par * cumul; rq = rq.slerp(cumul * droit[n], seul)
		_poser(n, tronc.basis.get_rotation_quaternion().inverse() * rq)
		tronc = Transform3D(Basis(rq), gl.origin)
		if n == "Spine":
			sp1 = tronc
	_poser_jambes(sp0, sp1, jambes)
	var qtr := tronc.basis.get_rotation_quaternion()
	# regard : droit vers le point que fixe le joueur (Regles.regard_de), sans suivre l'inclinaison du buste
	var cou := tronc * Transform3D(Basis(_pose("Neck")), _base("Neck"))
	var vb := to_local(Vector3(_lire(f, g, o + I.R_X, a), _lire(f, g, o + I.R_Y, a), _lire(f, g, o + I.R_Z, a))) - cou.origin - Vector3(0, 0.14, 0)
	var loin := Vector2(vb.x, vb.z).length()
	var but := Vector2(clampf(atan2(vb.x, vb.z), -1.25, 1.25), clampf(atan2(vb.y, maxf(loin, 0.4)), -0.75 if act == Joueur.RAMASSE or pt > 0.5 else -0.30, 1.0 if pt > 0.5 else 0.6))
	if absf(atan2(vb.x, vb.z)) > 2.2: # derrière lui : il regarde devant
		but = Vector2.ZERO
	regard += (but - regard) * (1.0 - exp(-dt * 7.0))
	var tourne := Quaternion(Vector3.UP, regard.x)
	var raide: float = absf(plat[0]) / (PI * 0.5) if not plat.is_empty() else 0.0 # allongé, le cou ne relève la tête qu'en partie
	var qn := cou.basis.get_rotation_quaternion().slerp(Quaternion(Vector3.UP, regard.x * 0.5) * Quaternion(Vector3.RIGHT, -regard.y * 0.5) * droit["Neck"], 0.6 - 0.32 * raide)
	_poser("Neck", qtr.inverse() * qn)
	var qh := (qn * _pose("Head")).slerp(tourne * Quaternion(Vector3.RIGHT, -regard.y) * droit["Head"], 0.85 - 0.45 * raide)
	_poser("Head", qn.inverse() * qh)
	# bras
	var sig := int(g[o + I.SIGNE])
	var cou1 := Transform3D(Basis(qn), cou.origin)
	var ex := 1.0 / scale.x
	var ey := TAILLE_REPOS / 1.88
	var mg := Vector3(-_lire(f, g, o + I.G_Z, a) * ex, _lire(f, g, o + I.G_Y, a) * ey, _lire(f, g, o + I.G_X, a) * ex)
	var md := Vector3(-_lire(f, g, o + I.D_Z, a) * ex, _lire(f, g, o + I.D_Y, a) * ey, _lire(f, g, o + I.D_X, a) * ex)
	if g[o + I.CH_T] > 0.0 or g[o + I.PORTE] > 0.0: mg = Contact.ecarter(self, g, o, mg); md = Contact.ecarter(self, g, o, md)
	var w := w_bras
	w_crie += ((1.0 if g[o + I.CRIE] > 0.0 and act == 0 else 0.0) - w_crie) * (1.0 - exp(-dt * 11.0))
	if sig > 0: signe_lent = sig == Regles.PASSIF
	if sig == 0 and signe_lent and w_signe > 0.0: sig = Regles.PASSIF # il baisse le bras
	var leve := int(g[o + I.SIGNE]) > 0
	if sig > 0: # gestes de l'arbitre
		mg = Vector3(0.28, 0.95, 0.1)
		match sig:
			Regles.DIRECTION: md = Vector3(-0.78, 1.50, 0.10)
			Regles.DIRECTION_G: mg = Vector3(0.78, 1.50, 0.10); md = Vector3(-0.28, 0.95, 0.1)
			Regles.BUT: mg = Vector3(0.24, 2.30, 0.06); md = Vector3(-0.11, 1.42, 0.25) # bras levé, sifflet à la bouche
			Regles.PASSIF: # geste n° 17, tenu, l'autre bras libre ; rien ne presse : la main monte posément, en passant devant lui
				var k := smoothstep(0.0, 1.0, w_signe)
				md = Vector3(-0.30, 0.92, 0.14).lerp(Vector3(-0.52, 1.35, 0.48), k).lerp(Vector3(-0.52, 1.35, 0.48).lerp(Vector3(-0.38, 1.95, 0.12), k), k)
			Regles.PASSIF_SIFFLE: mg = Vector3(-0.09, 2.10, 0.14); md = Vector3(0.09, 2.14, 0.06) # geste n° 11 : avant-bras croisés au-dessus de la tête
			Regles.SEPT: md = Vector3(-0.2, 1.2, 0.65)
			Regles.TEMPS: mg = Vector3(0.09, 2.00, 0.10); md = Vector3(-0.05, 1.86, 0.14) # une main à plat sur les doigts dressés de l'autre
			_: # bras levé : deux doigts ou un carton ; l'autre main désigne le joueur
				md = Vector3(-0.24, 2.30, 0.06)
				if sig in [Regles.DEUX_JOUEUR, Regles.ROUGE_JOUEUR, Regles.JAUNE]: mg = Vector3(0.26, 1.36, 0.62)
		if w_signe < 0.02: geste[1] = md
		if w_signe_g < 0.02: geste[0] = mg
		geste[0] += (mg - geste[0]) * (1.0 - exp(-dt * 13.0)); geste[1] += (md - geste[1]) * (1.0 - exp(-dt * 13.0))
	w_signe = move_toward(w_signe, 1.0 if leve else 0.0, dt * (1.8 if signe_lent else 4.5))
	w_signe_g = move_toward(w_signe_g, 1.0 if leve and sig != Regles.PASSIF else 0.0, dt * 4.5)
	var wg := -1.0 # part de la main gauche, si elle diffère
	if w_signe > 0.0: # le bras monte et redescend, sans sauter d'une pose à l'autre
		w = maxf(w, smoothstep(0.0, 0.35 if signe_lent else 1.0, w_signe)); wg = smoothstep(0.0, 1.0, w_signe_g); mg = geste[0]; md = geste[1]
	elif w_crie > 0.01: # il annonce l'enclenchement : la main libre bien haute, l'autre garde le ballon
		w = maxf(w, w_crie)
		if sg > 0.0: mg = mg.lerp(Vector3(0.26, 2.22, 0.12), w_crie)
		else: md = md.lerp(Vector3(-0.26, 2.22, 0.12), w_crie)
	elif w_assis > 0.02: # assis : les mains sur les cuisses
		w = maxf(w, w_assis)
		mg = mg.lerp(Vector3(0.17, 0.68, 0.40), w_assis); md = md.lerp(Vector3(-0.17, 0.68, 0.40), w_assis)
	if arbitre:
		_former("R ", "deux" if sig == Regles.DEUX_JOUEUR or sig == Regles.DEUX_TABLE else "")
	# paume : vers l'avant en défense, au tir et à la passe ; vers le sol en dribble ; vers le ballon quand il est tenu à deux mains
	var porte := int(g[o + I.PORTE])
	for c in ["L ", "R "]:
		var cote := 1.0 if c == "L " else -1.0
		var forte := cote == -sg
		if not accueil.is_empty() and _accueillir(c, cou, cou1, mg if cote > 0.0 else md, cote, qtr * droit["Spine2"].inverse()): continue
		var face := Vector3(-cote * 0.25, 0.15, 1.0)
		if sig == Regles.TEMPS:
			face = Vector3(0, -1.0, 0.1) if cote > 0.0 else Vector3(0.9, 0.0, 0.4)
		elif sig == Regles.PASSIF or sig == Regles.PASSIF_SIFFLE: # main ouverte, paume vers l'avant
			face = Vector3(0, 0.1, 1.0)
		elif sig >= Regles.DEUX_JOUEUR:
			face = Vector3(0, 0.1, 1.0) if cote < 0.0 else Vector3(-0.7, 0.5, 0.2)
		elif sig > 0:
			face = Vector3(-cote, 0, 0.3)
		elif w_assis > 0.5:
			face = Vector3(0, -1.0, 0.1)
		elif porte == 2 and forte:
			face = Vector3(-cote * 0.1, -1.0, 0.15)
		elif forte and tir >= 0:
			face = _paume(tir, q, cote)
		elif act == Joueur.RELEVE or tir == Gestes.PLONGEANT or act == Joueur.CHUTE: # il se reçoit sur les paumes
			face = Vector3(0, -1.0, 0.2)
		elif duel >= 0:
			face = Vector3(-cote * 0.9, 0.1, 0.45) if (mg - md).length() < 0.42 else Vector3(-cote * 0.35, -0.25, 1.0) if forte else Vector3(-cote * 0.6, 0.0, 0.7)
		elif porte == 1 and act == 0:
			face = Vector3(-cote * 0.9, 0.1, 0.45)
		if forte and porte == 1 and tir < 0: # bras armé sans tirer encore : le ballon regarde derrière
			var m := mg if cote > 0.0 else md
			var arme := smoothstep(0.12, -0.12, m.z) * smoothstep(1.35, 1.6, m.y)
			if arme > 0.0: face = _paume_armee(cote, lerpf(117.0, 340.0, arme))
		var visee := face.normalized()
		var proche: float = (paumes[c] as Vector3).dot(visee)
		if proche > 0.99999: # déjà en place : l'axe de rotation serait indéfini
			paumes[c] = visee
		else:
			paumes[c] = (paumes[c] as Vector3).slerp(visee, 1.0 - exp(-dt * (70.0 if tir >= 0 or porte == 2 else 25.0))).normalized()
		face = paumes[c]
		var suit: bool = forte and tir >= 0 and (Gestes.classique(Gestes.TIRS[tir]) or Gestes.monte(Gestes.TIRS[tir]) and q < Gestes.TIRS[tir].rel * 0.5)
		if suit != chaine[c] or (act == Joueur.CHUTE) != tombe[c]: # autre conduite du bras, début ou fin de chute
			chaine[c] = suit; tombe[c] = act == Joueur.CHUTE; fondu[c] = 0.0
			bras_vu[c] = dernier.get(c, [])
		fondu[c] = minf(1.0, fondu[c] + dt / (0.09 if suit or tir >= 0 else 0.2))
		if suit:
			_bras_tir(c, cou, cou1, cote, Gestes.TIRS[tir], maxf(q, Gestes.TIRS[tir].rel + Gestes.ARME / Gestes.TIRS[tir].dur if Gestes.classique(Gestes.TIRS[tir]) else Gestes.TIRS[tir].rel * 0.42) if g[o + I.DU_M] > 0.5 else q, w)
			continue
		if contact.poser(self, c, cou, cou1, mg if cote > 0.0 else md, face.normalized(), cote, w, qtr * droit["Spine2"].inverse()): continue
		_bras(c, cou, cou1, mg if cote > 0.0 else md, wg if cote > 0.0 and wg >= 0.0 else w, cote, face.normalized(), qtr * droit["Spine2"].inverse(), forte and (tir >= 0 or porte == 2 and (mg if cote > 0.0 else md).y < 1.12) or w_signe > 0.0, pt if act != Joueur.CHUTE else -0.9) # en dribble, le bras n'est libre qu'une fois la main descendue

## Entrée des équipes (vue/entree.gd) : par côté, la part du bras qu'elle mène, où regarde la paume (repère du squelette), la part de poing fermé et le sens voulu de l'avant-bras.
## La main de l'instantané est alors ce qui touche, et non le poignet : le creux de la paume, ou les phalanges du poing.
var accueil := {}
var pole_accueil := Vector3.ZERO ## vers où plie alors le coude
func _accueillir(c: String, cou0: Transform3D, cou1: Transform3D, cible: Vector3, cote: float, buste: Quaternion) -> bool:
	if not accueil.has(c) or accueil[c][0] < 0.01: return false
	var w: float = accueil[c][0]; var face: Vector3 = accueil[c][1]; var poing: float = accueil[c][2]; var l: Array = dernier.get(c, [])
	if l.size() == 4: face = (face - l[1] * face.dot(l[1]) * poing).normalized() # poing fermé, le poignet reste droit
	var doigts: Vector3 = l[2] if l.size() == 4 else (Vector3.UP - face * face.y).normalized(); var paume: Vector3 = l[3] if l.size() == 4 else face
	paumes[c] = face; _serrer(c, w, poing)
	var touche := touchers(c); var m := (touche[0] as Vector3).lerp(touche[1], poing); var ny: Vector3 = paume * sens[c]
	cible -= doigts * m.x + ny * m.y + doigts.cross(ny) * m.z
	var haut := 0.42 * clampf((cible.y - 1.45) / 0.6, 0.0, 1.0) * w; var ep := cou0 * _base(c + "Clavicle") + Quaternion(Vector3(0, 0, 1), haut * cote) * cou0.basis.get_rotation_quaternion() * _pose(c + "Clavicle") * _base(c + "UpperArm")
	var d: float = ep.distance_to(cible) / (lon[c + "bras"] + lon[c + "avant"])
	if d > 0.9: cible = ep + (cible - ep) * (0.9 - 0.085 * log(maxf(0.06, 1.0 - (d - 0.9) / 0.085))) / d # _plier raccourcit un bras presque tendu : on vise d'autant plus loin
	var devant := buste * Vector3(0, 0, 1) # penché en freinant, il peut lever la main à la verticale
	var sens_: Vector3 = accueil[c][3]; var k := clampf(sens_.length(), 0.0, 1.0) # le coude se place pour que l'avant-bras parte dans ce sens
	var la: Vector3 = cible - sens_.normalized() * lon[c + "avant"] - ep
	la.x = cote * maxf(0.0, cote * la.x) # jamais devant ni dans son propre corps
	pole_accueil = Vector3(cote * 0.5, -0.8, -0.1).lerp((la + Vector3.DOWN * 3.0 * maxf(0.0, lon[c + "bras"] - la.length())).normalized(), k) # trop près de l'épaule, il descend
	_bras(c, cou0, cou1, cible, w, cote, face, Quaternion(Vector3.UP, atan2(devant.x, devant.z)), false)
	return true
## Ce qui touche, dans le repère de l'os de la main : le creux de la paume, le devant du poing. Lu sur les os des doigts.
func touchers(c: String) -> Array[Vector3]:
	var m := Vector3.ZERO
	for d in ["1", "2", "3", "4"]: m += sk.get_bone_rest(_os_i(c + "Finger" + d)).origin * 0.25
	return [Vector3(m.x * 0.83, 0.032 * sens[c], 0.0), m + Vector3(0.012, 0.5 * sk.get_bone_rest(_os_i(c + "Finger21")).origin.x * sens[c], 0.0)]
## Doigts : à demi fermés quand k vaut 0, puis droits, ou serrés en poing.
func _serrer(c: String, k: float, poing := 0.0) -> void:
	for d in 5:
		for ph in 3:
			var i := _os_i(c + "Finger%d" % d + ["", "1", "2"][ph])
			var pli: float = lerpf([0.22, 0.38, 0.38][ph], lerpf(-0.10, [1.35, 1.65, 1.0][ph], poing), k) if d > 0 else [0.25, 0.7, 0.7][ph] * poing * k
			sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3(0, 0, 1), pli * sens[c]))

## Main posée sur un corps, ou qui agrippe un maillot. pli : index à annulaire, auriculaire (rad par phalange), puis de combien le pouce se relève.
func _mouler(c: String, pli: Vector3, cote: float) -> void:
	for d in 5:
		for ph in 3:
			var i := _os_i(c + "Finger%d" % d + ["", "1", "2"][ph]); var q := sk.get_bone_rest(i).basis.get_rotation_quaternion()
			if d == 0: q = Quaternion(Vector3(1, 0, 0), -pli.z * cote) * q if ph == 0 else q
			else: q *= Quaternion(Vector3(0, 0, 1), (pli.y if d == 4 else pli.x) * sens[c])
			sk.set_bone_pose_rotation(i, q)

## Direction de la paume du bras tireur. Le poignet casse après le lâcher ; à la roucoulette, l'avant-bras tourne en pronation :
## paume vers le haut à l'armé, vers l'intérieur au lâcher, puis vers le sol et l'extérieur, pouce en bas. Le ballon part avec
## cet effet, dans le sens inverse des aiguilles d'une montre vu d'un tireur droitier.
static func _paume(tir: int, q: float, cote: float) -> Vector3:
	var rel := Gestes.TIRS[tir].rel
	if tir == Gestes.ROUCOULETTE:
		var a := lerpf(deg_to_rad(15.0), deg_to_rad(95.0), smoothstep(rel * 0.70, rel, q)) + deg_to_rad(125.0) * smoothstep(rel, minf(1.0, rel * 1.22), q)
		return Vector3(-cote * sin(a), cos(a), lerpf(0.55, 0.12, smoothstep(rel * 0.70, rel, q)))
	var av := Vector3(-cote * 0.25, 0.15, 1.0)
	if tir != Gestes.KUNGFU and q < rel: # tir classique : à l'armé le ballon regarde derrière ; l'avant-bras pivote pendant la frappe
		var recu := lerpf(200.0, 340.0, smoothstep(0.0, rel * 0.34, q))
		av = _paume_armee(cote, lerpf(recu, 194.0, smoothstep(rel * 0.56, rel * 0.97, q)))
	if tir == Gestes.LOB or tir == Gestes.CHABALA: # main sous le ballon au lâcher
		return av.lerp(Vector3(-cote * 0.1, 0.95, 0.45), smoothstep(rel * 0.72, rel, q))
	if tir == Gestes.PLONGEANT and q > rel * 1.6: # il se reçoit sur les paumes
		return Vector3(0, -1.0, 0.2)
	return av.lerp(Vector3(-cote * 0.35, -0.95, 0.30), smoothstep(rel, minf(1.0, rel + 0.16), q))

## Paume du bras fort autour de l'avant-bras levé, en degrés : 90 vers la tête, 180 vers le but, 270 vers l'extérieur, 360 vers l'arrière.
## À l'armé, le poignet d'un droitier tourne dans le sens horaire vu de dessus, par l'extérieur ; il revient par le même chemin en frappant.
static func _paume_armee(cote: float, degres: float) -> Vector3:
	var a := deg_to_rad(degres)
	return Vector3(-cote * sin(a), 0.12, -cos(a)).normalized()

## Empreinte d'un pied au sol : base orientée du talon vers la pointe ; la hauteur est celle de la cheville au-dessus de sa position à plat.
func pied(c: int) -> Transform3D:
	var n := "L " if c == 0 else "R "
	var t := sk.global_transform * sk.get_bone_global_pose(b[n + "Toe0"]).origin
	var a := sk.global_transform * sk.get_bone_global_pose(b[n + "Foot"]).origin
	var v := Vector3(t.x - a.x, 0, t.z - a.z)
	v = v.normalized() if v.length() > 0.02 else Vector3.FORWARD
	return Transform3D(Basis(v.cross(Vector3.UP) * 0.19, Vector3.UP, v * 0.40), Vector3((a.x + t.x) * 0.5, minf(a.y - 0.09, t.y - 0.02), (a.z + t.z) * 0.5))

## Tête affichée, dans la salle.
func tete() -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(b["Head"]).origin

## Centre d'un ballon tenu dans la main affichée.
func ballon_en_main() -> Vector3:
	return sk.to_global(creux["L " if lefty else "R "])

## pare : part de la pose de parade ; c'est alors la paume, et non le poignet, qui est là où la simulation arrête le ballon.
## cou0 : cou tel que capté, dont dépend l'épaule ; cou1 : cou tourné par le regard, parent réel de la clavicule.
func _bras(c: String, cou0: Transform3D, cou1: Transform3D, cible: Vector3, w: float, cote: float, face: Vector3, buste: Quaternion, lance: bool, pare := 0.0) -> void:
	var qc := cou0.basis.get_rotation_quaternion() * _pose(c + "Clavicle")
	var oc := cou0 * _base(c + "Clavicle")
	var haut := clampf((cible.y - 1.45) / 0.6, 0.0, 1.0) * w # l'épaule monte avec le bras
	if haut > 0.01:
		qc = Quaternion(Vector3(0, 0, 1), 0.42 * haut * cote) * qc
	_poser(c + "Clavicle", cou1.basis.get_rotation_quaternion().inverse() * qc)
	sk.set_bone_pose_position(b[c + "Clavicle"], cou1.affine_inverse() * oc)
	var ep := oc + qc * _base(c + "UpperArm")
	var frein := 1.0 - exp(-duree * 22.0) if duree < 0.1 else 1.0
	for n: String in ALLANT[c]: # au démarrage, l'allure traverse la marche, le trot et la course en un quart de seconde : le bras ne les suit pas une à une
		var k: int = b[n]
		var q := sk.get_bone_pose_rotation(k)
		if allant.has(n): q = (allant[n] as Quaternion).slerp(q, frein)
		allant[n] = q; sk.set_bone_pose_rotation(k, q)
	if w < 0.01:
		var q1a := qc * _pose(c + "UpperArm")
		var lb := _pose(c + "Forearm")
		var lm := _pose(c + "Hand")
		dernier.erase(c)
		var qa := q1a * lb
		var qm := qa * lm
		creux[c] = ep + q1a * _base(c + "Forearm") + qa * _base(c + "Hand") + qm * Vector3(0.075, 0.10 * sens[c], 0)
		return
	var pole := Vector3(cote * 0.45, -0.85, -0.3).lerp(Vector3(cote * 0.9, -0.1, -0.35), smoothstep(1.45, 1.75, cible.y))
	if accueil.has(c) and accueil[c][0] >= 0.01: pole = pole_accueil
	if bascule != Basis.IDENTITY: # allongé, les coudes s'écartent
		pole = Vector3(cote * 0.95, 0.25, -0.1)
	var r: Array[Vector3]
	var devant := buste * Vector3(0, 0, 1)
	if bascule != Basis.IDENTITY or lance and tir_vu >= 0: # le bras qui lance s'arme derrière l'épaule
		r = _plier(ep, cible, lon[c + "bras"], lon[c + "avant"], pole)
		coude_vu[c] = 0.0
	elif lance: # il dribble en pivotant : la main reste sur le ballon, le coude recule
		r = _coude(c, ep, cible, pole, devant, INF)
		if r.is_empty(): r = _plier(ep, cible, lon[c + "bras"], lon[c + "avant"], pole - devant * 4.0)
	else: # partout ailleurs, la main reste devant l'épaule et l'avant-bras ne part jamais vers l'arrière du buste
		cible += devant * maxf(0.0, 0.10 - (cible - ep).dot(devant))
		var paume := cible
		if pare > 0.0: cible -= (cible - ep).normalized() * PAUME * pare
		for passe in 2 if pare > 0.0 else 1:
			var plafond := ep.y + 0.05 + maxf(0.0, cible.y - ep.y - 0.15)
			# main tout près de l'épaule : si le coude n'a aucune place, elle s'écarte un peu du buste, puis revient sans hâte
			var ecarte := 0.0
			while ecarte < 0.26:
				r = _coude(c, ep, cible + devant * ecarte, pole, devant, plafond)
				if not r.is_empty(): break
				ecarte += 0.02
			if passe == 0 and ecarte < ecart_vu[c]:
				ecarte = maxf(ecarte, ecart_vu[c] - 0.9 * duree)
				var s := _coude(c, ep, cible + devant * ecarte, pole, devant, plafond)
				if not s.is_empty(): r = s
			if r.is_empty(): r = _plier(ep, cible + devant * ecarte, lon[c + "bras"], lon[c + "avant"], pole - devant * 4.0)
			if passe == 0: ecart_vu[c] = ecarte
			if pare > 0.0: cible = paume - _doigts((r[1] - r[0]).normalized(), face, pare) * PAUME * pare
	# main : la paume (axe y) regarde face, les doigts prolongent l'avant-bras et se redressent jusqu'à 60 degrés
	var av := (r[1] - r[0]).normalized()
	var doigts := _doigts(av, face, pare)
	retenu = devant if bascule == Basis.IDENTITY and not (lance and tir_vu >= 0) else Vector3.ZERO
	_monter(c, qc, ep, (r[0] - ep).normalized(), av, doigts, (face - doigts * face.dot(doigts)).normalized(), w)

## Coude d'un bras dont la main va en cible : au plus près de sa place naturelle (pole), sans que l'avant-bras parte derrière le buste ni que le coude
## dépasse plafond. Chaque interdit est un arc du cercle que le coude peut décrire : il en longe le bord, au lieu de sauter d'un essai à l'autre.
## Vide si aucune place ne convient.
func _coude(c: String, ep: Vector3, cible: Vector3, pole: Vector3, devant: Vector3, plafond: float) -> Array[Vector3]:
	var l1: float = lon[c + "bras"]; var l2: float = lon[c + "avant"]
	var droit_ := _plier(ep, cible, l1, l2, pole)
	var n := (droit_[1] - ep).normalized()
	var a := (droit_[0] - ep).dot(n)
	var lat := droit_[0] - ep - n * a # rayon du cercle, vers la place naturelle
	var bi := n.cross(lat)
	var tour := COUDE_VITE * duree if vite_bras < INF else PI
	var s1 := (droit_[1] - ep).dot(devant) - a * n.dot(devant); var s2 := plafond - ep.y - a * n.y
	if lat.dot(devant) < s1 - 0.002 and lat.y < s2 - 0.002 and absf(coude_vu[c]) <= tour: # le plus souvent, sa place naturelle convient et il y est déjà
		coude_vu[c] = 0.0
		return droit_
	var arcs: Array[Vector2] = [] # centre, demi-largeur
	for b: Array in [[devant, s1], [Vector3.UP, s2]]:
		var x: float = lat.dot(b[0]); var y: float = bi.dot(b[0]); var m := sqrt(x * x + y * y)
		if b[1] >= m: continue
		if b[1] <= -m: return []
		arcs.append(Vector2(atan2(y, x), acos(b[1] / m) + 0.004))
	var angle := INF; var cout := INF
	var essais: Array[float] = [0.0]
	for i in arcs: essais.append(i.x - i.y - 0.001); essais.append(i.x + i.y + 0.001)
	for e in essais:
		if arcs.any(func(i: Vector2) -> bool: return absf(angle_difference(i.x, e)) < i.y): continue
		var k := absf(wrapf(e, -PI, PI)) + 0.4 * absf(angle_difference(e, coude_vu[c])) # à distance égale, il reste du côté où il est
		if k < cout: cout = k; angle = e
	if angle == INF: return []
	coude_vu[c] = wrapf(coude_vu[c] + clampf(angle_difference(coude_vu[c], angle), -tour, tour), -PI, PI)
	droit_[0] = ep + n * a + lat * cos(coude_vu[c]) + bi * sin(coude_vu[c])
	return droit_
const ALLANT := {"L ": ["L UpperArm", "L Forearm", "L Hand"], "R ": ["R UpperArm", "R Forearm", "R Hand"]}
const COUDE_VITE := 14.0 ## tour du coude autour de la ligne épaule-main, en rad/s

const PAUME := 0.08 ## du poignet au creux de la main
## Pendant une parade, la main reste dans le prolongement du bras tendu. pare < 0 : en appui au sol, le poignet se casse assez pour poser la main à plat.
static func _doigts(av: Vector3, face: Vector3, pare: float) -> Vector3:
	var d := (av - face * av.dot(face) + (Vector3.UP - face * face.y) * 0.2).normalized() # le léger appel vers le haut évite un saut quand l'avant-bras pointe comme la paume
	return av.slerp(d, minf(1.0, lerpf(1.05, 0.55, pare) / maxf(0.01, av.angle_to(d))))

## Bras fort d'un tir classique : les angles de la chaîne sont appliqués tels quels, l'épaule suit le buste.
func _bras_tir(c: String, cou0: Transform3D, cou1: Transform3D, cote: float, g: Gestes.Geste, q: float, w: float) -> void:
	var l := Gestes.boucle(feinte_k) if feinte_k > 0.0 else Gestes.chaine(Gestes.temps_chaine(g, q))
	var m := Gestes.main_chaine(l)
	var ici := func(v: Vector3) -> Vector3: return Vector3(cote * v.z, v.y, v.x) # du repère du geste à celui du personnage, en miroir pour un gaucher
	var bras: Vector3 = ici.call(l[0])
	var qc := cou0.basis.get_rotation_quaternion() * _pose(c + "Clavicle")
	var oc := cou0 * _base(c + "Clavicle")
	qc = Quaternion(Vector3(0, 0, 1), 0.42 * clampf((bras.y + 0.15) * 1.3 + 0.2, 0.0, 1.0) * w * cote) * qc
	_poser(c + "Clavicle", cou1.basis.get_rotation_quaternion().inverse() * qc)
	sk.set_bone_pose_position(b[c + "Clavicle"], cou1.affine_inverse() * oc)
	_monter(c, qc, oc + qc * _base(c + "UpperArm"), bras, ici.call(l[1]), ici.call(m[0]), ici.call(m[1]), w)

## Place les os du bras d'après leurs directions. Au passage d'une conduite à l'autre, et entre l'allure captée et le geste (w), ce sont les directions
## qui se rejoignent : le coude plie toujours dans son axe. La main ne tourne pas seule sur le poignet, l'avant-bras fait la moitié du chemin.
func _monter(c: String, qc: Quaternion, ep: Vector3, bras: Vector3, av: Vector3, doigts: Vector3, paume: Vector3, w: float) -> void:
	var k := smoothstep(0.0, 1.0, fondu[c] as float)
	if k < 1.0 and bras_vu[c].size() == 4:
		bras = _vers(bras_vu[c][0], bras, k); av = _vers(bras_vu[c][1], av, k)
		doigts = _vers(bras_vu[c][2], doigts, k); paume = _vers(bras_vu[c][3], paume, k)
	var q1a := qc * _pose(c + "UpperArm")
	var lb := _pose(c + "Forearm")
	var lm := _pose(c + "Hand")
	var q2a := q1a * lb
	if w < 0.999: # directions de l'allure captée
		var q3a := q2a * lm
		bras = _vers(q1a * Vector3.RIGHT, bras, w); av = _vers(q2a * Vector3.RIGHT, av, w)
		doigts = _vers(q3a * Vector3.RIGHT, doigts, w); paume = _vers(q3a * Vector3(0, sens[c], 0), paume, w)
	if vite_bras < INF and dernier.has(c): # un bras n'est jamais d'un coup ailleurs
		var l: Array = dernier[c]
		var v: PackedFloat32Array = elan_bras[c]
		bras = _suivre(l[0], bras, vite_bras, v, 0); av = _suivre(l[1], av, vite_bras * 1.3, v, 1); doigts = _suivre(l[2], doigts, vite_bras * 1.6, v, 2); paume = _suivre(l[3], paume, vite_bras * 1.6, v, 3)
		elan_bras[c] = v
		if retenu != Vector3.ZERO: av = (av - retenu * minf(0.0, av.dot(retenu))).normalized()
	paume = (paume - doigts * paume.dot(doigts)).normalized()
	dernier[c] = [bras, av, doigts, paume]
	var ny: Vector3 = paume * sens[c]
	var q1 := _charniere(c, bras, av, -av)
	var q2 := _viser(q1 * lb, av)
	var q3 := Basis(doigts, ny, doigts.cross(ny)).get_rotation_quaternion()
	var y0: Vector3 = (q2 * lm) * Vector3.UP
	y0 = (y0 - av * y0.dot(av)).normalized()
	var y1: Vector3 = (ny - av * ny.dot(av)).normalized()
	q2 = Quaternion(av, _vriller(c, y0.signed_angle_to(y1, av)) * 0.5) * q2
	if w < 0.999: # il ne reste à partager que la rotation de chaque os sur lui-même
		var r := w if not accueil.has(c) else smoothstep(0.0, 0.5, w) # à l'entrée des équipes, le bras se lève de loin : son coude revient plus tôt dans son axe
		q1 = _viser(q1a, bras).slerp(q1, r); q2 = _viser(q2a, av).slerp(q2, r)
	_poser(c + "UpperArm", qc.inverse() * q1); _poser(c + "Forearm", q1.inverse() * q2); _poser(c + "Hand", q2.inverse() * q3)
	creux[c] = ep + q1 * _base(c + "Forearm") + q2 * _base(c + "Hand") + q3 * Vector3(0.075, 0.10 * sens[c], 0)
## Direction qui va de l'une vers l'autre, à v rad/s au plus, et qui prend cette vitesse en un dixième de seconde. elan : vitesses de l'image précédente.
func _suivre(de: Vector3, a: Vector3, v: float, elan: PackedFloat32Array, k: int) -> Vector3:
	var e := de.angle_to(a)
	if duree <= 0.0: return de
	var pas := minf(e, minf(v, elan[k] + v * 10.0 * duree) * duree)
	elan[k] = pas / duree
	return a if pas >= e else _vers(de, a, pas / e)
static func _vers(de: Vector3, a: Vector3, k: float) -> Vector3:
	return a if de.dot(a) < -0.999 else de.slerp(a, k)

## Rotation de l'avant-bras la plus proche de la précédente : pas de saut d'un demi-tour. Au bout de la rotation possible, il revient par l'autre côté.
func _vriller(c: String, angle: float) -> float:
	var v: float = vrille[c] + wrapf(angle - vrille[c], -PI, PI)
	if absf(v) > 4.2:
		v = angle
	vrille_vue[c] = lerpf(vrille_vue[c], v, 0.35) if absf(v - vrille_vue[c]) > 1.0 else v
	vrille[c] = v
	return vrille_vue[c]

## De combien baisser le bassin pour que la jambe i atteigne son appui.
var w_fente := 0.0
func _descendre(sp: Transform3D, jambes: Array, i: int) -> float:
	var c := "L " if i == 0 else "R "
	var v: Vector3 = sp * _base(c + "Thigh") - (jambes[i][0] as Vector3); var l: float = (lon[c + "cuisse"] + lon[c + "jambe"]) * 0.92 # au-delà, _plier retient l'extension
	return clampf(v.y - sqrt(maxf(0.01, l * l - v.x * v.x - v.z * v.z)), 0.0, 0.16)

## Jet de 7 m : le pied avant ne bouge pas (règle 14.4), tout le poids passe dessus et la jambe arrière se lève derrière lui.
var feinte_k := -1.0
var corps7 := [0.0, 0.0, 0.0] ## bassin penché (rad), avancé, baissé (m)
var w_corps7 := 0.0
var appui_arriere := Vector3.ZERO
func _sur_la_jambe_avant(k: float, sg: float, dt: float) -> void:
	var i := 1 if sg > 0.0 else 0
	if tir_vu < 0: appui_arriere = pas_vus[i].origin * Vector3(1, 0, 1); w_corps7 = 0.0
	w_corps7 += (1.0 - w_corps7) * (1.0 - exp(-dt * 16.0))
	var c := Gestes.penche(k)
	corps7 = [c[2] * w_corps7, c[3] * w_corps7, c[4] * w_corps7]
	pas_vus[i].origin = appui_arriere - global_transform.basis.z.normalized() * c[5] + Vector3(0.0, c[6], 0.0)
## Le geste fini, il se redresse sans hâte.
func _finir_penche(dt: float) -> void:
	for j in 3: corps7[j] = 0.0 if absf(corps7[j]) < 0.002 else corps7[j] * exp(-dt * 9.0)

## Règle 15.1 : le lanceur d'un jet garde le même pied au sol jusqu'au lâcher, celui du bras fort. La pointe ne bouge plus, il pivote dessus.
## Sur une touche, elle est posée sur la ligne (règle 11.4).
var jet_pied := -1
var jet_ou := Vector3.ZERO
var jet_flex := 0.0
var tir_jet := false
func _appui_jet(oui: bool, sg: float, jambes: Array, dt: float) -> void:
	if not oui:
		jet_pied = -1; return
	var i := 1 if sg > 0.0 else 0
	var ici := global_transform.basis.orthonormalized() * Basis(Vector3.UP, 0.45 if i == 0 else -0.45) # pied ouvert vers l'extérieur
	if jet_pied < 0:
		jet_ou = (to_global(jambes[i][0]) + ici.z * Duels.POINTE) * Vector3(1, 0, 1); w_pas[i] = 0.0
		if absf(jet_ou.z) > 9.5: jet_ou.z = 9.975 * signf(jet_ou.z)
	jet_pied = i
	pas_vus[i] = Transform3D(ici, jet_ou - ici.z * Duels.POINTE)
	w_pas[i] = minf(1.0, w_pas[i] + dt * 7.0)

## Tir en appui : pied opposé au bras loin devant, l'autre pied derrière ; il pivote sur la pointe quand le bras part. k = 1 au lâcher.
func _fente(k: float, v: Vector2, sg: float, sept: bool) -> void:
	for i in 2:
		var cote := 1.0 if i == 0 else -1.0
		var devant: bool = cote == sg
		if tir_vu < 0: tir_jet = jet_pied >= 0
		if i == jet_pied: continue
		if tir_vu < 0:
			var l := Vector3(cote * 0.15, 0.0, (0.34 if sept else 0.46) if devant else -0.24) # jet de 7 m : dressé sur la jambe avant
			pas_vus[i] = Transform3D(global_transform.basis.orthonormalized(), to_global(l) * Vector3(1, 0, 1) + Vector3(v.x, 0, v.y) * 0.10)
			w_pas[i] = 0.0
		w_pas[i] = maxf(w_pas[i], smoothstep(0.05, (0.48 if sept else 0.62) if devant else 0.35, k))
		if not devant:
			pas_vus[i].origin.y = 0.07 * (smoothstep(1.0, 1.4, k) if tir_jet else smoothstep(0.75, 1.15, k))

## Pieds d'un duel : posés là où la simulation les compte, immobiles jusqu'au pas suivant. dep : départ (x, cap, z).
## Appui zéro : les pieds se rejoignent en l'air, se posent ensemble et restent en place ; le premier pas part du pied opposé au bras fort.
var joints := [false, false]
func _pieds_zero(zt: float, sg: float) -> void:
	for i in 2:
		var cote := 1.0 if i == 0 else -1.0
		joints[i] = zt > 0.0 and zt < (0.33 if cote == sg else 0.42)
		if not joints[i]:
			continue
		if zt < 0.21 or position.y > 0.004: # en l'air : il prépare sa réception, pieds de niveau
			var l := Vector3(cote * 0.13, 0.0, 0.07)
			pas_vus[i] = Transform3D(global_transform.basis.orthonormalized(), global_transform * l)
		pas_vus[i].origin.y = position.y * 1.15
		w_pas[i] = maxf(w_pas[i], smoothstep(0.0, 0.09, zt))

func _pieds_duel(duel: int, fente: bool, td: float, dep: Vector3, m: float, dt: float, jambes: Array) -> void:
	var ca := cos(dep.y)
	var sa := sin(dep.y)
	for i in 2: # 0 : pied gauche
		if duel >= 0:
			var p := Duels.pied(duel, i if m > 0.0 else 1 - i, td)
			if p[4] > 0.0:
				var c := p[2] * m
				var haut := p[1]
				if not Duels.LISTE[duel].saut.is_empty():
					haut += position.y * (1.0 if haut > 0.0 else 0.0)
				pas_vus[i] = Transform3D(Basis(Vector3.UP, PI * 0.5 - (dep.y + m * deg_to_rad(p[3]))), Vector3(dep.x + ca * p[0] - sa * c, haut, dep.z + sa * p[0] + ca * c))
			w_pas[i] = p[4]
		elif not fente and not joints[i] and i != jet_pied:
			w_pas[i] *= exp(-dt * 14.0)
		if w_pas[i] < 0.02:
			continue
		var n := "L " if i == 0 else "R "
		var rep := sk.get_bone_global_rest(b[n + "Foot"])
		var l: Transform3D = global_transform.affine_inverse() * pas_vus[i]
		var cap := l.basis.get_rotation_quaternion()
		var leve := clampf((pas_vus[i].origin.y - position.y) / 0.13, 0.0, 1.0)
		# le corps passe devant l'appui : le talon se lève, la pointe reste en place
		var derriere := (cap.inverse() * -l.origin).z
		var talon := Quaternion(Vector3.RIGHT, 0.85 * smoothstep(0.18, 0.55, derriere))
		var pointe := Vector3(0, 0.02, Duels.POINTE)
		var but := l.origin + cap * (pointe + talon * (Vector3(0, rep.origin.y, 0) - pointe))
		jambes[i][0] = (jambes[i][0] as Vector3).lerp(but, w_pas[i])
		jambes[i][1] = (jambes[i][1] as Quaternion).slerp(cap * talon * Quaternion(Vector3.RIGHT, 0.45 * leve) * rep.basis.get_rotation_quaternion(), w_pas[i])

## Semelle au repos, depuis la cheville : talon, pointe, bords de l'avant-pied (pied gauche, à l'échelle 1).
const SEMELLE := [Vector3(0.0, -0.10, -0.072), Vector3(0.045, -0.10, 0.215), Vector3(-0.045, -0.10, 0.12), Vector3(0.09, -0.10, 0.14)]
## Bousculé pendant son tir, il touche terre avant la fin du geste, la pointe encore tendue : elle se pose au lieu de s'enfoncer.
func _pieds_au_sol(jambes: Array) -> void:
	for i in 2:
		var tourne: Quaternion = (jambes[i][1] as Quaternion) * sk.get_bone_global_rest(b["L Foot" if i == 0 else "R Foot"]).basis.get_rotation_quaternion().inverse()
		var bas := 0.0
		for e: Vector3 in SEMELLE: bas = minf(bas, (global_transform * ((jambes[i][0] as Vector3) + tourne * Vector3(e.x if i == 0 else -e.x, e.y, e.z))).y)
		jambes[i][0] = (jambes[i][0] as Vector3) - Vector3(0.0, bas / echelle, 0.0)

## Un pied posé, ou qui va se poser, reste devant la ligne des 6 m : le pas est raccourci. En l'air, il peut la survoler.
func _pieds_dehors(jambes: Array, w: float) -> void:
	for i in 2:
		var tourne: Quaternion = (jambes[i][1] as Quaternion) * sk.get_bone_global_rest(b["L Foot" if i == 0 else "R Foot"]).basis.get_rotation_quaternion().inverse()
		var pousse := Vector3.ZERO
		for e: Vector3 in SEMELLE:
			var m := global_transform * ((jambes[i][0] as Vector3) + tourne * Vector3(e.x if i == 0 else -e.x, e.y, e.z))
			var s := signf(m.x)
			var u := Terrain.DEMI_L - absf(m.x)
			var ez := m.z - clampf(m.z, -1.5, 1.5)
			var l := maxf(0.01, sqrt(u * u + ez * ez))
			var k := (Terrain.R6 + 0.025 - l) * (1.0 - smoothstep(0.045, 0.14, m.y))
			if k > pousse.length(): pousse = Vector3(-s * u / l, 0.0, ez / l) * k
		jambes[i][0] = (jambes[i][0] as Vector3) + global_transform.basis.inverse() * pousse * w

## Jambes du pivot qui plonge : tendues derrière lui, puis pliées, pieds vers le haut.
func _pieds_plongeon(plat: Array, jambes: Array, w: float) -> void:
	for i in 2:
		var cote := 1.0 if i == 0 else -1.0
		var v: Vector3 = plat[5] if (i == 0) == lefty else plat[4]
		var n := "L " if i == 0 else "R "
		var rep := sk.get_bone_global_rest(b[n + "Foot"])
		var pied := Vector3(cote * absf(v.z), v.y - position.y / echelle + rep.origin.y * (1.0 - plat[0] / PI), v.x)
		var pointe := bascule * Basis(Vector3.RIGHT, 0.75 * sin(plat[0]))
		var bout := pied.y + (pointe * (sk.get_bone_global_rest(b[n + "Toe0"]).origin - rep.origin)).y + position.y / echelle
		pied.y += maxf(0.0, 0.03 - bout) # la pointe ne traverse pas le sol
		jambes[i][0] = (jambes[i][0] as Vector3).lerp(pied, w)
		jambes[i][1] = (jambes[i][1] as Quaternion).slerp((pointe * rep.basis).get_rotation_quaternion(), w)

## Pieds d'une parade : là où la simulation les pose ou les lève. Le genou s'ouvre du côté où la jambe part ; la pointe se redresse quand le pied est levé.
func _pieds_parade(f: PackedFloat32Array, g: PackedFloat32Array, o: int, a: float, jambes: Array) -> void:
	var av := f if f[o + I.P_J] > 0.0 else g
	var w := smoothstep(0.0, 1.0, _lire(f, g, o + I.P_J, a))
	for i in 2:
		var cote := 1.0 if i == 0 else -1.0
		var k := o + I.FG_X + 3 * i
		var l := to_local(Vector3(_lire(av, g, k, a), _lire(av, g, k + 1, a), _lire(av, g, k + 2, a)))
		var rep := sk.get_bone_global_rest(b["L Foot" if i == 0 else "R Foot"])
		var ecart := clampf((l.x * cote - 0.25) / 0.45, 0.0, 1.0)
		var leve := clampf(_lire(av, g, k + 1, a) / 0.35, 0.0, 1.0)
		var cap := Quaternion(Vector3.UP, cote * (0.27 + _lire(av, g, o + I.FG_C + i, a)))
		jambes[i][0] = (jambes[i][0] as Vector3).lerp(l + Vector3(0, rep.origin.y, 0), w)
		jambes[i][1] = (jambes[i][1] as Quaternion).slerp(cap * Quaternion(Vector3.RIGHT, 0.35 * leve * (1.0 - ecart) - 0.45 * leve * ecart) * rep.basis.get_rotation_quaternion(), w)
		jambes[i][3] = (jambes[i][3] as Vector3).lerp(Vector3(cote * (0.25 + 0.9 * ecart), 0.5 * leve, 1.0), w)

## Position voulue et orientation de chaque pied, gauche puis droit.
func _cibles_pieds(sp: Transform3D, tir: int, q: float, vy: float, sg: float) -> Array:
	var res := []
	for c in ["L ", "R "]:
		var cote := 1.0 if c == "L " else -1.0
		var qt := sp.basis.get_rotation_quaternion() * _pose(c + "Thigh")
		var han := sp * _base(c + "Thigh")
		var qk := qt * _pose(c + "Calf")
		var cib := han + qt * _base(c + "Calf") + qk * _base(c + "Foot")
		cib.x += cote * 0.09 * w_garde * w_repos
		if w_air > 0.02:
			var libre: bool = cote != sg # jambe du côté du bras tireur
			var v := Vector3(cote * 0.17, 0.46, 0.12) if libre else Vector3(cote * 0.10, 0.08, -0.14) # genou libre haut, jambe d'appel tendue
			if tir >= 0: # au lâcher, ciseau : la jambe libre part en arrière, la jambe d'appel revient devant pour la réception
				var rel := Gestes.TIRS[tir].rel
				var ci := smoothstep(rel * 0.72, rel * 1.08, q)
				var fin := smoothstep(rel * 1.1, 1.0, q)
				v = v.lerp(Vector3(cote * 0.16, 0.30, -0.36) if libre else Vector3(cote * 0.10, 0.12, 0.10), ci).lerp(Vector3(cote * 0.15, 0.20, -0.20) if libre else Vector3(cote * 0.10, 0.02, 0.08), fin)
			if tir < 0:
				v = Vector3(cote * 0.12, 0.14, -0.10).lerp(Vector3(cote * 0.13, 0.05, 0.05), clampf((-vy - 1.2) / 1.6, 0.0, 1.0))
			cib = cib.lerp(v, w_air)
		res.append([cib, qk * _pose(c + "Foot"), qt, Vector3(cote * 0.22, 0.0, 1.0).rotated(Vector3.UP, appuis.bassin)])
	return res

## sp0 : colonne telle que captée, qui place les hanches ; sp1 : colonne inclinée, parent réel des cuisses.
func _poser_jambes(sp0: Transform3D, sp1: Transform3D, cibles: Array) -> void:
	var qs := sp1.basis.get_rotation_quaternion().inverse()
	var inv := sp1.affine_inverse()
	for i in 2:
		var c := "L " if i == 0 else "R "
		var han := sp0 * _base(c + "Thigh")
		var r := _plier(han, cibles[i][0], lon[c + "cuisse"], lon[c + "jambe"], bascule * (cibles[i][3] as Vector3))
		if bascule != Basis.IDENTITY: # au ras du sol, le genou s'ouvre sur le côté
			for ouvre in [0.6, 1.1, 1.8, 3.0]:
				if (r[0] as Vector3).y + position.y / echelle > 0.05: break
				r = _plier(han, cibles[i][0], lon[c + "cuisse"], lon[c + "jambe"], bascule * Vector3(ouvre if i == 0 else -ouvre, 0.0, 1.0))
		var q1 := _viser(cibles[i][2], (r[0] - han).normalized())
		var q2 := _viser(q1 * _pose(c + "Calf"), (r[1] - r[0]).normalized())
		sk.set_bone_pose_position(b[c + "Thigh"], inv * han)
		_poser(c + "Thigh", qs * q1); _poser(c + "Calf", q1.inverse() * q2); _poser(c + "Foot", q2.inverse() * cibles[i][1])
