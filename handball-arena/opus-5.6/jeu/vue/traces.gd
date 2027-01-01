class_name Traces extends MeshInstance3D
## Courses prévues d'un enclenchement, montrées au sol quelques instants quand le demi-centre l'annonce : un trait jaune par joueur qui touche le ballon, une flèche au bout.
## Elles viennent de la description de l'enclenchement (Combinaisons), côté compris, et de la place des joueurs à l'annonce. Ne fait que regarder : la simulation n'en sait rien.
## Le ballon n'est pas tracé : ses passes croiseraient les courses, et un anneau jaune montre déjà à qui le donner.

const HAUT := 0.009        ## m au-dessus du sol : sur les ombres des pieds, sous les anneaux
const DESSIN := 0.7        ## s pour tout dessiner, dans l'ordre où les joueurs courront
const FONDU := 0.35        ## s pour s'effacer
const MAXI := 8.0          ## s au plus, même si une personne garde le ballon
const DEMI := 0.09         ## demi-largeur du trait (m), liseré compris
const MARGE := 0.10        ## m de maillage en plus de chaque côté : de loin, le trait s'élargit pour garder trois pixels (traces.gdshader)
const POINTE := Vector2(0.75, 0.29) ## longueur et demi-largeur de la flèche (m)
const COURTE := 1.5        ## m : un déplacement plus court n'est pas une course
const PAS := 1.0 / 30.0    ## s, pas du calcul
const MAILLE := 0.2        ## m entre deux points du trait
const ROND := 4            ## points pris de chaque côté pour arrondir un changement de direction
const GENE := 2.2          ## m : un défenseur placé si près du porteur aura avancé sur lui, le ballon part plus tôt

var jeu: Node3D
var actif := true          ## réglage
var equipe := -1           ## équipe dont les courses sont au sol ; -1 : rien
var courses: Array[Dictionary] = []
var t := 0.0               ## s depuis l'annonce
var reste := PackedFloat32Array([0, 0, 0, 0, 0, 0]) ## opacité de chaque course
var _cri_n := 0

func brancher(j: Node3D) -> void:
	jeu = j; mesh = ArrayMesh.new(); cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; custom_aabb = AABB(Vector3(-21, 0, -11), Vector3(42, 0.1, 22))
	var m := ShaderMaterial.new()
	m.shader = load("res://vue/traces.gdshader"); m.render_priority = -1; m.set_shader_parameter("demi", DEMI) # dessiné avant les ombres de contact et le filet
	material_override = m
	_mailler([{pts = PackedVector2Array([Vector2.ZERO, Vector2(1, 0)]), ts = PackedFloat32Array([0, 1])}]) # de quoi compiler le matériau pendant la préchauffe

func effacer() -> void:
	equipe = -1; courses.clear(); visible = false

## Une fois par image, la caméra placée.
func maj(dt: float) -> void:
	var s: Simulation = jeu.s
	if jeu.prechauffe > 0: visible = true; return
	if s.cri_n != _cri_n:
		_cri_n = s.cri_n
		if actif and not s.cri.is_empty() and montre(s.cri.team): _tracer(s, s.cri.team)
	if equipe < 0 or not actif or s.phase in [Regles.Phase.MENU, Regles.Phase.FIN] or not jeu.rejeu.is_empty() or jeu.immersif or jeu.gros_plan or jeu.real.tourne(): # le terrain n'est plus montré en direct : oublié pour de bon, rien ne revient ensuite
		effacer(); return
	t += dt
	var e := s.tm[equipe]; var encore := false
	var fini: bool = e.combo.is_empty() or s.phase != Regles.Phase.JEU or t > MAXI
	for i in courses.size():
		if fini or e.etape > courses[i].fin: courses[i].fin = -9 # course finie : elle s'efface, même si les autres continuent
		if courses[i].fin < -1: reste[i] = maxf(0.0, reste[i] - dt / FONDU)
		encore = encore or reste[i] > 0.0
	if not encore: effacer(); return
	visible = not jeu.pause
	material_override.set_shader_parameter("avance", t / DESSIN); material_override.set_shader_parameter("reste", reste)

## Les courses de cette équipe sont-elles montrées ? En match, seulement si toutes les personnes devant cet écran jouent pour elle : le tracé dévoilerait le jeu de l'adversaire,
## qu'il soit l'ordinateur, en ligne ou assis à côté. Match automatique et entraînement : toujours.
func montre(team: int) -> bool:
	if jeu.s.auto: return true
	if jeu.ligne != null: return jeu.cmd.team == team
	return jeu.s.commandes.all(func(c: Commande) -> bool: return c.team == team)

func _tracer(s: Simulation, team: int) -> void:
	courses = prevoir(s, team)
	if courses.is_empty(): effacer(); return
	equipe = team; t = 0.0; reste.fill(1.0)
	_mailler(courses)

