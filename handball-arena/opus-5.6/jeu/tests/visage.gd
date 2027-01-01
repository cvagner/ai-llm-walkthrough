extends Node
## Visages : la bonne expression au bon moment, sans saut ni unisson, rejouée à l'identique, coupée de loin et en « Très légère », sans effet sur le match.
## godot --headless tests/visage.tscn
const I = preload("res://vue/instantane.gd")
const DT := 1.0 / 60.0
var jeu: Node3D
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Visage : %s | affichage | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func ouvrir(graine: int, femmes := false) -> void:
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false); jeu.prechauffe = 0
	jeu._regler_qualite(jeu.NORMALE); jeu.jouer(true, 300.0, graine, femmes); jeu.pause = false; jeu.camera_libre = true
func fermer() -> void:
	jeu.queue_free(); await get_tree().process_frame; await get_tree().process_frame
## Tous les visages de près : la caméra est loin, mais son champ est très serré.
func viser(champ := 9.0) -> void:
	jeu.cam.position = Vector3(0, 12, 34); jeu.cam.fov = champ; jeu.cam.look_at(Vector3(0, 1, 0))
func poser(f: PackedFloat32Array, g: PackedFloat32Array, dt := DT) -> void:
	for i in I.JOUEURS: jeu.gens[i].maj(f, g, i * I.N, 1.0, dt, Vector3(g[I.BALLON], g[I.BALLON + 1], g[I.BALLON + 2]))

func _ready() -> void:
	Engine.max_fps = 0
	for femmes in [false, true]: await _paupieres(femmes)
	await _clignements()
	for graine in [11, 21]: await _match(graine)
	_bilan()
	await _coupures()
	await get_tree().create_timer(0.3).timeout # le mixeur rend ses flux un peu après l'arrêt
	get_tree().quit(1 if ko else 0)

## Sur chaque tête, la paupière du haut rejoint celle du bas au milieu de l'œil, sans jamais entrer dans le globe.
func _paupieres(femmes: bool) -> void:
	ouvrir(11, femmes); viser()
	var tetes: Array = Personnage.TETES_F if femmes else Personnage.TETES; var globe := 0.91 if femmes else 1.0 # leurs yeux sont plus petits : 16 mm de rayon contre 17,7
	var mal := []; var vus := 0; var couvre := []
	for m in tetes.size():
		var qui: int = jeu.TETES.find(m); var g: Personnage = jeu.gens[qui]; var nom: String = tetes[m]
		var me: Mesh = load(Personnage.DOS + "tete_%s.res" % nom); var peau: Skin = load(Personnage.DOS + "tete_%s_peau.res" % nom)
		var a := me.surface_get_arrays(0); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var os: PackedInt32Array = a[Mesh.ARRAY_BONES]; var po: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]; var n := os.size() / v.size()
		var l := []
		for i in peau.get_bind_count(): l.append(g.sk.find_bone(peau.get_bind_name(i)))
		var haut: int = g.sk.find_bone("Bip01 LEyeBlinkTop"); var dessous: int = g.sk.find_bone("Bip01 LEyeBlinkBottom"); var tete: int = g.sk.find_bone("Bip01 Head"); var centre := g.sk.get_bone_global_rest(g.sk.find_bone("Bip01 LEye")).origin
		var bord := []; var bord_bas := [] # sommets du bord de chaque paupière, à la surface du globe
		for i in v.size():
			var p := Vector3.ZERO; var w := 0.0; var w2 := 0.0
			for k in n:
				var b: int = l[os[i * n + k]]
				p += g.sk.get_bone_global_rest(b) * peau.get_bind_pose(os[i * n + k]) * v[i] * po[i * n + k]
				if b == haut: w = po[i * n + k]
				elif b == dessous: w2 = po[i * n + k]
			if p.distance_to(centre) < 0.0178 * globe or absf(p.x - centre.x) > 0.005: continue
			if w > 0.5: bord.append(i)
			elif w2 > (0.25 if femmes else 0.28): bord_bas.append(i)
		if bord.is_empty() or bord_bas.is_empty(): mal.append("%s : bord introuvable" % nom)
		for clos in [0.5, 1.0]:
			var bas := 1.0; var monte := -1.0
			g.visage.impose = {"clin": clos}
			g.maj(jeu.apres, jeu.apres, qui * I.N, 1.0, DT, Vector3.ZERO)
			var inv: Transform3D = (g.sk.get_bone_global_pose(tete) * g.sk.get_bone_global_rest(tete).affine_inverse()).affine_inverse() # tête redressée
			for i: int in bord + bord_bas:
				var p := Vector3.ZERO
				for k in n: p += inv * g.sk.get_bone_global_pose(l[os[i * n + k]]) * peau.get_bind_pose(os[i * n + k]) * v[i] * po[i * n + k]
				vus += 1
				if i in bord: bas = minf(bas, p.y - centre.y)
				else: monte = maxf(monte, p.y - centre.y)
				if p.distance_to(centre) < 0.0176 * globe: mal.append("%s à %.1f : %.1f mm du centre" % [nom, clos, p.distance_to(centre) * 1000.0])
			if clos == 1.0: couvre.append(snappedf((monte - bas) * 1000.0, 0.1))
	noter("la paupière couvre l'œil sans le traverser, sur les dix têtes%s" % (" de femmes" if femmes else ""), mal.is_empty() and vus > 100 and couvre.size() == 10 and couvre.min() >= 0.0, "%d points ; elle recouvre le bord du bas de %.1f à %.1f mm" % [vus, couvre.min(), couvre.max()] if mal.is_empty() else str(mal.slice(0, 4)))
	await fermer()

