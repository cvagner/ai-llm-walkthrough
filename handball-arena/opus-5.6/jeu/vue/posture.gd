class_name Posture extends RefCounted
## Ce que le poids du corps ajoute à l'allure captée. Il se penche vers où il accélère et se retient en arrière quand il freine ;
## ses genoux plient quand il retombe ; à l'arrêt, il passe d'une jambe sur l'autre et respire, chacun à son rythme.
## Les pieds ne bougent pas (Appuis) : c'est le bassin qui se déplace au-dessus d'eux. Affichage seul.
## Repère du squelette : +z vers l'avant, +x à gauche.

const PENCHE := 0.0105     ## inclinaison du corps (rad) par m/s² d'accélération
const PENCHE_MAX := 0.19
const SUIT := 10.0         ## le corps se penche en un quart de seconde environ
const AMORTI := 11.0       ## les genoux rendent ce qu'ils ont absorbé en une demi-seconde
const PLI_MAX := 0.16

var penche := Vector2.ZERO ## inclinaison (rad) : à gauche, devant
var pli := 0.0             ## bassin plus bas (m), à la retombée
var hanche := Vector3.ZERO ## à l'arrêt : bassin déplacé (m)
var buste := Vector3.ZERO  ## tangage, lacet, roulis ajoutés au buste (rad)
var _vp := Vector2.ZERO
var _vpli := 0.0
var _chute := 0.0          ## vitesse de descente à la dernière image en l'air
var _t := 0.0
var _rythme := 1.0

## Chacun son rythme et son point de départ : sans cela, toute l'équipe respirerait ensemble.
func _init(graine := 0) -> void:
	_t = fposmod(graine * 7.31, 40.0); _rythme = 0.85 + 0.3 * fposmod(graine * 0.618, 1.0)

## acc : accélération (gauche, devant) ; part : ce que le geste en cours laisse au corps ; vy : vitesse verticale ; repos : part de l'attente, 0 à 1.
func avancer(acc: Vector2, part: float, vole: bool, vy: float, amortit: bool, repos: float, dt: float) -> void:
	var h := minf(dt, 0.033)
	var but := (acc * PENCHE * part).limit_length(PENCHE_MAX * part)
	_vp += ((but - penche) * SUIT * SUIT - _vp * 2.0 * SUIT) * h; penche += _vp * h
	if vole: _chute = maxf(0.0, -vy)
	elif _chute > 0.0: # il touche le sol : le corps continue de descendre, les genoux le freinent
		if amortit: _vpli += _chute * 1.4
		_chute = 0.0
	_vpli += (-pli * AMORTI * AMORTI - _vpli * 2.0 * AMORTI) * h; pli = clampf(pli + _vpli * h, 0.0, PLI_MAX)
	_t += dt * _rythme
	var jambe := clampf(2.6 * sin(_t * 0.83) + 1.1 * sin(_t * 0.37 + 1.3), -1.0, 1.0) # quelques secondes sur une jambe, puis sur l'autre
	jambe = jambe * (1.5 - 0.5 * jambe * jambe)
	var souffle := sin(_t * 1.75)
	hanche = Vector3(0.045 * jambe, -0.008 * absf(jambe) - 0.002 + 0.002 * souffle, 0.008 * sin(_t * 0.61)) * repos
	buste = Vector3(0.35 * absf(penche.y) + 0.9 * pli + 0.018 * souffle * repos, 0.06 * sin(_t * 0.47 + 0.8) * repos, 0.045 * jambe * repos)

## Corps entier penché autour de ses appuis, puis bassin déplacé.
func rotation() -> Transform3D:
	var n := penche.length()
	return Transform3D(Basis(Vector3(penche.y, 0.0, -penche.x) / n, n) if n > 0.0005 else Basis.IDENTITY, hanche)

## Penché, il plie un peu : sans cela, la jambe qui pousse serait trop courte.
func baisse() -> float:
	return pli + 0.26 * penche.length()
