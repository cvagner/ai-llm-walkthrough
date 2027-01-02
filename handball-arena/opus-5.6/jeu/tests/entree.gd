extends Node
## Entrée des équipes avant le match (vue/entree.gd). godot --headless res://tests/entree.tscn -- <plan | hommes | femmes | bras_h | bras_f | jeu | abreger | ligne>
const I = preload("res://vue/instantane.gd")
const Autre = preload("res://tests/ligne.gd")
const Personne = preload("res://tests/personne.gd")
const Volumes = preload("res://tests/volumes.gd")
const DT := 1.0 / 60.0
var jeu: Node3D
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Entrée : %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); var quoi := a[0] if a.size() > 0 else "plan"
	Engine.max_fps = 0
	match quoi:
		"plan": _plan()
		"hommes", "femmes": _corps(quoi == "femmes")
		"bras_h", "bras_f": _bras(quoi == "bras_f")
		"jeu": await _jeu()
		"abreger": await _abreger()
		"ligne": await _ligne()
	await get_tree().create_timer(0.3).timeout # le mixeur rend ses flux un peu après l'arrêt
	get_tree().quit(1 if ko else 0)
func ouvrir() -> Node3D:
	var j: Node3D = load("res://jeu.tscn").instantiate(); add_child(j); j.set_process(false)
	for i in 10: j._image(DT) # préchauffage
	return j
func prevu(g: int, femmes: bool) -> EntreeEquipes.Plan:
	jeu.equiper(femmes); var s := Simulation.new(); s.feminin = femmes; s.creer_joueurs(); s.debuter(g, 300.0)
	return EntreeEquipes.prevoir(s, g, jeu.gens)

