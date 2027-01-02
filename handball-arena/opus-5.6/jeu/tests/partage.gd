extends Node
## Vidéo des dix dernières secondes (partage.gd), la page web étant jouée par le script. godot --headless res://tests/partage.tscn -- <film | match | arrets | ligne>
const I = preload("res://vue/instantane.gd")
const Autre = preload("res://tests/ligne.gd")
const DT := 1.0 / 60.0
var jeu: Node3D
var v: Partage
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Vidéo à partager : %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); Engine.max_fps = 0
	match a[0] if a.size() > 0 else "film":
		"film": _film()
		"match": _match()
		"arrets": await _arrets()
		"ligne": _ligne()
	await get_tree().create_timer(0.3).timeout
	get_tree().quit(1 if ko else 0)
func ouvrir() -> Node3D:
	var j: Node3D = load("res://jeu.tscn").instantiate(); add_child(j); j.set_process(false); j.partage.essai = true
	for i in 10: j._image(DT)
	for o in j.real.chances: j.real.chances[o] = 0.0 # les passages sur le public ont leur propre hasard
	return j
## Joue jusqu'à ce que la condition soit vraie ; faux si elle ne l'est jamais.
func jusque(f: Callable, sec := 200.0) -> bool:
	for i in int(sec * 60.0):
		if f.call(): return true
		jeu._image(DT)
	return false
func ordres() -> Array:
	return v.appels.filter(func(x: Array) -> bool: return x[0] != "son" and x[0] != "image").map(func(x: Array) -> String: return x[0])

