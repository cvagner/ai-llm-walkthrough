extends Node
## Contacts appuyés et fautes à deux minutes : ralenti de la faute, joueur déséquilibré, chute, même match avec ou sans ralenti.
## godot --headless tests/chocs.tscn [-- corps]
## Aucune graine ni aucun instant n'est attendu : les fautes sont cherchées dans des matchs automatiques, puis le même match est rejoué avec l'affichage.
const I = preload("res://vue/instantane.gd")
const DT := 1.0 / 60.0
const COTES := ["L ", "R "]
const OS_VUS := ["Pelvis", "Spine2", "Head", "L Thigh", "R Thigh", "L Calf", "R Calf"]
var jeu: Node3D
var s: Simulation
var ko := 0
var maille := {} ## os -> points du corps, dans le repère de l'os

func noter(nom: String, regle: String, ok: bool, detail := "") -> void:
	print("| %s | %s | %s | %s |" % [nom, regle, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

func empreinte() -> int:
	return hash([var_to_bytes(I.prendre(s)), s.alea.state, s.t, s.clock, s.phase, s.score])

func _ready() -> void:
	jeu = load("res://jeu.tscn").instantiate(); add_child(jeu); jeu.set_process(false); jeu.prechauffe = 0
	if "corps" in OS.get_cmdline_user_args(): _corps(_fautes(true))
	else:
		_force()
		var f := _fautes(false)
		_ralenti(f)
		await _abreger(f[0])
	get_tree().quit(1 if ko else 0)

## Un match automatique neuf : la même graine redonne le même match.
func _match(graine: int) -> void:
	s = Simulation.new(); s.commandes.assign([jeu.cmd]); s.def_sys = [graine % 3, graine % 3]; s.creer_joueurs(); s.placer_equipes()
	jeu.s = s; jeu.jouer(true, 300.0, graine)

# ---------- le contact

## Un attaquant lancé à 5 m/s, un défenseur à 0,85 m qui appuie sur CONTACT. Renvoie [terrain gagné vers le but, écart à sa ligne, dispersion du tir] après 0,4 s.
func _heurt(force: int) -> Array:
	s = Simulation.new(); s.alea.seed = 7; s.commandes.assign([Commande.new()]); s.entrainer("combo", 0)
	s.entr = {}; s.tm[0].combo = {}; s.tm[0].etape = -1
	var h := s.p[3]; var o := s.p[10]
	for q in s.p:
		if q != h and q != o: q.x = -15.0 - q.id * 0.2; q.z = -9.0 + q.id * 1.1
	h.x = 4.0; h.z = 0.0; h.y = 0.0; h.vx = 5.0; h.vz = 0.0; h.yaw = 0.0; h.act = 0; o.x = 4.6; o.z = 0.6; o.y = 0.0; o.vx = 0.0; o.vz = 0.0; o.yaw = PI; o.act = 0
	h.contact = 0.25
	if force: Chocs.frapper(s, h, o, force)
	var gene := Chocs.gene(h)
	for k in 24:
		h.tx = h.x + 5.0; h.tz = h.z; h.tsp = 5.0
		if k == 12: h.contact = 0.0
		s._deplacer(h)
	return [h.x - 4.0, absf(h.z), gene]

func _force() -> void:
	var l: Array[Array] = []
	for f in 4: l.append(_heurt(f))
	var ok := true
	for f in range(1, 4): ok = ok and l[f][0] < l[f - 1][0] and l[f][1] > l[f - 1][1] + 0.02 and l[f][2] > l[f - 1][2]
	noter("Contact plus fort : l'attaquant perd du terrain, part de côté et tire moins juste", "demande", ok,
		"en 0,4 s, avant ce réglage, puis contact, faute, deux minutes : " + ", ".join(l.map(func(x: Array) -> String: return "%.2f m vers le but et %.0f cm de côté, tir dispersé × %.2f" % [x[0], x[1] * 100.0, x[2]])))

# ---------- chercher des fautes

## Joue des matchs sans rien afficher et relève tout ce que l'arbitre montre. Renvoie une liste par match : {graine, fin, proces, seules}.
func _fautes(tous: bool) -> Array[Dictionary]:
	var r: Array[Dictionary] = []
	for graine in range(1, 13):
		if tous and graine > 8 and r.reduce(func(n: int, x: Dictionary) -> int: return n + x.montre.size(), 0) >= 6: break # huit matchs, et jusqu'à douze tant que les fautes sont trop rares pour juger
		_match(graine)
		var m := {graine = graine, fin = 0.0, montre = [], simples = 0}
		var ouvert := false; var vu := 0
		while s.t < 200.0 and s.phase != Regles.Phase.FIN:
			if m.montre.size() > 1 and m.simples > 0 and s.proces.is_empty() and s.phase == Regles.Phase.JEU: break # assez vu dans ce match
			s.pas(); s.sons.clear()
			var codes: Array = s.ev.slice(s.ev.size() - mini(s.ev.size(), s.ev_n - vu)).map(func(e: Dictionary) -> String: return e.c)
			if ("faute" in codes or "avertissement" in codes) and not "2min" in codes: m.simples += 1 # jet franc, jet de 7 m ou avertissement seulement
			vu = s.ev_n
			if s.proces.is_empty(): ouvert = false
			elif not ouvert:
				ouvert = true
				for l: Array in s.proces.liste:
					if l[1] != "jaune" and l.size() > 3: m.montre.append(l.duplicate())
		m.fin = s.t; m.trace = empreinte()
		if not m.montre.is_empty(): r.append(m)
		if not tous and r.size() == 3 and r.any(func(x: Dictionary) -> bool: return x.montre.size() > 1): break
	return r

# ---------- le ralenti

func _ralenti(matchs: Array[Dictionary]) -> void:
	var attendus := 0; var vus := 0; var autres := 0; var simples := 0
	var long := 0.0; var fige := true; var tot := true; var arbitre := 0; var meme := true; var loin := 0.0; var hors := 0; var annonce := true; var direct := true
	for m in matchs.slice(0, 2):
		_match(m.graine)
		attendus += m.montre.size(); simples += m.simples
		var instants: Array = m.montre.map(func(l: Array) -> float: return l[3])
		while s.t < m.fin - DT * 0.5 and s.phase != Regles.Phase.FIN:
			jeu._avancer(DT); jeu.pause = false
			if jeu.rejeu.is_empty(): continue
			if not jeu.rejeu.has("faute"): # ralenti d'un but : il se termine, et la faute qui l'a précédé peut suivre
				while not jeu.rejeu.is_empty() and not jeu.rejeu.has("faute"): jeu._rejouer(DT * 8.0)
				if jeu.rejeu.is_empty(): continue
			if jeu.rejeu.vu in instants: vus += 1
			else: autres += 1
			var h := empreinte(); var d := 0.0; var r: Dictionary = jeu.rejeu
			tot = tot and s.proces.t <= 0.05 # l'arbitre n'a encore rien montré
			annonce = annonce and jeu.ui.l_info.text.begins_with("Ralenti de la faute")
			while not jeu.rejeu.is_empty():
				jeu._rejouer(DT); d += DT
				if jeu.rejeu.is_empty() or absf(r.i - r.faute) > 8.0: continue
				jeu._camera(DT, false)
				for i: int in [r.v, r.o]:
					var q: PackedFloat32Array = jeu.film[int(r.i)]
					var ou := Vector3(q[i * I.N + I.X], q[i * I.N + I.Y] + 1.1, q[i * I.N + I.Z])
					loin = maxf(loin, jeu.cam.position.distance_to(ou)); hors += 0 if _dans_l_ecran(ou) else 1
			long = maxf(long, d); fige = fige and h == empreinte()
			direct = direct and jeu.gros_plan # aucune vue large entre le ralenti et l'arbitre
			var n := 0
			while s.proces.get("t", 9.0) < 2.0 and n < 200: jeu._avancer(DT); n += 1
			if not s.sanction_vue().is_empty() and s.p[s.proces.arb].sig in [Regles.DEUX_JOUEUR, Regles.ROUGE_JOUEUR]: arbitre += 1
		meme = meme and s.t - m.fin < DT * 0.5 and empreinte() == m.trace
	noter("Une faute à deux minutes se revoit au ralenti, les autres fautes non", "demande", attendus > 1 and vus == attendus and autres == 0 and simples > 0, "%d ralentis pour %d exclusions ; %d fautes sans exclusion (jet franc, 7 m, avertissement) dans les mêmes matchs, sans ralenti" % [vus + autres, attendus, simples])
	noter("Ralenti de la faute : court, annoncé, avant que l'arbitre ne montre les deux minutes", "demande", long > 1.5 and long < 4.6 and tot and annonce and direct and arbitre == vus, "%.1f s au plus, puis droit à l'arbitre, aux deux doigts %d fois sur %d" % [long, arbitre, vus])
	noter("Ralenti de la faute : les deux joueurs de près, dans le cadre au contact", "demande", hors == 0 and loin < 7.5, "à %.1f m au plus" % loin)
	noter("Même graine, même match, avec ou sans ralenti", "demande", fige and meme, "%d matchs rejoués, %d ralentis" % [mini(2, matchs.size()), vus])
	_leger(matchs[0])

## Dans le cadre d'un écran 16:9 ; sans fenêtre, celle du test est carrée et bien plus étroite.
func _dans_l_ecran(ou: Vector3) -> bool:
	var v: Vector3 = jeu.cam.to_local(ou); var t := tan(deg_to_rad(jeu.cam.fov * 0.5))
	return v.z < 0.0 and absf(v.y) < -v.z * t and absf(v.x) < -v.z * t * 16.0 / 9.0

## Va jusqu'au ralenti de la première faute à deux minutes du match.
func _jusqu_au_ralenti(m: Dictionary) -> bool:
	_match(m.graine)
	while s.t < m.montre[0][3] - 1.5: s.pas(); s.sons.clear()
	jeu.apres = I.prendre(s); jeu.avant = jeu.apres
	for k in 60 * 40:
		jeu._avancer(DT)
		if jeu.rejeu.has("faute"): return true
		if not jeu.rejeu.is_empty(): jeu.rejeu.i = jeu.rejeu.fin; jeu._rejouer(DT)
		if jeu.rejeu.has("faute"): return true
	return false

func _abreger(m: Dictionary) -> void:
	var l: Array[String] = []; var ok := true
	for cas in ["écran", "passe"]:
		if not _jusqu_au_ralenti(m): ok = false; break
		for k in 20: jeu._rejouer(DT)
		ok = ok and jeu.rejeu.has("faute")
		if cas == "passe": Input.action_press("passe")
		else: jeu.tactile.touche = true
		jeu._rejouer(DT); ok = ok and jeu.rejeu.is_empty()
		Input.action_release("passe"); jeu.tactile.touche = false
		var t := s.t; var encore := false
		for k in 60: jeu._avancer(DT); encore = encore or not jeu.rejeu.is_empty()
		ok = ok and s.t > t and not encore; l.append(cas)
	for k in 2: await get_tree().process_frame # l'appui ne vaut que pour une image
	noter("Ralenti de la faute abrégé, il ne revient pas", "demande", ok, "par : " + ", ".join(l))

## Image « Très légère » et doigts : même ralenti.
func _leger(m: Dictionary) -> void:
	var q0: int = jeu.qualite
	jeu._regler_qualite(jeu.TRES_LEGERE); jeu.passer_au_tactile(true)
	var ok := _jusqu_au_ralenti(m); var n := 0
	ok = ok and jeu.ui.l_info.text.contains("touchez l'écran")
	while not jeu.rejeu.is_empty() and n < 600: jeu._rejouer(DT); jeu._afficher(DT); n += 1
	noter("Ralenti de la faute en image « Très légère » et aux doigts", "demande", ok and n > 60 and n < 300, "%.1f s" % (n * DT))
	jeu.passer_au_tactile(false); jeu._regler_qualite(q0)

# ---------- les corps

func _os(p: Personnage, nom: String) -> Transform3D:
	return p.sk.global_transform * p.sk.get_bone_global_pose(p.b[nom])

## Points du maillage attachés à un seul os : ils le suivent sans se déformer.
func _relever(p: Personnage) -> void:
	for mi in p.sk.get_children():
		if not mi is MeshInstance3D: continue
		for su in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(su)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]; var po: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			if bo.is_empty(): continue
			var k := bo.size() / v.size()
			for i in range(0, v.size(), 9):
				for j in k:
					if po[i * k + j] < 0.9: continue
					var nom: String = mi.skin.get_bind_name(bo[i * k + j])
					maille.get_or_add(p.sk.find_bone(nom), PackedVector3Array()).append(mi.skin.get_bind_pose(bo[i * k + j]) * v[i])

func _plus_bas(p: Personnage) -> float:
	var y := 9.0
	for o: int in maille:
		var t := p.sk.global_transform * p.sk.get_bone_global_pose(o)
		for v: Vector3 in maille[o]: y = minf(y, (t * v).y)
	return y

func _corps(matchs: Array[Dictionary]) -> void:
	_relever(jeu.gens[1])
	var penche: Array[float] = []; var contre := 0; var chutes := 0; var droits := 0; var n := 0; var sol := 0.0; var genou := 180.0; var vif := 0.0; var quoi := ""; var glisse := 0.0; var appuis := 0
	for m in matchs:
		_match(m.graine)
		for l: Array in m.montre:
			if s.t > l[3] - 0.3: continue # deux fautes coup sur coup : la première suffit
			while s.t < l[3] - 0.3: s.pas(); s.sons.clear()
			var q := s.p[l[2]]; var p: Personnage = jeu.gens[q.id]
			jeu.apres = I.prendre(s); var cle := {}; var tombe := false; var depart := 0.0; var pire := -9.0; var sens := Vector2.ZERO
			var fin: float = l[3] + 4.2
			while s.t < fin and s.phase != Regles.Phase.FIN and not q.off:
				s.pas(); s.sons.clear(); jeu.avant = jeu.apres; jeu.apres = I.prendre(s)
				p.maj(jeu.avant, jeu.apres, q.id * I.N, 1.0, DT, Vector3(s.b.x, s.b.y, s.b.z))
				if s.t < l[3] - DT * 0.5: continue
				# buste par rapport aux pieds, dans le sens de la poussée
				var cou := _os(p, "Neck").origin; var pieds := (_os(p, "L Foot").origin + _os(p, "R Foot").origin) * 0.5
				if sens == Vector2.ZERO: sens = q.ch_d; depart = Vector2(cou.x - pieds.x, cou.z - pieds.z).dot(sens)
				if s.t < l[3] + 0.5: pire = maxf(pire, Vector2(cou.x - pieds.x, cou.z - pieds.z).dot(sens) - depart)
				if q.act == Joueur.CHUTE and not tombe: tombe = true; chutes += 1; fin = s.t + 3.4
				if q.ch_t <= 0.0 and q.act != Joueur.CHUTE: cle = {}; continue
				n += 1
				if q.y <= 0.0: sol = maxf(sol, -_plus_bas(p))
				var ici := {}
				for o in OS_VUS:
					ici[o] = p.sk.get_bone_global_pose(p.b[o]).basis.get_rotation_quaternion()
					if cle.has(o) and q.act == Joueur.CHUTE:
						var w := rad_to_deg((ici[o] as Quaternion).angle_to(cle[o])) / DT
						if w > vif: vif = w; quoi = "%s, graine %d à %.2f s" % [o, m.graine, s.t]
				for c in COTES:
					var mollet := _os(p, c + "Calf"); var axe := (mollet.basis.orthonormalized() * (p.sk.get_bone_global_rest(p.b[c + "Calf"]).basis.inverse().orthonormalized() * Vector3.RIGHT)).normalized()
					genou = minf(genou, rad_to_deg((mollet.origin - _os(p, c + "Thigh").origin).signed_angle_to(_os(p, c + "Foot").origin - mollet.origin, axe)))
					if q.act != Joueur.CHUTE or q.at < 0.2: continue
					var pied := _os(p, c + "Foot"); var rep := p.sk.get_bone_global_rest(p.b[c + "Foot"]).basis.inverse(); var pas_ := 9.0
					for j in Personnage.SEMELLE.size():
						var x: Vector3 = pied * (rep * (Personnage.SEMELLE[j] as Vector3)); ici[c + str(j)] = x
						if cle.has(c + str(j)) and x.y < 0.012 and cle[c + str(j)].y < 0.012: pas_ = minf(pas_, Vector2(x.x - cle[c + str(j)].x, x.z - cle[c + str(j)].z).length() / DT)
					if pas_ < 9.0: appuis += 1; glisse += pas_
				cle = ici
			penche.append(pire)
			if pire < 0.04: contre += 1
			if q.off or q.act != Joueur.CHUTE and q.ch_t <= 0.0: droits += 1
	penche.sort()
	noter("Joueur déséquilibré du côté de la poussée", "demande", penche.size() > 3 and contre == 0, "%d fautes ; en une demi-seconde son buste dépasse ses appuis de %.0f cm de plus (médiane), %.0f au moins" % [penche.size(), penche[penche.size() / 2] * 100.0, penche[0] * 100.0])
	noter("Il tombe parfois, se relève et rejoue normalement", "demande", chutes > 0 and chutes < penche.size() and droits == penche.size(), "%d chutes sur %d fautes, %d joueurs d'aplomb ensuite" % [chutes, penche.size(), droits])
	noter("Déséquilibre et chute : rien sous le sol, genoux dans leur sens, appuis qui tiennent, pas d'à-coup", "demande", n > 200 and sol < 0.075 and genou > 5.0 and glisse / maxi(1, appuis) < 0.8 and vif < 2600.0,
		"%d images ; %.1f cm sous le sol au plus, genou plié de %.0f° au moins, appui au sol déplacé à %.2f m/s en moyenne, %.0f°/s au plus (%s)" % [n, sol * 100.0, genou, glisse / maxi(1, appuis), vif, quoi])