# ---------- ce qui est prévu, sur douze matchs d'hommes et douze de femmes
func _plan() -> void:
	jeu = ouvrir()
	var rang := 0.0; var ordre := true; var un_par_un := INF; var chez_soi := INF; var proches := INF; var qui := ""; var court := INF; var long := 0.0
	var acc := 0.0; var vif := 0.0; var saut := 0.0; var bout := 0.0; var bout_cap := 0.0; var tapes := 0; var manque := 0; var identiques := true; var salut := INF; var vus := {}
	var ensemble := 0; var paires := 0; var irregulier := 0.0; var serre := INF; var allures := Vector2(INF, 0.0) # le rythme de chacun au croisement
	for g in range(1, 13):
		for f in [false, true]:
			var p := prevu(g, f); court = minf(court, p.duree()); long = maxf(long, p.duree())
			var n0 := int((p.j.salut + 0.85) / DT)
			for e in 2:
				var avant := -1.0
				for k in 7:
					var i: int = e * 7 + EntreeEquipes.FILE[k]; var la := Vector2((-1.0 if e == 0 else 1.0) * (EntreeEquipes.TETE + k * EntreeEquipes.ECART), EntreeEquipes.RANG_Z)
					rang = maxf(rang, p.place(i, n0).distance_to(la))
					var n := 0
					while p.place(i, n).distance_to(la) > 0.3: n += 1
					if avant >= 0.0: un_par_un = minf(un_par_un, n * DT - avant); ordre = ordre and n * DT > avant
					avant = n * DT
			for i in 16:
				for n in p.n:
					var ou := p.place(i, n)
					if i < 14 and n * DT < p.j.croise: chez_soi = minf(chez_soi, ou.x * (-1.0 if i < 7 else 1.0))
					if n == 0: continue
					vif = maxf(vif, (ou - p.place(i, n - 1)).length() / DT)
					if n >= 8: acc = maxf(acc, (ou - 2.0 * p.place(i, n - 4) + p.place(i, n - 8)).length() / (16.0 * DT * DT)) # d'un quinzième de seconde au suivant
					saut = maxf(saut, absf(angle_difference(p.cap[i][n - 1], p.cap[i][n])) / DT)
				var o := i * I.N; var z := EntreeEquipes.photo(p, p.n - 2)
				bout = maxf(bout, Vector2(z[o] - p.fin[o], z[o + I.Z] - p.fin[o + I.Z]).length()); bout_cap = maxf(bout_cap, absf(angle_difference(z[o + I.CAP], p.fin[o + I.CAP])))
				for j in range(i + 1, 16):
					for n in range(0, p.n, 2):
						var d := p.place(i, n).distance_to(p.place(j, n))
						if d < proches: proches = d; qui = "%d et %d à %.1f s" % [i, j, n * DT]
			for i in 14:
				tapes += p.tapes[i].size(); var l: Array = p.tapes[i].map(func(x: EntreeEquipes.Tape) -> int: return x.vers); l.sort()
				manque += int(l != range(14).filter(func(x: int) -> bool: return x != i))
				salut = minf(salut, p.saluts[i].c - p.saluts[i].a)
				vus["%d %d" % [p.saluts[i].ga, p.saluts[i].gb]] = true
			var quand := [] # les 49 tapes du croisement
			for i in 14:
				var l: Array = p.tapes[i].filter(func(x: EntreeEquipes.Tape) -> bool: return x.vers / 7 != i / 7).map(func(x: EntreeEquipes.Tape) -> float: return x.t)
				var moy: float = (l[6] - l[0]) / 6.0; var ec := 0.0; var a := roundi(l[0] / DT); var b := roundi(l[6] / DT); var chemin := 0.0
				for q in 6: ec += pow(l[q + 1] - l[q] - moy, 2.0) / 6.0; serre = minf(serre, l[q + 1] - l[q])
				for n in range(a, b): chemin += p.place(i, n + 1).distance_to(p.place(i, n))
				irregulier += sqrt(ec) / moy / 14.0 / 24.0; chemin /= (b - a) * DT; allures = Vector2(minf(allures.x, chemin), maxf(allures.y, chemin))
				if i < 7: quand.append_array(l)
			for x: float in quand: paires += 1; ensemble += int(quand.filter(func(y: float) -> bool: return absf(x - y) < 0.034).size() > 2)
			identiques = identiques and EntreeEquipes.photo(p, p.n - 1) == p.fin and prevu(g, f).x == p.x
	noter("le premier arrivé est au plus près de la ligne médiane, les suivants derrière lui, un par un", ordre and un_par_un > 0.3 and rang < 0.01, "au moins %.2f s entre deux arrivées ; écart au rang %.1f cm au plus" % [un_par_un, rang * 100.0])
	noter("chaque équipe reste dans sa moitié jusqu'au croisement", chez_soi > 0.4, "jamais à moins de %.2f m de la ligne médiane" % chez_soi)
	noter("chacun tape dans la main de ses six coéquipiers et de ses sept adversaires", manque == 0, "%d tapes prévues, comptées des deux côtés" % tapes)
	noter("personne ne se frôle", proches > 0.65, "au plus près : %.2f m d'axe en axe (%s)" % [proches, qui])
	noter("ni départ ni arrêt net", acc < 9.0 and saut < 5.5 and vif < 6.0, "accélération %.1f m/s², rotation %.1f rad/s, vitesse %.1f m/s au plus" % [acc, saut, vif])
	noter("places finales : celles de l'engagement, sans saut", identiques and bout < 0.005 and bout_cap < 0.02, "dernier pas à %.1f mm et %.2f° du premier du match" % [bout * 1000.0, rad_to_deg(bout_cap)])
	noter("au croisement, chacun va à son rythme", ensemble < 0.25 * paires and irregulier > 0.11 and serre > 0.18 and allures.y - allures.x > 0.3, "%.0f %% des tapes tombent à trois paires ou plus en même temps ; entre deux tapes, l'attente d'une même personne varie de %.0f %% et dure au moins %.2f s ; en moyenne, du plus lent au plus pressé : %.2f à %.2f m/s" % [100.0 * ensemble / paires, 100.0 * irregulier, serre, allures.x, allures.y])
	# le poing ou la paume, sur deux cents matchs
	var part := Vector2(1.0, 0.0); var serie := 0; var pareils := true; var constants := 0
	for g in 200:
		var p := EntreeEquipes.Plan.new(); EntreeEquipes._choisir(p, fposmod(g * 97.31, 97.0)); var total := 0
		for i in 14:
			var moi := 0
			for o in 14: if o != i: moi += int(p.poings[i][o]); pareils = pareils and p.poings[i][o] == p.poings[o][i]
			total += moi; constants += int(moi == 0 or moi == 13)
			for e in 2: # dans l'ordre où il les rencontre
				var n := 0; var avant := -1; var k := EntreeEquipes.FILE.find(i % 7)
				for l in 7:
					var o: int = e * 7 + EntreeEquipes.FILE[l]
					if o == i or e == i / 7 and l == k + 1: n = 0; avant = -1 # ceux qu'il longe, puis ceux qui le longent
					if o == i: continue
					n = n + 1 if int(p.poings[i][o]) == avant else 1; avant = int(p.poings[i][o]); serie = maxi(serie, n)
		part = Vector2(minf(part.x, total / 182.0), maxf(part.y, total / 182.0))
	noter("les deux mêmes font toujours le même geste, moitié poing moitié paume, sans longue série", pareils and part.x > 0.4 and part.y < 0.6 and serie <= 3, "de %.0f à %.0f %% de poings selon le match, au plus %d fois de suite le même, sur 200 matchs" % [part.x * 100.0, part.y * 100.0, serie])
	noter("entre 15 et 21 secondes", court > 15.0 and long < 21.0, "de %.1f à %.1f s ; salut de %.1f s au moins ; %d suites de gestes différentes" % [court, long, salut, vus.size()])

# ---------- ce qu'on voit, mesuré sur les squelettes
func os(p: Personnage, n: String) -> Vector3:
	return p.sk.global_transform * p.sk.get_bone_global_pose(p.b[n]).origin
## Ce qui touche, lu sur les os : le creux de la paume, ou le devant des phalanges du poing fermé.
func contact(p: Personnage, c: String, poing: bool) -> Vector3:
	if not poing: return paume(p, c)
	var m := Vector3.ZERO; var f := p.sk.global_transform
	for d in 4: for x: String in ["Finger%d" % (d + 1), "Finger%d1" % (d + 1)]: m += f * p.sk.get_bone_global_pose(p._os_i(c + x)).origin * 0.125
	return m + (f.basis * p.sk.get_bone_global_pose(p.b[c + "Hand"]).basis.x).normalized() * 0.012
func paume(p: Personnage, c: String) -> Vector3:
	return p.sk.global_transform * p.sk.get_bone_global_pose(p.b[c + "Hand"]) * p.touchers(c)[0]
## Têtes, mains et pieds des seize.
func membres() -> Array:
	var l := []
	for p: Personnage in jeu.gens: for n: String in ["Head", "L Hand", "R Hand", "L Foot", "R Foot"]: l.append(os(p, n))
	return l
func au_tronc(x: Vector3, bas: Vector3, haut: Vector3) -> float:
	return x.distance_to(Geometry3D.get_closest_point_to_segment(x, bas, haut))
