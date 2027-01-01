class_name Appuis extends RefCounted
## Pieds d'un personnage qui se déplace : un pied posé ne bouge plus, l'autre va se poser là où il le faut.
## Les allures ont été captées droit devant, de côté et en arrière ; entre ces directions, le mélange raccourcit la foulée et les pieds patinaient.
## Trois corrections : le bassin s'oriente vers la course, la foulée s'étire jusqu'à celle de la simulation, puis le pied d'appui reste où il s'est posé.
## Affichage seul : rien de tout cela ne retourne à la simulation.

const BOUT := Vector3(0.0, -0.10, 0.13)    ## avant-pied, depuis la cheville : il reste en place quand le talon se lève
const TALON := Vector3(0.0, -0.10, -0.072)
## Chemin d'un pied posé, par cycle (m), dans les allures captées mélangées : une ligne par angle entre le regard et la course (0 devant, 180 derrière),
## une colonne par vitesse (0,5 1 1,5 2 2,5 3 4 5 6 m/s). Relevé sur assets/personnages/allures.res ; à refaire si les allures changent (tests/mouvements.gd le verrait).
static var FOULEES := PackedFloat32Array([
	0.69, 1.27, 1.52, 1.74, 1.90, 2.36, 2.62, 2.97, 3.33,
	0.66, 1.09, 1.21, 1.50, 1.88, 1.91, 2.09, 2.48, 2.83,
	0.56, 0.91, 0.99, 1.26, 1.48, 1.42, 1.61, 1.83, 2.06,
	0.44, 0.73, 0.84, 1.03, 1.11, 1.15, 1.21, 1.27, 1.35,
	0.34, 0.58, 0.70, 0.88, 0.99, 0.99, 0.99, 0.99, 1.00,
	0.25, 0.49, 0.64, 0.75, 0.89, 1.02, 1.04, 1.05, 1.07,
	0.22, 0.43, 0.65, 0.78, 0.94, 1.04, 1.08, 1.08, 1.08,
	0.21, 0.43, 0.58, 0.68, 0.80, 0.87, 0.98, 1.02, 1.02,
	0.23, 0.42, 0.58, 0.69, 0.73, 0.74, 0.75, 0.80, 0.86,
	0.25, 0.42, 0.61, 0.76, 0.77, 0.76, 0.75, 0.75, 0.75,
	0.29, 0.47, 0.58, 0.81, 0.85, 0.87, 0.93, 0.97, 1.03,
	0.33, 0.56, 0.65, 0.93, 1.12, 1.20, 1.35, 1.35, 1.35,
	0.35, 0.68, 0.75, 0.92, 1.33, 1.40, 1.40, 1.40, 1.40,
])
const OUVERT := 0.96       ## bassin tourné vers la course, au plus (rad) : au-delà, il passe aux pas chassés
const DERIVE := 0.34       ## un pied posé trop loin de sa place se lève (m)
const PAS := 0.21          ## durée d'un pas de replacement, à l'arrêt (s)

static var permis := true  ## faux en image « Très légère » (Allege) : un pied qui glisse un peu n'y coûte pas un calcul de plus
var bassin := 0.0          ## rotation du bassin vers la course (rad, vers la gauche)
var etire := 1.0           ## foulée voulue sur foulée captée
var pose: Array[bool] = [false, false] ## pied gauche, pied droit : au sol, immobile
var place: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## avant-pied posé, dans la salle
var cap: Array[float] = [0.0, 0.0] ## direction de ce pied dans la salle
var reste: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## écart entre le pied affiché et sa place dans l'allure : il se résorbe pendant que le pied est en l'air
var reste_cap: Array[float] = [0.0, 0.0]
var pas: Array[float] = [1.0, 1.0]      ## avancement d'un pas de replacement, 1 : aucun
var depart: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var depart_cap: Array[float] = [0.0, 0.0]
var lent := true           ## presque à l'arrêt : l'allure captée ne lève plus assez les pieds
var ecarts: Array[float] = [0.0, 0.0]
var _vus: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _rep: Array[Quaternion] = []  ## pieds au repos, et l'inverse
var _inv: Array[Quaternion] = []
var _ou := Vector3.INF     ## position du corps à l'image précédente

## Angle du bassin pour une vitesse locale (droite, avant) : face à la course jusqu'à 55 degrés, de côté à 90, dos à la course au-delà de 125.
static func orientation(v: Vector2) -> float:
	var a := atan2(v.x, v.y)
	var d := absf(a)
	var h := d if d < OUVERT else OUVERT * (PI * 0.5 - d) / (PI * 0.5 - OUVERT) if d < PI - OUVERT else d - PI
	return -signf(a) * h * smoothstep(0.5, 1.4, v.length())

static func foulee(v: Vector2) -> float:
	var n := clampf(v.length(), 0.5, 6.0)
	var c := minf(n * 2.0 - 1.0 if n < 3.0 else n + 2.0, 7.999) # colonnes : 0,5 à 3 m/s de demi en demi, puis 4, 5 et 6
	var l := minf(rad_to_deg(absf(atan2(v.x, v.y))) / 15.0, 11.999)
	var k := int(l) * 9 + int(c); var u := c - int(c)
	return lerpf(lerpf(FOULEES[k], FOULEES[k + 1], u), lerpf(FOULEES[k + 9], FOULEES[k + 10], u), l - int(l))

