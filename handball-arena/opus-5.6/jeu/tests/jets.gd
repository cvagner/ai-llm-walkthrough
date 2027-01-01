extends Node
## Jets joués par une personne : engagement, jet franc, touche, corner. Ni saut ni changement d'appui avant le lâcher (règles 11.4 et 15.1), tir direct permis (15.2).
## godot --headless tests/jets.tscn
const DT := 1.0 / 60.0
const CAS := [["jf", 10.0, 0.0, "jet franc dans l'axe"], ["jf", 12.5, -7.0, "jet franc de côté"], ["touche", 12.0, 9.9, "touche"], ["touche", 17.5, -9.9, "touche près du but"], ["touche", 19.85, 9.9, "corner"], ["eng", 0.0, 0.0, "engagement"]]
var jeu: Node3D
var ko := 0

func noter(nom: String, regle: String, ok: bool, detail: String) -> void:
	print("| %s | %s | %s | %s |" % [nom, regle, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

## Une personne reçoit le jet, puis tire ou passe. Hauteur atteinte avant le lâcher, chemin parcouru, geste joué, suite du tir.
func jouer(cas: Array, geste: int, quoi: String, graine: int) -> Dictionary:
	var s := Simulation.new(); s.alea.seed = graine
	var c := Commande.new(); c.aide = true; c.vise_auto = true; c.geste = geste; s.commandes = [c]; s.auto = false
	s.creer_joueurs(); s.debuter(graine, 300.0); s.phase = Regles.Phase.JEU; s.reprise(cas[0], 0, cas[1], cas[2])
	for i in 1500:
		if s.coup_jete: break
		s.pas()
	var q := s.porteur()
	if not s.coup_jete or q == null: return {}
	var de := Vector2(q.x, q.z); var haut := 0.0; var n := 0
	while s.porteur() == q and n < 200: # une passe très courte est reçue dans le même pas
		c.tir = quoi == "tir" and n > 4 and n < 22; c.passe = quoi == "passe" and n == 6
		s.pas(); n += 1; haut = maxf(haut, q.y)
	var r := {haut = haut, loin = de.distance_to(Vector2(q.x, q.z)), cle = Gestes.TIRS[q.shot].cle if quoi == "tir" else "passe", parti = s.porteur() != q, x = absf(de.x), res = ""}
	var k := s.ev.size()
	for i in 150:
		if r.res != "": break
		s.pas()
		for e in s.ev.slice(k):
			if e.c in ["but", "arret", "contre", "poteau", "reprise:renvoi", "reprise:touche", "reprise:jf"]: r.res = e.c; break
	return r

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.is_empty() or "sol" in a: _sol()
	if a.is_empty() or "pied" in a: await _pied()
	get_tree().quit(1 if ko else 0)

func _sol() -> void:
	var sauts := 0; var tirs := 0; var passes := 0; var loin := 0.0; var cles := {}; var det := []; var directs := 0; var angle := 99.0; var corners := 0; var buts := 0
	for cas in CAS:
		var b := 0; var t := 0
		for geste in [-1, -1, -1, Gestes.SUSPENSION, Gestes.DESAXE, Gestes.AILIER, Gestes.PLONGEANT, Gestes.LOB, Gestes.CHABALA, Gestes.ROUCOULETTE]:
			for g in 2:
				var r := jouer(cas, geste, "tir", 10 + g + 7 * t)
				if r.is_empty(): continue
				t += 1; tirs += 1; sauts += int(r.haut > 0.0 or not r.parti); loin = maxf(loin, r.loin); cles[r.cle] = cles.get(r.cle, 0) + 1; b += int(r.res == "but")
				if cas[3] == "corner": angle = minf(angle, r.x)
		for g in 3:
			var r := jouer(cas, -1, "passe", 30 + g)
			if not r.is_empty(): passes += 1; sauts += int(r.haut > 0.0 or not r.parti); loin = maxf(loin, r.loin)
		if cas[3] == "corner": corners = t; buts = b
		else: directs += b
		det.append("%s %d sur %d" % [cas[3], b, t])
	noter("Jets : le lanceur tire ou passe sans sauter, quel que soit le geste choisi", "15.1", sauts == 0 and tirs >= 110 and passes >= 17 and loin < 0.05, "%d tirs et %d passes, %d sauts, %.0f cm parcourus au plus, gestes %s" % [tirs, passes, sauts, loin * 100.0, cles])
	noter("Jets : le tir direct compte, mais le gardien en place l'arrête le plus souvent", "15.2", directs >= 4 and directs <= 25 and corners >= 18 and buts <= corners * 0.15, "buts : " + ", ".join(det))
	noter("Corner : joué à l'angle des deux lignes", "11.3", angle > 19.6, "à %.2f m de la ligne médiane au moins" % angle)
	# une touche loin du but, une fois le ballon en jeu : on peut de nouveau sauter
	var libre := 0
	for g in 4:
		var s := Simulation.new(); s.alea.seed = g; var c := Commande.new(); c.aide = true; c.vise_auto = true; c.geste = Gestes.SUSPENSION; s.commandes = [c]; s.auto = false
		s.creer_joueurs(); s.debuter(g, 300.0); s.phase = Regles.Phase.JEU; s.rs.type = "touche"; s.coup_jete = false
		var q := s.p[Terrain.ARG]; q.x = 10.0; q.z = -3.0; s.poss = -1; s.donner(q); s.rs.exec = q.id
		for i in 60: c.tir = i > 2 and i < 14; s.pas(); libre += int(q.y > 0.3 and q.act == Joueur.TIR); if q.y > 0.3: break
	noter("Ballon en jeu : le même joueur peut de nouveau sauter", "15.1", libre == 4, "%d tirs en suspension sur 4" % libre)

## Personnage affiché : la pointe du pied d'appui ne bouge ni ne se lève du sifflet au lâcher ; sur une touche, le pied est sur la ligne.
func _pied() -> void:
	jeu = load("res://jeu.tscn").instantiate(); add_child(jeu); jeu.set_process(false)
	for i in 3: await get_tree().process_frame
	var n := 0; var bouge := 0.0; var leve := 0.0; var ligne := 0.0; var det := []
	for cas in CAS:
		for quoi in ["tir", "passe"]:
			jeu.duels = false; jeu.jouer(false, 300.0, 20 + n); jeu.tactile.actif = false; jeu.cmd.aide = true
			var s: Simulation = jeu.s; s.phase = Regles.Phase.JEU; s.reprise(cas[0], 0, cas[1], cas[2])
			for i in 1500:
				if s.coup_jete: break
				jeu._image(DT)
			var q := s.porteur()
			if q == null: continue
			for i in 12: jeu._image(DT) # le pied vient de se poser
			if s.b.etat != Regles.B_TENU: continue
			var p: Personnage = jeu.gens[q.id]; var os := "L Toe0" if q.lefty else "R Toe0"
			var de := pointe(p, os); var pire := 0.0; var haut := 0.0
			Input.action_press(quoi)
			for i in 60:
				jeu._image(DT)
				if i == 15: Input.action_release(quoi)
				if s.porteur() != q: break
				var v := pointe(p, os) - de; pire = maxf(pire, Vector2(v.x, v.z).length()); haut = maxf(haut, semelle(p, 0 if q.lefty else 1))
			Input.action_release(quoi); await get_tree().process_frame; await get_tree().process_frame
			n += 1; bouge = maxf(bouge, pire); leve = maxf(leve, haut)
			if cas[0] == "touche": ligne = maxf(ligne, absf(absf(de.z) - 9.975))
			det.append("%s %s %.0f et %.0f" % [cas[3], quoi, pire * 100.0, haut * 100.0])
	noter("Jets : le même pied reste au sol jusqu'au lâcher", "15.1", n >= 11 and bouge < 0.06 and leve < 0.03, "%d jets, pointe déplacée de %.0f cm au plus, semelle à %.0f cm du sol au plus (%s)" % [n, bouge * 100.0, leve * 100.0, ", ".join(det)])
	noter("Touche et corner : ce pied est sur la ligne", "11.4", ligne < 0.06, "à %.0f cm du milieu de la ligne au plus" % (ligne * 100.0))
## Hauteur du point le plus bas de la semelle.
func semelle(p: Personnage, i: int) -> float:
	var k: int = p.b["L Foot" if i == 0 else "R Foot"]; var t := p.sk.global_transform * p.sk.get_bone_global_pose(k); var bas := 9.0
	var tourne := t.basis.orthonormalized() * p.sk.get_bone_global_rest(k).basis.orthonormalized().inverse()
	for e: Vector3 in Personnage.SEMELLE: bas = minf(bas, (t.origin + tourne * (Vector3(e.x if i == 0 else -e.x, e.y, e.z) * p.echelle)).y)
	return bas
func pointe(p: Personnage, nom: String) -> Vector3:
	return p.sk.global_transform * p.sk.get_bone_global_pose(p.b[nom]).origin
