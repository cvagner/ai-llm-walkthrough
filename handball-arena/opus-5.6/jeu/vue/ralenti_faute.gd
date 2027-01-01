class_name RalentiFaute
## Ralenti d'une faute qui vaut deux minutes (ou un carton rouge) : après le coup de sifflet et avant que l'arbitre ne montre la sanction,
## on revoit le contact de près. Comme le ralenti du but, il relit le film déjà enregistré : la simulation attend, rien n'y change.
## En ligne, les deux machines l'ouvrent au même pas, puisque seul l'état du match en décide.

const I = preload("res://vue/instantane.gd")
const AVANT := 0.60      ## film montré avant le contact (s)
const APRES := 1.15      ## et après : il a le temps de toucher le sol
const ENCHAINE := 0.45   ## juste après le ralenti du but, on va droit au contact
const LOIN := 4.3        ## caméra : distance aux deux joueurs
const AUTOUR := 16       ## places essayées tout autour

## Le ralenti à lancer maintenant, vide s'il n'y en a pas. vue : instant de la dernière faute déjà montrée. enchaine : le ralenti du but vient de finir.
static func ouvrir(s: Regles, film: Array[PackedFloat32Array], vue: float, enchaine := false) -> Dictionary:
	if s.proces.is_empty() or not s.entr.is_empty(): return {}
	var l: Array = s.proces.liste[s.proces.i]
	if l.size() < 4 or l[3] == vue or not enchaine and s.proces.t < 0.0: return {}
	var k := film.size() - 1 - roundi((s.t - l[3]) / Regles.DT)
	if k < 6: return {vu = l[3]} # trop ancienne : le film ne remonte pas jusque-là
	var r := {i = maxf(0.0, k - (ENCHAINE if enchaine else AVANT) * 60.0), fin = minf(film.size() - 2, k + APRES * 60.0), faute = k, v = l[2], o = l[0], vu = l[3], cote = false}
	r.place = _place(film, r)
	return r

## Sanction à montrer de près. Le ralenti fini, on passe droit à l'arbitre, même s'il n'a pas encore levé le bras : sans cela la vue large clignoterait entre les deux.
static func sanction(s: Regles, vue: float) -> Array:
	if s.proces.is_empty() or s.proces.t >= 0.0: return s.sanction_vue()
	var l: Array = s.proces.liste[s.proces.i]
	return l if l.size() > 3 and l[3] == vue else []

## Vitesse du film : vif à l'approche, très lent au contact, lent pendant la perte d'équilibre. Environ quatre secondes en tout.
static func vitesse(r: Dictionary) -> float:
	var t: float = (r.i - r.faute) / 60.0
	return lerpf(0.66, 0.25, smoothstep(-0.34, -0.05, t)) + 0.22 * smoothstep(0.22, 0.50, t) + 0.20 * smoothstep(0.80, 1.05, t)

static func _au_sol(f: PackedFloat32Array, i: int) -> Vector2:
	return Vector2(f[i * I.N + I.X], f[i * I.N + I.Z])
static func _centre(f: PackedFloat32Array, r: Dictionary) -> Vector2:
	return _au_sol(f, r.v).lerp(_au_sol(f, r.o), 0.36 if _au_sol(f, r.v).distance_to(_au_sol(f, r.o)) < 2.5 else 0.15) # s'ils se séparent, elle garde celui qui tombe

## Choisit d'où filmer : aucun autre joueur devant, le contact de profil, le visage plutôt que le dos, dans la salle et pas à travers le but.
static func _place(film: Array[PackedFloat32Array], r: Dictionary) -> Vector2:
	var images: Array[PackedFloat32Array] = []
	for d in [-24, -8, 0, 12, 26, 44, 62]: images.append(film[clampi(r.faute + d, int(r.i), int(r.fin))])
	var choc := images[2]
	var apres := film[mini(r.faute + 4, film.size() - 1)]; var axe := Vector2(apres[r.v * I.N + I.CH_X], apres[r.v * I.N + I.CH_Z]) # sens de la poussée : vu de profil, on le voit partir
	if axe == Vector2.ZERO: axe = (_au_sol(choc, r.v) - _au_sol(choc, r.o) + Vector2(0.01, 0.0)).normalized()
	var regard := Vector2.from_angle(choc[r.v * I.N + I.CAP])
	var mieux := Vector2(0.0, 1.0); var note := -1e9
	for a in AUTOUR:
		var u := Vector2.from_angle(TAU * a / AUTOUR)
		var n := 1.8 * absf(axe.cross(u)) + 0.5 * regard.dot(u) + 0.25 * u.y # à égalité, du côté du public habituel
		for f in images:
			var c := _centre(f, r); var p := c + u * LOIN
			if absf(p.y) > 11.2 or absf(p.x) > 21.8: n -= 1.5
			if absf(p.x) > 18.9 and absf(p.y) < 2.6: n -= 2.0 # dans le but, ou derrière le filet
			var fautif := _au_sol(f, r.o) - _au_sol(f, r.v)
			var cache := 1.0 - smoothstep(0.20, 0.70, absf(fautif.cross(u)))
			if fautif.dot(u) > 0.15: n -= (0.5 if f == choc else 1.0) * cache # le fautif lui-même ne doit pas cacher celui qui tombe
			elif f == choc: n -= 0.9 * cache # ni l'inverse au moment du contact
			for i in I.JOUEURS:
				if i == r.v or i == r.o or f[i * I.N + I.HORS] > 0.5: continue
				var q := _au_sol(f, i) - c; var av := q.dot(u)
				if av < 0.35 or av > LOIN + 0.4: continue
				var large := absf(q.cross(u))
				n -= 1.3 * (1.0 - smoothstep(0.25, 0.95, large * lerpf(1.6, 1.0, av / LOIN))) # il cache le contact
				n -= 0.9 * smoothstep(0.8, 2.6, av) * (1.0 - smoothstep(0.60, 0.85, maxf(0.0, large - 0.3) / maxf(0.3, LOIN - av))) # de dos au premier plan, il mange l'image
		if n > note: note = n; mieux = u
	return mieux

## [place de la caméra, point visé, champ]. Elle suit les deux joueurs et descend un peu quand l'un d'eux tombe.
static func cadre(film: Array[PackedFloat32Array], r: Dictionary) -> Array:
	var k := clampi(int(r.i), 0, film.size() - 2); var c := Vector2.ZERO; var n := 0
	for d in [-10, -5, 0, 5, 10]: # moyenne sur un tiers de seconde de film : pas de secousse
		c += _centre(film[clampi(k + d, 0, film.size() - 1)], r); n += 1
	c /= n
	var bas := smoothstep(0.35, 0.85, (r.i - r.faute) / 60.0) * (1.0 if int(film[k][r.v * I.N + I.ACTION]) == Joueur.CHUTE else 0.0)
	r.bas = move_toward(r.get("bas", 0.0), bas, 0.02)
	var h := 0.0 # un tireur touché en l'air : elle recule et lève les yeux
	for d in [-8, -4, 0, 4, 8]: h = maxf(h, film[clampi(k + d, 0, film.size() - 1)][r.v * I.N + I.Y] * (1.0 - absf(d) * 0.06))
	var p: Vector2 = c + r.place * (LOIN + 0.9 * h)
	return [Vector3(clampf(p.x, -22.0, 22.0), 1.55 - 0.25 * r.bas, clampf(p.y, -11.4, 11.4)), Vector3(c.x, 1.05 - 0.35 * r.bas + 0.62 * h, c.y), 38.0]
