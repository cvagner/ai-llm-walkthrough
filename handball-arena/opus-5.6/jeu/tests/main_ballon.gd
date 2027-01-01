extends Node
## Écart entre le ballon affiché et la main affichée du porteur, pour chaque geste de tir. godot --headless tests/main_ballon.tscn
func _ready() -> void:
	var jeu: Node3D = load("res://jeu.tscn").instantiate()
	add_child(jeu)
	jeu.set_process(false)
	var ko := 0
	for g in Gestes.TIRS.size():
		jeu.s.alea.seed = 3
		jeu.entrainer("tir", g)
		var pire := 0.0; var quand := 0.0; var n := 0; var som := 0.0
		for k in 2400:
			if k >= 700 and n > 0: break # un kung-fu demande parfois plusieurs essais
			if k % 60 == 0: await get_tree().process_frame # rend la main au moteur : sinon ses files d'attente gonflent et la fermeture dure 30 s
			jeu._avancer(1.0 / 60.0); jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(1.0 / 60.0)
			var s: Simulation = jeu.s
			if s.b.etat != Regles.B_TENU: continue
			var q := s.p[s.b.porteur]
			if q.act != Joueur.TIR or q.hold_t < 0.09: continue # les premières images : il attrape le ballon
			var p: Personnage = jeu.gens[q.id]
			var c := "L " if q.lefty else "R "
			var m: Vector3 = p.sk.global_transform * p.sk.get_bone_global_pose(p.b[c + "Finger2"]).origin
			var e: float = m.distance_to(jeu.ballon.position)
			n += 1; som += e
			if e > pire: pire = e; quand = q.at / q.ad
		var ok := n > 0 and pire < 0.20
		if not ok: ko += 1
		print("| Ballon en main : %s | affichage | %s | %.0f cm au plus entre le ballon et la base des doigts (moyenne %.0f, au geste %.2f) |" % [Gestes.TIRS[g].nom, "réussi" if ok else "**ÉCHEC**", pire * 100, som / maxf(1, n) * 100, quand])
	# dribble : chaque trajet affiché, main vers sol et sol vers main, doit être une droite ; le rebond est dans la course
	jeu.s = Simulation.new(); jeu.s.commandes.assign([jeu.cmd, jeu.cmd2]); jeu.s.creer_joueurs() # rien ne reste des exercices : toujours le même match
	jeu.s.def_sys = [0, 0]; jeu.jouer(true, 300.0, 7)
	var pts: Array[Vector3] = []; var ecarts := {descente = 0.0, montee = 0.0}; var traj := 0; var avance := 0.0; var avances := 0
	var sens := 0; var vu := 0; var montees := 0; var hautes := 0; var v0 := Vector2.ZERO; var p0 := Vector2.ZERO; var virages := 0
	for k in 60 * 170:
		if k % 60 == 0: await get_tree().process_frame
		var t0: float = jeu.s.t
		for essai in 5: # un pas de simulation exactement, même dans le ralenti qui suit un but
			if jeu.s.t == t0: jeu._avancer(1.0 / 60.0)
		jeu.acc = 0.0; jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(1.0 / 60.0)
		var tr: float = jeu.apres[Instantane.TRAJET]
		var q: Joueur = jeu.s.porteur()
		var en_vol: bool = q != null and q.drib and tr > 0.0
		var sn := vu; vu = jeu.s.b.sens if en_vol else 0 # l'écran montre le pas précédent
		if sn != sens:
			if pts.size() >= 6:
				var u := (pts[-1] - pts[0]).normalized()
				var cle := "descente" if sens > 0 else "montee"
				var vire := sens < 0 and q != null and (Vector2(q.vx, q.vz).distance_to(v0) > 0.8 or Vector2(q.x, q.z).distance_to(p0 + v0 * pts.size() / 60.0) > 0.08) # le ballon suit la main d'un joueur qui tourne, freine, accélère ou se fait bousculer
				if vire: virages += 1
				if sens > 0 or sn == 0 and q != null and q.drib and not vire:
					var loin := 0.0
					for x in pts: loin = maxf(loin, (x - pts[0]).cross(u).length())
					ecarts[cle] = maxf(ecarts[cle], loin); hautes += int(sens < 0 and loin > 0.08)
					traj += 1; montees += 1 if sens < 0 else 0
				if sens > 0 and q != null and q.vitesse() > 3.0:
					avance += (pts[-1] - Vector3(q.x, 0, q.z)).dot(Vector3(q.vx, 0, q.vz).normalized()); avances += 1
			pts.clear(); sens = sn
			if q != null: v0 = Vector2(q.vx, q.vz); p0 = Vector2(q.x, q.z)
		if sn != 0: pts.append(jeu.ballon.position)
	# un vrai rebond de 0,25 s s'écarte déjà de 7,7 cm de la droite sous l'effet de la gravité (g t² / 8) : une remontée sur cinquante peut dépasser 8 cm
	var ok3: bool = traj > 20 and montees > 5 and ecarts.descente < 0.03 and ecarts.montee < 0.10 and hautes <= montees / 50.0
	if not ok3: ko += 1
	print("| Dribble : trajets rectilignes entre la main et le sol | demande | %s | %d trajets dont %d montées, écart à la droite %.1f cm au plus en descente, %.1f cm en montée (hors %d changements d'allure ou bousculades) ; rebond %.2f m devant le joueur en course |" % ["réussi" if ok3 else "**ÉCHEC**", traj, montees, ecarts.descente * 100, ecarts.montee * 100, virages, avance / maxf(1, avances)])
	# têtes : inclinaison affichée, mesurée sur le squelette pendant un match
	jeu.s.def_sys = [0, 0]; jeu.jouer(true, 300.0, 7)
	var tete := 0.0; var basse := 0; var total := 0
	for k in 60 * 40:
		if k % 60 == 0: await get_tree().process_frame
		jeu._avancer(1.0 / 60.0); jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(1.0 / 60.0)
		if k % 10 or k < 60: continue
		for i in 14:
			var q: Joueur = jeu.s.p[i]
			if q.off or q.act == Joueur.RAMASSE: continue
			var p: Personnage = jeu.gens[i]
			var av: Vector3 = (p.sk.get_bone_global_pose(p.b["Head"]).basis.get_rotation_quaternion() * p.droit["Head"].inverse()) * Vector3(0, 0, 1)
			var a := rad_to_deg(asin(clampf(av.y, -1.0, 1.0)))
			tete += a; total += 1
			if a < -20.0: basse += 1
	var ok2 := tete / total > -8.0 and basse < total * 0.05
	if not ok2: ko += 1
	print("| Têtes droites pendant le match | demande | %s | inclinaison moyenne %.0f°, %.1f %% du temps à plus de 20° vers le bas |" % ["réussi" if ok2 else "**ÉCHEC**", tete / total, 100.0 * basse / total])
	get_tree().quit(1 if ko else 0)
