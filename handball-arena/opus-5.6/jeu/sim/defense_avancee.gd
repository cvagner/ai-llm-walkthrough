class_name DefenseAvancee
## 1-5 de zone : un défenseur avancé devant cinq alignés à 6 m. Tout se décide d'après le côté où joue le pivot.
##   L'avancé tient l'axe sans suivre le ballon d'une aile à l'autre : ballon du côté du pivot, il reste au milieu, sur la passe longue ;
##   à l'opposé, rien dans son dos, il va gêner l'arrière.
##   Le n° 2 opposé au pivot s'aligne avec l'avancé : deux défenseurs sur la première ligne. Ballon de l'autre côté, il redescend vers l'axe.
##   Le n° 2 côté pivot s'aligne avec le n° 3 : ils encadrent le pivot et se le passent selon le ballon.
##   Deux pivots : plus de côté libre, les n° 2 restent en bas et l'avancé redescend d'un mètre.
## Sources : Costantini et Bezeau, « La défense 1-5 homme à homme » (Approches du handball n° 82, FFHB) pour les alignements ; Canayer (n° 70)
## pour l'avancé et le flottement ; Šibila, « Theory of open 5:1 zone defence » (EHF) pour la sortie du n° 2 selon le pivot.

const PAR_RANG := [5, 4, 6, 3, 2, 1] ## joueur de chaque rang (inverse de Terrain.RANG_DEF) : n° 1, n° 2, n° 3, avancé, n° 2, n° 1
const AVANCE := 3
const CENTRAL := 2
const MARGE := 0.10      ## le pivot doit dépasser l'axe d'un bon mètre, et s'y tenir, pour que la défense change de côté
const TENUE := 0.3       ## s
const BASCULE := 0.8     ## s pour glisser d'un côté à l'autre
const HAUT := 9.4        ## m : alignement le plus haut du n° 2 avec l'avancé
const ECART := 0.15      ## le long de l'arc, entre un n° 2 et le n° 3 : un peu moins de deux mètres
const LARGE := 0.30      ## le long de l'arc, entre les mêmes quand le ballon arrive entre eux : un peu moins de quatre mètres
const SORTIE := 8.0      ## m : côté pivot, le n° 2 ne sort pas plus haut, il laisserait son n° 3 seul avec le pivot

class Etat:
	var cote := 0        ## côté du pivot le long de l'arc : 1 ou -1 ; 0 tant qu'il n'a pas choisi
	var vu := 0.0        ## temps qu'il vient de passer de l'autre côté
	var lat := 0.0       ## ce côté, qui glisse de -1 à 1 : les places se déplacent sans sauter
	var deux := 0.0      ## vers 1 : un deuxième pivot est rentré
	var pl := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) ## places par joueur : (t sur l'arc, distance au but)

## À un de moins, la défense se resserre en une seule ligne : plus personne devant.
static func active(s: Simulation, team: int) -> bool:
	if s.def_sys[team] != 1: return false
	for i in range(1, 7):
		if Simulation._sorti(s.p[team * 7 + i]): return false
	return true
static func _rang(s: Simulation, team: int, rd: int) -> Joueur:
	return s.p[team * 7 + PAR_RANG[rd]]

static func _ou(q: Joueur, d: float, prof: float) -> Vector2:
	var u := Regles.DL - d * q.x
	return Vector2(Terrain.arc_t(u, d * q.z, prof), Terrain.zone_dist(u, d * q.z))

## Un deuxième attaquant installé au bord de la surface, dans l'axe ?
static func _deux_pivots(s: Simulation, at: int, d: float) -> bool:
	for r in range(1, 6):
		var q := s.p[at * 7 + r]
		if q.off or q.role == Terrain.PVT or q.act == Joueur.TIR or s.b.etat == Regles.B_TENU and s.b.porteur == q.id: continue
		var o := _ou(q, d, 7.0)
		if absf(o.x) < 0.42 and (q.dedans or o.y < 7.9): return true
	return false