# ---------- ce que montre la vidéo
func _film() -> void:
	jeu = ouvrir(); v = jeu.partage
	var tot := {n = 0, place = 0.0, ballon = 0.0, score = 0, passif = 0, propre = 0, humeur = 0.0}; var durees := Vector2(INF, 0.0); var bons := true; var lents := INF; var buts := 0; var voulus := 0; var joues := 0; var tard := 0; var vus := 0; var camera := 0.0; var bref := true
	for g in [3, 4, 5]:
		jeu.jouer(true, 300.0, g, g == 4); jeu.s.passif_max = 4.0 if g == 5 else jeu.s.passif_max # averti presque à chaque attaque
		bref = bref and not v.prete() and not v.bouton.visible
		for quoi: String in ["but", "pause", "but"]:
			if quoi == "but":
				var n: int = jeu.s.score[0] + jeu.s.score[1]
				if not jusque(func() -> bool: return jeu.s.score[0] + jeu.s.score[1] > n and not jeu.rejeu.is_empty()): bons = false; break
				vus += int(v.bouton.visible)
			else:
				jusque(func() -> bool: return jeu.rejeu.is_empty(), 30.0); var t0: float = jeu.s.t; jusque(func() -> bool: return jeu.s.t > t0 + 14.0, 60.0); jeu.basculer_pause()
			var base: int = v._n - v.notes.size(); var score := [jeu.s.score[0], jeu.s.score[1]]; var attente: Dictionary = jeu.rejeu
			v.appels.clear(); v.demander(); bons = bons and v.tourne() and jeu.pause and not jeu.ui.voile.visible and not v.bouton.visible
			var de: int = v.clip.de; var fin: int = v.clip.fin; var t := 0.0; var avant := Vector3.INF; var pas := -1.0
			if quoi == "but": buts += int(v.buts[-1][0] - base > de + 300 and v.buts[-1][0] - base < fin)
			while v.tourne():
				jeu._image(DT); t += DT
				if not v.tourne(): break
				var k := int(jeu.rejeu.i); var a := fposmod(jeu.rejeu.i, 1.0); var f: PackedFloat32Array = jeu.film[k]; var h: PackedFloat32Array = jeu.film[k + 1]; tot.n += 1
				for i in 16: tot.place = maxf(tot.place, Vector2(jeu.gens[i].position.x - lerpf(f[i * I.N + I.X], h[i * I.N + I.X], a), jeu.gens[i].position.z - lerpf(f[i * I.N + I.Z], h[i * I.N + I.Z], a)).length())
				if int(h[I.BALLON + 8]) < 0 and v.clip.lance: tot.ballon = maxf(tot.ballon, jeu.ballon.position.distance_to(Vector3(lerpf(f[I.BALLON], h[I.BALLON], a), lerpf(f[I.BALLON + 1], h[I.BALLON + 1], a), lerpf(f[I.BALLON + 2], h[I.BALLON + 2], a)) + jeu.ecart))
				var n: Array = v.notes[k]; tot.score += int(jeu.ui.l_score[0].text != str(n[0]) or jeu.ui.l_score[1].text != str(n[1]) or jeu.ui.l_temps.text != "%02d:%02d" % [int(n[2]) / 60, int(n[2]) % 60] or jeu.ui.l_passif.visible != (n[6] >= 0) or n[6] >= 0 and jeu.ui.l_passif.get_child(0).text != JeuPassif.texte(n[6])); tot.passif += int(n[6] >= 0)
				tot.humeur = maxf(tot.humeur, absf(jeu.ambiance.debout[0] - n[5][0]) + absf(jeu.ambiance.claque[1] - n[5][3]))
				tot.propre += int(jeu.ui.bords.any(func(b: Dictionary) -> bool: return b.barre.visible) or jeu.anneaux.any(func(x: MeshInstance3D) -> bool: return x.visible) or jeu.repere.visible or jeu.cible.visible or jeu.ui.voile.visible or v.bouton.visible or jeu.ui.bulle.visible or jeu.ui.p_info.modulate.a > 0.0)
				if avant != Vector3.INF and v.clip.lance: camera = maxf(camera, avant.distance_to(jeu.cam.position) / DT)
				avant = jeu.cam.position
				if pas >= 0.0 and v.clip.t == 0.0: lents = minf(lents, jeu.rejeu.i - pas)
				pas = jeu.rejeu.i
			durees = Vector2(minf(durees.x, t), maxf(durees.y, t))
			bons = bons and ordres() == ["debut", "carton", "finir"] and jeu.pause and jeu.ui.voile.visible and jeu.rejeu == attente and score == [jeu.s.score[0], jeu.s.score[1]] and fin - de <= Partage.DUREE
			var attendus: Array = v.sons.filter(func(x: Array) -> bool: return x[0] > base + maxi(0, de - Partage.AMORCE) and x[0] <= base + fin).map(func(x: Array) -> String: return x[1])
			var faits: Array = v.appels.filter(func(x: Array) -> bool: return x[0] == "son"); voulus += attendus.size(); joues += faits.size(); bons = bons and faits.map(func(x: Array) -> String: return x[1]) == attendus
			for x: Array in faits: tard = maxi(tard, x[3] - x[2])
			jeu.basculer_pause()
	noter("le bouton apparaît après un but, et rien n'est proposé avant deux secondes de jeu", vus == 6 and bref, "%d fois sur 6" % vus)
	noter("dix secondes de jeu, le but dedans, puis le menu de pause", bons and buts == 6 and durees.x > 10.0 and durees.y < 17.5, "neuf vidéos de trois matchs, de %.1f à %.1f s avec l'amorce et le carton de fin" % [durees.x, durees.y])
	noter("joueurs et ballon là où ils étaient", tot.place < 0.001 and tot.ballon < 0.001, "%d images ; au pire %.1f mm pour un joueur, %.1f mm pour le ballon" % [tot.n, tot.place * 1000.0, tot.ballon * 1000.0])
	noter("score, chronomètre, décompte du jeu passif et humeur du public sont ceux du moment", tot.score == 0 and tot.humeur < 0.0001 and tot.passif > 120, "%d images pendant un avertissement" % tot.passif)
	noter("ni anneaux, ni tableau de bord, ni menus à l'image", tot.propre == 0)
	noter("tous les sons du passage, dans l'ordre et à leur place", joues == voulus and voulus > 60 and tard <= 1, "%d sons, %d pas de retard au plus" % [voulus, tard])
	noter("ralenti autour du but, caméra du match sans saut", lents < 0.45 and camera < 14.0, "au plus lent %.0f %% de la vitesse ; caméra à %.1f m/s au plus" % [lents * 100.0, camera])