## Dix minutes de clignements, seize personnes.
func _clignements() -> void:
	ouvrir(11)
	var ecarts := []; var ensemble := 0; var pire := 0; var moyennes := []
	var avant := []; avant.resize(16); avant.fill(0.0); var dernier := []; dernier.resize(16); dernier.fill(-1.0); var nb := []; nb.resize(16); nb.fill(0)
	for k in 600 * 60:
		var t := k * DT; var clos := 0
		for i in 16:
			var c: float = jeu.gens[i].visage.cligner(t)
			if c > 0.5:
				clos += 1
				if avant[i] <= 0.5:
					if dernier[i] >= 0.0: ecarts.append(t - dernier[i])
					dernier[i] = t; nb[i] += 1
			avant[i] = c
		pire = maxi(pire, clos)
		if clos >= 4: ensemble += 1
	for i in 16: moyennes.append(600.0 / nb[i])
	var longs := ecarts.filter(func(e): return e > 0.6)
	noter("clignements irréguliers, toutes les deux à six secondes, parfois doubles", longs.min() > 0.7 and longs.max() < 9.0 and longs.max() > 2.5 * longs.min() and ecarts.size() - longs.size() > 50, "%d clignements, de %.1f à %.1f s, %d doubles" % [ecarts.size(), longs.min(), longs.max(), ecarts.size() - longs.size()])
	noter("chacun a son rythme, jamais toute l'équipe ensemble", pire <= 5 and ensemble * DT < 3.0 and moyennes.max() - moyennes.min() > 0.8, "au plus %d à la fois, un clignement toutes les %.1f à %.1f s" % [pire, moyennes.min(), moyennes.max()])
	await fermer()

var buts := []; var pris := []; var tirs := []; var chutes := []; var cris := []; var sifflets := []; var semblables := []; var jumeaux := []; var regards := []; var gardes := []
var saut := 0.0; var saut_ou := ""; var tourne := 0.0; var rejoues := 0; var differents := 0
## Un match de démonstration, tous les visages montrés ; relève ce que chacun exprime quand il se passe quelque chose, puis rejoue la fin du film.
func _match(graine: int) -> void:
	ouvrir(graine); viser()
	var s: Simulation = jeu.s; var n := s.ev.size(); var attendus := []; var film := []; var vu := []; var os := {}; var avant: PackedFloat32Array = jeu.apres
	while s.t < 120.0:
		s.pas(); s.sons.clear()
		var g := I.prendre(s); poser(avant, g)
		if s.t > 105.0:
			if film.is_empty(): film.append(avant)
			film.append(g); vu.append(jeu.gens.map(func(x): return x.visage.forces.duplicate()))
		avant = g
		for e in s.ev.slice(n):
			if e.c == "but": attendus.append([s.t + 0.75, e.a, (1 - e.team) * 7])
		n = s.ev.size()
		for x: Array in attendus.duplicate():
			if s.t < x[0]: continue
			attendus.erase(x)
			buts.append(humeur(x[1], ["joie", "crie_sa_joie"])); pris.append(humeur(x[2], ["peine", "rage", "souffle"]))
			for e in 2: # dans chaque équipe : écart moyen entre deux visages, et les deux plus proches
				var pire := 1e9; var somme := 0.0
				for i in 7:
					for j in i: var d := distance(e * 7 + i, e * 7 + j); pire = minf(pire, d); somme += d / 21.0
				semblables.append(somme); jumeaux.append(pire)
		for i in 16: _relever(s, g, i, os)
	# le ralenti relit les mêmes instantanés
	for k in range(1, film.size()):
		poser(film[k - 1], film[k])
		for i in 16:
			rejoues += 1
			if jeu.gens[i].visage.forces != vu[k - 1][i]: differents += 1
	# une chute de chaque sorte, provoquée
	for i in [graine % 5 + 1, graine % 5 + 8]:
		var q := s.p[i]; q.act = 0; q.y = 0.0; q.ch_t = DT; q.ch_f = Chocs.VIOLENT; q.ch_d = Vector2.from_angle(q.yaw + (0.0 if i < 7 else PI)); q.ch_g = Chocs.POUSSE
		Chocs._tomber(s, q); var fort := 0.0
		for k in 90:
			s.pas(); s.sons.clear(); var g := I.prendre(s); poser(avant, g); avant = g; fort = maxf(fort, humeur(i, ["douleur"]))
		chutes.append(fort)
	await fermer()
