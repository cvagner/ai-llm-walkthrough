extends Node
## Semelles affichées contre la ligne des 6 m, dans un match joué par une personne ou automatique.
## Un pied posé sur la ligne est dans la surface (règle 6.1). Permis : retomber dans la surface après un tir ou un contre (6.3a).
## godot --headless tests/semelles.tscn -- graine système(0 à 2) personne(0|1) durée
const I = preload("res://vue/instantane.gd")
const Personne = preload("res://tests/personne.gd")
const COTES := ["L ", "R "]
const PIED := ["Foot", "Toe0"]
var jeu: Node3D
var s: Simulation
var semelle := {} ## os -> points extrêmes de la chaussure, dans le repère de l'os

func _ready() -> void:
	var a := [5, 2, 1, 110]
	var l := OS.get_cmdline_user_args()
	for i in l.size(): a[i] = int(l[i])
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false); s = jeu.s
	_relever(jeu.gens[1])
	s.def_sys = [a[1], a[1]]; jeu.duels = false; jeu.jouer(a[2] == 0, 300.0, a[0])
	var qui := Personne.new(a[0])
	var fautes := []; var suivi := {}; var libre := {}; var appuis := 0; var tirs := 0; var pres := 9.0
	while s.t < a[3]:
		if a[2] == 1: qui.jouer(s, s.commandes[0])
		s.pas(); jeu.apres = I.prendre(s); jeu.avant = jeu.apres; jeu.acc = 0.0; jeu.rejeu = {}; jeu.but_a = -1; jeu._afficher(1.0 / 60.0)
		for i in 14:
			var q := s.p[i]
			if q.role == 0 or q.off or absf(q.x) < 11.0: continue
			var centre := Terrain.zone_dist(20.0 - absf(q.x), q.z)
			if q.y > 0.02 and (q.act == Joueur.TIR or q.act == Joueur.CONTRE or q.kf) or q.act == Joueur.RELEVE: libre[i] = 1
			elif libre.has(i) and centre < 5.9: libre[i] = 2 # retombé dans la surface : il en ressort, son dernier appui compris
			elif libre.has(i) and centre > 6.36 and (libre[i] == 1 or centre > 7.0 or _appui(jeu.gens[i], q.y <= 0.0) >= 6.0): libre.erase(i)
			if centre > 7.0 or libre.has(i) or s.phase != Regles.Phase.JEU: suivi.erase(i); continue
			var m := _appui(jeu.gens[i], q.y <= 0.0)
			if m > 8.0: continue
			appuis += 1; pres = minf(pres, m)
			if m >= 6.0: suivi.erase(i)
			elif not suivi.has(i):
				suivi[i] = true; fautes.append("n° %d à %.1f s, %.0f cm" % [i, s.t, (6.0 - m) * 100.0])
	tirs = s.ev.filter(func(e): return e.c.begins_with("tir:")).size()
	var nom := "Pieds devant la ligne des 6 m, " + ("une personne joue" if a[2] == 1 else "match automatique")
	print("| %s | 6.1 et demande | %s | %d images d'appui à moins de 7 m, %d tirs, pied le plus proche à %.2f m du but%s |" % [nom, "réussi" if fautes.is_empty() and appuis > 1500 and tirs > 4 else "**ÉCHEC**", appuis, tirs, pres, "" if fautes.is_empty() else " ; " + ", ".join(fautes.slice(0, 6))])
	get_tree().quit()

## Distance au but du point de semelle posé le plus proche, 9 si aucun pied n'est posé. Le pied le plus bas porte toujours le joueur au sol.
func _appui(p: Personnage, au_sol: bool) -> float:
	var l: Array[Vector3] = []
	var bas := 9.0
	for c in COTES:
		for t in PIED:
			var o: Transform3D = p.sk.global_transform * p.sk.get_bone_global_pose(p.b[c + t])
			for v: Vector3 in semelle[c + t]:
				l.append(o * v); bas = minf(bas, l[-1].y)
	var d := 9.0
	for v in l:
		if v.y < (maxf(0.022, bas + 0.018) if au_sol else 0.022): d = minf(d, Terrain.zone_dist(20.0 - absf(v.x), v.z))
	return d

func _relever(p: Personnage) -> void:
	for mi in p.sk.get_children():
		if not mi is MeshInstance3D: continue
		for su in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(su)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]; var po: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var k := bo.size() / v.size()
			for i in v.size():
				var m := 0
				for j in k: if po[i * k + j] > po[i * k + m]: m = j
				var nom: String = mi.skin.get_bind_name(bo[i * k + m])
				for c in COTES:
					for t in PIED:
						if p.sk.find_bone(nom) != p.b[c + t]: continue
						var l: Vector3 = mi.skin.get_bind_pose(bo[i * k + m]) * v[i]
						var x := p.sk.get_bone_global_rest(p.b[c + t]) * l
						if x.y < 0.03: semelle.get_or_add(c + t, []).append([x, l])
	for o in semelle: # quatre extrêmes par os suffisent
		var l: Array = semelle[o]; var g: Array[Vector3] = []
		for axe in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
			var b: Array = l[0]
			for x in l: if (x[0] as Vector3).dot(axe) > (b[0] as Vector3).dot(axe): b = x
			g.append(b[1])
		semelle[o] = g
