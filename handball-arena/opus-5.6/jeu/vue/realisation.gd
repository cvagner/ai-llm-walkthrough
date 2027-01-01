class_name Realisation extends RefCounted
## Réalisation télévisée : de temps en temps, la caméra passe sur le public puis revient sur le terrain d'un seul mouvement.
## Tout se passe dans un arrêt de jeu. S'il est trop court, le match attend hors champ, jamais en ligne : là, c'est le passage qui raccourcit.
## Ne fait que regarder : ses tirages lui sont propres et la simulation, au pire, avance un peu plus tard. Camp 0 : Hérons, à gauche ; camp 1 : Atlas, à droite.

const ESPACE := 90.0  ## s au moins entre deux passages
const MARGE := 0.35   ## s entre le retour de la caméra et le coup de sifflet, au plus tôt
const LENTE := 0.030  ## s par image : au-delà, l'appareil peine sur les tribunes, il n'y aura plus de passage
const COURT := 0.8    ## s sur le public au moins
const VIF := 2.0      ## s pour revenir au moins
## Par occasion : [chance, s sur le public, s pour revenir].
const OCCASIONS := {"lancement": [0.6, 3.6, 3.0], "mi-temps": [0.7, 3.2, 2.8], "temps-mort": [0.8, 3.6, 2.8], "but": [0.4, 2.3, 2.6]}

var jeu: Node3D
var alea := RandomNumberGenerator.new()
var chances := {}            ## les scripts de contrôle y forcent ou y interdisent une occasion
var imposee := ""            ## prise voulue par un script de contrôle
var prise := {}              ## passage en cours ; vide : caméra du match
var t := 0.0                 ## s depuis le début du passage
var depuis := 0.0            ## s depuis le début du dernier passage
var _retour := -1.0          ## instant où le retour commence, -1 : pas encore
var _coupe := false          ## la vue vient de sauter
var _dernier := ""           ## prise précédente : on ne montre pas deux fois de suite la même
var _au_lancement := false   ## le match précédent a commencé par les tribunes
var _rejeu := false          ## un ralenti était montré à l'image précédente
var _promis := false         ## ce ralenti sera suivi du public
var _acheve := false         ## il est allé à son terme : qui l'abrège veut jouer
var _mt := 0
var _tmo := false
var _images := 0
var _lent := false

func brancher(j: Node3D) -> void:
	jeu = j; alea.randomize()
	for o in OCCASIONS: chances[o] = OCCASIONS[o][0]

func tourne() -> bool:
	return not prise.is_empty()
## Nouveau match, entraînement, menu : la caméra du match reprend la main.
func oublier() -> void:
	prise = {}; _retour = -1.0; _rejeu = false; _promis = false; _mt = 0; _tmo = false; depuis = ESPACE * 0.5
## Un match commence sur cette machine. Un script qui fixe la graine veut le jeu tout de suite, sauf s'il demande le passage.
func lancer(graine: int) -> void:
	if graine >= 0: alea.seed = graine
	var oui: bool = alea.randf() < chances.lancement and not _au_lancement and (graine < 0 or chances.lancement >= 1.0) # jamais à deux matchs de suite
	if oui: # la caméra du match se règle encore sur le ballon du match précédent : le retour serait jugé d'après une place périmée
		jeu.ballon.position = Vector3(jeu.s.b.x, jeu.s.b.y, jeu.s.b.z); jeu._camera(0.0, true)
	_au_lancement = oui and _partir("lancement", 0 if alea.randf() < 0.65 else 1)

# ---------- quand
## Une fois par image, après la simulation ou le ralenti.
func suivre(dt: float) -> void:
	var s: Simulation = jeu.s
	if not s.entr.is_empty() or s.phase == Regles.Phase.MENU: return
	depuis += dt
	var occasion := ""; var r: bool = not jeu.rejeu.is_empty(); var arret := s.phase == Regles.Phase.ARRET
	if r:
		if not _rejeu: _promis = arret and s.rs.type == "eng" and s.proces.is_empty() and _tirer("but")
		_acheve = jeu.rejeu.get("i", 0.0) >= jeu.rejeu.get("fin", 0.0) - 4.0
		if _promis: jeu.ambiance.tenir(1 - s.rs.team) # le camp qui a marqué fête encore son but quand la caméra arrive sur lui
	elif _rejeu and _promis and _acheve: occasion = "but"
	_rejeu = r
	if s.half != _mt and jeu.but_a < 0: # but à la dernière seconde : son ralenti d'abord
		_mt = s.half
		if arret and _tirer("mi-temps"): occasion = "mi-temps" # la coupe cache aussi le changement de côté
	var tmo: bool = arret and s.rs.tmo
	if tmo and not _tmo and s.rs.t > 1.0: # le temps de lire l'annonce
		_tmo = true
		if _tirer("temps-mort"): occasion = "temps-mort"
	elif not tmo: _tmo = false
	if tourne(): _mener(dt)
	elif occasion != "": _partir(occasion, 1 - s.rs.team if occasion == "but" else 0 if alea.randf() < 0.65 else 1)

func _tirer(quoi: String) -> bool:
	return depuis >= ESPACE and alea.randf() < chances[quoi]
## La caméra du match est-elle demandée ailleurs ? Ralenti en cours ou à venir, duel au tir, sanction, ou changement d'image imminent.
func _prise_ailleurs() -> bool:
	return not jeu.rejeu.is_empty() or jeu.but_a >= 0 or not jeu.s.vs.is_empty() or not jeu.s.proces.is_empty() or jeu._descente != 0.0 or jeu.s.phase != Regles.Phase.ARRET
