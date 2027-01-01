extends Node
## Naturel des déplacements, mesuré sur le squelette affiché de tous les personnages pendant deux matchs : pieds qui tiennent au sol, coudes sans à-coup,
## corps qui se penche, genoux qui amortissent, attente vivante. godot --headless tests/mouvements.tscn
const I = preload("res://vue/instantane.gd")
const DT := 1.0 / 60.0
const DUREE := 40.0
var jeu: Node3D
var ko := 0
var poses := 0; var glisse := 0; var somme := 0.0
var coudes := 0; var sauts := 0; var pire := 0.0
var depart := Vector2.ZERO; var freine := Vector2.ZERO ## somme des inclinaisons (degrés), nombre
var attentes: Array[float] = []

func noter(nom: String, ok: bool, detail: String) -> void:
	print("| %s | affichage | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

func os(p: Personnage, nom: String) -> Vector3:
	return p.sk.global_transform * p.sk.get_bone_global_pose(p.b[nom]).origin

func _ready() -> void:
	jeu = load("res://jeu.tscn").instantiate()
	add_child(jeu); jeu.set_process(false)
	for graine in [1, 5]: _match(graine)
	noter("Pieds : celui qui porte reste où il s'est posé", poses > 20000 and glisse < 0.14 * poses and somme / poses < 0.35, "%d appuis mesurés en déplacement, %.1f %% glissent à plus de 0,6 m/s, %.2f m/s en moyenne" % [poses, 100.0 * glisse / maxi(1, poses), somme / maxi(1, poses)])
	noter("Coudes : ils ne sautent pas d'une image à l'autre", coudes > 100000 and sauts < 0.0035 * coudes, "%d images, %d à-coups de plus de 10 cm (%.2f pour mille), pire %.0f cm" % [coudes, sauts, 1000.0 * sauts / maxi(1, coudes), pire * 100.0])
	var d := depart.x / maxf(1.0, depart.y); var f := freine.x / maxf(1.0, freine.y)
	noter("Le corps se penche vers où il accélère, et se retient quand il freine", depart.y > 3000 and freine.y > 1500 and d > 4.5 and f > 0.5, "%.1f° vers l'avant au départ (%d images), %.1f° vers l'arrière au freinage (%d images)" % [d, depart.y, f, freine.y])
	attentes.sort()
	var med := attentes[attentes.size() / 2] if attentes.size() > 0 else 0.0
	noter("À l'arrêt, le poids passe d'une jambe sur l'autre", attentes.size() > 12 and med > 4.0 and med < 14.0, "%d attentes de trois secondes, bassin déplacé de %.1f cm (médiane)" % [attentes.size(), med])
	_retombees()
	get_tree().quit(1 if ko else 0)

func _match(graine: int) -> void:
	jeu.duels = false; jeu.jouer(true, 300.0, graine); jeu.tactile.actif = false
	var s: Simulation = jeu.s
	var vu := [] # par personnage : deux images précédentes des pieds et des coudes, vitesse et accélération, attente
	for i in 16: vu.append({pieds = [], coudes = [], v = Vector2.ZERO, acc = Vector2.ZERO, n = 0, bas = Vector2.INF, haut = -Vector2.INF})
	while s.t < DUREE:
		s.pas(); s.sons.clear()
		jeu.avant = jeu.apres; jeu.apres = Instantane.prendre(s)
		for i in 16:
			var p: Personnage = jeu.gens[i]; var q: Joueur = s.p[i]; var e: Dictionary = vu[i]
			p.maj(jeu.avant, jeu.apres, i * I.N, 1.0, DT, Vector3.ZERO)
			if q.off or s.t < 1.0: e.pieds = []; e.coudes = []; e.n = 0; continue
			var v := Vector2(q.vx, q.vz)
			e.acc = (e.acc as Vector2).lerp((v - e.v) / DT, 0.15); e.v = v
			_pieds(p, q, e, v.length()); _coudes(p, q, e)
			if q.arbitre or q.role == 0: pass
			elif q.y <= 0.0 and q.act == 0 and (e.acc as Vector2).length() > 7.0 and v.length() > 0.3:
				var sens := (e.acc as Vector2).normalized(); var cou := os(p, "Neck")
				var x := rad_to_deg(atan2(Vector2(cou.x - q.x, cou.z - q.z).dot(sens), cou.y))
				if v.normalized().dot(sens) > 0.6: depart += Vector2(x, 1)
				elif v.normalized().dot(sens) < -0.6: freine += Vector2(x, 1)
			if v.length() < 0.25 and q.act == 0 and q.y <= 0.0:
				var b := os(p, "Pelvis") - p.position
				e.bas = (e.bas as Vector2).min(Vector2(b.x, b.z)); e.haut = (e.haut as Vector2).max(Vector2(b.x, b.z)); e.n += 1
				if e.n == 180: attentes.append((e.haut - e.bas).length() * 100.0); e.n = 0
			else: e.n = 0
			if e.n == 0: e.bas = Vector2.INF; e.haut = -Vector2.INF

## Talon et avant-pied de chaque pied : au sol sur trois images de suite, le plus lent des deux ne devrait pas bouger.
func _pieds(p: Personnage, q: Joueur, e: Dictionary, vitesse: float) -> void:
	var x := []
	for n in ["L Foot", "R Foot"]:
		var g := p.sk.global_transform * p.sk.get_bone_global_pose(p.b[n])
		var r := p.sk.get_bone_global_rest(p.b[n]).basis.inverse()
		x.append(g * (r * Vector3(0.0, -0.10, 0.13))); x.append(g * (r * Vector3(0.0, -0.10, -0.072)))
	var l: Array = e.pieds
	if q.y > 0.0 or q.act != 0: l.clear(); return
	l.append(x)
	if l.size() > 3: l.pop_front()
	if l.size() < 3 or vitesse < 0.5: return
	for c in 2:
		var lent := INF
		for k in [2 * c, 2 * c + 1]:
			if maxf(l[0][k].y, maxf(l[1][k].y, l[2][k].y)) > 0.02: continue
			for j in 2:
				var d: Vector3 = l[j + 1][k] - l[j][k]
				lent = minf(lent, Vector2(d.x, d.z).length() / DT)
		if lent < 9.0: poses += 1; somme += lent; glisse += int(lent > 0.6)

## À-coup : écart entre le déplacement du coude sur cette image et sur la précédente, vu du corps.
func _coudes(p: Personnage, q: Joueur, e: Dictionary) -> void:
	var l: Array = e.coudes
	l.append([p.to_local(os(p, "L Forearm")), p.to_local(os(p, "R Forearm"))])
	if l.size() > 3: l.pop_front()
	if l.size() < 3 or q.act in [Joueur.RELEVE, Joueur.CHUTE]: return
	for c in 2:
		var a: float = ((l[2][c] - l[1][c]) - (l[1][c] - l[0][c])).length()
		coudes += 1; sauts += int(a > 0.10); pire = maxf(pire, a)

## Tirs en suspension : après l'impact, le bassin descend nettement sous sa hauteur debout, puis remonte.
func _retombees() -> void:
	var plis: Array[float] = []; var fins: Array[float] = []
	for graine in 8:
		jeu.s.alea.seed = 11 + graine; jeu.entrainer("tir", [Gestes.SUSPENSION, Gestes.DESAXE][graine % 2])
		var air := 0; var sol := -1; var bas := INF; var qui := -1
		for k in 260:
			jeu.s.pas(); jeu.s.sons.clear(); jeu.avant = jeu.apres; jeu.apres = Instantane.prendre(jeu.s)
			for i in 14: jeu.gens[i].maj(jeu.avant, jeu.apres, i * I.N, 1.0, DT, Vector3.ZERO)
			if qui < 0:
				for i in 14:
					if jeu.s.p[i].act == Joueur.TIR and jeu.s.p[i].y > 0.05: qui = i
				continue
			var q: Joueur = jeu.s.p[qui]; var p: Personnage = jeu.gens[qui]
			var debout := p.sk.get_bone_global_rest(p.b["Pelvis"]).origin.y * p.scale.y
			var h := debout - os(p, "Pelvis").y
			if q.act in [Joueur.CHUTE, Joueur.RELEVE]: break
			if q.y > 0.0: air += 1; continue
			if air < 8: continue
			sol += 1; bas = minf(bas, -h)
			if sol == 24: plis.append(-bas * 100.0)
			if sol == 60: fins.append(h * 100.0); break
	plis.sort(); fins.sort()
	var med := plis[plis.size() / 2] if plis.size() > 0 else 0.0; var fin := fins[fins.size() / 2] if fins.size() > 0 else 99.0
	noter("Retombée d'un tir en suspension : les genoux amortissent", plis.size() >= 5 and med > 13.5 and fin < med - 4.0, "%d retombées, bassin %.1f cm sous sa hauteur debout (médiane), %.1f cm une seconde après" % [plis.size(), med, fin])
