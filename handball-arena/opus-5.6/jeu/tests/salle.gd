extends Node
## Public et sons : réactions aux événements, sifflets, boucles, réglage du son, et aucune influence sur le match. godot --headless tests/salle.tscn
const DT := 1.0 / 60.0
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| %s | salle | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

func ouvrir(graine: int) -> Node3D:
	var jeu: Node3D = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false); jeu.jouer(true, 300.0, graine)
	return jeu

func empreinte(s: Simulation) -> int:
	var l := []
	for e in s.ev: l.append([e.c, e.team, snappedf(e.t, 0.001)])
	return hash([l, s.score, s.b.x, s.b.y, s.b.z])

func _ready() -> void:
	_fichiers()
	await _match()
	await _neutre()
	_compteur()
	await _reglage()
	await get_tree().create_timer(0.3).timeout # le mixeur rend ses flux un peu après l'arrêt
	get_tree().quit(1 if ko else 0)

func _fichiers() -> void:
	var attendus := {}
	for n in ["sifflet_court", "sifflet_long", "corne", "bravo", "murmure", "pression", "applaudissements", "gronde", "tambours"]: attendus[n] = true
	for n in Son.VARIANTES:
		for i in Son.VARIANTES[n]: attendus["%s_%d" % [n, i]] = true
	for c in Combinaisons.LISTE: # annonces criées, une voix par équipe
		if c.has("cri"):
			for i in 2: attendus["cri_%s_%d" % [c.k, i]] = true; attendus["cri_f_%s_%d" % [c.k, i]] = true
	var muets := []; var presents := 0
	for n in attendus:
		var f: AudioStream = load(Son.DOS % n) if ResourceLoader.exists(Son.DOS % n) else null
		if f == null or f.get_length() < 0.2: muets.append(n)
	for f in DirAccess.get_files_at("res://assets/sons"):
		if f.ends_with(".ogg") : presents += 1
	noter("Sons : chaque son du jeu a son fichier, sans fichier inutile", muets.is_empty() and presents == attendus.size(), "%d sons, %d fichiers, manquants : %s" % [attendus.size(), presents, muets])