func _corps(femmes: bool) -> void:
	jeu = ouvrir(); jeu.arrivee.permise = true; jeu.arrivee.imposee = true
	var genre := "femmes" if femmes else "hommes"; var r := {}; var regards := 0; var regards_n := 0
	var axe := 0.0; var axe_qui := ""; var arriere := 0.0; var bras := 0; var coudes := 0; var sauts := 0; var pire := 0.0; var autre := INF; var autre_qui := ""; var soi := INF; var soi_qui := ""
	var mains := 0; var vives := 0; var vif := 0.0; var vif_qui := ""; var cache := 0
	var poses := 0; var glisse := 0; var somme := 0.0; var bouge := 0.0; var cam := 0.0; var coupes := 0; var joint := 0.0
	for g in [1, 2, 3]:
		if g == 3: jeu._regler_qualite(0) # image très légère
		jeu.jouer(false, 300.0, g, femmes)
		var e: EntreeEquipes = jeu.arrivee; var p := e.plan; var vu: Array = []; var tapes := []
		for i in 16: vu.append({pieds = [], coudes = []})
		for i in 14: for x: EntreeEquipes.Tape in p.tapes[i]: if i < x.vers: tapes.append({t = x.t, i = i, o = x.vers, c = "R " if x.droite else "L ", poing = x.poing, d = INF})
		var c0: Vector3 = jeu.cam.position; var prise := -1; var corps := []; var poignets := {}
		while e.tourne():
			jeu._image(DT)
			if not e.tourne(): # l'image où le match reprend la main
				joint = maxf(joint, jeu.cam.position.distance_to(c0))
				var l := membres()
				for i in l.size(): bouge = maxf(bouge, l[i].distance_to(corps[i]))
				break
			corps = membres()
			var k := int(e.t / DT); var dc: Vector3 = jeu.cam.position - c0
			if e._plan_vu != prise: coupes += 1; prise = e._plan_vu
			else: cam = maxf(cam, dc.length() / DT)
			c0 = jeu.cam.position
			for x in tapes:
				if absf(x.t - e.t) > 0.05: continue
				x.d = minf(x.d, contact(jeu.gens[x.i], x.c, x.poing).distance_to(contact(jeu.gens[x.o], x.c, x.poing)))
				if absf(x.t - e.t) < DT * 0.51:
					_geste(x)
					for y in [[x.i, x.o], [x.o, x.i]]: # le visage est tourné vers l'autre
						var q: Personnage = jeu.gens[y[0]]; var vers: Vector3 = jeu.gens[y[1]].position - q.position
						var face: Vector3 = (q.sk.global_transform * q.sk.get_bone_global_pose(q.b["Head"])).basis * (q.sk.get_bone_global_rest(q.b["Head"]).basis.inverse() * Vector3(0, 0, 1))
						regards_n += 1; regards += int(Vector2(face.x, face.z).angle_to(Vector2(vers.x, vers.z)) < deg_to_rad(60.0) and Vector2(face.x, face.z).angle_to(Vector2(vers.x, vers.z)) > -deg_to_rad(60.0))
			for i in 16:
				var q: Personnage = jeu.gens[i]; var d: Dictionary = vu[i]; var v := Vector2(jeu.apres[i * I.N + I.VX], jeu.apres[i * I.N + I.VZ])
				var pieds := _pieds(q, d, v.length(), jeu.apres[i * I.N + I.ACTION] != 0.0)
				for l: float in (pieds if g < 3 else []): poses += 1; somme += l; glisse += int(l > 0.6)
				d.coudes.append([q.to_local(os(q, "L Forearm")), q.to_local(os(q, "R Forearm"))])
				if d.coudes.size() > 3: d.coudes.pop_front()
				if d.coudes.size() == 3:
					for c in 2:
						var a: float = ((d.coudes[2][c] - d.coudes[1][c]) - (d.coudes[1][c] - d.coudes[0][c])).length(); coudes += 1; sauts += int(a > 0.10); pire = maxf(pire, a)
				if i > 13: continue
				var pris := false; var loin: bool = not p.tapes[i].any(func(x: EntreeEquipes.Tape) -> bool: return absf(x.t - e.t) < 0.2); var saluant: bool = e.t > p.saluts[i].a - 0.1 and e.t < p.saluts[i].c + 0.5
				for c: String in ["L ", "R "]: # la main vue de son propre corps, et entre la caméra et son visage
					var m := os(q, c + "Hand"); var la: Vector3 = q.to_local(m) * q.scale; var cle := c + str(i)
					if poignets.has(cle) and q.accueil.has(c) and not saluant:
						var al: float = la.distance_to(poignets[cle]) / DT; mains += 1; vives += int(al > 4.5)
						if al > vif: vif = al; vif_qui = "%s%d à %.2f s, graine %d" % [c, i, e.t, g]
					poignets[cle] = la
					if not q.accueil.has(c) or saluant or not loin: continue
					var bout: Vector3 = m + (q.sk.global_transform.basis * q.sk.get_bone_global_pose(q.b[c + "Hand"]).basis.x).normalized() * 0.15
					for l: Array in [[os(q, c + "Forearm"), m], [m, bout]]:
						var z := Geometry3D.get_closest_points_between_segments(jeu.cam.global_position, os(q, "Head") + Vector3(0, 0.07, 0), l[0], l[1]); pris = pris or z[0].distance_to(z[1]) < 0.10
				cache += int(pris and jeu.cam.is_position_in_frustum(q.tete()))
				var buste: Quaternion = q.sk.get_bone_global_pose(q.b["Spine2"]).basis.get_rotation_quaternion() * q.droit["Spine2"].inverse(); var devant := buste * Vector3(0, 0, 1); var cap := Quaternion(Vector3.UP, atan2(devant.x, devant.z)) # penché en freinant, il peut lever la main à la verticale
				for c: String in q.accueil:
					if q.accueil[c][0] < 0.5: continue
					var h: Transform3D = q.sk.get_bone_global_pose(q.b[c + "UpperArm"]); var a := q.sk.get_bone_global_pose(q.b[c + "Forearm"]).origin; var av := (q.sk.get_bone_global_pose(q.b[c + "Hand"]).origin - a).normalized()
					bras += 1; arriere = minf(arriere, (cap.inverse() * av).z)
					if rad_to_deg((a - h.origin).angle_to(av)) > 15.0:
						var v2: Vector3 = h.basis.get_rotation_quaternion().inverse() * av; var x := rad_to_deg(absf(Vector2(v2.y, v2.z).angle_to(Vector2(-0.995, 0.105 if c == "L " else -0.105))))
						if x > axe: axe = x; axe_qui = "%s%d à %.2f s, graine %d, part %.2f, pli %.0f°" % [c, i, e.t, g, q.accueil[c][0], rad_to_deg((a - h.origin).angle_to(av))]
					var main := paume(q, c); var coude := os(q, c + "Forearm"); var milieu := coude.lerp(os(q, c + "Hand"), 0.6)
					for j in 16:
						var z: Personnage = jeu.gens[j]
						if Vector2(z.position.x - q.position.x, z.position.z - q.position.z).length() > 1.4: continue
						var bas := os(z, "Pelvis"); var haut := os(z, "Neck")
						for x: Vector3 in ([main, milieu] if j == i else [main, milieu, coude]):
							var l := au_tronc(x, bas, haut)
							if j == i: if l < soi: soi = l; soi_qui = "%d à %.2f s, graine %d" % [i, e.t, g]
							if j != i: if l < autre: autre = l; autre_qui = "%d sur %d à %.2f s, graine %d" % [i, j, e.t, g]
		for x in tapes:
			var n := ("poing, " if x.poing else "paume, ") + ("rang" if (x.i < 7) == (x.o < 7) else "croisement")
			if not r.has(n): r[n] = {d = [], face = [], poignet = [], coude = [], haut = [], tete = []}
			for z: String in r[n]: r[n][z].append_array(x[z] if x[z] is Array else [x[z]])
	var tous := func(quoi: String, sorte: String) -> Array: # toutes les mesures d'une sorte de geste, rangées
		var l := []
		for n: String in r: if n.begins_with(sorte): l.append_array(r[n][quoi])
		l.sort(); return l
	var bilan := []; var total := 0
	for n: String in ["poing, rang", "poing, croisement", "paume, rang", "paume, croisement"]: r[n].d.sort(); total += r[n].d.size(); bilan.append("%s : %d, médiane %.1f cm, pire %.1f" % [n, r[n].d.size(), r[n].d[r[n].d.size() / 2] * 100.0, r[n].d[-1] * 100.0])
	noter("%s, les mains se touchent à chaque fois" % genre, total == 273 and maxf(tous.call("d", "poing")[-1], tous.call("d", "paume")[-1]) < 0.04, " ; ".join(bilan))
	var pf: Array = tous.call("face", "poing"); var pp: Array = tous.call("poignet", "poing"); var ph: Array = tous.call("haut", "poing"); var pc: Array = tous.call("coude", "poing")
	noter("%s, le poing : fermé, poignet droit, phalanges contre phalanges, à hauteur de poitrine" % genre, pf[pf.size() / 2] < 25.0 and pf[-1] < 50.0 and pp[-1] < 20.0 and ph[0] > 1.05 and ph[-1] < 1.45, "vus de dessus, les deux poings dans le même axe à %.0f° près (médiane), %.0f° au pire ; poignet plié de %.0f° au plus ; de %.2f à %.2f m du sol ; coude de %.0f à %.0f°" % [pf[pf.size() / 2], pf[-1], pp[-1], ph[0], ph[-1], pc[0], pc[-1]])
	var of: Array = tous.call("face", "paume"); var oh: Array = tous.call("haut", "paume"); var ot: Array = tous.call("tete", "paume"); var oc: Array = tous.call("coude", "paume")
	noter("%s, la paume : bras levé, à plat l'une contre l'autre, vers le haut de la tête du plus petit, coude jamais bloqué" % genre, of[-1] < 12.0 and ot[0] > -0.02 and ot[-1] < 0.45 and oc[-1] < 162.0 and oc[oc.size() / 2] > 105.0, "à plat à %.0f° près au pire ; de %.2f à %.2f m du sol, soit %.0f à %.0f cm au-dessus du centre de la tête du plus petit ; coude à %.0f° (médiane), %.0f à %.0f°" % [of[-1], oh[0], oh[-1], ot[0] * 100.0, ot[-1] * 100.0, oc[oc.size() / 2], oc[0], oc[-1]])
	noter("%s, d'un geste à l'autre la main reste fluide" % genre, mains > 5000 and vif < 7.5 and vives < 0.004 * mains, "%d images, %d au-delà de 4,5 m/s, %.1f m/s au plus (%s)" % [mains, vives, vif, vif_qui])
	noter("%s, celui qui attend garde le visage dégagé" % genre, cache < 45, "sa main ou son avant-bras entre la caméra et son visage, à plus de 0,2 s d'une tape : %.2f s en tout sur trois entrées" % (cache * DT))
	noter("%s, on regarde celui dont on tape la main" % genre, regards > 0.95 * regards_n, "%d visages sur %d tournés à moins de 60°" % [regards, regards_n])
	noter("%s, coudes pliés dans leur axe, avant-bras jamais en arrière" % genre, bras > 5000 and axe < 5.0 and arriere > -0.05, "%d bras ; %.1f° de l'axe (%s), %.2f vers l'arrière au pire" % [bras, axe, axe_qui, arriere])
	noter("%s, aucun bras dans un corps" % genre, autre > 0.20 and soi > 0.12, "de l'axe du tronc : %.0f cm chez un autre (%s), %.0f cm chez soi (%s)" % [autre * 100.0, autre_qui, soi * 100.0, soi_qui])
	noter("%s, les coudes ne sautent pas" % genre, sauts < 0.0035 * coudes, "%d images, %d à-coups de plus de 10 cm, pire %.0f cm" % [coudes, sauts, pire * 100.0])
	noter("%s, les pieds ne glissent pas (hors image très légère, où rien ne les retient)" % genre, poses > 5000 and glisse < 0.14 * poses and somme / poses < 0.35, "%d appuis, %.1f %% à plus de 0,6 m/s, %.2f m/s en moyenne" % [poses, 100.0 * glisse / maxi(1, poses), somme / maxi(1, poses)])
	noter("%s, le match commence sans saut d'image" % genre, bouge < 0.03, "têtes, mains et pieds : %.1f cm au plus entre la dernière image de l'entrée et la première du match" % (bouge * 100.0))
	noter("%s, la caméra revient d'un seul mouvement" % genre, coupes == 15 and joint < 0.02 and cam < 16.0, "%d plans pour trois entrées, %.1f m/s au plus, %.1f mm d'écart quand le match commence" % [coupes, cam, joint * 1000.0])
