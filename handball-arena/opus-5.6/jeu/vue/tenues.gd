class_name Tenues
## Couleurs des tenues. Les dessins sont communs (assets/personnages/motif_*) : seule la palette change d'un match à l'autre.
## Les Hérons restent dans les bleus et turquoises, les Atlas dans les rouges, comme leurs tribunes ; les palettes des joueuses sont plus vives.

enum {BASE, SECONDE, ACCENT, SHORT, CHAUSSETTES, ENCRE, FONCEE}
const EQUIPES := ["herons", "atlas"]
## base, seconde, accent, short, chaussettes, numéro. La première de chaque liste est celle des matchs à graine imposée.
const HOMMES := {
	herons = {"blanc": ["f3f6f8", "00b2a9", "0a2a6e", "0a2a6e", "f3f6f8", "0a2a6e"], "turquoise": ["0a9f98", "0a2a6e", "f3f6f8", "f3f6f8", "0a9f98", "0a2a6e"], "bleu ciel": ["8fcbee", "f3f6f8", "0a2a6e", "0a2a6e", "8fcbee", "0a2a6e"]},
	atlas = {"rouge": ["c8202f", "7a0f1c", "f4c542", "1a1a20", "c8202f", "f4c542"], "grenat": ["7d1020", "c8202f", "f3e9dc", "7d1020", "7d1020", "f3e9dc"], "rouge et noir": ["cf1f2d", "1f1a22", "f5f1ec", "cf1f2d", "1f1a22", "f5f1ec"]},
	gardien_herons = {"orange": ["f59a1b", "d9700a", "20242c", "20242c", "20242c", "20242c"], "violet": ["8a5bd6", "5a34a3", "f3f6f8", "2a1b52", "2a1b52", "f3f6f8"]},
	gardien_atlas = {"vert": ["3fae49", "1f7a34", "15181d", "15181d", "15181d", "15181d"], "noir et or": ["23262d", "3b404a", "f4c542", "15181d", "15181d", "f4c542"]},
	arbitre = {"jaune": ["f2ea3e", "17191e", "17191e", "17191e", "17191e", "17191e"]}}
const FEMMES := {
	herons = {"turquoise et fuchsia": ["08d2c5", "14307a", "ff2f92", "14307a", "08d2c5", "14307a"], "blanc, turquoise et fuchsia": ["f7fafc", "14d3c6", "ff2f92", "12b3a9", "f7fafc", "0f2a68"], "bleu ciel, bleu vif et rose": ["86d3ff", "2347d9", "ff4fa3", "2347d9", "86d3ff", "14307a"]},
	atlas = {"corail et violet": ["f7333d", "7b2fa8", "fff3e6", "7b2fa8", "f7333d", "ffffff"], "framboise et orange": ["d80f43", "8c0f33", "ffc04a", "8c0f33", "d80f43", "fff3e6"], "grenat et corail": ["8a1038", "ff4f5e", "ffd0c2", "8a1038", "ff4f5e", "fff0ea"]},
	gardien_herons = {"mandarine": ["ff9500", "e85d00", "1b2230", "1b2230", "1b2230", "1b2230"], "violet": ["9a5bff", "6a2fd0", "f5f0ff", "2c1a57", "2c1a57", "ffffff"]},
	gardien_atlas = {"vert pomme": ["4cc93a", "1f8a3c", "10161c", "10161c", "10161c", "10161c"], "nuit et citron": ["272b3d", "424a66", "d4f03c", "151a22", "151a22", "d4f03c"]},
	arbitre = {"jaune": ["f2ea3e", "17191e", "17191e", "17191e", "17191e", "17191e"]}}

static func toutes(feminin: bool) -> Dictionary: return FEMMES if feminin else HOMMES

## Noms des palettes du match : équipe des Hérons, des Atlas, leurs gardiens, puis les arbitres.
## Le tirage vient de la graine seule : deux appareils d'un même match voient les mêmes couleurs, et le hasard de la simulation n'est pas touché.
static func tirer(graine: int, feminin: bool) -> Array:
	var h := graine & 0xffffffff; var l := []
	for k: String in ["herons", "atlas", "gardien_herons", "gardien_atlas"]:
		h = ((h ^ (h >> 15)) * 2246822519 + 2654435761) & 0xffffffff; var noms: Array = toutes(feminin)[k].keys()
		l.append(noms[(h >> 9) % noms.size()])
	return l + ["jaune"]
static func premieres(feminin: bool) -> Array: return toutes(feminin).values().map(func(x: Dictionary): return x.keys()[0])

## Palette d'une personne, prête pour le nuanceur. qui : 0 et 1 pour les équipes, 2 et 3 pour leurs gardiens, 4 pour les arbitres.
static func palette(noms: Array, qui: int, feminin: bool) -> PackedColorArray:
	var p := PackedColorArray(toutes(feminin).values()[qui][noms[qui]].map(func(x: String): return Color(x)))
	p.append(p[SECONDE].darkened(0.55)) # versants et plumes à l'ombre
	return p
static func rang(q: Joueur) -> int: return 4 if q.arbitre else q.team + (2 if q.role == 0 else 0)
static func motif(qui: int, feminin: bool) -> String: return "motif_" + ("f_" if feminin else "") + ["herons", "atlas", "gardien", "gardien", "arbitre"][qui]