func _match() -> void:
	var jeu := ouvrir(5); var s: Simulation = jeu.s; var a: Ambiance = jeu.ambiance; var son: Son = jeu.son
	var buts := 0; var bons := 0; var dernier := -99.0; var camp := -1; var leve := [0.0, 0.0]; var sif := 0; var doubles := 0; var retombe := 0; var suivis := 0; var decale := 0.0; var coups := 0
	for k in 60 * 200:
		if k % 60 == 0: await get_tree().process_frame
		jeu._avancer(DT); jeu.rejeu = {}; jeu.but_a = -1; a.maj(DT, s, true); son.maj(DT, s, a, true)
		for e in a.neufs:
			if e.c == "but":
				dernier = s.t; camp = e.team; leve = [0.0, 0.0]; sif = son.joues.get("sifflet_court", 0)
		if camp >= 0:
			for i in 2: leve[i] = maxf(leve[i], a.debout[i])
			if s.t - dernier > 1.2: # un but de la dernière seconde observée n'est pas compté
				buts += 1
				if leve[camp] > 0.9 and leve[1 - camp] < 0.3: bons += 1
				if int(son.joues.get("sifflet_court", 0)) - sif == 2: doubles += 1
				camp = -1
		if a.tambour: coups += 1
		if dernier > 0.0 and absf(s.t - dernier - 9.0) < DT * 0.6:
			suivis += 1
			if a.debout[0] + a.debout[1] < 0.05: retombe += 1
	noter("Public : le camp qui marque se lève, l'autre reste assis", buts >= 2 and bons == buts, "%d buts, %d réactions justes" % [buts, bons])
	noter("Public : les spectateurs se rassoient", suivis > 0 and retombe == suivis, "%d fois sur %d, 9 s après le but" % [retombe, suivis])
	noter("Arbitre : deux coups de sifflet brefs après un but", buts >= 2 and doubles == buts, "%d buts sur %d" % [doubles, buts])
	noter("Kop : tambours pendant les attaques des Hérons, avec des pauses", coups > 60 * 5 and coups < 60 * 100, "%.0f %% du temps" % (100.0 * coups / (60 * 200)))
	# applaudissements : ils gagnent le camp puis s'éteignent peu à peu, au lieu de démarrer et de cesser d'un coup
	var h := Ambiance.new(); var s2 := Simulation.new(); h.maj(DT, s2, true); s2.evt("but", 0, null); var haut := 0.0; var t90 := 0.0; var fin := 0.0; var debut_fin := 0.0
	for k in 60 * 14:
		h.maj(DT, s2, true); s2.t += DT; haut = maxf(haut, h.claque[0])
		if t90 == 0.0 and h.claque[0] > 0.8: t90 = k * DT
		if haut > 0.8 and h.claque[0] < haut - 0.02 and debut_fin == 0.0: debut_fin = k * DT
		if debut_fin > 0.0 and fin == 0.0 and h.claque[0] < 0.05: fin = k * DT - debut_fin
	noter("Public : les applaudissements montent et s'éteignent peu à peu", haut < 0.97 and t90 > 0.7 and fin > 2.5, "%.1f s pour gagner le camp, %.1f s pour s'éteindre, %.0f %% du camp au plus" % [t90, fin, 100.0 * haut])
	# drapeaux : un tir ou un but les anime un peu ; leur phase ne fait jamais de bond
	var pub: Node3D = jeu.salle.public; var h2 := Ambiance.new(); h2.maj(DT, s2, true); var vite := 0.0; var calme := 0.0
	for k in 60 * 8:
		var avant: float = pub.vagues[0]
		if k == 120: s2.evt("tir:suspension", 0, 3)
		if k == 180: s2.evt("but", 0, null)
		s2.t += DT; h2.maj(DT, s2, true); pub.maj(DT, h2)
		var r := fposmod(pub.vagues[0] - avant, TAU * 100.0) / DT
		if k < 100: calme = r
		vite = maxf(vite, r)
	noter("Kop : les drapeaux ne s'emballent pas lors d'un tir ou d'un but", vite < 2.6 and calme > 1.0, "un aller-retour en %.1f s au calme, %.1f s au plus vif" % [TAU / calme, TAU / vite])
	var fait := son.joues.duplicate(); s.evt("poteau-rentrant", 0, 24.0); s.evt("but", 0, null); a.maj(DT, s, true); son.maj(DT, s, a, true)
	var clac: bool = son.joues.get("poteau", 0) == fait.get("poteau", 0) + 1 and son.joues.get("filet", 0) == fait.get("filet", 0)
	for i in 8: a.maj(DT, s, true); son.maj(DT, s, a, true)
	noter("Poteau rentrant : le claquement, puis le filet", clac and son.joues.get("filet", 0) == fait.get("filet", 0) + 1, "poteau %d puis %d, filet %d puis %d" % [fait.get("poteau", 0), son.joues.get("poteau", 0), fait.get("filet", 0), son.joues.get("filet", 0)])
	for i in 60: son.maj(DT, s, a, true) # les coups de sifflet du but précédent
	fait = son.joues.duplicate(); s.evt("arret-temps", 0, 3); s.evt("2min", 0, 3)
	for i in 60: a.maj(DT, s, true); son.maj(DT, s, a, true)
	noter("Arrêt du temps : trois coups de sifflet brefs", son.joues.get("sifflet_court", 0) == fait.get("sifflet_court", 0) + 3 and son.joues.get("sifflet_long", 0) == fait.get("sifflet_long", 0), "%d coups" % (int(son.joues.get("sifflet_court", 0)) - int(fait.get("sifflet_court", 0))))
	var j: Dictionary = son.joues
	noter("Sons du jeu entendus dans un match", ["rebond", "main", "tir", "filet", "crissement", "sifflet_court", "but"].all(func(n): return j.get(n, 0) > 0), str(j))
	jeu.queue_free(); await get_tree().process_frame

## Même graine, avec puis sans salle ni son : le match doit être identique.
func _neutre() -> void:
	var r := []
	for avec in [true, false]:
		var jeu := ouvrir(11)
		for k in 60 * 90:
			if k % 60 == 0: await get_tree().process_frame
			jeu._avancer(DT); jeu.rejeu = {}; jeu.but_a = -1
			if avec: jeu.ambiance.maj(DT, jeu.s, true); jeu.son.maj(DT, jeu.s, jeu.ambiance, true); jeu.salle.maj(DT, jeu.ambiance)
		r.append([empreinte(jeu.s), jeu.s.ev.size()])
		jeu.queue_free(); await get_tree().process_frame
	noter("La salle et le son ne changent rien au match", r[0] == r[1] and r[0][1] > 30, "%d événements identiques" % r[0][1])