# ---------- le match n'en sait rien
func _match() -> void:
	var suites := []; var videos := 0
	for avec: bool in [false, true]: # un jeu neuf à chaque fois : la caméra part de là où le match précédent l'a laissée
		if jeu: jeu.free()
		jeu = ouvrir(); v = jeu.partage; jeu.jouer(true, 300.0, 8); var l := []; var prochaine := 7.0
		while jeu.s.t < 75.0:
			if avec and jeu.s.t > prochaine:
				prochaine += 9.0; videos += 1; v.demander()
				if videos % 3 == 0: for i in 200: jeu._image(DT)
				if videos % 3 == 0: v.interrompre()
				while v.tourne(): jeu._image(DT)
				jeu.basculer_pause()
			jeu._image(DT); l.append([I.prendre(jeu.s), jeu.rejeu.get("i", -1.0), jeu.ambiance.etat(), jeu.s.alea.state, jeu.c_pos, jeu.ballon.position])
		suites.append(l)
	var ecart := -1; var cam := 0.0; var ballon := 0.0; var loin := 0
	for i in mini(suites[0].size(), suites[1].size()):
		var x: Array = suites[0][i]; var y: Array = suites[1][i]
		if x.slice(0, 4) != y.slice(0, 4): ecart = i; break
		cam = maxf(cam, x[4].distance_to(y[4])); ballon = maxf(ballon, x[5].distance_to(y[5])); loin += int(x[5].distance_to(y[5]) > 0.03)
	noter("le match reprend à l'identique : simulation, ralenti en cours, public et hasard", ecart < 0 and suites[0].size() == suites[1].size() and videos == 8, "%d vidéos en 75 s de jeu, %d images comparées%s" % [videos, suites[0].size(), "" if ecart < 0 else ", écart à l'image %d" % ecart])
	noter("les joueurs la quittent dans leur pose du match : le ballon affiché ne saute pas", ballon < 0.1 and loin <= videos / 2 and cam < 0.005, "au pire %.0f mm pour le ballon, plus de 3 cm sur %d images ; %.1f mm pour la caméra" % [ballon * 1000.0, loin, cam * 1000.0])