## Rien ne passe au travers : bras, mains, têtes et troncs de deux personnes différentes, avec les épaisseurs du maillage, à chaque image de six entrées.
## Seules les deux mains qui se tapent peuvent se recouvrir, le temps du contact : la peau s'y écrase.
func _bras(femmes: bool) -> void:
	jeu = ouvrir(); jeu.arrivee.permise = true; jeu.arrivee.imposee = true; var genre := "femmes" if femmes else "hommes"
	var vues := 0; var cas := 0; var pire := 0.0; var pire_qui := "rien"; var mains := 0.0; var mains_qui := ""; var long := 0; var plan := -INF; var plan_qui := ""
	for g in range(1, 7):
		jeu.jouer(false, 300.0, g, femmes)
		var e: EntreeEquipes = jeu.arrivee; var p := e.plan; var vol := []; var tapes := []; var colle := {}
		for q: Personnage in jeu.gens: vol.append(Volumes.new(q))
		for i in 14: for x: EntreeEquipes.Tape in p.tapes[i]: if i < x.vers: tapes.append([x.t, i, x.vers, int(x.droite)])
		while e.tourne():
			jeu._image(DT)
			if not e.tourne(): break
			vues += 1
			for x: Array in Volumes.fouiller(vol, tapes, e.t, 0.07):
				var qui := "%d et %d, %s et %s, à %.2f s, graine %d" % [x[0], x[1], x[2], x[3], e.t, g]
				if x[5]: # les deux mains qui se tapent
					var cle := "%d %d" % [x[0], x[1]] if x[4] > 0.005 else ""; colle[cle] = colle.get(cle, 0) + 1
					if cle != "": long = maxi(long, colle[cle])
					if x[4] > mains: mains = x[4]; mains_qui = qui
				else:
					cas += int(x[4] > 0.006)
					if x[4] > pire: pire = x[4]; pire_qui = qui
			for x in tapes: # au croisement, un plan vertical sépare les deux files : seules les mains l'atteignent
				if (x[1] < 7) == (x[2] < 7) or absf(x[0] - e.t) > 0.14: continue
				for i: int in [x[1], x[2]]:
					var v: RefCounted = vol[i]
					for l: Array in (v.bras[1] as Array).slice(0, Volumes.MAIN): for b: int in l:
						var d: float = ((v.ou[b] as Vector3).z - EntreeEquipes.AXE) * (1.0 if i < 7 else -1.0) + v.rayon(b)
						if d > plan: plan = d; plan_qui = "%d à %.2f s, graine %d" % [i, e.t, g]
	noter("%s, rien ne passe au travers : ni bras, ni main, ni tête de deux personnes" % genre, vues > 7000 and cas == 0, "%d images de six entrées ; au pire %.1f cm (%s)" % [vues, pire * 100.0, pire_qui])
	noter("%s, seules les mains qui se tapent se touchent, à peine et un instant" % genre, mains > 0.002 and mains <= 0.0165 and long <= 5, "%.1f cm au plus (%s), %d images de suite au plus à plus de 5 mm" % [mains * 100.0, mains_qui, long])
	noter("%s, au croisement chacun garde son bras de son côté" % genre, plan < 0.01, "avant-bras, coude et bras : %.1f cm au-delà du plan entre les deux files au pire (%s)" % [plan * 100.0, plan_qui])
