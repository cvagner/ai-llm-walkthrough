extends Node
## Parades du gardien, sur le personnage affiché et dans la simulation : il ne reste jamais planté sous un ballon qui le lobe, ses gestes varient, sa main est là où le ballon la touche. godot --headless tests/gardien.tscn
var jeu: Node3D
var ko := 0

func noter(nom: String, ok: bool, detail: String) -> void:
	print("| %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func os(p: Personnage, nom: String) -> Vector3:
	return (p.sk.global_transform * p.sk.get_bone_global_pose(p.b[nom])).origin
func avancer() -> void:
	jeu.s.pas(); jeu.s.sons.clear(); jeu.apres = Instantane.prendre(jeu.s); jeu.avant = jeu.apres
	jeu.acc = 0.0; jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(1.0 / 60.0)

func _ready() -> void:
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false)
	if OS.get_cmdline_user_args().has("repos"): # le plus long, à part
		_au_repos(); get_tree().quit(1 if ko else 0); return
	for x in [["Lob", Gestes.LOB, 0.7], ["Chabala", Gestes.CHABALA, 0.8], ["Roucoulette", Gestes.ROUCOULETTE, 0.95]]: _trompe(x[0], x[1], x[2])
	_varie(); _seul(); _colle()
	get_tree().quit(1 if ko else 0)

## En match : bras au repos après un but et quand son équipe attaque, en garde quand l'adversaire approche. Hauteur de la main la plus haute, puis de la plus basse.
func _au_repos() -> void:
	var s: Simulation = jeu.s
	s.alea.seed = 15; jeu.jouer(true, 240.0, 15); s.auto = true
	var apres: Array[float] = []; var attaque: Array[float] = []; var garde: Array[float] = []; var buts := 0; var total := 0; var calme := [0.0, 0.0]; var der := [0.0, 0.0]; var saut := 0.0
	var but_t := -99.0; var loin := 0.0; var poses := 0; var coin := 0
	while s.t < 65.0 and s.phase != Regles.Phase.FIN:
		avancer()
		if s.score[0] + s.score[1] > total: total = s.score[0] + s.score[1]; buts += 1; but_t = s.t
		if s.t - but_t > 0.5 and s.t - but_t < 6.0: # les deux pieds du même côté du bassin : penché, il y passe un instant (0,35 m) ; au-delà, il serait assis en l'air
			for i in 16:
				var x: Joueur = s.p[i]
				if x.off or x.act != 0 or x.y > 0.02 or x.ch_t > 0.0 or x.ge_t > 0.0 or i % 7 == 0 and i < 14: continue
				var b := os(jeu.gens[i], "Pelvis"); var l := (os(jeu.gens[i], "L Foot") - b) * Vector3(1, 0, 1); var r := (os(jeu.gens[i], "R Foot") - b) * Vector3(1, 0, 1)
				poses += 1; coin += int(x.arbitre and absf(x.x) < 20.0 and Terrain.zone_dist(Regles.DL - absf(x.x), x.z) < 6.0)
				if l.dot(r) > 0.0: loin = maxf(loin, minf(l.length(), r.length()))
		for i in 2:
			var k: Joueur = s.p[i * 7]; var p: Personnage = jeu.gens[i * 7]
			var g := os(p, "L Hand").y / k.h; var d := os(p, "R Hand").y / k.h; var haut := maxf(g, d)
			if k.act == 0 and not k.recv and absf(haut - der[i]) < 1.0 and der[i] > 0.0: saut = maxf(saut, absf(haut - der[i]) * 60.0)
			der[i] = haut
			var occupe := k.act != 0 or k.recv or s.b.porteur == k.id and s.b.etat == Regles.B_TENU or k.pt > 0.0 or k.off
			var h := s.porteur()
			var quoi := 1 if s.phase == Regles.Phase.ARRET and s.rs.type == "eng" else 2 if s.phase == Regles.Phase.JEU and h != null and h.team == k.team else 3 if s.phase == Regles.Phase.JEU and h != null and h.team != k.team and Vector2(h.x - k.x, h.z - k.z).length() < 13.0 else 0
			calme[i] = calme[i] + 1.0 / 60.0 if not occupe and quoi > 0 and quoi == int(p.get_meta("quoi", 0)) else 0.0
			p.set_meta("quoi", quoi)
			if calme[i] < 0.8: continue
			if quoi == 1: apres.append(haut)
			elif quoi == 2: attaque.append(haut)
			else: garde.append(minf(g, d))
	for l in [apres, attaque, garde]: l.sort()
	var q := func(l: Array[float], part: float) -> float: return l[int((l.size() - 1) * part)] if l.size() else -1.0
	noter("Gardien : il laisse retomber les bras après un but, et quand son équipe attaque", buts >= 2 and apres.size() > 200 and q.call(apres, 1.0) < 1.25 and q.call(attaque, 1.0) < 1.25, "%d buts ; main à %.2f m au plus après un but, %.2f m quand son équipe a le ballon" % [buts, q.call(apres, 1.0), q.call(attaque, 1.0)])
	noter("Arbitres et joueurs : les pieds restent sous le corps après un but, même dans l'angle de la surface", poses > 3000 and coin > 20 and loin < 0.42, "%d poses, dont %d d'un arbitre dans la surface ; %.2f m au pire" % [poses, coin, loin])
	noter("Gardien : en garde dès que l'adversaire approche", garde.size() > 200 and q.call(garde, 0.02) > 1.35 and saut < 8.0, "les deux mains au-dessus de %.2f m, 98 %% du temps ; main à %.1f m/s au plus" % [q.call(garde, 0.02), saut])

