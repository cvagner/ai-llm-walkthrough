extends Node
## Gestes mesurés sur le squelette affiché : appuis fixes, corps au-dessus du sol, sens du poignet. godot --headless tests/gestes.tscn
var jeu: Node3D
var ko := 0

func noter(nom: String, regle: String, ok: bool, detail: String) -> void:
	print("| %s | %s | %s | %s |" % [nom, regle, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

func os(p: Personnage, nom: String) -> Transform3D:
	return p.sk.global_transform * p.sk.get_bone_global_pose(p.b[nom])

func avancer() -> void:
	var t: float = jeu.s.t
	for essai in 5: # un pas de simulation exactement, même dans le ralenti qui suit un but
		if jeu.s.t == t: jeu._avancer(1.0 / 60.0)
	jeu.acc = 0.0; jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(1.0 / 60.0)

func _ready() -> void:
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false)
	_duels(); _plongeon(); _poignet(); _arme(); _fouette(); _sept_metres(); _coudes(); _manches()
	get_tree().quit(1 if ko else 0)

## Un pied posé ne bouge plus ; le ballon tenu reste dans la main.
func _duels() -> void:
	for type in Duels.PIVOT:
		jeu.s.alea.seed = 3; jeu.entrainer("duel", type)
		var pose := {}; var glisse := 0.0; var quand := 0.0; var main := 0.0; var n := 0
		for k in 100:
			avancer()
			var q: Joueur = jeu.s.p[3]
			if q.act != Joueur.DUEL: continue
			var p: Personnage = jeu.gens[3]
			var td: float = q.at - 1.0 / 60.0 # l'écran montre le pas précédent
			n += 1
			for i in 2:
				var x := Duels.pied(type, i if q.du_m > 0.0 else 1 - i, td)
				if x[4] < 1.0 or x[1] > 0.0 or td < 0.2:
					pose.erase(i); continue
				var o := os(p, ("L " if i == 0 else "R ") + "Toe0").origin
				var cle := Vector2(x[0], x[2])
				if not pose.has(i) or pose[i][1] != cle: pose[i] = [o, cle]; continue
				var e: float = Vector2(o.x - pose[i][0].x, o.z - pose[i][0].z).length()
				if e > glisse: glisse = e; quand = td
			var l: Array = Duels.LISTE[type].ballon
			if td > 0.15 and jeu.s.b.etat == Regles.B_TENU and (l.is_empty() or td < l[0] - 0.02 or td > l[2] + 0.05):
				var f := INF
				for c in ["L ", "R "]: f = minf(f, os(p, c + "Finger2").origin.distance_to(jeu.ballon.position))
				main = maxf(main, f)
		noter("Appuis fixes et ballon en main : " + Duels.LISTE[type].nom, "affichage", n > 30 and glisse < 0.05 and main < 0.20, "pied posé déplacé de %.1f cm au plus (à %.2f s), ballon à %.0f cm au plus de la base des doigts" % [glisse * 100, quand, main * 100])

## Tir du pivot : le corps se couche, les mains touchent les premières, rien ne traverse le sol.
func _plongeon() -> void:
	jeu.s.alea.seed = 3; jeu.entrainer("tir", Gestes.PLONGEANT)
	# au repos, l'os de la pointe du pied est à 2 mm du sol : 1 cm de tolérance
	var bas := INF; var quoi := ""; var couche := 0.0; var t_main := -1.0; var t_corps := -1.0; var t := 0.0
	for k in 260:
		avancer()
		var q: Joueur = jeu.s.p[6]
		if not (q.act == Joueur.TIR and q.shot == Gestes.PLONGEANT or q.act == Joueur.RELEVE):
			if t > 0.0: break
			continue
		t += 1.0 / 60.0
		var p: Personnage = jeu.gens[6]
		for nom in ["Pelvis", "Spine1", "Head", "L Hand", "R Hand", "L Finger2", "R Finger2", "L Calf", "R Calf", "L Foot", "R Foot", "L Toe0", "R Toe0"]:
			if not p.b.has(nom): continue
			var y := os(p, nom).origin.y
			if y < bas: bas = y; quoi = nom
			if nom.ends_with("Hand") and y < 0.12 and t > 0.3 and t_main < 0.0: t_main = t
			if nom == "Pelvis" and y < 0.24 and t_corps < 0.0: t_corps = t
		var tronc := os(p, "Neck").origin - os(p, "Pelvis").origin
		couche = maxf(couche, rad_to_deg(tronc.angle_to(Vector3.UP)))
	noter("Tir du pivot : réception sur les mains, puis la poitrine", "demande", couche > 70.0 and t_main > 0.0 and t_corps >= t_main and bas > -0.01, "buste incliné de %.0f°, mains au sol à %.2f s, bassin à %.2f s, os le plus bas %.1f cm (%s)" % [couche, t_main, t_corps, bas * 100, quoi])

## Roucoulette : au lâcher, la main tourne autour de l'avant-bras dans le sens de l'effet du ballon.
func _poignet() -> void:
	jeu.s.alea.seed = 3; jeu.entrainer("tir", Gestes.ROUCOULETTE)
	var rel := Gestes.TIRS[Gestes.ROUCOULETTE].rel; var prec := Quaternion.IDENTITY; var suivi := false; var som := 0.0; var effet := 0.0; var fin := Vector3.ZERO
	for k in 240:
		avancer()
		var q: Joueur = jeu.s.p[1]
		if q.act != Joueur.TIR or q.shot != Gestes.ROUCOULETTE: suivi = false; continue
		var p: Personnage = jeu.gens[1]
		var c := "L " if q.lefty else "R "
		var h := os(p, c + "Hand"); var r := h.basis.get_rotation_quaternion(); var x := q.at / q.ad
		if suivi and x > rel * 0.7 and x < rel * 1.25:
			var dq := r * prec.inverse()
			som += wrapf(2.0 * atan2(Vector3(dq.x, dq.y, dq.z).dot((h.origin - os(p, c + "Forearm").origin).normalized()), dq.w), -PI, PI)
			var paume: Vector3 = h.basis.y.normalized() * p.sens[c]
			fin = p.global_transform.basis.orthonormalized().inverse() * paume
			if q.lefty: fin.x = -fin.x
		if q.released and effet == 0.0: effet = jeu.s.b.w.dot(Vector3(jeu.s.b.vx, 0, jeu.s.b.vz).normalized())
		suivi = true; prec = r
	noter("Roucoulette : le poignet tourne dans le sens de l'effet", "demande", som * effet > 0.0 and absf(som) > deg_to_rad(90.0) and fin.y < -0.5, "main tournée de %.0f° autour de l'avant-bras, effet du ballon %.0f rad/s, paume finale vers le sol (%.2f)" % [rad_to_deg(som), effet, fin.y])

## Direction de la paume du bras fort dans le repère du joueur : x vers l'extérieur, z vers l'avant.
func _paume(p: Personnage, q: Joueur) -> Vector3:
	var c := "L " if q.lefty else "R "
	var v: Vector3 = p.global_transform.basis.orthonormalized().inverse() * (os(p, c + "Hand").basis.y.normalized() * p.sens[c])
	return Vector3(v.x if q.lefty else -v.x, v.y, v.z)

## Tir classique : à l'armé le ballon regarde derrière, au lâcher la main est face au but. Entre les deux, la paume passe par l'extérieur :
## le poignet d'un droitier s'arme dans le sens horaire vu de dessus, celui d'un gaucher dans l'autre.
func _arme() -> void:
	var l: Array[String] = []; var ok := true
	for g in [Gestes.APPUI, Gestes.SUSPENSION, Gestes.AILIER, Gestes.SEPT_M]:
		jeu.s.alea.seed = 3; jeu.entrainer("tir", g)
		var rel := Gestes.TIRS[g].rel; var arme := 1.0; var lache := -1.0; var avant := {}; var cote := 1.0; var tours := 0
		for k in 420:
			avancer()
			for q: Joueur in jeu.s.p:
				if q.act != Joueur.TIR or q.shot != g or q.fe_k > 0.0: avant.erase(q.id); continue # pendant une feinte au bout, la paume accompagne le ballon vers le sol
				var x := q.at / q.ad; var v := _paume(jeu.gens[q.id], q); var z := v.z
				if avant.has(q.id) and avant[q.id] * z < 0.0 and x < rel * 1.05: tours += 1; cote = minf(cote, v.x) # la paume passe de l'avant à l'arrière, ou l'inverse : de quel côté ?
				avant[q.id] = z
				if x < rel: arme = minf(arme, z)
				if x > rel * 0.98 and x < rel * 1.10: lache = maxf(lache, z)
			if lache > -1.0 and jeu.s.b.etat != Regles.B_TENU: break
		ok = ok and arme < -0.6 and lache > 0.6 and tours > 0 and cote > 0.15
		l.append("%s %.2f puis %.2f, par l'extérieur %.2f" % [Gestes.TIRS[g].cle, arme, lache, cote])
	noter("Tir classique : ballon vers l'arrière à l'armé en tournant le poignet par l'extérieur, main face au but au lâcher", "demande", ok, "direction de la paume (-1 derrière, 1 devant ; de côté, 1 extérieur, -1 tête) : " + ", ".join(l))

## Le bras fort est une chaîne : aucune articulation ne saute d'une image à l'autre, la main est la plus rapide au lâcher et ralentit peu à peu ensuite.
func _fouette() -> void:
	var l: Array[String] = []; var ok := true
	for g in [Gestes.APPUI, Gestes.SUSPENSION, Gestes.AILIER, Gestes.SEPT_M, Gestes.HANCHE, Gestes.DESAXE, Gestes.LOB, Gestes.CHABALA]:
		jeu.s.alea.seed = 3; jeu.entrainer("tir", g)
		var vu := {}; var pire := 0.0; var v: Array[float] = []; var rel := -1; var normal := Gestes.classique(Gestes.TIRS[g])
		for k in 420:
			avancer()
			var tire := false
			for q: Joueur in jeu.s.p:
				if q.act != Joueur.TIR or q.shot != g: continue
				tire = true
				var p: Personnage = jeu.gens[q.id]; var c := "L " if q.lefty else "R "; var x := {}
				for n in ["UpperArm", "Forearm"]: x[n] = os(p, c + n).basis.get_rotation_quaternion()
				x.main = p.global_transform.basis.orthonormalized().inverse() * (os(p, c + "Hand").origin - p.global_position)
				if not vu.is_empty():
					for n in ["UpperArm", "Forearm"]: pire = maxf(pire, rad_to_deg(x[n].angle_to(vu[n])) * 60.0)
					v.append(x.main.distance_to(vu.main) * 60.0)
					if q.released and rel < 0: rel = v.size() - 1
				vu = x
			if not tire and not v.is_empty(): break
		var lache := maxf(v[rel], v[rel - 1]); var frein := 0.0 # plus forte perte de vitesse d'une image à l'autre après le lâcher
		for i in range(rel + 1, v.size()): frein = maxf(frein, v[i - 1] - v[i])
		ok = ok and pire < (3300.0 if normal else 4500.0) and (not normal or lache > 10.0 and v.max() <= lache * 1.05 and frein < 5.5) # 5 % : en appui, un départ sur 12 a sa pointe juste à côté du lâcher, de 0,5 m/s sur 14
		l.append("%s %.0f°/s%s" % [Gestes.TIRS[g].cle, pire, ", main %.1f m/s au lâcher (%.1f au plus), freinée de %.1f au plus" % [lache, v.max(), frein] if normal else ""])
	noter("Tir : le bras se déroule sans à-coup, de l'épaule au poignet", "demande", ok, "rotation la plus rapide du bras et de l'avant-bras : " + " ; ".join(l))

## Jet de 7 m : du coup de sifflet au lâcher, les deux pieds restent derrière la ligne, à un mètre au plus (règles 14.2 et 14.3).
## Même si la personne aux commandes pousse vers le but.
func _sept_metres() -> void:
	const BOUT := 0.09 # de l'os des orteils à la pointe de la chaussure
	var avant := INF; var loin := 0.0; var lancers := 0; var siffle := 0
	for cas in 4:
		jeu.s.alea.seed = 3 + cas; jeu.entrainer("tir", Gestes.SEPT_M)
		var suivi := false
		for k in 700:
			if cas > 1:
				for c: Commande in jeu.s.commandes: c.mx = 1.0
			avancer()
			var s: Simulation = jeu.s
			if not (s.coup_jete and s.rs.type == "7m" and s.phase == Regles.Phase.JEU):
				if suivi: break
				continue
			var q := s.p[s.rs.exec]
			if not suivi: q.lefty = cas % 2 == 1
			suivi = true
			if s.b.etat != Regles.B_TENU: break
			if cas > 1 and k % 90 == 60: s.commandes[0].tir = true
			for n in ["L ", "R "]:
				var u := Regles.DL - absf(os(jeu.gens[q.id], n + "Toe0").origin.x)
				avant = minf(avant, u - BOUT)
				if q.act == Joueur.TIR: loin = maxf(loin, minf(u, Regles.DL - absf(os(jeu.gens[q.id], ("R " if n == "L " else "L ") + "Toe0").origin.x)))
		lancers += 1 if jeu.s.ev.any(func(e): return e.c == "tir:7m") else 0
		siffle += jeu.s.ev.filter(func(e): return e.c in ["zone", "marcher", "3-secondes"]).size()
	noter("Jet de 7 m : les deux pieds derrière la ligne jusqu'au lâcher", "14.2 et 14.3", avant > 7.0 and loin < 8.0 and lancers == 4 and siffle == 0, "pointe du pied à %.2f m du but au plus près (ligne à 7,00), %d lancers sur 4 essais (droitier, gaucher, seul ou commandé)" % [avant, lancers])

## Pendant un match : le coude ne plie que dans son axe, et l'avant-bras ne part en arrière que pour lancer.
func _coudes() -> void:
	jeu.s.def_sys = [0, 1]; jeu.jouer(true, 240.0, 5)
	var pire := {gardiens = 0.0, joueurs = 0.0}; var arriere := {gardiens = 0.0, joueurs = 0.0}; var parades := 0; var n := 0
	for k in 60 * 75:
		avancer()
		var pare: bool = jeu.s.p[0].act == Joueur.PARADE or jeu.s.p[7].act == Joueur.PARADE
		if k % 5 and not pare: continue
		for i in 14:
			var q: Joueur = jeu.s.p[i]; var p: Personnage = jeu.gens[i]
			if q.off or p.w_bras < 0.98: continue
			var qui := "gardiens" if q.role == 0 else "joueurs"
			if q.role == 0 and q.act == Joueur.PARADE: parades += 1
			var buste: Quaternion = p.sk.get_bone_global_pose(p.b["Spine2"]).basis.get_rotation_quaternion() * p.droit["Spine2"].inverse()
			for c in ["L ", "R "]:
				var h: Transform3D = p.sk.get_bone_global_pose(p.b[c + "UpperArm"]); var a := p.sk.get_bone_global_pose(p.b[c + "Forearm"]).origin
				var av := (p.sk.get_bone_global_pose(p.b[c + "Hand"]).origin - a).normalized()
				n += 1
				if rad_to_deg((a - h.origin).angle_to(av)) > 15.0:
					var v: Vector3 = h.basis.get_rotation_quaternion().inverse() * av
					pire[qui] = maxf(pire[qui], rad_to_deg(absf(Vector2(v.y, v.z).angle_to(Vector2(-0.995, 0.105 if c == "L " else -0.105)))))
				if q.act != Joueur.TIR and q.act != Joueur.RELEVE and q.act != Joueur.CHUTE: arriere[qui] = minf(arriere[qui], (buste.inverse() * av).z)
	noter("Coudes : pliés dans leur axe, avant-bras jamais vers l'arrière hors tir", "demande", n > 1000 and parades > 60 and pire.gardiens < 5.0 and pire.joueurs < 5.0 and arriere.gardiens > -0.05 and arriere.joueurs > -0.05, "%d bras contrôlés ; écart à l'axe : gardiens %.1f°, joueurs %.1f° ; avant-bras vers l'arrière au pire : gardiens %.2f, joueurs %.2f" % [n, pire.gardiens, pire.joueurs, arriere.gardiens, arriere.joueurs])

## Le bras tourne sur lui-même à l'armé : la manche garde son épaisseur. Mesurée sur le maillage déformé, autour de l'axe du bras.
func _manches() -> void:
	var p: Personnage = jeu.gens[3]; var peau: Skin = load("res://assets/personnages/corps_peau.res")
	var a: Array = (load("res://assets/personnages/corps.res") as Mesh).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ob: PackedInt32Array = a[Mesh.ARRAY_BONES]; var ow: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var pire := INF; var ou := 0
	for c: String in ["L ", "R "]:
		var bras: int = p.b[c + "UpperArm"]; var repos := p.sk.get_bone_rest(bras).basis.get_rotation_quaternion()
		var ref := 0.0
		for tour in [0, 60, 90, 120, -60, -90, -120]:
			p.sk.set_bone_pose_rotation(bras, repos * Quaternion(Vector3.RIGHT, deg_to_rad(tour))); p.torsion[c] = 0.0; p._epaules()
			var mat: Array[Transform3D] = []
			for i in peau.get_bind_count(): mat.append(p.sk.get_bone_global_pose(p.sk.find_bone(peau.get_bind_name(i))) * peau.get_bind_pose(i))
			var inv := p.sk.get_bone_global_pose(bras).affine_inverse(); var rayon := 0.0; var nb := 0
			for i in v.size(): # rayon moyen de la manche, entre le quart et la moitié du bras
				var q := Vector3.ZERO
				for j in 4: q += mat[ob[i * 4 + j]] * v[i] * ow[i * 4 + j]
				q = inv * q; var t: float = q.x / p.lon[c + "bras"]
				if t > 0.15 and t < 0.5 and Vector2(q.y, q.z).length() < 0.12: rayon += Vector2(q.y, q.z).length(); nb += 1
			rayon /= maxi(1, nb)
			if tour == 0: ref = rayon
			elif rayon / ref < pire: pire = rayon / ref; ou = tour
	noter("Manche à l'armé du tir", "demande : l'épaule ne paraît pas coupée", pire > 0.85, "bras tourné de 60 à 120° : la manche garde au moins %d %% de son épaisseur (à %d°)" % [roundi(pire * 100.0), ou])
