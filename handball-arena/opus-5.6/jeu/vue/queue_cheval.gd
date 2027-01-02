class_name QueueCheval extends RefCounted
## Queue de cheval d'une joueuse : deux segments qui pendent, suivent la tête avec un temps de retard et glissent sur le dos et les épaules sans y entrer.
## Ses deux os sont à la suite de la tête ; leur place dépend de la coiffure (joueuses.json).

const PESANTEUR := 9.81
const RAIDE := [150.0, 45.0]  ## rappel vers la forme coiffée (1/s²) : l'élastique tient la racine, la pointe est libre
const AMORTI := 5.0           ## frottement de l'air et des cheveux entre eux (1/s)
const OUVERTURE := [1.2, 1.3] ## écart le plus grand avec la forme coiffée, puis avec le segment précédent (rad)
const COU := 0.095            ## rayon du cou et de la mâchoire : quand la tête tourne vite, la queue passe autour
const DOS := [0.122, 0.15]    ## rayon du haut du dos autour de la colonne, maillot compris (m) : bras baissés, bras levés
## Autour de l'épaule, du bras et de l'omoplate, maillot et demi-épaisseur des cheveux compris (m). Sans elles, la mèche entrait dans l'épaule dès que le buste tournait sous la tête.
const COTE := [0.070, 0.060, 0.105]
const COL := 0.105            ## nouée bas sur la nuque, tête en arrière, elle partait de dessous le col : l'élastique reste à cette distance de la colonne (m)

var os := [0, 0]
var repos: Array[Vector3] = []  ## les deux segments, dans le repère de la tête
var racine := Vector3.ZERO
var bouts: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var vits: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var vu := false

func construire(sk: Skeleton3D, noms: Dictionary, l: Array) -> void:
	var v: Array = l.map(func(x: Array) -> Vector3: return Vector3(x[0], x[1], x[2]))
	racine = v[0]; repos.assign([v[1], v[2]]); os = [noms["Bip01 Queue"], noms["Bip01 Queue1"]]
	sk.set_bone_rest(os[0], Transform3D(Basis.IDENTITY, racine)); sk.set_bone_rest(os[1], Transform3D(Basis.IDENTITY, repos[0]))
	sk.reset_bone_pose(os[0]); sk.reset_bone_pose(os[1])

## Dernière étape de la pose : la tête et le buste sont déjà à leur place.
func maj(p: Personnage, dt: float) -> void:
	var tete := p.sk.global_transform * p.sk.get_bone_global_pose(p.b["Head"]); var ech := tete.basis.get_scale().y
	var bq := tete.basis.orthonormalized(); var ou := tete * racine; var avant := ou
	var haut := p.sk.global_transform * p.sk.get_bone_global_pose(p.b["Neck"]).origin; var bas := p.sk.global_transform * p.sk.get_bone_global_pose(p.b["Spine1"]).origin
	var col := ou - Geometry3D.get_closest_point_to_segment(ou, bas, haut)
	ou += col.normalized() * clampf(COL * ech - col.length(), 0.0, 0.035); avant = ou; p.sk.set_bone_pose_position(os[0], tete.affine_inverse() * ou)
	var leve := 0.0 # un bras levé remonte l'épaule et le maillot
	var bras: Array[Vector3] = []
	for c in ["L", "R"]:
		var u := p.sk.get_bone_global_pose(p.b[c + " UpperArm"]).origin; var v := p.sk.get_bone_global_pose(p.b[c + " Forearm"]).origin
		leve = maxf(leve, smoothstep(-0.3, 0.5, (v - u).normalized().y)); bras.append_array([p.sk.global_transform * u, p.sk.global_transform * v])
	var r := lerpf(DOS[0], DOS[1], leve) * ech
	var neuf := not vu or dt > 0.2 or bouts[0].distance_to(ou) > 1.0 # première image, ou joueuse restée hors du cadre
	vu = true
	var large := (bras[0] - bras[2]).normalized(); var i := 0 if (bouts[1] - haut).dot(large) > 0.0 else 2; var vers := large if i == 0 else -large # l'épaule du côté où pend la mèche
	var milieu := p.sk.global_transform * p.sk.get_bone_global_pose(p.b["Spine2"]).origin
	var corps := [[bas, haut, r], [haut, tete.origin, COU * ech], [haut.lerp(bas, 0.06), bras[i], COTE[0] * ech], [bras[i], bras[i + 1], COTE[1] * ech], [bas + vers * 0.06 * ech, milieu.lerp(bras[i], 0.5), COTE[2] * ech]]
	var droit := bq # repère du segment précédent
	for k in 2:
		var l := repos[k].length() * ech; var forme := droit * repos[k].normalized()
		if neuf: bouts[k] = avant + forme * l; vits[k] = Vector3.ZERO
		elif dt > 0.0:
			var h := minf(dt, 0.033)
			vits[k] += (Vector3(0, -PESANTEUR, 0) + (avant + forme * l - bouts[k]) * RAIDE[k] - vits[k] * AMORTI) * h
			var vise := bouts[k] + vits[k] * h
			# hors du corps, son milieu comme son bout
			for m: Array in corps:
				for x: float in [1.0, 0.5]:
					var pt := avant.lerp(vise, x); var e := pt - Geometry3D.get_closest_point_to_segment(pt, m[0], m[1]); var n := e.length()
					if n < m[2]: vise += (e / n if n > 0.01 else -p.global_basis.z.normalized()) * (m[2] - n) / x
			var d := (vise - avant).normalized(); var an := forme.angle_to(d)
			if an > OUVERTURE[k]: d = forme.slerp(d, OUVERTURE[k] / an)
			vise = avant + d * l; vits[k] = (vise - bouts[k]) / h; bouts[k] = vise
		var sens := (bouts[k] - avant).normalized(); var local := (droit.inverse() * sens).normalized()
		var q := Quaternion(repos[k].normalized(), local); p.sk.set_bone_pose_rotation(os[k], q)
		droit = droit * Basis(q); avant += sens * l
		if k == 0: bouts[0] = avant