func _relever(s: Simulation, g: PackedFloat32Array, i: int, os: Dictionary) -> void:
	var q := s.p[i]; var v: Visage = jeu.gens[i].visage; var sk: Skeleton3D = jeu.gens[i].sk
	if q.act == Joueur.TIR and absf(q.at / q.ad - 0.45) < 0.5 * DT / q.ad: tirs.append(maxf(humeur(i, ["effort", "expire"]), v.forces.douleur))
	if q.crie > 0.9 and q.crie > 1.3 - 1.5 * DT: cris.append(0.0)
	if q.crie > 0.45 and not cris.is_empty(): cris[-1] = maxf(cris[-1], v.dose[Visage.OUVRE])
	if q.arbitre and q.sig > 0 and absf(g[I.SIFFLE] - 0.15) < 0.5 * DT: sifflets.append(v.forces.siffle)
	if q.role == 0 and not q.arbitre and q.veille > 0.95 and q.pt == 0.0 and q.ch_t == 0.0 and g[I.FAIT_T] > 5.0: gardes.append(v.forces.guette)
	if fmod(s.t, 0.5) < DT and absf(v.yeux.x) < 0.3 and absf(v.yeux.y) < 0.25: # l'axe de l'œil passe-t-il par le point fixé ?
		var o: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 LEye")); var c := i * I.N
		var vers := Vector3(g[c + I.R_X], g[c + I.R_Y], g[c + I.R_Z]) - o.origin
		var tete: Vector3 = sk.global_transform.basis * (sk.get_bone_global_pose(sk.find_bone("Bip01 Head")).basis * (v._droite.inverse() * Vector3(0, 0, 1)))
		if vers.length() > 1.5 and tete.angle_to(vers) < 0.9: regards.append(rad_to_deg(o.basis.x.normalized().angle_to(vers.normalized())))
	for b in v._os:
		var p: Vector3 = sk.get_bone_pose_position(b); var cle := i * 100 + b
		if os.has(cle) and p.distance_to(os[cle]) > saut: saut = p.distance_to(os[cle]); saut_ou = "%s, joueur %d à %.2f s" % [sk.get_bone_name(b), i, s.t]
		os[cle] = p
	if os.has(-i - 1): tourne = maxf(tourne, rad_to_deg(v.yeux.distance_to(os[-i - 1])))
	os[-i - 1] = v.yeux
func humeur(i: int, noms: Array) -> float:
	var t := 0.0
	for n in noms: t += jeu.gens[i].visage.forces.get(n, 0.0)
	return t
func distance(i: int, j: int) -> float:
	var t := 0.0
	for m in Visage.NB: t += absf(jeu.gens[i].visage.dose[m] - jeu.gens[j].visage.dose[m])
	return t