## Les deux bras au moment du contact : angles en degrés, hauteurs en mètres.
func _geste(x: Dictionary) -> void:
	var sens := []; x.poignet = []; x.coude = []; x.haut = 0.0; var tetes := []
	for i: int in [x.i, x.o]:
		var q: Personnage = jeu.gens[i]; var h: Transform3D = q.sk.global_transform * q.sk.get_bone_global_pose(q.b[x.c + "Hand"]); var a := os(q, x.c + "Forearm"); var b := os(q, x.c + "UpperArm")
		sens.append((h.basis.x if x.poing else h.basis.y * q.sens[x.c]).normalized()); x.poignet.append(rad_to_deg((h.origin - a).angle_to(h.basis.x))); x.coude.append(180.0 - rad_to_deg((a - b).angle_to(h.origin - a)))
		x.haut += contact(q, x.c, x.poing).y * 0.5; tetes.append(q.tete().y)
	if x.poing: for k in 2: sens[k].y = 0.0 # l'avant-bras monte un peu vers le poing : c'est vu de dessus que les deux se font face
	x.face = rad_to_deg(sens[0].angle_to(-sens[1])); x.tete = x.haut - minf(tetes[0], tetes[1])
## Comme tests/mouvements.gd : vitesse au sol du plus lent, talon ou avant-pied, de chaque pied posé trois images de suite.
func _pieds(p: Personnage, e: Dictionary, vitesse: float, geste: bool) -> Array:
	var x := []; var res := []; var l: Array = e.pieds
	for n: String in ["L Foot", "R Foot"]:
		var g := p.sk.global_transform * p.sk.get_bone_global_pose(p.b[n]); var r := p.sk.get_bone_global_rest(p.b[n]).basis.inverse()
		x.append(g * (r * Vector3(0.0, -0.10, 0.13))); x.append(g * (r * Vector3(0.0, -0.10, -0.072)))
	if geste: l.clear(); return res
	l.append(x)
	if l.size() > 3: l.pop_front()
	if l.size() < 3 or vitesse < 0.5: return res
	for c in 2:
		var lent := INF
		for k in [2 * c, 2 * c + 1]:
			if maxf(l[0][k].y, maxf(l[1][k].y, l[2][k].y)) > 0.02: continue
			for j in 2: lent = minf(lent, Vector2(l[j + 1][k].x - l[j][k].x, l[j + 1][k].z - l[j][k].z).length() / DT)
		if lent < 9.0: res.append(lent)
	return res