## Exercices de tir : du lâcher jusqu'au but, plus longue durée sans bouger, et distance entre sa main et le ballon.
func _trompe(nom: String, type: int, pres: float) -> void:
	var fige := 0.0; var proches: Array[float] = []; var leve := 0
	for graine in 12:
		jeu.s.alea.seed = graine; jeu.entrainer("tir", type)
		var k := -1; var arret := 0.0; var mini := 9.0; var der: Array[Vector3] = []; var haut := 0.0
		for i in 900:
			avancer()
			var b: Regles.Ballon = jeu.s.b
			if k < 0:
				if b.etat == Regles.B_VOL and b.kind == Regles.K_TIR: k = (1 - jeu.s.p[b.tireur].team) * 7
				else: continue
			if b.etat != Regles.B_VOL or b.kind != Regles.K_TIR: break
			var p: Personnage = jeu.gens[k]; var ici: Array[Vector3] = [os(p, "L Hand"), os(p, "R Hand"), os(p, "Pelvis")]
			for c in 2: mini = minf(mini, ici[c].distance_to(Vector3(b.x, b.y, b.z))); haut = maxf(haut, ici[c].y)
			if not der.is_empty():
				var v := 0.0
				for c in 3: v = maxf(v, ici[c].distance_to(der[c]) * 60.0)
				arret = arret + 1.0 / 60.0 if v < 0.3 else 0.0
				fige = maxf(fige, arret)
			der = ici
		if k >= 0: proches.append(mini); leve += 1 if haut > 1.7 else 0
	proches.sort()
	var med: float = proches[proches.size() / 2] if proches.size() else 9.0
	noter("%s : le gardien trompé va chercher le ballon" % nom, proches.size() >= 10 and fige < 0.30 and med < pres and (type == Gestes.ROUCOULETTE or leve >= proches.size() * 0.8), "%d tirs ; immobile %.2f s au plus ; sa main passe à %.2f m du ballon (médiane), au pire %.2f m ; bras levé au-dessus de 1,70 m %d fois" % [proches.size(), fige, med, proches[-1] if proches.size() else 9.0, leve])