func _bilan() -> void:
	buts.sort(); pris.sort(); tirs.sort(); regards.sort(); gardes.sort(); semblables.sort()
	noter("le buteur montre sa joie 0,75 s après son but", buts.size() >= 3 and buts[0] > 0.5, "%d buts, au moins %.2f" % [buts.size(), buts[0]])
	noter("le gardien battu est déçu", pris.size() >= 3 and pris[0] > 0.4, "au moins %.2f" % pris[0])
	noter("l'effort se lit pendant le tir", tirs.size() >= 6 and tirs[tirs.size() / 10] > 0.4, "%d tirs, %.2f en médiane" % [tirs.size(), tirs[tirs.size() / 2]])
	noter("la douleur se lit sur celui qui tombe", not chutes.is_empty() and chutes.min() > 0.5, "%d chutes : %s" % [chutes.size(), chutes.map(func(x): return snappedf(x, 0.01))])
	noter("le meneur ouvre la bouche quand il annonce", cris.size() >= 3 and cris.min() > 0.35, "%d annonces, ouverture d'au moins %.2f" % [cris.size(), cris.min()])
	noter("l'arbitre gonfle les joues quand il siffle", sifflets.size() >= 5 and sifflets.min() > 0.6, "%d coups de sifflet" % sifflets.size())
	noter("le gardien en garde se concentre", gardes.size() > 200 and gardes[gardes.size() / 2] > 0.6, "%.2f en médiane" % gardes[gardes.size() / 2])
	noter("les yeux visent le point que fixe le joueur", regards.size() > 500 and regards[regards.size() / 2] < 4.0 and regards[regards.size() * 9 / 10] < 12.0, "écart médian de %.1f degrés, %.1f au neuvième décile, %d relevés" % [regards[regards.size() / 2], regards[regards.size() * 9 / 10], regards.size()])
	noter("aucun saut d'une image à l'autre", saut < 0.0028 and tourne < 11.0, "au plus %.1f mm (%s), yeux %.0f degrés" % [saut * 1000.0, saut_ou, tourne])
	noter("après un but, chacun réagit à sa façon", semblables[0] > 0.75 and jumeaux.min() > 0.1, "écart moyen d'au moins %.2f entre coéquipiers, %.2f entre les deux plus proches" % [semblables[0], jumeaux.min()])
	noter("un ralenti montre exactement les mêmes expressions", differents == 0 and rejoues > 8000, "%d visages comparés" % rejoues)

## De loin, derrière la caméra ou en « Très légère » : visage au repos, tous les os à leur place ; le match est le même avec et sans visages.
func _coupures() -> void:
	var traces := []; var repos := []; var montres := []
	for cas in 3: # de près, de loin, puis « Très légère »
		ouvrir(11); var s: Simulation = jeu.s
		if cas == 2: jeu._regler_qualite(jeu.TRES_LEGERE)
		viser(9.0 if cas != 1 else 40.0)
		var trace := []; var n := 0
		for k in 60 * 40:
			jeu._avancer(DT); jeu._afficher(DT)
			for g in jeu.gens: if g.visage.part > 0.0: n += 1
			if k % 60 == 0: trace.append(hash([var_to_bytes(s.p.map(func(q): return [q.x, q.y, q.z, q.yaw, q.act, q.at])), s.alea.state, s.t, s.score]))
		traces.append(trace); montres.append(n); repos.append(au_repos())
		if cas == 0: # puis la caméra s'éloigne
			viser(40.0); poser(jeu.apres, jeu.apres); noter("la caméra s'éloigne : le visage revient au repos", not repos[0] and au_repos())
			jeu.cam.fov = 9.0; jeu.cam.look_at(Vector3(0, 12, 60)); poser(jeu.apres, jeu.apres); noter("rien n'est calculé derrière la caméra", jeu.gens.all(func(g): return g.visage.part == 0.0))
		jeu._regler_qualite(jeu.NORMALE)
		if cas == 2: viser(); poser(jeu.apres, jeu.apres); noter("les expressions reviennent quand on quitte « Très légère »", jeu.gens.all(func(g): return g.visage.part > 0.0))
		await fermer()
	noter("aucune expression de loin ni en « Très légère »", montres[0] > 10000 and montres[1] == 0 and montres[2] == 0 and repos[1] and repos[2], "visages calculés : %s" % [montres])
	noter("le match est le même avec et sans expressions", traces[0] == traces[1] and traces[1] == traces[2] and traces[0].size() == 40, "40 relevés sur 40 s")
func au_repos() -> bool:
	return jeu.gens.all(func(g: Personnage): return range(7, 35).all(func(i): return g.sk.get_bone_pose(i).is_equal_approx(g.sk.get_bone_rest(i))))
