extends Node
## Contre-attaque et changement de rythme, dans la simulation seule : qui part, par où passe le ballon, combien de fois, et ce que peut faire une personne. godot --headless tests/contre.tscn [-- personne | ailier | serie <graine>]
var ko := 0

func noter(nom: String, ok: bool, detail: String) -> void:
	print("| %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1
static func mediane(l: Array[float]) -> float:
	l.sort()
	return l[l.size() / 2] if l.size() else -1.0
static func part(a: int, b: int) -> float:
	return 100.0 * a / maxi(1, b)
func partie(graine: int, defense: int) -> Simulation:
	var s := Simulation.new(); s.alea.seed = graine; s.creer_joueurs(); s.auto = true; s.def_sys = [defense, defense]; s.debuter(graine, 300.0)
	return s
## Événements parus depuis le rang vu.
static func nouveaux(s: Simulation, vu: int) -> Array:
	return s.ev.slice(s.ev.size() - mini(s.ev.size(), s.ev_n - vu))

func _ready() -> void:
	if "personne" in OS.get_cmdline_user_args(): _personne([0])
	elif "ailier" in OS.get_cmdline_user_args(): _personne([1])
	elif "serie" in OS.get_cmdline_user_args(): _ordinateur(int(OS.get_cmdline_user_args()[1]))
	else: _ordinateur(); _pareil()
	get_tree().quit(1 if ko else 0)

## Douze mi-temps jouées par l'ordinateur, suivies pas à pas. Elles donnent une quinzaine de contre-attaques, trop peu pour juger la part de buts : lancer.sh additionne les lignes « #contre » de cinq séries.
func _ordinateur(g0 := 40) -> void:
	const MATCHS := 6.0
	var departs := 0; var cotes := 0; var faux := 0; var lances := {longue = 0, relais = 0}; var par := {}; var recus := {longue = 0, relais = 0}; var coupes := 0; var buts := 0; var fautes := 0
	var mauvais := 0; var lent: Array[float] = []; var vite: Array[float] = []; var reveil: Array[float] = []; var nl := 0; var rythmes := 0; var ailleurs := 0; var passes := 0; var loin := 0; var forts := 0; var encl := 0
	for g in 12:
		var s := partie(g0 + g, g % 3); var vu := 0
		var ca := {}; var ry := {}
		while s.half == 0 and s.phase != Regles.Phase.FIN and s.t < 450.0:
			s.pas(); s.sons.clear()
			for e: Dictionary in nouveaux(s, vu):
				var c: String = e.c
				passes += int(c == "passe"); loin += int(c == "saut:place"); forts += int(c == "temps-fort"); encl += int(c.begins_with("combinaison:"))
				if c == "contre-attaque":
					var q := s.porteur() if s.porteur() != null else s.p[s.b.last_p]; var tir := q.role == Terrain.GB and s.b.tireur >= 0 and s.p[s.b.tireur].team != q.team
					var z := s.p[s.b.tireur].z if tir else q.z
					departs += 1; ca = {t = s.t, eq = e.team, j = e.a, z = z, l = "", recu = false}
					if absf(z) > ContreAttaque.AXE:
						cotes += 1
						if s.p[e.a].z * z > 0.0: faux += 1
				elif not ca.is_empty() and s.t - ca.t < 9.0:
					if c in ["contre-longue", "contre-relais"] and ca.l == "":
						ca.l = c.trim_prefix("contre-"); lances[ca.l] += 1
						var q := s.p[e.a]; var n: String = Terrain.ROLES[q.role]; par[n] = par.get(n, 0) + 1
						if ca.l == "relais" and q.role != Terrain.PVT or ca.l == "longue" and q.role != Terrain.GB and (q.role not in [Terrain.ARG, Terrain.ARD] or absf(ca.z) > ContreAttaque.AXE and q.z * ca.z < 0.0): mauvais += 1
					elif c == "contre-ailier" and ca.l != "": ca.recu = true; recus[ca.l] += 1
					elif c == "but" and ca.l != "" and e.team == ca.eq: buts += 1; ca = {}
					elif c in ["marcher", "reprise-dribble", "zone", "3-secondes"] and e.team == ca.eq: fautes += 1
					elif c == "possession" and e.team != ca.eq:
						if ca.l != "" and not ca.recu: coupes += 1
						ca = {}
					elif c.begins_with("reprise:"): ca = {}
				if c == "rythme-lent": nl += 1; ry = {j = e.a, v = [] as Array[float], t = -1.0}
				elif c == "rythme" and not ry.is_empty() and ry.j == e.a:
					rythmes += 1; s.adversaire_proche(s.p[e.a]); ry.t = s.t; ry.o = s._proche.id; ry.vite = 0.0; ry.tenu = 0; ry.reveil = -1.0
					if ry.v.size() > 15: lent.append(mediane(ry.v.slice(-15)))
					if s.p[ry.o].leurre_t <= 0.0: ailleurs += 1
			vu = s.ev_n
			if not ry.is_empty():
				var q := s.p[ry.j]
				if ry.t < 0.0: ry.v.append(q.vitesse())
				else:
					if s.b.porteur == q.id and q.act == 0: ry.vite = maxf(ry.vite, q.vitesse()); ry.tenu += 1
					if ry.reveil < 0.0 and s.t - ry.t > 0.12 and s.p[ry.o].vitesse() > 2.5: ry.reveil = s.t - ry.t
					if s.t - ry.t > 1.0:
						if ry.tenu >= 30: vite.append(ry.vite) # une demi-seconde balle en main : celui qui passe aussitôt n'a pas le temps d'accélérer
						reveil.append(ry.reveil if ry.reveil > 0.0 else 1.0); ry = {}
	var n: int = lances.longue + lances.relais
	print("#contre %d %d" % [n, buts])
	noter("Contre-attaque : ni faute de pied ni de zone (série %d)" % g0, fautes == 0, "%d fautes pour %d ballons lancés" % [fautes, n])
	if g0 != 40: return
	noter("Contre-attaque : c'est l'ailier du côté opposé à la récupération qui file", departs >= 12 and cotes >= 8 and faux == 0, "%d départs, %d récupérations d'un côté, %d du mauvais côté" % [departs, cotes, faux])
	noter("Contre-attaque : de temps en temps", n / MATCHS >= 2.0 and n / MATCHS <= 6.0, "%.1f ballons lancés par match de 2 × 5 min, pour les deux équipes" % (n / MATCHS))
	noter("Contre-attaque : les deux circuits existent", lances.longue >= 3 and lances.relais >= 2 and mauvais == 0, "%d passes longues, %d par le pivot ; lancées par %s ; %d d'un autre joueur que le gardien, le numéro 2 du côté de la récupération ou le pivot" % [lances.longue, lances.relais, par, mauvais])
	noter("Contre-attaque : le relais du pivot aboutit", part(recus.relais, lances.relais) >= 50.0 and part(recus.relais + recus.longue, n) >= 75.0 and part(coupes, n) <= 25.0, "l'ailier reçoit %d relais sur %d et %d passes longues sur %d ; %d ballons coupés" % [recus.relais, lances.relais, recus.longue, lances.longue, coupes])
	var ml := mediane(lent); var mv := mediane(vite); var mr := mediane(reveil)
	noter("Changement de rythme : l'arrière marche, puis part à pleine vitesse", ml <= 1.5 and mv >= 5.0 and vite.size() >= 6, "%.1f m/s avant, %.1f m/s après (médianes de %d départs, dont %d où il garde le ballon)" % [ml, mv, lent.size(), vite.size()])
	noter("Jeu placé : passes de voisin à voisin", loin <= 0.02 * passes and forts >= 5 * MATCHS and forts + encl >= 20 * MATCHS, "par match de 2 × 5 min : %.0f passes, %.1f par-dessus un voisin, %.1f temps forts, %.1f enclenchements" % [passes / MATCHS, loin / MATCHS, forts / MATCHS, encl / MATCHS])
	noter("Changement de rythme : le défenseur endormi réagit en retard", mr >= 0.3 and mr <= 1.0 and ailleurs <= rythmes * 0.15, "il se remet à courir %.2f s après le départ (médiane) ; %d fois sur %d il n'était pas pris" % [mr, ailleurs, rythmes])
	noter("Changement de rythme : pas à chaque possession", nl / MATCHS >= 3.0 and nl / MATCHS <= 13.0, "%.1f par match de 2 × 5 min, pour les deux équipes, dont %.1f jusqu'au départ" % [nl / MATCHS, rythmes / MATCHS])

## Même graine, même match : indispensable au jeu en ligne.
func _pareil() -> void:
	var l := []
	for k in 2:
		var s := partie(41, 0)
		for i in 60 * 150: s.pas(); s.sons.clear()
		var h := 0
		for q in s.p: h = hash([h, q.x, q.z, q.vx, q.vz, q.ai_mode, q.leurre_t])
		for e in s.tm: h = hash([h, e.ca.etape, e.ca.t0, e.ca.ailier, e.rythme_t])
		l.append([h, s.ev_n, s.score[0], s.score[1]])
	noter("Même graine, même match", l[0] == l[1], "deux fois 150 s : état %x, %d événements, score %d-%d" % l[0])

## Une personne récupère le ballon : l'ailier opposé et le pivot font leur course à chaque fois, et la touche de passe les trouve.
func _personne(modes: Array) -> void:
	const Personne := preload("res://tests/personne.gd")
	var reprises := 0; var courses := 0; var avance: Array[float] = []; var bilan := {}
	for mode: int in modes: # 0 : sans direction (94 % de servis sur 48 mi-temps, mais une douzaine de cas seulement ici) ; 1 : vers l'ailier
		var b := {passes = 0, ailier = 0, pivot = 0, perdues = 0, libres = 0, servis = 0}; var libre := false
		for g in 12:
			var s := partie(60 + g, g % 3); s.auto = false
			var c := Commande.new(); c.team = 0; c.aide = true; s.commandes = [c]
			var qui := Personne.new(g); var vu := 0; var t0 := -99.0; var fait := false; var x0 := 0.0; var suit := -1.0; var w := -1
			while s.half == 0 and s.phase != Regles.Phase.FIN and s.t < 450.0:
				qui.jouer(s, c)
				var ca := s.tm[0].ca; var p := s.porteur(); var d: float = s.dir[0]
				if s.t - t0 < 4.0 and not fait and p != null and p.id == c.joueur and s.phase == Regles.Phase.JEU and ca.etape != ContreAttaque.RIEN:
					c.passe = false; c.tir = false; c.feinte = false; c.mx = d; c.mz = 0.0
					if s.t - t0 > 0.9:
						var a := s.p[ca.ailier]; var v := Vector2(a.x - p.x, a.z - p.z).normalized() if mode == 1 else Vector2.ZERO
						c.mx = v.x; c.mz = v.y; c.passe = true; fait = true; suit = s.t; w = a.id; b.passes += 1
						libre = s.p.any(func(m: Joueur) -> bool: return m.team == 0 and not m.off and ContreAttaque.attrait(s, p, m, 0.0, 0.0) > 0.0); b.libres += int(libre) # l'ailier ou le pivot peut recevoir sans risque
				s.pas(); s.sons.clear()
				for e: Dictionary in nouveaux(s, vu):
					if e.c == "contre-attaque" and e.team == 0: t0 = s.t; fait = false; courses += 1; x0 = s.p[e.a].x; w = e.a
					if suit > 0.0 and s.t - suit < 3.0:
						if e.c == "reception": b.ailier += int(e.a == w); b.pivot += int(s.p[e.a].role == Terrain.PVT); b.servis += int(libre and (e.a == w or s.p[e.a].role == Terrain.PVT)); suit = -1.0
						elif e.c == "possession" and e.team == 1: b.perdues += 1; suit = -1.0
				vu = s.ev_n
				if t0 > 0.0 and absf(s.t - t0 - 1.0) < Regles.DT * 0.5 and s.phase == Regles.Phase.JEU and s.att == 0: avance.append(d * (s.p[w].x - x0))
		bilan[mode] = b
	if 1 in modes:
		noter("Une personne vise l'ailier : il reçoit le ballon", bilan[1].passes >= 20 and bilan[1].ailier >= bilan[1].passes * 0.5 and bilan[1].perdues <= bilan[1].passes * 0.25, "%d passes : ailier %d, pivot %d, perdues %d" % [bilan[1].passes, bilan[1].ailier, bilan[1].pivot, bilan[1].perdues]) # environ 69 % sur 118 passes
		return
	var ma := mediane(avance)
	noter("Une personne récupère : l'ailier opposé file tout de suite", courses >= 8 and ma >= 4.0, "%d départs ; %.1f m parcourus en 1 s (médiane)" % [courses, ma])
	noter("Une personne passe sans direction : le ballon va à l'ailier lancé ou au pivot, si l'un des deux est libre", bilan[0].passes >= 10 and bilan[0].libres >= 5 and bilan[0].servis >= bilan[0].libres * 0.7 and bilan[0].perdues <= bilan[0].passes * 0.2, "%d servis sur %d ; en tout %d passes : ailier %d, pivot %d, perdues %d" % [bilan[0].servis, bilan[0].libres, bilan[0].passes, bilan[0].ailier, bilan[0].pivot, bilan[0].perdues])
