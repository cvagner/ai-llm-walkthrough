extends Node
## Niveaux d'image : choix dans les réglages, passage à « Très légère » et retour, baisse automatique, aucune influence sur le match. godot --headless tests/image.tscn
const I = preload("res://vue/instantane.gd")
const JEU := preload("res://jeu.gd")
const DT := 1.0 / 60.0
var jeu: Node3D
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Image : %s | affichage | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
func images(n: int) -> void:
	for i in n: await get_tree().process_frame
func ouvrir() -> void:
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false)
func fermer() -> void:
	jeu.queue_free(); await images(2)

func _ready() -> void:
	Engine.max_fps = 0
	JEU.reglages = "user://essai-image.cfg"; _oublier() # ni lire ni changer les réglages de la personne qui joue sur cet ordinateur
	ouvrir()
	await _reglages()
	_retour()
	_leger()
	_baisse()
	await fermer()
	await _garde()
	_oublier()
	await _match()
	await get_tree().create_timer(0.3).timeout # le mixeur rend ses flux un peu après l'arrêt
	get_tree().quit(1 if ko else 0)

func _oublier() -> void:
	if FileAccess.file_exists(JEU.reglages): DirAccess.remove_absolute(ProjectSettings.globalize_path(JEU.reglages))
## Le choix fait à la main se retrouve au lancement suivant ; ni une baisse automatique ni un fichier abîmé ne le changent.
func _garde() -> void:
	var suite := []
	ouvrir(); jeu.tactile.actif = true; jeu.choisir_qualite(jeu.ELEVEE); jeu._regler_qualite(jeu.LEGERE); await fermer()
	ouvrir(); suite.append(jeu.qualite); suite.append(JEU.qualite_de_depart(true)); await fermer()
	for texte in ["[image]\nniveau=\"Inconnue\"\n", "[image]\nniveau=7\n", "pas un fichier de réglages"]:
		var f := FileAccess.open(JEU.reglages, FileAccess.WRITE); f.store_string(texte); f.close()
		suite.append(JEU.qualite_de_depart(true))
	noter("le niveau choisi est gardé au lancement suivant", suite == [JEU.ELEVEE, JEU.ELEVEE, JEU.TRES_LEGERE, JEU.TRES_LEGERE, JEU.TRES_LEGERE], str(suite))

## Écrans de téléphone, en pixels : Pixel 4a, 16:9 et 20:9.
func _reglages() -> void:
	noter("un ordinateur démarre en « Normale », un téléphone en « Très légère »", jeu.qualite == jeu.NORMALE and jeu.qualite_de_depart(true) == jeu.TRES_LEGERE and jeu.qualite_de_depart(false) == jeu.NORMALE)
	jeu.tactile.actif = true
	var mal := []; var vus := 0
	for e in [Vector2i(2340, 1080), Vector2i(1334, 750), Vector2i(2400, 1080)]:
		get_window().size = e; get_window().content_scale_factor = 1.6; await images(3)
		jeu.ui.menu("reglages"); await images(3)
		var rangee := _rangee()
		vus += rangee.size()
		var fin := 0.0
		for b: Button in rangee:
			var r := b.get_global_rect()
			if r.position.x < fin or r.end.x > jeu.tactile.size.x or r.size.y < 70.0 or b.get_minimum_size().x > r.size.x + 0.5: mal.append("%s %s sur %s" % [b.text, r, e])
			fin = r.end.x
	noter("quatre niveaux et « Mesures » sur une rangée, dans l'écran du téléphone", mal.is_empty() and vus == 15, "trois écrans" if mal.is_empty() else str(mal))
	var suite := []
	for i in [jeu.TRES_LEGERE, jeu.ELEVEE, jeu.LEGERE]:
		_rangee()[i].pressed.emit(); await images(2); suite.append(jeu.qualite)
	noter("chaque bouton donne son niveau", suite == [jeu.TRES_LEGERE, jeu.ELEVEE, jeu.LEGERE], str(suite.map(func(q): return jeu.QUALITES[q])))
	get_window().content_scale_factor = 1.0
func _rangee() -> Array:
	return jeu.ui.voile.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion() and (b.text in jeu.QUALITES or b.text == "Mesures"))

