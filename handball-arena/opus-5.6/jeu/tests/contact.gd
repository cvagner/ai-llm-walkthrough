extends Node
## Contact réel pendant les fautes : du choc au retrait des mains, celles du défenseur touchent le corps affiché de l'autre, sans vide ni traversée, en direct et au ralenti.
## godot --headless tests/contact.tscn -- hommes | femmes
## Aucune faute n'est choisie : toutes celles des premiers matchs automatiques comptent. Les distances se mesurent au maillage, pas au corps simplifié dont se sert vue/contact.gd.
const I = preload("res://vue/instantane.gd")
const DT := 1.0 / 60.0
const CHAUFFE := 40 ## images affichées avant de mesurer : la pose doit avoir pris son allure
const APRES := 45
const FAUTES := 24
var jeu: Node3D
var s: Simulation
var ko := 0
var corps: Peau     ## tronc et bras de celui qui est touché
var mains: Array[Peau] = []
var mesures := [[], []] ## en direct, au ralenti : une par faute

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

## Une partie du maillage, déformée comme à l'écran.
class Peau:
	var local: Array[PackedVector3Array] = [] ## par sommet, sa place dans le repère de chacun de ses os
	var os: Array[PackedInt32Array] = []
	var poids: Array[PackedFloat32Array] = []
	var tri: Array[PackedInt32Array] = []
	var autour: Array[PackedInt32Array] = [] ## triangles qui touchent chaque sommet
	var v := PackedVector3Array()
	var repos := PackedVector3Array()
	func _init(p: Personnage, garde: Callable, un_sur := 1) -> void:
		for m in p.sk.get_children():
			if not m is MeshInstance3D or m.skin == null: continue
			for su: int in m.mesh.get_surface_count():
				var a: Array = m.mesh.surface_get_arrays(su); var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ao: PackedInt32Array = a[Mesh.ARRAY_BONES]; var ap: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				if ao.is_empty(): continue
				var n := ao.size() / pts.size(); var rang := {}; var la := {}; var vus := 0
				for i in pts.size():
					var mieux := 0
					for j in n: if ap[i * n + j] > ap[i * n + mieux]: mieux = j
					if not garde.call(String(m.skin.get_bind_name(ao[i * n + mieux])).trim_prefix("Bip01 ")): continue
					vus += 1
					if vus % un_sur: continue
					var cle := pts[i].snappedf(0.0001) # un sommet de couture est répété : c'est le même point
					if la.has(cle): rang[i] = la[cle]; continue
					var lo := PackedVector3Array(); var lb := PackedInt32Array(); var lp := PackedFloat32Array(); var r := Vector3.ZERO
					for j in n:
						var w := ap[i * n + j]
						if w < 0.01: continue
						var b := p.sk.find_bone(m.skin.get_bind_name(ao[i * n + j])); lo.append(m.skin.get_bind_pose(ao[i * n + j]) * pts[i]); lb.append(b); lp.append(w); r += p.sk.get_bone_global_rest(b) * lo[-1] * w
					rang[i] = local.size(); la[cle] = local.size(); local.append(lo); os.append(lb); poids.append(lp); autour.append(PackedInt32Array()); repos.append(r)
				if un_sur > 1: continue
				var at: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				for i in range(0, at.size(), 3):
					if not (rang.has(at[i]) and rang.has(at[i + 1]) and rang.has(at[i + 2])): continue
					var t := PackedInt32Array([rang[at[i]], rang[at[i + 1]], rang[at[i + 2]]])
					for x in t: autour[x].append(tri.size())
					tri.append(t)
		v.resize(local.size())
	func poser(p: Personnage) -> void:
		var g := p.sk.global_transform; var t: Array[Transform3D] = []
		for b in p.sk.get_bone_count(): t.append(g * p.sk.get_bone_global_pose(b))
		for i in local.size():
			var x := Vector3.ZERO; var l := local[i]; var o := os[i]; var w := poids[i]
			for j in l.size(): x += t[o[j]] * l[j] * w[j]
			v[i] = x
	## Distance signée d'un point à cette peau (négative : dedans), en ne regardant que les sommets de la liste.
	func distance(q: Vector3, pres: PackedInt32Array) -> float:
		var k := PackedInt32Array([-1, -1, -1]); var dk := PackedFloat32Array([INF, INF, INF]) # les trois sommets les plus proches : le triangle le plus proche en touche un
		for i in pres:
			var e := v[i].distance_squared_to(q)
			if e >= dk[2]: continue
			var j := 2
			while j > 0 and e < dk[j - 1]: dk[j] = dk[j - 1]; k[j] = k[j - 1]; j -= 1
			dk[j] = e; k[j] = i
		var mieux := Vector3.INF; var n := Vector3.ZERO; var d := INF; var faits := {}
		for y in k:
			if y < 0: continue
			for i in autour[y]:
				if faits.has(i): continue
				faits[i] = true
				var a := v[tri[i][0]]; var b := v[tri[i][1]]; var c := v[tri[i][2]]; var nt := (c - a).cross(b - a).normalized(); var r := _au_plus_pres(q, a, b, c)
				var e := r.distance_to(q)
				if e < d - 0.00001: d = e; mieux = r; n = nt
				elif e < d + 0.00001: n += nt # sur une arête, les deux faces décident du côté
		return d if (q - mieux).dot(n) >= 0.0 else -d
	## Vrai si la peau entoure ce point : elle y couvre plus de la moitié du ciel. Lent, mais sûr près des coutures et des ouvertures (cou, poignets).
	func entoure(q: Vector3) -> bool:
		var somme := 0.0
		for t in tri:
			var a := v[t[0]] - q; var b := v[t[1]] - q; var c := v[t[2]] - q; var la := a.length(); var lb := b.length(); var lc := c.length()
			somme += atan2(a.dot(b.cross(c)), la * lb * lc + a.dot(b) * lc + b.dot(c) * la + c.dot(a) * lb)
		return absf(somme) > PI
	static func _au_plus_pres(q: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
		var n := (b - a).cross(c - a); var h := q - n * ((q - a).dot(n) / maxf(1e-12, n.length_squared()))
		if (b - a).cross(h - a).dot(n) >= 0.0 and (c - b).cross(h - b).dot(n) >= 0.0 and (a - c).cross(h - c).dot(n) >= 0.0: return h
		var r := Vector3.INF
		for x: Array in [[a, b], [b, c], [c, a]]:
			var y := Geometry3D.get_closest_point_to_segment(q, x[0], x[1])
			if y.distance_squared_to(q) < r.distance_squared_to(q): r = y
		return r

func _ready() -> void:
	var fem := "femmes" in OS.get_cmdline_user_args(); var qui := "femmes" if fem else "hommes"
	jeu = load("res://jeu.tscn").instantiate(); add_child(jeu); jeu.set_process(false); jeu.prechauffe = 0; jeu.camera_libre = true; jeu.duels = false; jeu.arrivee.permise = false
	jeu.equiper(fem)
	var p: Personnage = jeu.gens[1]
	corps = Peau.new(p, func(n: String) -> bool: return n == "Pelvis" or n.begins_with("Spine") or ["Clavicle", "Epaule", "UpperArm", "MiBras", "Forearm"].any(func(x: String) -> bool: return n.ends_with(x)))
	for c in ["L ", "R "]: mains.append(Peau.new(p, func(n: String) -> bool: return n.begins_with(c) and (n.contains("Hand") or n.contains("Finger")), 3))
	_silhouette(fem, qui)
	for graine in range(1, 7):
		_match(graine, fem)
		if mesures[0].size() >= FAUTES: break
	for mode in 2: _juger(mode, "%s, %s" % [["en direct", "au ralenti"][mode], qui])
	get_tree().quit(1 if ko else 0)

# ---------- le corps simplifié

## Le tronc que suivent les mains (Contact.TRONC) est bien celui du maillage.
func _silhouette(fem: bool, qui: String) -> void:
	var l: Array[float] = []; var tronc := Peau.new(jeu.gens[1], func(n: String) -> bool: return n == "Pelvis" or n.begins_with("Spine"))
	for x in tronc.repos:
		if x.y > 0.98 and x.y < 1.34 and absf(x.x) < 0.20: l.append(Vector2(x.x, x.z + 0.01).length() - Contact._rayon(1 if fem else 0, x.y, atan2(x.x, x.z + 0.01)))
	l.sort(); var n := l.size()
	noter("Contact : les mains suivent la vraie silhouette, %s" % qui, n > 60 and absf(l[n / 2]) < 0.012 and l[int(n * 0.05)] > -0.04 and l[int(n * 0.95)] < 0.04, "%d points du tronc à %.1f cm du maillage (médiane), de %.1f à %.1f pour neuf sur dix" % [n, l[n / 2] * 100.0, l[int(n * 0.05)] * 100.0, l[int(n * 0.95)] * 100.0])

# ---------- les fautes

func _match(graine: int, fem: bool) -> void:
	s = Simulation.new(); s.commandes.assign([jeu.cmd]); s.def_sys = [graine % 3, graine % 3]; s.feminin = fem; s.creer_joueurs(); s.placer_equipes()
	jeu.s = s; jeu.jouer(true, 300.0, graine, fem)
	var film: Array[PackedFloat32Array] = [I.prendre(s)]; var att: Array[Dictionary] = []; var base := 0
	while s.t < 240.0 and s.phase != Regles.Phase.FIN and mesures[0].size() < FAUTES:
		s.pas(); s.sons.clear(); film.append(I.prendre(s))
		for o: Joueur in s.p: if o.ge_t > 0.0 and o.ge_t < DT * 1.5 and o.ge_f >= Chocs.FORT: att.append({g = graine, t = s.t, o = o.id, v = o.ge_v, ge = o.ge, k = base + film.size() - 1})
		if not att.is_empty() and base + film.size() - 1 > att[0].k + APRES + 2: _montrer(film, att[0].k - base, att.pop_front())
		if film.size() > 400 and att.is_empty(): base += film.size() - 120; film = film.slice(film.size() - 120)

func _montrer(film: Array[PackedFloat32Array], k: int, e: Dictionary) -> void:
	if k < CHAUFFE + 2: return
	jeu.rejeu = {}; jeu.film = film; jeu.acc = DT; var m := {e = e, dist = [], vif = 0.0}; var av := []
	for j in range(-CHAUFFE, APRES):
		jeu.avant = film[k + j - 1]; jeu.apres = film[k + j]; jeu._afficher(DT); _relever(e, j, m, av)
	mesures[0].append(m)
	Contact.annoncer(film, k) # ce que fait le jeu en enregistrant le film du ralenti
	m = {e = e, dist = [], vif = 0.0}; av = []
	jeu.rejeu = {i = k - 36.0, fin = k + APRES, faute = k, v = e.v, o = e.o, vu = 0.0, cote = false, place = Vector2(0, 1)}
	for j in 12: jeu._afficher(DT)
	while jeu.rejeu.i < k + APRES - 1.0: jeu.rejeu.i += DT * 60.0 * RalentiFaute.vitesse(jeu.rejeu); jeu._afficher(DT); _relever(e, jeu.rejeu.i - k, m, av)
	jeu.rejeu = {}; mesures[1].append(m)

## j : images depuis le choc. Distance des deux mains au corps tant qu'il le tient, et à-coups des poignets par rapport aux épaules, de l'approche au retrait.
func _relever(e: Dictionary, j: float, m: Dictionary, av: Array) -> void:
	var o: Personnage = jeu.gens[e.o]; var g := o.sk.global_transform; var ici := []
	for c in ["L ", "R "]: ici.append(g * o.sk.get_bone_global_pose(o.b[c + "Hand"]).origin - g * o.sk.get_bone_global_pose(o.b["Spine2"]).origin)
	av.append(ici)
	if av.size() > 3: av.pop_front()
	if av.size() == 3 and j > -14.0: for c in 2: m.vif = maxf(m.vif, (av[2][c] - 2.0 * av[1][c] + av[0][c]).length())
	if j < 2.0 or j > 14.5: return
	corps.poser(jeu.gens[e.v]); var d := INF; var fond := []
	for i in 2:
		mains[i].poser(o); var boite := AABB(mains[i].v[0], Vector3.ZERO); var pres := PackedInt32Array(); var moi := INF
		for x in mains[i].v: boite = boite.expand(x)
		var c := boite.get_center(); var loin := INF
		for x in corps.v: loin = minf(loin, x.distance_to(c))
		var b := boite.grow(loin + boite.size.length() * 0.5) # rien de plus proche n'est oublié, pour aucun point de la main
		for x in corps.v.size(): if b.has_point(corps.v[x]): pres.append(x)
		var dedans := []
		for x in mains[i].v:
			var y := corps.distance(x, pres)
			if y < 0.0 and y > -0.13: dedans.append([y, x]) # plus profond, il serait ressorti de l'autre côté
			else: moi = minf(moi, absf(y))
		dedans.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for x: Array in dedans:
			if x[0] > -0.012 or corps.entoure(x[1]): moi = x[0]; break
			moi = minf(moi, -x[0])
		d = minf(d, moi); fond.append(maxf(0.0, -moi))
	m.dist.append([d, fond])

func _juger(mode: int, ou: String) -> void:
	var duree: Array[float] = []; var vides: Array[float] = []; var fonds: Array[float] = []; var vifs: Array[float] = []; var gestes := [0, 0, 0, 0]
	for m: Dictionary in mesures[mode]:
		var n := 0; var l: Array[float] = []
		for x: Array in m.dist: l.append(maxf(0.0, x[0])); n += 1 if x[0] < 0.015 else 0; fonds.append_array(x[1])
		l.sort(); vides.append(l[l.size() / 2]); duree.append(100.0 * n / l.size()); vifs.append(m.vif); gestes[m.e.ge] += 1
	duree.sort(); vides.sort(); fonds.sort(); vifs.sort()
	var k := vides.size(); var quoi := "%d fautes (%d poussées, %d tirages, %d ceintures)" % [k, gestes[1], gestes[2], gestes[3]]
	var dix := func(l: Array[float]) -> float: return l[int((l.size() - 1) * 0.9)]
	var trop := 100.0 * fonds.filter(func(x: float) -> bool: return x > 0.03).size() / fonds.size()
	noter("Faute : les mains touchent vraiment l'autre, %s" % ou, k >= 16 and vides[k / 2] < [0.025, 0.010][mode] and dix.call(vides) < [0.30, 0.08][mode], "%s ; vide entre la main la plus proche et le corps : %.1f cm (médiane), %.1f (9e décile), %.1f au pire" % [quoi, vides[k / 2] * 100.0, dix.call(vides) * 100.0, vides[-1] * 100.0])
	noter("Faute : elles restent au contact pendant la poussée, %s" % ou, duree[k / 2] > [40.0, 70.0][mode], "%.0f %% du temps (médiane), %.0f %% pour neuf fautes sur dix" % [duree[k / 2], duree[int((k - 1) * 0.1)]])
	noter("Faute : elles n'entrent pas dans le corps, %s" % ou, trop < [18.0, 14.0][mode] and fonds[-1] < 0.15, "%.1f %% des mains à plus de 3 cm, %.1f cm au pire" % [trop, fonds[-1] * 100.0])
	noter("Faute : ni saut ni vibration des mains, de l'approche au retrait, %s" % ou, vifs[k / 2] < [0.13, 0.09][mode] and dix.call(vifs) < [0.26, 0.20][mode], "écart au mouvement régulier, d'une image à l'autre : %.1f cm (médiane), %.1f (9e décile), %.1f au pire" % [vifs[k / 2] * 100.0, dix.call(vifs) * 100.0, vifs[-1] * 100.0])
