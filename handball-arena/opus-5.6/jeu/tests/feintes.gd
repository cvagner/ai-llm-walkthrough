extends Node
## Feintes de tir et de passe : combien, et de quelle façon. Groupes : geste (par défaut), match <graine>, personne. godot --headless --path jeu res://tests/feintes.tscn -- <groupe>
var ko := 0
var vu := 0
var c := Commande.new()

func noter(nom: String, ok: bool, detail: String) -> void:
	print("| %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func nouveaux(s: Simulation) -> Array:
	var l := s.ev.slice(s.ev.size() - mini(s.ev.size(), s.ev_n - vu)); vu = s.ev_n
	return l
func part(a: int, b: int) -> float:
	return 100.0 * a / maxi(1, b)

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	match a[0] if a.size() else "geste":
		"match": _match(int(a[1]))
		"personne": _personne_7m(); _personne_aile(); _personne_passe()
		"reussite": _reussite(); _gardien_la()
		_: _geste("7m", Gestes.SEPT_M); _geste("aile", Gestes.AILIER); _geste_passe()
	get_tree().quit(1 if ko else 0)

# ---------- combien, en match : 18 par série, car sur 9 la moyenne varie de ± 0,3 d'une série à l'autre
func _match(g0: int) -> void:
	var n := {}; var jets := 0; var tirs := 0; var nb := 18; var par := {passe = [], aile = []}
	for g in range(g0, g0 + nb):
		var s := Simulation.new(); s.alea.seed = g; s.creer_joueurs(); s.auto = true; s.def_sys = [g % 3, g % 3]; s.debuter(g, 120.0); vu = 0; var ici := {}
		while s.phase != Regles.Phase.FIN and s.t < 500.0:
			s.pas(); s.sons.clear()
			for e: Dictionary in nouveaux(s):
				var k: String = e.c
				if k == "tir:7m": jets += 1
				elif k == "tir:ailier": tirs += 1
				if k.begins_with("feinte"): n[k] = n.get(k, 0) + 1; ici[k] = ici.get(k, 0) + 1
		for k: String in par: par[k].append(ici.get("feinte-" + k, 0))
	for x in [["passe", "Feintes de passe"], ["aile", "Feintes de tir à l'aile, en suspension"]]:
		var m: float = n.get("feinte-" + x[0], 0) / float(nb)
		noter("%s : deux à trois par match de 4 min" % x[1], m >= 1.6 and m <= 3.1 and par[x[0]].max() <= 3, "%.1f en moyenne sur %d matchs : %s" % [m, nb, par[x[0]]])
	if jets > 0: print("  jets de 7 m en match : %d, feintes : %d" % [jets, n.get("feinte-7m", 0)])

# ---------- le geste, mesuré sur le personnage affiché
var jeu: Node3D
func avancer() -> void:
	jeu.s.pas(); jeu.s.sons.clear(); jeu.apres = Instantane.prendre(jeu.s); jeu.avant = jeu.apres
	jeu.acc = 0.0; jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(1.0 / 60.0)
func os(p: Personnage, nom: String) -> Vector3:
	return (p.sk.global_transform * p.sk.get_bone_global_pose(p.b[nom])).origin
func ouvrir() -> void:
	if jeu == null: jeu = load("res://jeu.tscn").instantiate(); add_child(jeu); jeu.set_process(false)

func _geste(sorte: String, type: int) -> void:
	ouvrir(); var s: Simulation = jeu.s; s.alea.seed = 5; s.fe_alea.seed = 5; jeu.entrainer("tir", type); vu = s.ev_n; var t0 := s.t
	var vus := 0; var jets := 0; var course := 9.0; var pied := 0.0; var hors := 0; var vit := 0.0; var vit_tir := 0.0; var bas := 9.0; var siff := 0.0; var tard := 0.0; var pieds := Vector3.INF; var pris := 0; var autre := 0; var pas_pris := 0.0; var tot := 0
	var q: Joueur = null; var mains: Array[float] = []; var der := Vector3.INF; var combien := 0; var mord := false; var cote := 0.0; var creux := 9.0; var ballon := 9.0; var jambe := 9.0; var prises := 0; var couche := 0; var essai := [0.0, 9.0, 0.0]
	while jets < 14 and s.t - t0 < 260.0:
		avancer()
		for e: Dictionary in nouveaux(s):
			if e.c == "sifflet": siff = s.t
			elif e.c == "tir:" + Gestes.TIRS[type].cle and (type != Gestes.SEPT_M or s.coup_jete): q = s.p[e.a]; mains.clear(); der = Vector3.INF; pieds = Vector3.INF; combien = 0; mord = false; essai = [0.0, 9.0, 0.0]
			elif e.c == "feinte-" + sorte: combien += 1
			elif e.c == "feinte-prise": mord = true; cote = s.p[e.a].gc
		if q == null: continue
		var p: Personnage = jeu.gens[q.id]; var bassin := os(p, "Pelvis"); var d: float = s.dir[q.team]
		var m := os(p, "L Hand" if q.lefty else "R Hand") - bassin
		if q.released:
			if combien > 0:
				if type == Gestes.SEPT_M: # le plus loin qu'il soit allé pendant ce jet : buste, ballon, pied arrière
					creux = minf(creux, essai[0]) if jets > 0 else essai[0]; ballon = maxf(ballon, essai[1]) if jets > 0 else essai[1]; jambe = minf(jambe, essai[2])
					if mord: prises += 1; couche += int(s.p[7 * (1 - q.team)].baisse > 0.12 or s.p[7 * (1 - q.team)].geste == Parades.UNE_MAIN)
				jets += 1; vus += combien; bas = minf(bas, q.y if type == Gestes.AILIER else 1.0); tard = maxf(tard, s.t - siff)
				if mains.size() > 4: course = minf(course, mains.max() - mains.min())
			q = null; continue
		if s.b.porteur != q.id: hors += 1
		if q.fe_n == 0 and der != Vector3.INF: vit_tir = maxf(vit_tir, (m - der).length() * 60.0) # le bras part pour de bon
		if q.fe_n > 0 and q.fe_t > 0.0:
			mains.append(m.x * d)
			if der != Vector3.INF: vit = maxf(vit, (m - der).length() * 60.0)
			if type == Gestes.SEPT_M:
				var f := os(p, "R Foot" if q.lefty else "L Foot")
				if pieds == Vector3.INF: pieds = f
				pied = maxf(pied, (f - pieds).length())
				var dos := os(p, "Head") - bassin
				essai = [maxf(essai[0], rad_to_deg(Vector3.UP.angle_to(dos))), minf(essai[1], s.b.y), maxf(essai[2], os(p, "L Foot" if q.lefty else "R Foot").y)]
		der = m
	var nom: String = {"7m": "Jet de 7 m", "aile": "Tir d'ailier"}[sorte]
	noter("%s : la feinte ressemble au tir, le ballon reste dans la main" % nom, jets >= 10 and hors == 0 and course > 0.25 and vit > 2.5 and vit < vit_tir, "%d tirs feintés, main avancée d'au moins %.2f m, à %.1f m/s au plus contre %.1f pour le tir ; ballon hors de la main : %d" % [jets, course, vit, vit_tir, hors])
	if type == Gestes.SEPT_M:
		noter("Jet de 7 m : la feinte est franche, le corps plonge sur la jambe avant et le ballon descend devant les genoux", creux > 45.0 and ballon < 0.75 and jambe > 0.40, "au moins %.0f° d'inclinaison, ballon à %.2f m du sol, pied arrière levé à %.2f m" % [creux, ballon, jambe])
		noter("Jet de 7 m : le gardien qui s'y laisse prendre est encore au sol ou en extension quand le vrai tir part", prises >= 2 and couche == prises, "%d fois sur %d" % [couche, prises])
		noter("Jet de 7 m : le pied avant ne bouge pas, et il tire dans les trois secondes (règle 14.4)", pied < 0.02 and tard < 3.0 and tard > 0.5, "pied déplacé de %.1f cm au plus ; lâcher %.2f s après le coup de sifflet au plus tard" % [pied * 100.0, tard])
	else:
		noter("Tir d'ailier feinté : il lâche le ballon avant de retomber", bas > 0.15, "%.2f m au-dessus du sol au plus bas" % bas)

func _geste_passe() -> void:
	ouvrir(); var n := 0; var garde := 0; var course := 9.0; var pris := 0
	for g in 40:
		if n >= 8: break
		var s := Simulation.new(); jeu.s = s; s.commandes.assign([jeu.cmd, jeu.cmd2]); s.alea.seed = g; s.creer_joueurs(); s.auto = true; s.debuter(300 + g, 120.0); vu = 0
		var q: Joueur = null; var mains: Array[float] = []; var av := 0
		while s.t < 75.0:
			if q == null and s.porteur() != null and s.porteur().fe_n > 0 and s.porteur().act == Joueur.PASSE: q = s.porteur(); mains.clear(); av = n
			if q == null: s.pas(); s.sons.clear()
			else: avancer()
			for e: Dictionary in nouveaux(s):
				if e.c == "feinte-passe": n += 1
				elif e.c == "feinte-prise": pris += 1
			if q == null: continue
			if q.fe_n > 0:
				var p: Personnage = jeu.gens[q.id]; var r: Joueur = s.p[q.pass_to]; var m := os(p, "L Hand" if q.lefty else "R Hand") - os(p, "Pelvis")
				mains.append(m.dot(Vector3(r.x - q.x, 0, r.z - q.z).normalized()))
			else:
				if n > av and mains.size() > 6: course = minf(course, mains.max() - mains[-1]); garde += int(s.b.porteur == q.id)
				q = null
	noter("Passe feintée : le bras part vers le partenaire, le ballon reste dans la main", n >= 6 and garde >= n - 1 and course > 0.10, "%d passes feintées, ballon gardé %d fois ; main avancée puis ramenée d'au moins %.2f m ; défenseur trompé %d fois" % [n, garde, course, pris])

# ---------- ce qu'elles rapportent, et combien sur un jet de 7 m
func _reussite() -> void:
	for x in [["7m", Gestes.SEPT_M, 430.0], ["aile", Gestes.AILIER, 430.0]]:
		var s := Simulation.new(); s.alea.seed = 9; s.fe_alea.seed = 9; s.entrainer("tir", x[1]); vu = s.ev_n
		var n := [0, 0, 0]; var but := [0, 0, 0]; var f := 0; var jets := 0; var k := -1; var tir := false; var vrai := false
		while s.t < x[2]:
			s.pas(); s.sons.clear()
			for e: Dictionary in nouveaux(s):
				if e.c.begins_with("tir:"): k = 0; tir = true; vrai = x[1] != Gestes.SEPT_M or s.coup_jete; n[0] += int(vrai); jets += int(vrai)
				elif e.c == "feinte-" + x[0] and k == 0: n[0] -= 1; n[1] += 1; k = 1; f += 1
				elif e.c == "feinte-" + x[0]: f += 1
				elif e.c == "feinte-prise" and k == 1: n[1] -= 1; n[2] += 1; k = 2
				elif e.c == "but" and tir and vrai: but[k] += 1; tir = false
		var tot: int = but[0] + but[1] + but[2]
		if x[0] == "7m": noter("Jet de 7 m : deux feintes en moyenne", jets >= 40 and f / float(jets) > 1.6 and f / float(jets) < 2.4, "%.2f par jet sur %d" % [f / float(jets), jets])
		noter("%s : un gardien qui s'y laisse prendre encaisse plus souvent, sans rendre le tir imparable" % ("Jet de 7 m" if x[0] == "7m" else "Tir d'ailier"), n[2] >= 8 and part(but[2], n[2]) > part(but[1], n[1]) and part(tot, jets) > 65.0 and part(tot, jets) < 92.0, "sans feinte %d/%d, avec %d/%d, gardien pris %d/%d ; en tout %.0f %%" % [but[0], n[0], but[1], n[1], but[2], n[2], part(tot, jets)])

## Le ballon du tir précédent a roulé au loin : le gardien ne quitte pas son but pour lui, ou y est revenu avant le coup de sifflet.
func _gardien_la() -> void:
	var loin := 0.0; var attente := 0.0; var n := 0; var parti := 0.0
	for g in 10:
		var s := Simulation.new(); s.alea.seed = g; s.creer_joueurs(); s.auto = true; s.debuter(g, 300.0)
		while s.t < 9.0: s.pas(); s.sons.clear()
		var d: float = s.dir[0]; var k := s.p[7]; k.x = d * (Regles.DL - 1.5); k.z = 0.0
		s.b.etat = Regles.B_LIBRE; s.b.porteur = -1; s.b.x = d * (Regles.DL - 4.0); s.b.y = 0.3; s.b.z = 0.5; s.b.vx = -d * (6.0 + g); s.b.vz = -3.0 + 0.6 * g; s.b.vy = 2.0
		s.reprise("7m", 0, 0.0, 0.0); var t0 := s.t; vu = s.ev_n; var siffle := false
		s.b.vx = -d * (6.0 + g); s.b.vz = -3.0 + 0.6 * g
		while s.t < t0 + 30.0 and not siffle:
			s.pas(); s.sons.clear(); parti = maxf(parti, Regles.d2(d * Regles.DL - k.x, k.z))
			for e: Dictionary in nouveaux(s): siffle = siffle or e.c == "sifflet"
		if siffle: n += 1; loin = maxf(loin, Regles.d2(d * Regles.DL - k.x, k.z)); attente = maxf(attente, s.t - t0)
	noter("Jet de 7 m : le gardien est dans son but au coup de sifflet, même si le ballon a roulé au loin", n == 10 and loin < 3.7 and attente < 18.0, "%d jets ; à %.1f m de sa ligne au plus, %.1f m pendant l'arrêt ; attente de %.1f s au plus" % [n, loin, parti, attente])

# ---------- une personne aux commandes
func partie(g: int) -> Simulation:
	var s := Simulation.new(); c = Commande.new(); c.aide = true; c.vise_auto = true; s.commandes.assign([c]); s.alea.seed = g; s.creer_joueurs(); s.auto = false; s.debuter(g, 300.0); vu = s.ev_n
	return s
func relacher() -> void:
	c.tir = false; c.passe = false; c.feinte = false; c.mx = 0.0; c.mz = 0.0

## TIR tenu : il feinte. TIR relâché : il tire. Une pression brève : il tire sans feinter.
func _personne_7m() -> void:
	var l := []
	for essai in [[0.1, 0], [0.9, 1], [1.5, 2], [9.0, 2]]:
		var s := partie(3)
		while s.t < 8.0: s.pas(); s.sons.clear()
		s.reprise("7m", 0, 0.0, 0.0); var n := 0; var t0 := -1.0; var tire := -1.0
		while s.t < 40.0 and tire < 0.0:
			relacher()
			if s.coup_jete and t0 < 0.0: t0 = s.t
			if t0 >= 0.0: c.tir = s.t - t0 > 0.15 and s.t - t0 < 0.15 + essai[0]
			s.pas(); s.sons.clear()
			for e: Dictionary in nouveaux(s): n += int(e.c == "feinte-7m")
			if s.b.etat == Regles.B_VOL and s.b.kind == Regles.K_TIR: tire = s.t - t0
		l.append([essai[0], n, tire, n >= essai[1] and (essai[1] > 0 or n == 0) and tire > 0.0 and tire < 3.0])
	noter("Une personne, jet de 7 m : TIR tenu, il feinte ; relâché, il tire", l.all(func(x: Array) -> bool: return x[3]), "TIR tenu %s" % ", ".join(l.map(func(x: Array) -> String: return "%.1f s : %d feintes, lâcher à %.2f s" % [x[0], x[1], x[2]])))

## Il saute, puis TIR de nouveau.
func _personne_aile() -> void:
	var l := []
	for essai in 3: # sans rien, TIR de nouveau, DUEL
		var s := partie(4); s.fe_plan = {"aile0": []}
		while s.phase != Regles.Phase.JEU or s.coup_jete: s.pas(); s.sons.clear()
		var d: float = s.dir[0]; var q := s.p[Terrain.ALG]; var n := 0; var t0 := -1.0; var haut := -1.0
		q.x = d * (Regles.DL - 3.4); q.z = -d * 7.6 if Terrain.BASE_ATT[Terrain.ALG].y < 0.0 else d * 7.6; q.vx = 0.0; q.vz = 0.0
		for i in 7: s.p[7 + i].z = -signf(q.z) * 4.0 if i else 0.0
		s.donner(q); s.tm[0].st = Regles.PLACE; c.choisi = q.id; var k := 0
		while k < 150 and haut < 0.0:
			relacher(); c.joueur = q.id
			if q.act == 0: c.tir = k < 12
			else:
				if t0 < 0.0: t0 = s.t
				c.tir = essai == 1 and s.t - t0 > 0.15 and s.t - t0 < 0.25; c.feinte = essai == 2 and absf(s.t - t0 - 0.2) < 0.01
			s.pas(); s.sons.clear(); k += 1
			for e: Dictionary in nouveaux(s): n += int(e.c == "feinte-aile")
			if q.released and q.act == Joueur.TIR: haut = q.y
		l.append([n, haut, Gestes.TIRS[q.shot].cle])
	noter("Une personne, à l'aile : TIR ou DUEL de nouveau en l'air, il feinte", l[0][0] == 0 and l[1][0] == 1 and l[2][0] == 1 and l.all(func(x: Array) -> bool: return x[1] > 0.1), "sans : %d feinte ; TIR : %d ; DUEL : %d ; lâcher à %.2f, %.2f et %.2f m du sol (%s)" % [l[0][0], l[1][0], l[2][0], l[0][1], l[1][1], l[2][1], l[1][2]])

## PASSE et DUEL ensemble : l'un suit l'autre de peu, dans les deux ordres.
func _personne_passe() -> void:
	for ordre in [5, -5]:
		var garde := 0; var n := 0; var essais := 0; var pris := 0; var duel := 0
		for g in 8:
			var s := partie(20 + g); var per = preload("res://tests/personne.gd").new(g); var fait := false
			while s.t < 60.0 and not fait:
				per.jouer(s, c); var h := s.porteur()
				if c.passe and h != null and h.act == 0 and s.att == 0 and s.tm[0].st == Regles.PLACE and Terrain.zone_dist(Regles.DL - s.dir[0] * h.x, h.z) < 12.0:
					fait = true; var vers := Vector2(c.mx, c.mz); var siffle := false
					for i in range(mini(0, ordre), 45):
						if i != 0: relacher()
						if i <= 0: c.mx = vers.x; c.mz = vers.y
						c.passe = i == 0; c.feinte = i == ordre; s.pas(); s.sons.clear(); siffle = siffle or s.phase != Regles.Phase.JEU
						for e: Dictionary in nouveaux(s): n += int(e.c == "feinte-passe"); pris += int(e.c == "feinte-prise")
					if siffle: continue # une faute sur le porteur au même instant : l'essai ne dit rien
					essais += 1; garde += int(s.b.porteur == h.id); duel += int(h.act == Joueur.DUEL)
				else: s.pas(); s.sons.clear(); vu = s.ev_n
		noter("Une personne : %s, le ballon reste dans la main" % ("PASSE puis DUEL" if ordre > 0 else "DUEL puis PASSE"), essais >= 6 and n >= essais - 1 and garde >= essais - 2 and duel == 0, "%d essais, %d feintes, ballon gardé %d fois, défenseur trompé %d fois" % [essais, n, garde, pris])