## Sur plusieurs matchs : aucun geste ne domine, le ballon repoussé ne revient pas toujours au même endroit, et le gardien lobé en match bouge aussi.
func _varie() -> void:
	var n := {}; var total := 0; var ou := {}; var fige := 0.0; var lobes := 0
	for graine in 6: # trois matchs, et jusqu'à six tant qu'aucun ballon n'est sorti derrière la ligne : cela n'arrive que 0,6 fois par match
		if graine >= 3 and ou.size() == 4: break
		var s := Simulation.new(); s.alea.seed = graine; s.creer_joueurs(); s.auto = true; s.def_sys = [graine % 3, graine % 3]; s.debuter(graine, 300.0)
		var suite := -1.0; var k0 := -1; var arret := 0.0; var der: Array[Vector3] = []
		while s.phase != Regles.Phase.FIN and s.t < 900.0:
			var k := s.ev.size(); s.pas()
			if s.b.etat == Regles.B_VOL and s.b.kind == Regles.K_TIR and s.b.tir in [Gestes.LOB, Gestes.CHABALA] and absf(s.b.x) < Regles.DL and not s.p[(1 - s.p[s.b.tireur].team) * 7].off:
				var g := s.p[(1 - s.p[s.b.tireur].team) * 7]; var ici: Array[Vector3] = [g.mg, g.md, Vector3(g.x, g.y, g.z)]; var v := 0.0
				if k0 != g.id: k0 = g.id; lobes += 1; der = ici; arret = 0.0
				for c in 3: v = maxf(v, ici[c].distance_to(der[c]) * 60.0)
				arret = arret + 1.0 / 60.0 if v < 0.3 else 0.0; fige = maxf(fige, arret); der = ici
			else: k0 = -1
			for i in range(k, s.ev.size()):
				var c: String = s.ev[i].c
				if c.begins_with("parade:"): n[c.substr(7)] = n.get(c.substr(7), 0) + 1; total += 1
				if c == "arret": suite = s.t
				elif suite >= 0.0 and s.t - suite < 4.0 and c in ["bloque", "ramasse", "reprise:touche", "reprise:renvoi"]: ou[c] = ou.get(c, 0) + 1; suite = -1.0
	var plus := 0; var nom := ""
	for g in n: if n[g] > plus: plus = n[g]; nom = g
	noter("Parades variées", n.size() >= 9 and plus < total * 0.35, "%d parades, %d gestes différents, le plus fréquent (%s) %d %%" % [total, n.size(), nom, 100 * plus / maxi(1, total)])
	noter("Lobs et chabalas en match : le gardien bouge jusqu'au bout", lobes >= 1 and fige < 0.35, "%d tirs ; immobile %.2f s au plus" % [lobes, fige])
	noter("Ballons arrêtés : bloqués, repoussés, déviés en touche ou derrière", ou.size() == 4, "bloqués %d, repoussés devant %d, touche %d, derrière la ligne %d" % [ou.get("bloque", 0), ou.get("ramasse", 0), ou.get("reprise:touche", 0), ou.get("reprise:renvoi", 0)])