# ---------- dans le jeu
func images(n := 1) -> void:
	for i in n: await get_tree().process_frame
func appui(e: InputEvent, bas: bool) -> void:
	if e is InputEventJoypadMotion: e.axis_value = 1.0 if bas else 0.0
	else: e.pressed = bas
	Input.parse_input_event(e.duplicate()); Input.flush_buffered_events()
func touche(k: Key) -> InputEventKey:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; return e
func bouton(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new(); e.button_index = b; return e
## Joue `n` pas avec une personne simulée et garde tout ce qui s'affiche.
func film(n: int) -> Array:
	var per := Personne.new(5); var c := Commande.new(); var l := []; var s: Simulation = jeu.s
	c.team = 0; c.aide = true
	for k in n:
		c.joueur = jeu.cmd.joueur; per.jouer(s, c); var m: Commande = jeu.cmd
		m.mx = c.mx; m.mz = c.mz; m.passe = c.passe; m.tir = c.tir; m.feinte = c.feinte; m.aide = true; m.vise_auto = true
		s.pas(); s.sons.clear(); l.append(I.prendre(s))
	return l
## Une revanche garde des traces du match précédent (foulées, arbitres) : pour comparer deux matchs, il les faut neufs tous les deux.
func neuf() -> void:
	jeu.s = Simulation.new(); jeu.cmd = Commande.new()
func _jeu() -> void:
	jeu = ouvrir(); var e: EntreeEquipes = jeu.arrivee; await images(2)
	# quand
	jeu.jouer(false, 300.0); var script: bool = e.tourne()
	e.permise = true; jeu.jouer(false, 300.0, 5); var graine: bool = e.tourne(); jeu._image(DT)
	noter("un script ou une graine imposée ont le match tout de suite", not script and not graine and jeu.s.t > 0.0)
	var premiers := true; var suivants := 0; var public_ := 0; var barres := true
	for auto: bool in [false, true]:
		e.premier = true # comme à l'ouverture du jeu
		jeu.entrainer("tir", Gestes.SUSPENSION); premiers = premiers and not e.tourne() and e.premier and jeu.gens.all(func(g: Personnage) -> bool: return g.accueil.is_empty())
		jeu.jouer(auto, 300.0); premiers = premiers and e.tourne() and not jeu.real.tourne(); jeu._image(DT)
		barres = barres and not jeu.ui.bords[0].barre.visible
		while e.tourne(): jeu._image(DT); barres = barres and (jeu.ui.bords[0].barre.visible == (not e.tourne() and not auto))
		for i in 60:
			if i % 2 == 0: jeu.jouer(i % 4 == 0, 300.0)
			else: jeu.rejouer()
			suivants += int(e.tourne()); public_ += int(jeu.real.tourne())
	noter("au premier match depuis l'ouverture du jeu, joué ou d'exhibition, même après un entraînement", premiers)
	noter("ni aux suivants ni aux revanches, où la caméra passe de nouveau sur le public", suivants == 0 and public_ > 0, "120 lancements, aucune entrée, %d passages sur le public" % public_)
	noter("la barre du bas est masquée pendant l'entrée et revient avec le match", barres)
	e.imposee = true; jeu.jouer(true, 12.0, 3); e._fin = true; jeu._image(DT); var mt := false
	for k in 60 * 90:
		jeu._avancer(DT); jeu.rejeu = {}; mt = mt or e.tourne()
		if jeu.s.half == 1 and jeu.s.phase == Regles.Phase.JEU: break
	noter("pas à la mi-temps", jeu.s.half == 1 and not mt)
	# le match n'en sait rien
	var pareils := true; var sans_saut := true; var compares := 0
	for g in [5, 11]:
		neuf(); e.imposee = false; jeu.jouer(false, 300.0, g); var sans := film(60 * 40)
		neuf(); e.imposee = true; jeu.jouer(false, 300.0, g); var debut := I.prendre(jeu.s); var hasard: int = jeu.s.alea.state
		while e.tourne(): jeu._image(DT)
		sans_saut = sans_saut and jeu.avant == debut; pareils = pareils and jeu.s.t == 0.0 and I.prendre(jeu.s) == debut and jeu.s.alea.state == hasard
		var avec := film(60 * 40); compares += avec.size(); pareils = pareils and avec == sans
	noter("match identique pas à pas avec et sans entrée", pareils and sans_saut, "%d pas comparés, une personne aux commandes" % compares)
	# un entraînement, ou un match avant une partie en ligne, laisse des traces : bras, foulées, arbitres
	var raccord := 0.0
	for g in 3:
		e.imposee = false
		if g == 0: jeu.entrainer("tir", Gestes.SUSPENSION)
		else: jeu.jouer(true, 300.0, 40 + g)
		for i in 1500 + 431 * g: jeu._image(DT)
		e.imposee = true; jeu.jouer(false, 300.0, 60 + g, g == 1); var corps := []
		while e.tourne(): corps = membres(); jeu._image(DT)
		var l := membres()
		for i in l.size(): raccord = maxf(raccord, l[i].distance_to(corps[i]))
	noter("après un entraînement ou un autre match : pas de saut d'image non plus", raccord < 0.03, "3 essais, %.1f cm au plus" % (raccord * 100.0))
func _abreger() -> void:
	jeu = ouvrir(); var e: EntreeEquipes = jeu.arrivee; await images(2); e.permise = true; e.imposee = true
	var gachette := InputEventJoypadMotion.new(); gachette.axis = JOY_AXIS_TRIGGER_RIGHT
	var souris := InputEventMouseButton.new(); souris.button_index = MOUSE_BUTTON_LEFT
	var appuis := {"J, le tir" = touche(KEY_J), "Espace, la passe" = touche(KEY_SPACE), "Échap, la pause" = touche(KEY_ESCAPE), "C, la caméra" = touche(KEY_C), "3, un geste de tir" = touche(KEY_3), "D, une direction" = touche(KEY_D), "manette A" = bouton(JOY_BUTTON_A), "manette X" = bouton(JOY_BUTTON_X), "manette Start" = bouton(JOY_BUTTON_START), "gâchette" = gachette, "souris" = souris}
	var rates := []; var n := 0
	for nom: String in appuis:
		for quand in [0.5, 1.0 + 1.7 * n, 19.6]:
			n += 1; jeu.jouer(false, 300.0, 7); var geste: int = jeu.geste; var vue: int = jeu.vue
			while e.t < fmod(quand - 0.5, 19.2) + 0.5: jeu._image(DT)
			appui(appuis[nom], true); jeu._image(DT); await images()
			var s: Simulation = jeu.s; var net: bool = not e.tourne() and s.t == 0.0 and jeu.apres == I.prendre(s) and not jeu.pause and jeu.cam.position.distance_to(jeu.c_pos) < 0.001 and jeu.gens.all(func(g: Personnage) -> bool: return g.accueil.is_empty() and g.visage.impose.is_empty())
			for k in 20: # l'appui est encore tenu
				jeu._image(DT); await images(); net = net and not jeu.cmd.tir and not jeu.cmd.passe and not jeu.cmd.feinte and not jeu.cmd.dribble and jeu.cmd.mx == 0.0
			appui(appuis[nom], false); jeu._image(DT); await images()
			appui(touche(KEY_J), true); jeu._image(DT); net = net and jeu.cmd.tir and s.t > 0.0; appui(touche(KEY_J), false); jeu._image(DT); await images()
			if not net or jeu.geste != geste or jeu.vue != vue or jeu.pause: rates.append("%s à %.1f s" % [nom, quand])
	noter("n'importe quel appui l'abrège, à tout moment, et ne commande rien dans le match", rates.is_empty(), "%d essais, %d appuis différents %s" % [n, appuis.size(), rates])
	jeu.jouer(false, 300.0, 7); jeu._image(DT); appui(touche(KEY_SPACE), true); jeu._image(DT); appui(touche(KEY_SPACE), false)
	var garde: bool = e.tourne(); var niveau: int = jeu.son.niveau
	while e.t < 1.0: jeu._image(DT)
	await images(); appui(touche(KEY_N), true); jeu._image(DT); appui(touche(KEY_N), false); await images()
	noter("l'appui qui a lancé le match ne l'abrège pas, couper le son non plus", garde and e.tourne() and jeu.son.niveau != niveau); jeu.son.niveau = niveau
	# pause d'elle-même (téléphone tourné, appel), puis menu
	jeu.basculer_pause(); var t: float = e.t
	for i in 30: jeu._image(DT)
	var figee: bool = e.t == t and jeu.pause; jeu.basculer_pause(); jeu._image(DT); figee = figee and e.tourne() and e.t > t
	jeu.basculer_pause(); jeu.quitter(); jeu._image(DT)
	noter("une pause la suspend, quitter y met fin", figee and not e.tourne())
	# au doigt
	jeu.passer_au_tactile(true); jeu.jouer(false, 300.0, 7); var caches: bool = not jeu.tactile._dirige()
	for i in 60: jeu._image(DT)
	var ok := true
	for ou: Vector2 in [jeu.tactile.centre("tir"), jeu.tactile.centre_pause(), Vector2(200, 400)]:
		jeu.jouer(false, 300.0, 7)
		for i in 60: jeu._image(DT)
		var d := InputEventScreenTouch.new(); d.position = ou; d.index = 0; d.pressed = true; jeu.tactile._input(d); e._input(d); await images(); jeu._image(DT)
		ok = ok and not e.tourne() and not jeu.pause and jeu.tactile.doigts.is_empty() and jeu.tactile._dirige()
		for i in 5: jeu._image(DT); ok = ok and not jeu.cmd.tir
		d.pressed = false; jeu.tactile._input(d)
	noter("au doigt : commandes masquées, un toucher l'abrège sans rien commander", caches and ok)
	jeu.passer_au_tactile(false)

# ---------- deux appareils : deux jeux entiers reliés
## Le salon sans la page web : ce que chacun retient d'une invitation.
class SalonMuet extends Salon:
	func _ouvrir(_invitation: String) -> void: pass
	func _montrer(_o: Dictionary) -> void: pass
	func _dire(_t: String, _alerte := false) -> void: pass
const SDP := "v=0\r\na=ice-ufrag:0cJ9\r\na=ice-pwd:en2m91+uDKBYAstV1S7V1y1x\r\na=fingerprint:sha-256 FA:D4:0D:A9:E5:FC:F2:B6:19:EA:5A:F0:11:FA:19:08:80:F7:8C:4E:E8:C2:B4:31:1B:EF:52:26:A8:4C:A7:55\r\n"
func _ligne() -> void:
	var l := [ouvrir(), ouvrir()]; var n := 0
	# [nom, abrégée à, par qui, premier match de celui qui invite, de l'autre]
	for cas: Array in [["premier match des deux, allée à son terme", -1.0, 0, true, true], ["premier match de l'hôte seul, abrégée par lui", 6.0, 0, true, false], ["premier match des deux, abrégée par l'invité", 13.0, 1, true, true], ["premier match de l'hôte seul, abrégée tout de suite par l'invité", 0.4, 1, true, false], ["premier match de l'invité seul : pas d'entrée", -1.0, 0, false, true], ["ni l'un ni l'autre : pas d'entrée", -1.0, 0, false, false]]:
		n += 1; var a := Autre.Bout.new(); var b := Autre.Bout.new(); a.autre = b; b.autre = a
		var p := []; var salons := [SalonMuet.new(), SalonMuet.new()]
		for i in 2: l[i].quitter(); l[i].arrivee.permise = true; l[i].arrivee.premier = cas[3 + i]; salons[i].jeu = l[i]
		l[0].mode = n % 2; salons[0].creer(false, 300.0, true, 2); salons[1]._rejoindre(CodePartie.coder(true, SDP, ["candidate:1 1 udp 2113937151 203.0.113.7 45191 typ host"], salons[0].reglages))
		for i in 2:
			var lent := FilLent.new([a, b][i], 60.0, 10.0, 0.02); lent.alea.seed = n * 10 + i; p.append(PartieEnLigne.new(null, lent, i, salons[i].reglages)); salons[i].free()
			l[i].commencer_ligne(p[i])
		var voulue: bool = cas[3]; var memes: bool = p[0].reglages == p[1].reglages and l[0].arrivee.tourne() == voulue and l[1].arrivee.tourne() == voulue and not l[0].arrivee.premier and not l[1].arrivee.premier
		if voulue and memes: memes = l[0].arrivee.plan.x == l[1].arrivee.plan.x and l[0].arrivee.plan.cap == l[1].arrivee.plan.cap and l[0].arrivee.plan.poings == l[1].arrivee.plan.poings
		var fin := [-1.0, -1.0]; var messages := []; var t0 := Time.get_ticks_msec(); var tard := Time.get_ticks_usec()
		while Time.get_ticks_msec() - t0 < 60000:
			await get_tree().process_frame
			var dt := minf((Time.get_ticks_usec() - tard) / 1.0e6, 0.1); tard = Time.get_ticks_usec(); var t := (Time.get_ticks_msec() - t0) / 1000.0
			if cas[1] > 0.0 and t > cas[1] and l[cas[2]].arrivee.tourne(): l[cas[2]].arrivee._fin = true
			for i in 2:
				p[i].fil.horloge = Time.get_ticks_usec() / 1000.0; l[i]._image(dt)
				if fin[i] < 0.0 and not l[i].arrivee.tourne(): fin[i] = t
				var m: String = l[i].ui.l_attente.text if l[i].ui.p_attente.visible else l[i].ui.page if l[i].pause else ""
				if m != "" and not messages.has(m): messages.append(m)
			if mini(p[0].k, p[1].k) > 480: break
		var communs: Array = p[0]._empreintes.keys().filter(func(x: int) -> bool: return p[1]._empreintes.has(x))
		var d := absf(fin[0] - fin[1])
		noter("deux appareils, %s" % cas[0], memes and communs.size() >= 7 and communs.all(func(x: int) -> bool: return p[0]._empreintes[x] == p[1]._empreintes[x]) and p[0].ecart < 0 and p[1].ecart < 0 and messages.is_empty() and d < 0.35,
			"même chose des deux côtés : %s ; match commencé à %.2f et %.2f s ; %d empreintes égales sur %d pas ; messages : %s" % ["oui" if memes else "non", fin[0], fin[1], communs.size(), mini(p[0].k, p[1].k), messages])
	# la revanche : même partie, match suivant
	var encore := 0
	for i in 2:
		var q := PartieEnLigne.new(null, FilLent.new(Autre.Bout.new(), 0.0, 0.0, 0.0), i, {ensemble = false, duree = 300.0, duels = true, defense = 2, graine = 7, feminin = false, entree = true})
		q.manche = 1; l[i].arrivee.premier = true; l[i].commencer_ligne(q); encore += int(l[i].arrivee.tourne())
	noter("deux appareils, revanche : pas d'entrée", encore == 0)