## Avant le mélange des allures. v : vitesse locale ; cycle : chemin parcouru par cycle dans la simulation, 0 s'il est inconnu. Renvoie la vitesse vue par le bassin.
func avancer(v: Vector2, cycle: float, actif: float, dt: float) -> Vector2:
	bassin = lerp_angle(bassin, orientation(v) * actif, 1.0 - exp(-dt * 14.0))
	var vu := v.rotated(-bassin)
	var k := clampf(cycle / maxf(0.1, foulee(vu)), 0.6, 1.9) if cycle > 0.0 and v.length() > 0.4 else 1.0
	etire += (k - etire) * (1.0 - exp(-dt * 14.0))
	return vu

## jambes : cible de chaque cheville et orientation de chaque pied, dans le repère du personnage. libres : ces pieds suivent un geste qui les place lui-même.
func placer(p: Personnage, jambes: Array, v: Vector2, libres: bool, dt: float) -> void:
	if _rep.is_empty():
		for n in ["L Foot", "R Foot"]: _rep.append(p.sk.get_bone_global_rest(p.b[n]).basis.get_rotation_quaternion()); _inv.append(_rep[-1].inverse())
	var t := p.global_transform
	var ti := t.affine_inverse()
	var ici := t.origin * Vector3(1, 0, 1)
	var saut := _ou == Vector3.INF or dt > 0.12 or ici.distance_to(_ou) > 0.5 # il vient d'entrer dans le cadre, ou le film saute
	var corps := Vector3.ZERO if saut or dt <= 0.0 else (ici - _ou) / dt
	_ou = ici
	var allant := corps.length()
	lent = allant < (1.25 if lent else 0.95)
	var avance := corps * 0.20 # il se pose un peu devant, pour que le corps passe au-dessus
	var sens := Vector3(-v.x, 0.0, v.y).normalized() if v.length() > 0.3 else Vector3.ZERO
	var oublie := exp(-dt * (22.0 if libres else 11.0))
	for i in 2:
		var tourne: Quaternion = (jambes[i][1] as Quaternion) * _inv[i]
		var cheville: Vector3 = jambes[i][0]
		if not libres: cheville += sens * sens.dot(cheville) * (etire - 1.0)
		var bout := t * (cheville + tourne * BOUT)
		var bas := minf(bout.y, (t * (cheville + tourne * TALON)).y)
		var la := Vector3(bout.x, 0.0, bout.z)
		var av := t.basis * (tourne * Vector3(0, 0, 1))
		var dir := atan2(av.x, av.z)
		if saut:
			pose[i] = false; reste[i] = Vector3.ZERO; reste_cap[i] = 0.0; pas[i] = 1.0
		var va: Vector3 = (la - _vus[i]) / dt if dt > 0.0 and not saut else Vector3.ZERO
		_vus[i] = la
		# posé : près du sol, et l'allure ne l'emmène pas avec le corps
		var mene := va.dot(corps) / (allant * allant) if allant > 0.35 else 0.0
		var touche: bool = not libres and p.position.y < 0.01 and bas < (0.055 if pose[i] else 0.032) and (lent or mene < (0.95 if pose[i] else 0.6))
		var leve := 0.0
		if pose[i]:
			var e := place[i] - la
			if not touche or e.length() > DERIVE:
				pose[i] = false; reste[i] = e; reste_cap[i] = angle_difference(dir, cap[i])
			else:
				var c := clampf(angle_difference(dir, cap[i]), -0.75, 0.75) # le corps tourne : le pied pivote sur la pointe
				cap[i] = dir + c
				reste[i] = e; reste_cap[i] = c
				if lent and pas[1 - i] >= 1.0 and (e.length() > 0.09 + 0.10 * allant or absf(c) > 0.5) and e.length() + absf(c) * 0.2 >= ecarts[1 - i]: # à l'arrêt ou presque, il se replace d'un petit pas
					pas[i] = 0.0; pose[i] = false; depart[i] = e; depart_cap[i] = c
		if not pose[i]:
			if pas[i] < 1.0:
				pas[i] = minf(1.0, pas[i] + dt / PAS)
				var u := smoothstep(0.0, 1.0, pas[i])
				reste[i] = depart[i].lerp(avance, u); reste_cap[i] = depart_cap[i] * (1.0 - u)
				leve = (0.03 + 0.12 * depart[i].distance_to(avance)) * sin(PI * pas[i])
				if not lent or libres: pas[i] = 1.0 # il repart : l'allure reprend ce pied là où il est
			else:
				reste[i] *= oublie; reste_cap[i] *= oublie
				if touche:
					pose[i] = true; place[i] = la + reste[i]; cap[i] = dir + reste_cap[i]
		ecarts[i] = reste[i].length() + absf(reste_cap[i]) * 0.2
		if reste[i].length_squared() < 1e-7 and absf(reste_cap[i]) < 1e-4 and leve == 0.0 and bas >= 0.0 and not pose[i]:
			jambes[i][0] = cheville; continue
		var q := Quaternion(Vector3.UP, reste_cap[i]) * tourne
		var b := ti * (bout + reste[i])
		b.y += (leve + maxf(0.0, -bas) - (maxf(0.0, bas) * 0.7 if pose[i] else 0.0)) / p.echelle # ni dans le sol, ni au-dessus quand il porte
		jambes[i][0] = b - q * BOUT
		jambes[i][1] = q * _rep[i]