## Une personne part seule au but et lobe le gardien sorti à sa rencontre : il en touche une partie, mais le lob reste un bon choix.
func _seul() -> void:
	var r := RandomNumberGenerator.new(); r.seed = 5; var n := 0; var touches := 0; var buts := 0
	for i in 80:
		var s := Simulation.new(); s.alea.seed = i; s.creer_joueurs(); s.auto = false; s.vs_actif = false
		var c := Commande.new(); s.commandes.assign([c]); s.debuter(i, 300.0); c.aide = true; c.geste = Gestes.LOB
		var q: Joueur = null
		for k in 1200: # il engage d'une passe, puis prend le ballon
			var h := s.porteur(); var a_lui := s.phase == Regles.Phase.JEU and h != null and h.team == 0 and h.role != 0 and h.ctrl >= 0
			if a_lui and not s.coup_jete: q = h; break
			c.passe = a_lui and k % 20 == 0; s.pas()
		if q == null: continue
		var d: float = s.dir[0]; var loin := r.randf_range(6.5, 9.5); var arme := r.randi_range(6, 24); var t := 0; var k0 := -1; var fin := 0; var touche := false; var but := false
		q.x = d * 5.0; q.z = r.randf_range(-5.0, 5.0)
		for j in range(1, 7): # tous les autres sont restés derrière
			s.p[7 + j].x = -d * (3.0 + j); s.p[7 + j].z = -7.5 + 2.0 * j
			if s.p[j] != q: s.p[j].x = -d * (2.0 + j); s.p[j].z = 7.5 - 2.0 * j
		while fin < 110 and not but and s.t < 90.0:
			var v := Vector2(d * Regles.DL - q.x, -q.z); var libre := k0 < 0 and s.porteur() == q and q.act == Joueur.RIEN
			if libre and v.length() <= loin: t += 1
			c.mx = v.normalized().x if libre and t == 0 else 0.0; c.mz = v.normalized().y if libre and t == 0 else 0.0; c.vise_auto = true; c.tir = libre and t > 0 and t <= arme
			s.pas()
			if k0 < 0 and s.b.etat == Regles.B_VOL and s.b.kind == Regles.K_TIR: k0 = s.ev_n
			if k0 < 0: continue
			fin += 1
			for e in s.ev.slice(maxi(0, s.ev.size() - (s.ev_n - k0))): touche = touche or e.c == "arret"; but = but or e.c == "but"
		if k0 < 0: continue
		n += 1; touches += int(touche); buts += int(but)
	noter("Seul face au gardien : le lob reste un bon choix, mais il en touche", n >= 60 and touches >= n * 0.12 and buts >= n * 0.60, "%d lobs ; touchés %d %%, buts %d %%" % [n, 100 * touches / maxi(1, n), 100 * buts / maxi(1, n)])

## La main qui arrête le ballon, dans la simulation, et celle qu'on voit ; aucun saut d'une pose à l'autre, aucun pied sous le sol.
func _colle() -> void:
	jeu.s.def_sys = [0, 1]; jeu.jouer(true, 300.0, 7)
	var main: Array[float] = []; var pied: Array[float] = []; var vite := 0.0; var bas := 9.0; var der := {}
	for k in 60 * 75:
		avancer()
		for i in [0, 7]:
			var q: Joueur = jeu.s.p[i]; var p: Personnage = jeu.gens[i]; var ici := {}
			for x in ["L Hand", "R Hand", "L Foot", "R Foot", "Pelvis"]: ici[x] = os(p, x)
			if q.pt > 0.0 and der.has(i) and not q.off:
				for x in ici: vite = maxf(vite, ici[x].distance_to(der[i][x]) * 60.0)
				if q.pj >= 1.0: bas = minf(bas, minf(os(p, "L Toe0").y, os(p, "R Toe0").y))
			der[i] = ici
			if q.act != Joueur.PARADE or q.pt < 1.0: continue
			for c in 2:
				var x := "L " if c == 0 else "R "
				main.append((ici[x + "Hand"] + (os(p, x + "Finger2") - ici[x + "Hand"]) * 0.85).distance_to(q.mg if c == 0 else q.md))
				if q.pj >= 1.0: pied.append((ici[x + "Foot"] - Vector3(0, Parades.CHEVILLE * q.h, 0)).distance_to(q.pieds[c]))
	main.sort(); pied.sort()
	var m95: float = main[int(main.size() * 0.95)]; var p95: float = pied[int(pied.size() * 0.95)]
	noter("Main affichée et main qui arrête le ballon au même endroit", main.size() > 300 and main[main.size() / 2] < 0.05 and m95 < 0.12 and p95 < 0.05, "%d mains : écart médian %.1f cm, 95 %% sous %.1f cm, pire %.1f cm ; pieds : 95 %% sous %.1f cm" % [main.size(), main[main.size() / 2] * 100.0, m95 * 100.0, main[-1] * 100.0, p95 * 100.0])
	# la main va au plus à 12 m/s par rapport au corps, qui bouge aussi : 18 m/s, soit 30 cm en une image, serait un saut
	noter("Parades sans saut d'une pose à l'autre", vite < 18.0 and bas > -0.01, "point le plus rapide du corps %.1f m/s ; orteils à %.1f cm du sol au plus bas" % [vite, bas * 100.0])