# ---------- interruptions
func _arrets() -> void:
	jeu = ouvrir(); v = jeu.partage
	noter("sur une version sans navigateur, rien n'est proposé", not Partage.possible())
	var joue := func(s: float) -> void: jeu.jouer(true, 300.0, 6); jusque(func() -> bool: return jeu.s.t > s, 60.0); v.appels.clear(); v.demander(); for i in 120: jeu._image(DT)
	joue.call(12.0); var ok: bool = v.tourne(); jeu.basculer_pause()
	noter("la touche pause l'annule, sans relancer le match", ok and not v.tourne() and jeu.pause and jeu.ui.voile.visible and ordres() == ["debut", "annuler"])
	await get_tree().process_frame; var tenu := get_viewport().gui_get_focus_owner() as Button
	noter("puis le clavier est de nouveau sur « Reprendre »", tenu != null and tenu.text == "Reprendre")
	joue.call(12.0); ok = v.tourne(); jeu.ui.menu("pause"); jeu._image(DT)
	noter("un menu qui s'ouvre l'interrompt, et la page le dit", ok and not v.tourne() and jeu.ui.voile.visible and v.appels[-1][1].pourquoi == Partage.COUPE)
	joue.call(12.0); ok = v.tourne(); jeu.jouer(true, 300.0, 7); jeu._image(DT)
	noter("un nouveau match l'interrompt et repart de rien", ok and not v.tourne() and not jeu.pause and jeu.rejeu.is_empty() and v.notes.size() < 5 and v.sons.size() < 5)
	jusque(func() -> bool: return jeu.s.t > 1.5); v.demander(); ok = not v.tourne() and not jeu.pause
	jusque(func() -> bool: return jeu.s.t > 4.0); v.demander()
	noter("rien avant deux secondes ; ensuite, la vidéo est plus courte", ok and v.tourne() and v.clip.de == 0)
	while v.tourne(): jeu._image(DT)
	jeu.quitter(); jeu.jouer(true, 8.0, 3); ok = jusque(func() -> bool: return jeu.s.phase == Regles.Phase.FIN, 120.0); jeu._image(DT); var textes: Array = jeu.ui.voile.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return not b.is_queued_for_deletion()).map(func(b: Button) -> String: return b.text)
	v.appels.clear(); v.demander(); ok = ok and v.tourne()
	while v.tourne(): jeu._image(DT)
	noter("en fin de match aussi, et le menu de fin revient", ok and textes.has("Vidéo des 10 dernières secondes") and jeu.ui.page == "fin" and jeu.ui.voile.visible and ordres() == ["debut", "carton", "finir"])
	# au doigt
	jeu.passer_au_tactile(true); jeu.jouer(false, 300.0, 5); var plan: bool = jusque(func() -> bool: return v.bouton.visible, 120.0); var ou: Vector2 = v.bouton.get_global_rect().get_center(); jeu.tactile._poser(0, ou)
	var libre: bool = not jeu.tactile.touche and jeu.tactile.doigts.is_empty(); jeu.tactile._poser(1, ou + Vector2(0, 300)); var ailleurs: bool = jeu.tactile.touche; jeu.tactile.oublier()
	noter("au doigt, le bouton n'abrège pas le ralenti et ne déplace personne", plan and libre and ailleurs and v.bouton.size.y >= 74.0 and v.bouton.text == "Vidéo du but", "bouton de %.0f × %.0f" % [v.bouton.size.x, v.bouton.size.y])
	jusque(func() -> bool: return jeu.rejeu.is_empty() and jeu.but_a < 0, 60.0); var reste := 0.0
	while v.bouton.visible and reste < 20.0: jeu._image(DT); reste += DT
	noter("il s'efface cinq secondes après le ralenti", reste > 4.5 and reste < 5.5, "%.1f s" % reste)

# ---------- deux appareils
func _ligne() -> void:
	var l := [ouvrir(), ouvrir()]; var p := []; var a := Autre.Bout.new(); var b := Autre.Bout.new(); a.autre = b; b.autre = a; var t := 0.0
	for i in 2: p.append(PartieEnLigne.new(null, [a, b][i], i, {ensemble = false, duree = 300.0, duels = false, defense = 2, graine = 21})); l[i].commencer_ligne(p[i])
	var image := func() -> void:
		t += DT * 1000.0
		for i in 2: p[i].fil.set("horloge", t); l[i]._image(DT)
	var n := 0; var attend := 0; var k0 := 0; var filmees := 0
	while p[0].k < 1500 and n < 9000:
		image.call(); n += 1
		if filmees < 2 and p[filmees].k > 500 * (filmees + 1) and l[filmees].rejeu.is_empty():
			var moi: Node3D = l[filmees]; moi.partage.demander(); k0 = p[1 - filmees].k
			if not moi.partage.tourne(): break
			while moi.partage.tourne(): image.call(); attend += int(l[1 - filmees].ui.p_attente.visible and l[1 - filmees].ui.l_attente.text.contains("en pause"))
			if p[1 - filmees].k - k0 > 30: break
			moi.basculer_pause(); filmees += 1
	var communs: Array = p[0]._empreintes.keys().filter(func(x: int) -> bool: return p[1]._empreintes.has(x))
	noter("en ligne, l'autre appareil attend, prévenu, et les deux matchs restent les mêmes", filmees == 2 and attend > 800 and p[0].ecart < 0 and p[1].ecart < 0 and p[0].k >= 1500 and communs.size() >= 2 and communs.all(func(x: int) -> bool: return p[0]._empreintes[x] == p[1]._empreintes[x]), "%d vidéos, %d images d'attente annoncées, %d pas" % [filmees, attend, p[0].k])