## Tout ce que l'image change dans la scène, objet par objet.
func etat() -> Dictionary:
	var v := get_viewport(); var e := {}
	e["vue"] = [v.msaa_3d, snappedf(v.scaling_3d_scale, 0.001), v.mesh_lod_threshold, jeu.salle.lampes.map(func(l): return [l.visible, l.shadow_enabled]), jeu.salle.monde.glow_enabled, jeu.ombres.multimesh.visible_instance_count]
	var l: Array = jeu.salle.find_children("*", "GeometryInstance3D", true, false)
	for g in jeu.gens: l.append_array(g.sk.get_children())
	for m: GeometryInstance3D in l:
		var mat := m.material_override
		e[m] = [m.visible, mat, mat.shader.resource_path if mat is ShaderMaterial else "", mat.render_priority if mat != null else 0, snappedf(m.lod_bias, 0.0001), m.cast_shadow, m.multimesh.visible_instance_count if m is MultiMeshInstance3D else 0]
	return e
func _retour() -> void:
	# la version d'avant « Très légère » : anticrénelage, échelle, seuil de détail, ombres des lampes, halo, ombres au sol
	var voulu := {
		jeu.LEGERE: [Viewport.MSAA_DISABLED, 0.77, 1.0, [true, false], true, 32],
		jeu.NORMALE: [Viewport.MSAA_2X, 1.0, 1.0, [true, true], true, 32],
		jeu.ELEVEE: [Viewport.MSAA_4X, 1.0, 1.0, [true, true], true, 32]}
	var mal := []; var n := 0
	for q in voulu:
		jeu._regler_qualite(q)
		var avant := etat(); var vu: Array = avant["vue"].duplicate(); vu[3] = vu[3].slice(0, 2).map(func(l): return l[1])
		if vu != voulu[q]: mal.append("%s : %s" % [jeu.QUALITES[q], vu])
		if avant.values().any(func(x): return x[2] is String and x[2].contains("/leger/")): mal.append("%s : matériau léger" % jeu.QUALITES[q])
		jeu._regler_qualite(jeu.TRES_LEGERE); jeu._regler_qualite(jeu.TRES_LEGERE); jeu._regler_qualite(q)
		var apres := etat(); n = apres.size()
		if apres != avant: mal.append("%s : %d objets changés" % [jeu.QUALITES[q], avant.keys().filter(func(k): return apres.get(k) != avant[k]).size() + absi(apres.size() - avant.size())])
	noter("les trois autres niveaux ressortent intacts d'un passage par « Très légère »", mal.is_empty() and n > 100, "%d objets comparés" % n if mal.is_empty() else str(mal))

func _leger() -> void:
	jeu._regler_qualite(jeu.LEGERE)
	var compte := func() -> int: return etat().values().filter(func(x): return x[0] is bool and x[0]).size()
	var avant: int = compte.call(); jeu._regler_qualite(jeu.TRES_LEGERE); var apres: int = compte.call()
	var lents := []
	for k in etat():
		if not k is GeometryInstance3D or not k.is_visible_in_tree(): continue
		var m: Material = k.material_override
		if m is ShaderMaterial and not m.shader.code.contains("unshaded") or m is StandardMaterial3D and m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED: lents.append("%s %s" % [k.get_path(), m])
	noter("en « Très légère », aucune surface de la salle ni des joueurs ne passe par les lampes", lents.is_empty(), "%d objets au lieu de %d" % [apres, avant] if lents.is_empty() else str(lents.slice(0, 3)))
	var places := 0; var reste := 0
	for mm: MultiMesh in jeu.salle.public.groupes: places += mm.instance_count; reste += mm.visible_instance_count
	noter("les tribunes restent garnies", reste > places * 0.6, "%d spectateurs sur %d" % [reste, places])

## Deux tranches de 180 images trop lentes, ou assez rapides.
func jouer_lentement(dt: float, tranches := 2) -> void:
	for i in 120 + 180 * tranches: jeu._surveiller(dt)