# ---------- calcul des courses
## Une course par joueur qui touche le ballon : j, le joueur ; pts, ses points au sol ; ts, l'instant de chacun, en s depuis l'annonce ; fin, la dernière étape où il court.
## Chacun court comme dans Regles._deplacer, vers le point de chaque étape. Le ballon part au bout de l'étape ; l'ordinateur, lui, le donne ou tire plus tôt si un défenseur attend sur le chemin (Simulation._porteur_combinaison).
static func prevoir(s: Simulation, team: int) -> Array[Dictionary]:
	var l: Array[Dictionary] = []; var e := s.tm[team]; var d: float = s.dir[team]
	if e.combo.is_empty(): return l
	var etapes: Array = e.combo.v[e.vi].s; var eux := PackedVector2Array(); var nous := {}; var h := 0.0
	for r in range(1, 7):
		var q := s.coeq(team, r); var o := s.p[(1 - team) * 7 + r]
		if not o.off: eux.append(Vector2(o.x, o.z))
		if q != null and etapes.any(func(x: Dictionary) -> bool: return x.by == r):
			var ou := Vector2(q.x, q.z)
			nous[r] = {j = q.id, ou = ou, v = Vector2(q.vx, q.vz), but = ou, acc = q.acc, allure = minf(6.3, q.vmax), pts = PackedVector2Array([ou]), ts = PackedFloat32Array([0.0]), garde = 0, fin = -1}
	for k in range(maxi(0, e.etape), etapes.size()):
		var x: Dictionary = etapes[k]; var avant := {}; var t0 := h; var fin := INF
		for r: int in nous:
			avant[r] = nous[r].pts.size()
			if x.mv.has(r): nous[r].but = Vector2(d * (Regles.DL - x.mv[r].x), d * x.mv[r].y)
		while h - t0 < minf(fin, 3.0):
			h += PAS
			for r: int in nous: _pas(nous[r], h)
			if fin < INF: continue
			var ou: Vector2 = nous[x.by].ou if nous.has(x.by) else Vector2.INF
			var presse: bool = s.auto and h - t0 > x.t * 0.5 and not x.get("hold", false) and (not x.has("sh") or Terrain.zone_dist(Regles.DL - d * ou.x, ou.y) < 9.6) and Array(eux).any(func(o: Vector2) -> bool: return o.distance_to(ou) < GENE)
			if h - t0 >= x.t or presse:
				fin = h - t0 + (0.10 + 0.055 * ou.distance_to(nous[x.to].ou) if nous.has(x.get("to", -1)) else 0.0) # geste de passe et vol du ballon
		for r: int in nous:
			if nous[r].pts.size() - avant[r] >= 5 or x.by == r: nous[r].garde = nous[r].pts.size(); nous[r].fin = k # un petit replacement, à la fin, n'est pas dessiné
	for c: Dictionary in nous.values():
		if (c.garde - 1) * MAILLE < COURTE: continue
		l.append({j = c.j, pts = _arrondir(c.pts.slice(0, c.garde)), ts = c.ts.slice(0, c.garde), fin = c.fin})
	return l

static func _pas(c: Dictionary, h: float) -> void:
	var voulue: Vector2 = ((c.but - c.ou) * 5.5).limit_length(c.allure)
	c.v += (voulue - c.v).limit_length((c.acc + (7.0 if voulue.length() < c.v.length() else 0.0)) * PAS); c.ou += c.v * PAS
	if c.ou.distance_to(c.pts[-1]) >= MAILLE: c.pts.append(c.ou); c.ts.append(h)

## Chaque changement de direction devient un arc ; les deux bouts ne bougent pas.
static func _arrondir(p: PackedVector2Array) -> PackedVector2Array:
	for tour in 2:
		var o := p.duplicate()
		for i in range(1, p.size() - 1):
			var n := mini(ROND, mini(i, p.size() - 1 - i)); var m := Vector2.ZERO
			for k in range(i - n, i + n + 1): m += p[k]
			o[i] = m / (2 * n + 1)
		p = o
	return p

# ---------- maillage : un seul pour toutes les courses, refait à chaque annonce
## UV : part du dessin où le point apparaît, puis distance au bord du trait (m, négative en dehors). UV2 : numéro de la course.
func _mailler(l: Array[Dictionary]) -> void:
	var s := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var tri := PackedInt32Array(); var duree := 0.01
	for c in l: duree = maxf(duree, c.ts[-1])
	for i in l.size():
		var p: PackedVector2Array = l[i].pts; var ts: PackedFloat32Array = l[i].ts; var bout := p[-1]; var n := p.size() - 1
		while n > 1 and p[n - 1].distance_to(bout) < POINTE.x: n -= 1 # la flèche remplace la fin du trait
		var sens := (bout - p[n - 1]).normalized(); var pied := bout - sens * POINTE.x; var aile := sens.orthogonal() * POINTE.y
		var rayon := POINTE.x * POINTE.y / (POINTE.y + POINTE.length()) # cercle inscrit : les trois côtés de la flèche ont leur liseré
		var b := s.size()
		for x in [[pied + aile, 0.0], [pied - aile, 0.0], [bout, 0.0], [pied + sens * rayon, rayon]]: s.append(Vector3(x[0].x, HAUT, x[0].y)); uv.append(Vector2(ts[-1] / duree, x[1]))
		tri.append_array([b, b + 1, b + 3, b + 1, b + 2, b + 3, b + 2, b, b + 3])
		var axe := p.slice(0, n); axe.append(pied + sens * 0.05)
		for m in axe.size():
			var cote := (axe[mini(m + 1, n)] - axe[maxi(m - 1, 0)]).normalized().orthogonal() * (DEMI + MARGE); b = s.size()
			for x in [[axe[m] + cote, -MARGE], [axe[m], DEMI], [axe[m] - cote, -MARGE]]: s.append(Vector3(x[0].x, HAUT, x[0].y)); uv.append(Vector2(ts[m] / duree, x[1]))
			if m > 0: tri.append_array([b - 3, b - 2, b, b - 2, b + 1, b, b - 2, b - 1, b + 1, b - 1, b + 2, b + 1])
		while uv2.size() < s.size(): uv2.append(Vector2(i, 0))
	var a := []
	a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = s; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2; a[Mesh.ARRAY_INDEX] = tri
	mesh.clear_surfaces(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