## Côté du pivot, avec une marge : il va et vient autour de l'axe sans que la défense hésite.
static func _lire_pivot(s: Simulation, team: int, e: Etat, pv: Joueur, tp: float, d: float) -> void:
	if s.tm[1 - team].st == Regles.MONTEE or pv == null: e.cote = 0; e.vu = 0.0
	elif absf(tp) > MARGE and signf(tp) != e.cote:
		e.vu += Regles.DT
		if e.vu > TENUE: e.cote = int(signf(tp)); e.vu = 0.0
	else: e.vu = 0.0
	e.deux = move_toward(e.deux, float(pv != null and _deux_pivots(s, 1 - team, d)), Regles.DT / 0.35)
	e.lat = move_toward(e.lat, float(e.cote), Regles.DT * 2.0 / BASCULE)

## Places des six pour ce pas. bt : position du ballon sur l'arc.
static func placer(s: Simulation, team: int, bt: float) -> PackedVector2Array:
	var at := 1 - team; var d: float = s.dir[at]; var e: Etat = s.tm[team].avance
	var pv := s.coeq(at, Terrain.PVT)
	var tp := _ou(pv, d, 7.0).x if pv != null else 0.0
	_lire_pivot(s, team, e, pv, tp, d)
	var lat := e.lat * (1.0 - e.deux)
	var bz := Terrain.zone_dist(Regles.DL - d * s.b.x, d * s.b.z)
	var libre := -bt * lat # positif : le ballon est du côté sans pivot
	var aile := smoothstep(0.5, 0.8, absf(bt))
	var av := _rang(s, team, AVANCE); var o := _ou(av, d, 9.0)
	# l'avancé est-il vraiment devant ? Une personne peut le mener où elle veut : sans lui, personne ne s'aligne en haut
	var devant := smoothstep(7.6, 8.6, o.y) * (1.0 - smoothstep(0.22, 0.42, o.x * e.lat))
	var garde := 9.0 # quelqu'un est-il près du pivot ?
	for rd: int in [1, CENTRAL, 4]: if pv != null: garde = minf(garde, _dist(_rang(s, team, rd), pv))
	if pv != null: devant *= 1.0 - 0.7 * smoothstep(2.6, 3.6, garde)
	var t3 := 0.0; var ici3 := _ou(_rang(s, team, CENTRAL), d, 7.0).x
	for r in [6, 1, 2, 3, 4, 5]: # le n° 3 d'abord : les n° 2 se placent par rapport à lui
		var rd: int = Terrain.RANG_DEF[r]
		var s0: Vector2 = Terrain.SYS_DEF[1][rd]
		var tt := s0.x; var dd := s0.y
		if rd == AVANCE:
			var va := smoothstep(0.0, 0.12, libre) # il va gêner l'arrière, ou reste dans l'axe
			tt = -lat * 0.09 + lerpf(0.08, 0.42, va) * clampf(bt, -0.36, 0.36) * (1.0 - 0.6 * aile)
			dd = lerpf(Terrain.SYS_DEF[1][AVANCE].y, lerpf(10.0, 9.4, va), absf(e.lat)) - e.deux
			dd = lerpf(lerpf(clampf(bz - 0.4, 7.7, dd), dd, smoothstep(0.15, 0.32, absf(bt - tt))), 8.8, aile) # dépassé, il revient entre le ballon et le but ; ballon à côté, il reste haut, sur la passe longue
		elif rd == CENTRAL:
			tt = bt * 0.36
			var suit := absf(lat) * (1.0 - smoothstep(0.05, 0.28, libre)) # ballon de l'autre côté : il laisse le pivot à son n° 2
			tt = lerpf(tt, clampf(tp + clampf(bt - tp, -0.04, 0.04), -0.3, 0.3), suit); dd = 6.7; t3 = tt
		elif rd == 0 or rd == 5:
			pass # les extérieurs défendent comme dans les autres systèmes
		else:
			var c := signf(s0.x); var pres := bt * c # positif : le ballon est de son côté
			tt += (bt - tt) * 0.36; dd = 6.7
			var h := maxf(0.0, -c * lat) * devant * (1.0 - 0.5 * aile); var ici := smoothstep(-0.30, -0.06, pres)
			tt = lerpf(tt, c * lerpf(0.27, 0.33, smoothstep(0.1, 0.34, pres)), h * ici)
			dd = lerpf(dd, clampf(minf(o.y - 0.3, bz - 0.6), 6.7, HAUT), h * lerpf(0.65, 1.0, ici)) # à l'opposé du ballon, il reste à mi-hauteur, prêt à remonter
			tt = lerpf(tt, tp + c * 0.05, maxf(0.0, c * lat) * smoothstep(0.04, 0.26, -pres)) # le pivot est à lui quand le ballon est à l'opposé
			tt = lerpf(tt, c * minf(c * tt, c * ici3 + LARGE), (1.0 - h) * smoothstep(0.0, 0.1, pres - c * ici3) * (1.0 - smoothstep(0.28, 0.4, pres))) # le ballon arrive entre eux : il resserre, même si le n° 3 est retenu de l'autre côté
			tt = c * maxf(c * tt, minf(maxf(c * t3, c * ici3 - 0.04) + ECART, 0.6)) # épaule contre épaule, jamais l'un sur l'autre, même quand le n° 3 est retenu par un écran
		e.pl[r] = Vector2(tt, dd)
	return e.pl

