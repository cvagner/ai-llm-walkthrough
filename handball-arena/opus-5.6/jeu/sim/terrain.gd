class_name Terrain
## Cotes du terrain (règle 1 du livret de l'arbitrage) et repères tactiques.
## Repère d'attaque : u = distance à la ligne de sortie de but visée, w = écart latéral (w > 0 : à droite de l'attaquant).
## dir = +1 si l'équipe attaque vers +x : x = dir * (20 - u), z = dir * w.

const DEMI_L := 20.0
const DEMI_W := 10.0
const BUT_L := 3.0
const BUT_H := 2.0
const POTEAU := 0.08
const R6 := 6.0
const R9 := 9.0
const D7 := 7.0
const D4 := 4.0
const BALLON_R := 0.094   ## taille 3, 58 à 60 cm de circonférence (règle 3.2)
const BALLON_R_F := 0.0875 ## taille 2, 54 à 56 cm : équipes féminines

enum { GB, ALG, ARG, DC, ARD, ALD, PVT }
const ROLES := ["GB", "ALG", "ARG", "DC", "ARD", "ALD", "PVT"]
const NOMS_ROLES := ["gardien", "ailier gauche", "arrière gauche", "demi-centre", "arrière droit", "ailier droit", "pivot"]
## Rang dans la chaîne ailier - arrière - demi-centre - arrière - ailier (-1 : hors chaîne).
const RANG := [-1, 0, 1, 2, 3, 4, -1]
const CHAINE := [ALG, ARG, DC, ARD, ALD]
## Placement de base en attaque placée (u, w).
const BASE_ATT := [Vector2(0, 0), Vector2(1.6, -9.2), Vector2(10.8, -6.3), Vector2(11.8, 0), Vector2(10.8, 6.3), Vector2(1.6, 9.2), Vector2(6.75, 0.7)]
## Rang défensif tenu par chaque poste : l'ailier droit défend sur l'ailier gauche adverse.
const RANG_DEF := [-1, 5, 4, 3, 1, 0, 2]
const NOMS_DEF := ["0-6", "1-5", "3-2-1"]
## Systèmes défensifs : pour chaque rang, (t sur l'arc, distance au but).
const SYS_DEF := [
	[Vector2(-0.86, 6.35), Vector2(-0.52, 6.5), Vector2(-0.17, 6.6), Vector2(0.17, 6.6), Vector2(0.52, 6.5), Vector2(0.86, 6.35)],
	[Vector2(-0.84, 6.35), Vector2(-0.45, 6.5), Vector2(0.0, 6.6), Vector2(0.0, 9.6), Vector2(0.45, 6.5), Vector2(0.84, 6.35)],
	[Vector2(-0.82, 6.4), Vector2(-0.40, 7.9), Vector2(0.0, 6.6), Vector2(0.0, 9.7), Vector2(0.40, 7.9), Vector2(0.82, 6.4)],
]

## En infériorité, une ligne sans trou : demi-largeur de la ligne sur l'arc, selon le nombre de défenseurs restants.
const LARGEUR_DEF := [0.0, 0.0, 0.3, 0.52, 0.70, 0.80]

## Distance à la forme « but » : même courbe que la ligne des 6 m.
static func zone_dist(u: float, w: float) -> float:
	var dz := absf(w) - 1.5
	return sqrt(u * u + dz * dz) if dz > 0.0 else u

## Point de la courbe située à d mètres du but, paramétré par t entre -1 et 1. Renvoie (u, w).
static func arc_point(t: float, d: float) -> Vector2:
	var s := clampf(t, -1.0, 1.0) * (PI * d + 3.0) * 0.5
	var a_s := absf(s)
	if a_s <= 1.5:
		return Vector2(d, s)
	var a := (a_s - 1.5) / d
	return Vector2(d * cos(a), (-1.0 if s < 0.0 else 1.0) * (1.5 + d * sin(a)))

static func arc_t(u: float, w: float, d: float) -> float:
	var aw := absf(w)
	var s := aw if aw <= 1.5 else 1.5 + d * atan2(aw - 1.5, maxf(u, 0.01))
	return clampf((-s if w < 0.0 else s) / ((PI * d + 3.0) * 0.5), -1.0, 1.0)