func _compteur() -> void:
	var s := Simulation.new(); var a := Ambiance.new(); var lus := 0; var n0: int = s.ev_n
	a.maj(DT, s, true)
	for k in 13000:
		s.evt("passe", 0, null)
		if k % 7 == 6: a.maj(DT, s, true); lus += a.neufs.size()
	a.maj(DT, s, true); lus += a.neufs.size()
	noter("Événements : mémoire bornée, aucun perdu pour la salle", s.ev.size() <= 12000 and s.ev_n - n0 == 13000 and lus == 13000, "%d gardés, %d comptés, %d lus" % [s.ev.size(), s.ev_n - n0, lus])

func _reglage() -> void:
	var jeu := ouvrir(5); var son: Son = jeu.son
	var boucles: bool = son.fonds.values().all(func(j): return j.stream.loop)
	son.niveau = 0; var coupe := AudioServer.is_bus_mute(0)
	son.niveau = 1; var doux := AudioServer.get_bus_volume_db(0); var ouvert := not AudioServer.is_bus_mute(0)
	son.niveau = 2; var fort := AudioServer.get_bus_volume_db(0)
	noter("Son : coupé, doux, fort ; boucles continues", boucles and coupe and ouvert and doux < fort - 6.0, "doux %.0f dB, fort %.0f dB" % [doux, fort])
	var compte := func() -> int:
		var n := 0
		for mm in jeu.salle.public.groupes: n += mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
		return n
	var plein: int = compte.call(); jeu.salle.public.alleger(true); var peu: int = compte.call(); jeu.salle.public.alleger(false)
	noter("Public allégé quand la machine peine, puis rétabli", peu < plein * 0.8 and peu > plein * 0.5 and compte.call() == plein, "%d spectateurs, %d en allégé" % [plein, peu])
	jeu.set_process(true)
	for etat in [0, 2]:
		for bas in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = KEY_N; e.keycode = KEY_N; e.pressed = bas
			Input.parse_input_event(e)
			for i in 3: await get_tree().process_frame
		if son.niveau != etat: noter("Touche N", false, "niveau %d au lieu de %d" % [son.niveau, etat])
	noter("Touche N : coupe et rétablit le son", son.niveau == 2, "")
	jeu.set_process(false)
	jeu.ambiance.tambour = true; son.maj(DT, jeu.s, jeu.ambiance, true)
	var bat: bool = son.fonds.tambours.playing and not son.fonds.tambours.stream_paused
	son.maj(0.0, jeu.s, jeu.ambiance, true)
	noter("Pause : le tambour s'arrête avec les mains du kop", bat and son.fonds.tambours.stream_paused, "")
	# fin du match : les applaudissements retombent ; menu principal : silence
	jeu.jouer(true, 120.0, 3); jeu.ambiance.claque = [1.0, 1.0]; jeu.ambiance.gronde = 1.0
	for i in 60: son.maj(DT, jeu.s, jeu.ambiance, true)
	son.jouer("corne", 0.5); son.jouer("sifflet_long", 0.4, Vector3.ZERO, 1.0, 0.8)
	var fort_: float = son.fonds.applaudissements.volume_linear
	jeu.pause = true; jeu.ui.menu("fin")
	for i in 240: son.maj(0.0, jeu.s, jeu.ambiance, true)
	noter("Fin du match : les applaudissements retombent", fort_ > 0.1 and not son.fonds.applaudissements.playing and not son.fonds.gronde.playing, "de %.2f à 0 en 4 s" % fort_)
	jeu.ambiance.tambour = true; jeu.pause = false; son.maj(DT, jeu.s, jeu.ambiance, true); son.jouer("corne", 0.5)
	jeu.s.phase = Regles.Phase.MENU; jeu.ui.menu("accueil")
	for i in 30: son.maj(0.0 if i & 1 else DT, jeu.s, jeu.ambiance, true)
	var restes: Array = (son._voix + son.fonds.values()).filter(func(x): return x.playing)
	noter("Menu principal : silence après un match", restes.is_empty() and son._file.is_empty(), "%d son en cours après une demi-seconde" % restes.size())
	jeu.jouer(true, 120.0, 3)
	for i in 60: son.maj(DT, jeu.s, jeu.ambiance, true)
	noter("Nouveau match : le public revient", son.fonds.murmure.playing and son.fonds.murmure.volume_linear > 0.15, "")
	jeu.queue_free(); await get_tree().process_frame