static func _dist(a: Joueur, b: Joueur) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Distance, le long de l'arc, entre un défenseur et le porteur : le plus petit écart désigne celui qui sort. Dans l'axe, c'est l'avancé avant le n° 3.
static func ecart(t: float, ct: float, r: int) -> float:
	return absf(t - ct) * (0.6 if r == PAR_RANG[AVANCE] else 1.0) + (0.06 if r == PAR_RANG[CENTRAL] else 0.0)
## Jusqu'où sort celui qui défend sur le porteur. Défense avertie ou pas, un n° 2 ne laisse pas son n° 3 seul avec le pivot, ni avec deux.
static func sortie(s: Simulation, team: int, r: int) -> float:
	var c := signf(Terrain.SYS_DEF[1][Terrain.RANG_DEF[r]].x); var e: Etat = s.tm[team].avance
	return lerpf(9.1 if s.passif else 8.5, SORTIE, maxf(maxf(0.0, c * e.lat), e.deux) if r != PAR_RANG[AVANCE] else 0.0)
## Profondeur en deçà de laquelle l'attaque compte ce défenseur parmi ceux qui gardent la surface (Appels).
static func ligne(r: int) -> float:
	return HAUT + 0.3 if r == PAR_RANG[1] or r == PAR_RANG[4] else 8.4
## L'avancé et le n° 2 opposé au pivot mettent leur effort du côté libre ; de l'autre, l'avancé revient au petit trot tenir l'axe.
static func allure(s: Simulation, team: int, r: int, bt: float) -> float:
	var lat: float = s.tm[team].avance.lat; var va := smoothstep(-0.05, 0.15, -bt * lat)
	if r == PAR_RANG[AVANCE]: return lerpf(4.6, 6.2, va)
	return lerpf(5.2, 6.4, maxf(0.0, -signf(Terrain.SYS_DEF[1][Terrain.RANG_DEF[r]].x) * lat)) if r != PAR_RANG[CENTRAL] else 5.2

## Face à elle, le pivot choisit un côté et s'y tient entre le n° 2 et le n° 3, au lieu de suivre le ballon ; un bloc, une rentrée ou un enclenchement l'en fait changer.
static func pivot(s: Simulation, team: int, tp: float) -> float:
	var c := s.tm[team].avance.cote
	return tp if c == 0 else clampf(c * 0.17 + tp * 0.4, -0.46, 0.46)
