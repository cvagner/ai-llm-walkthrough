extends SceneTree
## Défense 1-5 : l'avancé tient l'axe et travaille à l'opposé du pivot, le numéro 2 de ce côté s'aligne avec lui, l'autre reste avec le numéro 3.
## godot --headless --script tests/un_cinq.gd -- <groupe>      Groupes : match | pivot | personne
## Les mesures se lisent sur les positions seules, dans le repère de l'attaque : w à sa droite, prof = distance au but.

const AV := 3       ## défenseurs, par joueur : l'avancé, le n° 3, puis les n° 2 à droite et à gauche de l'attaque
const CENTRAL := 6
const N2D := 2
const N2G := 4
var s: Simulation

func noter(nom: String, ok: bool, detail: String) -> void:
	print("| %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])

func _initialize() -> void:
	var g := OS.get_cmdline_user_args()
	match g[0] if g.size() > 0 else "match":
		"match": _match()
		"pivot": _pivot()
		"personne": _personne()
	quit()

## (w, distance au but) d'un joueur pour l'équipe qui attaque vers d.
static func _ou(x: float, z: float, d: float) -> Vector2:
	return Vector2(d * z, Terrain.zone_dist(Regles.DL - d * x, d * z))
func _def(r: int, d := 1.0, te := 1) -> Vector2:
	return _ou(s.p[te * 7 + r].x, s.p[te * 7 + r].z, d)

## Ordinateur contre ordinateur, tous en 1-5 : quatre matchs, soit une dizaine de minutes de défense en place.
func _match() -> void:
	var n := 0; var loin := 0; var balaye := []; var ins := 0; var oppose := 0; var devant := 0; var haut := 0; var aligne := 0; var bas := 0
	var pc := 0; var vers := 0; var vers_pv := 0; var opp := 0; var pris := 0.0; var sig := []
	for graine in [31, 32, 33, 34, 34]:
		s = Simulation.new(); s.alea.seed = graine; s.creer_joueurs(); s.auto = true; s.def_sys = [1, 1]; s.debuter(graine, 300.0 if graine < 34 else 240.0)
		var pos := -1; var lo := INF; var hi := -INF; var cote := 0; var dep := 0.0
		var compte: bool = graine < 34 or sig.is_empty() # le dernier, rejoué, ne sert qu'à comparer
		while s.phase != Regles.Phase.FIN and s.t < 900.0:
			s.pas()
			if s.poss != pos and s.poss >= 0:
				if hi > lo and compte: balaye.append(hi - lo)
				pos = s.poss; lo = INF; hi = -INF; cote = 0
			if not compte or s.phase != Regles.Phase.JEU or s.coup_jete or s.poss < 0 or s.tm[s.poss].st != Regles.PLACE: continue
			var at := s.poss; var te := 1 - at; var d: float = s.dir[at]; var pv := s.p[at * 7 + Terrain.PVT]
			if pv.off or pv.role != Terrain.PVT or range(1, 7).any(func(r: int) -> bool: return s.p[te * 7 + r].off): continue
			var av := _def(AV, d, te); var w := d * pv.z
			if av.y > 13.0: continue # il finit son repli
			n += 1; loin += int(absf(av.x) > 5.0); lo = minf(lo, av.x); hi = maxf(hi, av.x)
			if absf(w) > 1.2 and signf(w) != cote: cote = int(signf(w)); dep = s.t
			if cote == 0 or s.t - dep < 1.0: continue # le pivot est d'un côté depuis une seconde
			ins += 1; oppose += int(av.x * cote < 0.0)
			var libre := _def(N2G if cote > 0 else N2D, d, te); var garde := _def(N2D if cote > 0 else N2G, d, te); var bal := _ou(s.b.x, s.b.z, d)
			if bal.y > 9.5 and bal.x * cote < 2.8 and bal.x * cote > -7.3: # ballon devant la défense, au centre ou à l'opposé du pivot
				devant += 1; haut += int(libre.y > 8.3); aligne += int(absf(libre.y - av.y) < 1.0); bas += int(garde.y > 8.3)
			if bal.x * cote < -2.8: opp += 1; pris += Vector2(s.p[te * 7 + (N2D if cote > 0 else N2G)].x - pv.x, s.p[te * 7 + (N2D if cote > 0 else N2G)].z - pv.z).length()
			var h := s.porteur(); var a := s.coeq(at, Terrain.ARG if cote > 0 else Terrain.ARD); var b := s.coeq(at, Terrain.ARD if cote > 0 else Terrain.ARG)
			if h != null and h.role == Terrain.DC and h.act == 0 and a != null and b != null: pc += 1; vers += int(not s.couloir_libre(h, a, 0.85)); vers_pv += int(not s.couloir_libre(h, b, 0.85))
		if graine == 34: sig.append([s.score.duplicate(), s.ev_n, s.b.x, s.p[3].x, s.p[9].z])
	var moy := 0.0
	for x: float in balaye: moy += x / balaye.size()
	var pct := func(a: int, b: int) -> float: return 100.0 * a / maxi(1, b)
	noter("1-5 : l'avancé tient l'axe au lieu de balayer le terrain", moy < 5.5 and pct.call(loin, n) < 8.0, "%.1f m de large par attaque sur %d, à plus de 5 m de l'axe %.0f %% du temps" % [moy, balaye.size(), pct.call(loin, n)])
	noter("1-5 : l'avancé met son effort à l'opposé du pivot", pct.call(oppose, ins) > 60.0, "de ce côté %.0f %% du temps, sur %.0f s avec un pivot en place" % [pct.call(oppose, ins), ins / 60.0])
	noter("1-5 : il gêne surtout la passe du demi-centre vers ce côté", vers > vers_pv * 1.2, "coupée %.0f %% du temps, contre %.0f %% du côté du pivot, sur %.0f s" % [pct.call(vers, pc), pct.call(vers_pv, pc), pc / 60.0])
	noter("1-5 : le numéro 2 opposé au pivot s'aligne avec l'avancé", pct.call(haut, devant) > 45.0 and pct.call(aligne, devant) > 33.0 and pct.call(bas, devant) < 15.0, "ballon devant eux, sur %.0f s : sorti au-delà de 8,3 m %.0f %% du temps, à moins d'un mètre de la ligne de l'avancé %.0f %% ; l'autre numéro 2 n'est sorti que %.0f %%" % [devant / 60.0, pct.call(haut, devant), pct.call(aligne, devant), pct.call(bas, devant)])
	noter("1-5 : ballon à l'opposé, l'autre numéro 2 garde le pivot", pris / maxi(1, opp) < 2.6, "à %.1f m de lui en moyenne, sur %.0f s" % [pris / maxi(1, opp), opp / 60.0])
	noter("1-5 : même graine, même match", sig[0] == sig[1], "score %s, %d événements" % [sig[0][0], sig[0][1]])

## Attaque des Hérons arrêtée, ballon tenu au demi-centre par une personne qui ne fait rien ; les Atlas défendent en 1-5.
func _poser() -> void:
	s = Simulation.new(); s.alea.seed = 5; var c := Commande.new(); s.commandes = [c]; s.def_sys = [0, 1]
	s.entrainer("combo", 0); s.entr = {}; s.auto = false; s.tm[0].combo = {}; s.tm[0].etape = -1
	s.passif_max = 99.0
## Joue duree secondes : le pivot est tenu en w(t) à 6,8 m, l'arrière droit aussi s'il rentre. f : appelée à chaque pas.
func _tenir(duree: float, w: Callable, f := Callable(), rentre := false) -> void:
	for k in int(duree * 60):
		s.pas()
		_mettre(s.p[Terrain.PVT], w.call(k / 60.0))
		if rentre: _mettre(s.p[Terrain.ARD], 2.4)
		var dc := s.p[Terrain.DC]; dc.x = 8.0; dc.z = 0.0; dc.vx = 0.0; dc.vz = 0.0; dc.hold_t = 0.0 # ni marcher ni trois secondes
		if f.is_valid(): f.call()
func _mettre(q: Joueur, w: float) -> void:
	var a := Terrain.arc_point(Terrain.arc_t(6.8, w, 6.8), 6.8)
	q.x = Regles.DL - a.x; q.z = a.y; q.vx = 0.0; q.vz = 0.0; q.tx = q.x; q.tz = q.z

func _pivot() -> void:
	_poser(); var vu := {saut = 0.0}; var av := {}
	var suivi := func() -> void: # personne ne saute de place
		for r in range(1, 7):
			var q := s.p[7 + r]; var ou := Vector2(q.x, q.z)
			if av.has(r): vu.saut = maxf(vu.saut, ou.distance_to(av[r]))
			av[r] = ou
	_tenir(3.0, func(_t: float) -> float: return 2.4, suivi)
	var a := [_def(AV), _def(N2G), _def(N2D), _def(CENTRAL)]
	noter("1-5, pivot à droite : avancé et numéro 2 de gauche sur la première ligne", a[0].x < -0.3 and a[1].y > 8.3 and absf(a[1].y - a[0].y) < 1.3 and a[2].y < 7.8 and absf(a[2].y - a[3].y) < 0.8, _dire(a))
	_tenir(1.0, func(t: float) -> float: return lerpf(2.4, -2.4, t), suivi); _tenir(2.5, func(_t: float) -> float: return -2.4, suivi)
	var b := [_def(AV), _def(N2G), _def(N2D), _def(CENTRAL)]
	noter("1-5, le pivot passe à gauche : la défense s'inverse, sans à-coup", b[0].x > 0.3 and b[2].y > 8.3 and absf(b[2].y - b[0].y) < 1.3 and b[1].y < 7.8 and absf(b[1].y - b[3].y) < 0.8 and vu.saut < 0.16, _dire(b) + " ; %.0f cm au plus par image" % (vu.saut * 100))
	# le pivot va et vient d'un mètre autour de l'axe : le même numéro 2 reste devant
	var bas := {n = 0, tenu = 0}
	_tenir(6.0, func(t: float) -> float: return -1.0 * cos(t * 2.5), func() -> void: bas.n += 1; bas.tenu += int(_def(N2D).y - _def(N2G).y > 0.8 and _def(AV).x > -0.5))
	noter("1-5, pivot dans l'axe : la défense n'hésite pas d'un côté à l'autre", bas.tenu > bas.n * 0.95, "même numéro 2 en première ligne %.0f %% du temps pendant 6 s" % (100.0 * bas.tenu / bas.n))
	# un arrière rentre en deuxième pivot : plus de côté libre
	_tenir(2.5, func(_t: float) -> float: return -2.4, Callable(), true)
	var c := [_def(AV), _def(N2G), _def(N2D), _def(CENTRAL)]
	noter("1-5, deux pivots : les numéros 2 redescendent, l'avancé recule dans l'axe", c[1].y < 7.8 and c[2].y < 7.8 and absf(c[0].x) < 1.0 and c[0].y < b[0].y - 0.5, _dire(c))
static func _dire(l: Array) -> String:
	var t: Array[String] = []; var noms := ["avancé", "n° 2 gauche", "n° 2 droit", "n° 3"]
	for i in 4: t.append("%s à %.1f m du but et %.1f m de l'axe" % [noms[i], l[i].y, l[i].x])
	return ", ".join(t)

## Une personne dirige un défenseur de la 1-5 : il ne bouge que par elle, et ses partenaires s'adaptent.
func _personne() -> void:
	_poser(); var c := Commande.new(); c.team = 1; c.aide = false; s.commandes.append(c)
	var mener := func(r: int, w: float, prof: float) -> Callable: return func() -> void:
		c.choisi = 7 + r; var q := s.p[7 + r]; var a := Terrain.arc_point(Terrain.arc_t(prof, w, prof), prof)
		var v := Vector2(Regles.DL - a.x - q.x, a.y - q.z); v = v if v.length() > 0.3 else Vector2.ZERO
		c.mx = clampf(v.x, -1.0, 1.0); c.mz = clampf(v.y, -1.0, 1.0)
	var droite := func(_t: float) -> float: return 2.4
	_tenir(3.0, droite, mener.call(AV, -1.0, 9.6)); var devant := _def(N2G).y; var ici := _def(AV)
	_tenir(2.5, droite, mener.call(AV, 4.5, 7.2)); var parti := _def(N2G).y; var la := _def(AV)
	_tenir(2.5, droite, mener.call(AV, -1.0, 9.6)); var revenu := _def(N2G).y
	noter("1-5, une personne dirige l'avancé : le numéro 2 s'aligne s'il est devant, redescend s'il quitte l'axe", absf(ici.y - 9.6) < 0.6 and la.x > 3.5 and devant > 8.3 and parti < 7.6 and revenu > 8.3, "n° 2 à %.1f m du but, puis %.1f m quand elle l'emmène à %.1f m de l'axe, puis %.1f m" % [devant, parti, la.x, revenu])
	_tenir(2.5, droite, mener.call(N2G, -4.0, 6.6)); var n2 := _def(N2G); var av := _def(AV)
	noter("1-5, une personne dirige le numéro 2 et reste en bas : l'avancé tient quand même ce côté", absf(n2.y - 6.6) < 0.6 and av.x < -0.3 and av.y > 8.8, "n° 2 à %.1f m, avancé à %.1f m du but et %.1f m de l'axe" % [n2.y, av.y, av.x])