## Secondes avant la reprise du jeu, au plus tôt.
func _reste() -> float:
	return maxf(0.0, jeu.s.rs.wait - jeu.s.rs.t)
## Le match attend-il à cette image ? Seulement le temps qu'il faut pour que la caméra soit revenue au coup de sifflet.
func retient() -> bool:
	return tourne() and prise.attend and _reste() < prise.long + prise.retour - t + MARGE
## Personne ne voit le terrain : inutile de prolonger le ralenti qui suit un but.
func presse() -> bool:
	return tourne() and prise.attend

func _partir(quoi: String, camp: int) -> bool:
	var o: Array = OCCASIONS[quoi]; var attend: bool = jeu.ligne == null # en ligne, aucune des deux machines ne fait attendre l'autre
	var retour: float = o[2] if attend else minf(o[2], _reste() - COURT - MARGE)
	if _lent or _prise_ailleurs() or retour < VIF: return false
	if quoi == "but" and jeu.s.half_len * (jeu.s.half + 1) - jeu.s.clock < o[1] + retour + MARGE: return false # le temps court après un but : la période finirait pendant le passage
	var l := _prises(camp).filter(func(p): return attend or _praticable(p, retour))
	if imposee != "": camp = int(imposee); l = _prises(camp).filter(func(p): return p.nom == imposee)
	elif l.size() > 1: l = l.filter(func(p): return p.nom != _dernier)
	if l.is_empty(): return false
	prise = l[alea.randi() % l.size()]
	prise.merge({quoi = quoi, camp = camp, attend = attend, long = o[1], retour = retour})
	t = 0.0; _retour = -1.0; _coupe = true; _images = 0; depuis = 0.0; _dernier = prise.nom
	jeu.ambiance.debout[camp] = maxf(jeu.ambiance.debout[camp], 0.6) # la coupe arrive sur des gens déjà debout ; les derniers se lèvent sous nos yeux
	if quoi in ["lancement", "mi-temps"]: jeu.ui.annoncer("Tour des tribunes — %s pour l'abréger" % ("touchez l'écran" if jeu.tactile.actif else "passe")) # les deux seuls qui font vraiment attendre
	return true
func _mener(dt: float) -> void:
	t += dt; _images += 1
	if _prise_ailleurs() or t > 0.3 and (jeu._abrege() or Input.is_action_just_pressed("ui_accept")): couper(); return # au tout début, c'est encore l'appui qui a lancé le match
	if _retour < 0.0:
		jeu.ambiance.tenir(prise.camp)
		if t >= prise.long or not prise.attend and _reste() <= prise.retour + MARGE: _retour = t
	elif t >= _retour + prise.retour:
		if t / _images > LENTE: _lent = true
		prise = {}
func couper() -> void:
	prise = {}; _coupe = true

# ---------- où : au-dessus du terrain, jamais sous 5 m, donc au-dessus des joueurs, des buts et des panneaux, et sous les rampes
## Chaque prise : place et point visé au départ, puis leur déplacement par seconde, et la focale.
func _prises(camp: int) -> Array:
	var c := -1.0 if camp == 0 else 1.0
	var kop := {nom = "kop %d" % camp, de = Vector3(c * 9.0, 5.8, 12.0), vers = Vector3(c * 29.0, 4.5, 2.0 if camp == 0 else -2.5), dp = Vector3(c * 0.3, -0.1, -0.9), dv = Vector3(0, 0, -1.3), fov = 22.0}
	if camp == 1: return [kop] # face au terrain, trop peu de gens sont pour Atlas
	var x := clampf(jeu.s.b.x * 0.6, -9.0, 6.0); var v := -signf(x) if x != 0.0 else 1.0 # du côté du ballon, vers le milieu
	return [kop, {nom = "tribune", de = Vector3(x - v * 3.0, 5.8, 6.0), vers = Vector3(x - v * 5.0, 5.2, -20.0), dp = Vector3(v * 1.3, 0.0, 0.0), dv = Vector3(v * 1.6, 0, 0), fov = 19.0}]
## Le retour tient-il dans son temps sans filé ni ruée ?
func _praticable(p: Dictionary, r: float) -> bool:
	var de: Vector3 = p.de + p.dp * COURT; var vise: Vector3 = p.vers + p.dv * COURT - de
	return de.distance_to(jeu.c_pos) < 7.5 * r and vise.angle_to(jeu.c_but - jeu.c_pos) < deg_to_rad(30.0) * r

## Pose la caméra pendant un passage. Vrai si la vue vient de sauter. Reçoit la caméra du match, qui suit le jeu hors champ : le retour la rejoint.
func filmer(cam: Camera3D, pos: Vector3, but: Vector3, fov: float) -> bool:
	if tourne() and jeu.s.phase in [Regles.Phase.MENU, Regles.Phase.FIN]: oublier(); _coupe = true
	var saut := _coupe
	_coupe = false
	if tourne():
		var u := t - 0.5 * (1.0 - exp(-t / 0.5)) # part de l'arrêt et prend son allure en une seconde
		var k := smoothstep(0.0, 1.0, (t - _retour) / prise.retour) if _retour >= 0.0 else 0.0
		cam.position = (prise.de + prise.dp * u).lerp(pos, k); cam.fov = lerpf(prise.fov, fov, k)
		cam.look_at((prise.vers + prise.dv * u).lerp(but, k), Vector3.UP)
	return saut