func _baisse() -> void:
	jeu.jouer(true, 300.0, 3); jeu.pause = false
	var s: Simulation = jeu.s; s.phase = Regles.Phase.JEU
	var suite := []; var v := get_viewport()
	jeu._baisse = 0; jeu._regler_qualite(jeu.LEGERE); jouer_lentement(DT, 4); suite.append(jeu.qualite)
	jouer_lentement(0.03); var attend: bool = jeu.qualite == jeu.LEGERE and s.phase == Regles.Phase.JEU
	s.phase = Regles.Phase.ARRET
	for i in 3: jeu._surveiller(0.03)
	attend = attend and jeu.qualite == jeu.LEGERE
	var annonce: bool = jeu.ui.l_info.text.contains("Très légère") # avant l'à-coup, pas après
	jeu._surveiller(0.03); suite.append(jeu.qualite); s.phase = Regles.Phase.JEU
	jouer_lentement(DT, 4); suite.append(snappedf(v.scaling_3d_scale, 0.01)); jouer_lentement(0.03); suite.append(snappedf(v.scaling_3d_scale, 0.01))
	noter("« Légère » trop lente passe à « Très légère », puis réduit encore la 3D", suite == [jeu.LEGERE, jeu.TRES_LEGERE, 0.6, 0.5], str(suite))
	noter("le passage attend un arrêt de jeu et s'annonce avant", attend and annonce)
	jeu._baisse = 0; jeu._regler_qualite(jeu.LEGERE); var lent := 0.0
	while jeu.qualite == jeu.LEGERE and lent < 60.0: jeu._surveiller(0.07); lent += 0.07
	noter("sans arrêt de jeu, un appareil très lent y passe quand même", jeu.qualite == jeu.TRES_LEGERE and lent < 30.0, "en %.0f s à 14 images par seconde" % lent)
	jeu.choisir_qualite(jeu.LEGERE); jouer_lentement(0.03, 6)
	noter("remonter l'image à la main arrête la baisse automatique", jeu.qualite == jeu.LEGERE and is_equal_approx(v.scaling_3d_scale, 0.77))
	jeu._baisse = 0; jeu.tactile.actif = false; jeu._regler_qualite(jeu.ELEVEE); jouer_lentement(0.03, 12)
	noter("sur ordinateur, la baisse s'arrête à « Légère »", jeu.qualite == jeu.LEGERE)

## Même graine, « Légère » puis « Très légère » : le match est le même, seules des poses sont sautées.
func _match() -> void:
	var traces := []; var sautees := 0; var poses := 0; var pire := 0.0; var fautes := 0
	for q in 2:
		ouvrir()
		var s: Simulation = jeu.s
		jeu.jouer(true, 300.0, 11); jeu.pause = false; jeu.tactile.actif = true; jeu._regler_qualite(jeu.LEGERE if q == 0 else jeu.TRES_LEGERE)
		var trace := []
		for k in 60 * 45:
			if k % 60 == 0: await get_tree().process_frame; trace.append(hash([var_to_bytes(I.prendre(s)), s.alea.state, s.t, s.score]))
			var champ: Array[Plane] = jeu.cam.get_frustum() # celui de l'image à venir : la caméra bouge à la fin
			jeu._avancer(DT); jeu._afficher(DT)
			if q == 0 or not jeu.rejeu.is_empty(): continue
			var g: PackedFloat32Array = jeu.apres
			for i in I.JOUEURS:
				if not jeu._dans_le_cadre(g, i * I.N, champ): continue
				poses += 1
				if jeu._retard[i] == 0.0: continue
				sautees += 1; pire = maxf(pire, jeu._retard[i])
				if i == int(g[I.BALLON + 8]) or g[i * I.N + I.ACTION] != 0.0 or s.commandes.any(func(c): return c.joueur == i): fautes += 1
		traces.append(trace); await fermer()
	noter("le match est le même en « Légère » et en « Très légère »", traces[0] == traces[1] and traces[0].size() == 45, "45 relevés sur 45 s")
	noter("poses une image sur deux, jamais pour le porteur, un geste ou un joueur dirigé", fautes == 0 and sautees > poses * 0.2 and pire < 0.035, "%d %% des poses sautées, au plus %.0f ms de retard" % [roundi(100.0 * sautees / maxi(1, poses)), pire * 1000.0])
