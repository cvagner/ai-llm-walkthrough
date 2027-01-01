extends Node
## Tenues : contrastes calculés, mêmes couleurs sur les deux appareils d'un match en ligne, premières couleurs sur une graine imposée, et tout ce qui reprend ces couleurs.
## godot --headless tests/tenues.tscn
const JEU := preload("res://jeu.gd")
const Autre = preload("res://tests/ligne.gd")
const DT := 1.0 / 60.0
const SOL := Color("2b85c4"); const SURFACE := Color("f2c984") ## relevés sur une image de la caméra du match
const PARTS := [0.76, 0.14, 0.10]                              ## part de la base, de la seconde couleur et de l'accent sur un maillot
var jeu: Node3D
var ko := 0

func noter(nom: String, ok: bool, detail := "") -> void:
	print("| Tenues : %s | demande | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

## Couleur dans OKLab, où une distance se compare à un écart perçu. daltonien : vision sans cône vert (Viénot, 1999).
static func lab(c: Color, daltonien := false) -> Vector3:
	var l := c.srgb_to_linear()
	if daltonien: var rv := 0.29275 * l.r + 0.70725 * l.g; l = Color(rv, rv, maxf(0.0, l.b + 0.02234 * (l.g - l.r)))
	var m := Vector3(0.4122214708 * l.r + 0.5363325363 * l.g + 0.0514459929 * l.b, 0.2119034982 * l.r + 0.6806995451 * l.g + 0.1073969566 * l.b, 0.0883024619 * l.r + 0.2817188376 * l.g + 0.6299787005 * l.b)
	m = Vector3(pow(m.x, 1.0 / 3.0), pow(m.y, 1.0 / 3.0), pow(m.z, 1.0 / 3.0))
	return Vector3(0.2104542553 * m.x + 0.7936177850 * m.y - 0.0040720468 * m.z, 1.9779984951 * m.x - 2.4285922050 * m.y + 0.4505937099 * m.z, 0.0259040371 * m.x + 0.7827717662 * m.y - 0.8086757660 * m.z)
static func maillot(p: PackedColorArray, daltonien := false) -> Vector3:
	return lab(p[0], daltonien) * PARTS[0] + lab(p[1], daltonien) * PARTS[1] + lab(p[2], daltonien) * PARTS[2]
static func contraste(a: Color, b: Color) -> float: # rapport de luminance, comme pour un texte
	var la := a.srgb_to_linear().get_luminance(); var lb := b.srgb_to_linear().get_luminance()
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

func _ready() -> void:
	Engine.max_fps = 0; JEU.reglages = "user://essai-tenues.cfg"; _oublier()
	_contrastes(); _numeros(); _tirage()
	jeu = load("res://jeu.tscn").instantiate(); add_child(jeu); jeu.set_process(false)
	_graine(); _en_ligne(); _partout()
	_oublier(); jeu.queue_free(); await get_tree().create_timer(0.3).timeout
	get_tree().quit(1 if ko else 0)
func _oublier() -> void:
	if FileAccess.file_exists(JEU.reglages): DirAccess.remove_absolute(ProjectSettings.globalize_path(JEU.reglages))

## Toutes les rencontres possibles : le tirage n'en écarte aucune.
func _contrastes() -> void:
	for f in [false, true]:
		var l := []; var mal := []; var pire := {equipes = [9.0, ""], dalton = [9.0, ""], autres = [9.0, ""], sol = [9.0, ""]}
		for k in 5:
			var noms: Array = Tenues.toutes(f).values()[k].keys()
			if noms.size() != [3, 3, 2, 2, 1][k]: mal.append("%d palettes" % noms.size())
			for n: String in noms: var tous := Tenues.premieres(f); tous[k] = n; l.append([k, ["Hérons", "Atlas", "gardien des Hérons", "gardien des Atlas", "arbitres"][k] + " " + n, Tenues.palette(tous, k, f)])
		var baisser := func(nom: String, v: float, qui: String): if v < pire[nom][0]: pire[nom] = [v, qui]
		for a in l:
			for b in l:
				if a[0] >= b[0]: continue
				var e := maillot(a[2]).distance_to(maillot(b[2])); var qui: String = a[1] + " et " + b[1]
				baisser.call("equipes" if b[0] == 1 else "autres", e, qui)
				if b[0] == 1: baisser.call("dalton", maillot(a[2], true).distance_to(maillot(b[2], true)), qui)
			for s: Color in [SOL, SURFACE]: # de loin, une silhouette se détache par son maillot ou par son short
				baisser.call("sol", maxf(maillot(a[2]).distance_to(lab(s)), lab(a[2][Tenues.SHORT]).distance_to(lab(s))), a[1])
				if maillot(a[2]).distance_to(lab(s)) < 0.06: mal.append("%s se confond avec le sol" % a[1])
		for s in [["equipes", 0.25], ["dalton", 0.12], ["autres", 0.10], ["sol", 0.17]]: if pire[s[0]][0] < s[1]: mal.append("%s : %.2f, %s" % [s[0], pire[s[0]][0], pire[s[0]][1]])
		noter("contrastes " + ("des femmes" if f else "des hommes"), mal.is_empty(), "écart OKLab le plus faible : équipes %.2f (%.2f sans cône vert) ; gardiens et arbitres %.2f (%s) ; avec le sol %.2f" % [pire.equipes[0], pire.dalton[0], pire.autres[0], pire.autres[1], pire.sol[0]] if mal.is_empty() else "; ".join(mal))

## Le numéro et les inscriptions contre ce qui est vraiment dessiné dessous, et non contre la seule couleur du tissu.
func _numeros() -> void:
	var infos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/personnages/personnages.json"))
	var pire := [99.0, "", 0]; var mal := []
	for f in [false, true]:
		for qui in 4:
			var im := (load("res://assets/personnages/%s.webp" % Tenues.motif(qui, f)) as Texture2D).get_image(); im.decompress()
			var vues := [_dessous(im, infos, true), _dessous(im, infos, false)]
			for nom: String in Tenues.toutes(f).values()[qui]:
				var tous := Tenues.premieres(f); tous[qui] = nom; var p := Tenues.palette(tous, qui, f)
				var lire := func(quoi: String, a: int, b: int):
					var c := contraste(p[a], p[b]); pire[2] += 1
					if c < pire[0]: pire[0] = c; pire[1] = nom + ", " + quoi
					if c < 3.0: mal.append("%s, %s : %.1f" % [nom, quoi, c])
				for dos in 2:
					if not Tenues.BASE in vues[dos]: mal.append("rien sous le numéro") # place mal retrouvée
					for c: int in vues[1 - dos]: lire.call("numéro du dos" if dos else "numéro de la poitrine", Tenues.ENCRE, c)
				if qui < 2: lire.call("inscription", Tenues.FONCEE if f and qui == 0 else Tenues.ACCENT, Tenues.BASE)
	noter("numéros et inscriptions lisibles sur le dessin qu'ils recouvrent", mal.is_empty(), "%d couples ; contraste le plus faible %.1f : 1 (%s), 3 demandé" % [pire[2], pire[0], pire[1]] if mal.is_empty() else "; ".join(mal))
## Couleurs présentes sous le numéro : celles qui couvrent plus de 1 % de sa place.
func _dessous(im: Image, infos: Dictionary, dos: bool) -> Array:
	var l: Array = infos.numeros["dos" if dos else "torse"].map(func(v): return Vector3(v[0], v[1], v[2])); var vu := {}; var total := 0.0; var t := im.get_width()
	for y in range(int(t * (0.0 if dos else 0.50)), int(t * (0.44 if dos else 1.0))):
		for x in range(int(t * 0.37), int(t * 0.63)):
			var k := Vector3((x + 0.5) / t, (y + 0.5) / t, 1.0)
			var q := Vector2(-l[0].dot(k), 1.235 - l[1].dot(k)) / 0.25 if dos else Vector2(l[0].dot(k), 1.115 - l[1].dot(k)) / 0.12
			if absf(q.x) > 0.46 or absf(q.y) > 0.46: continue
			var c := im.get_pixel(x, y); var a := c.r > 0.5; var b := c.g > 0.5; total += 1.0
			var i := Tenues.FONCEE if a and b else (Tenues.SECONDE if a else (Tenues.ACCENT if b else Tenues.BASE)); vu[i] = vu.get(i, 0) + 1
	return vu.keys().filter(func(i): return vu[i] > total * 0.01)

func _tirage() -> void:
	var mal := []; var vus := {}
	for f in [false, true]:
		for g in 4000:
			var t := Tenues.tirer(g * 977 & 0xffffff, f)
			if t != Tenues.tirer(g * 977 & 0xffffff, f): mal.append("deux tirages pour une graine")
			for k in 4: var c := [f, k, t[k]]; vus[c] = vus.get(c, 0) + 1
			var paire := [f, t[0], t[1]]; vus[paire] = vus.get(paire, 0) + 1
	for c in vus:
		var voulu: float = 4000.0 / 9.0 if c[1] is String else 4000.0 / Tenues.toutes(c[0]).values()[c[1]].size()
		if absf(vus[c] / voulu - 1.0) > 0.15: mal.append("%s : %d fois" % [str(c), vus[c]])
	noter("toutes les palettes et toutes les rencontres sortent autant", mal.is_empty() and vus.size() == 2 * (10 + 9), "4000 graines par mode" if mal.is_empty() else "; ".join(mal.slice(0, 4)))

func trace(sec: float) -> int:
	var h := 0; var s: Simulation = jeu.s
	while s.t < sec:
		s.pas(); s.sons.clear(); h = hash([h, s.b.x, s.b.y, s.b.z])
		for q in s.p: h = hash([h, q.x, q.z, q.y, q.yaw])
	return h
func _graine() -> void:
	var mal := []
	for f in [false, true]:
		jeu.s = Simulation.new(); jeu.jouer(true, 300.0, 7, f) # une simulation neuve : un second match dans la même garde quelques restes du premier
		if jeu.tenues != Tenues.premieres(f): mal.append("graine imposée : %s" % str(jeu.tenues))
		var autres := Tenues.toutes(f).values().map(func(x): return x.keys()[-1]); var a := trace(25.0)
		jeu.s = Simulation.new(); jeu.jouer(true, 300.0, 7, f, autres)
		if jeu.tenues != autres: mal.append("palettes demandées ignorées")
		if trace(25.0) != a: mal.append("les couleurs changent le match")
	jeu.mode = jeu.MASCULIN; var vus := {}
	for i in 12: jeu.jouer(true, 300.0); vus[jeu.tenues] = true
	if vus.size() < 3: mal.append("toujours les mêmes couleurs")
	noter("premières couleurs sur une graine imposée, tirées au sort sinon, sans effet sur le match", mal.is_empty(), "25 s comparées pas à pas ; %d tenues différentes en 12 matchs" % vus.size() if mal.is_empty() else "; ".join(mal))

## Deux jeux, deux rangs, une seule graine : ils affichent les mêmes couleurs, à la revanche aussi.
func _en_ligne() -> void:
	var mal := []; var vus := {}
	for graine in [1234, 99, 654321]:
		for f in [false, true]:
			var r := {ensemble = false, duree = 300.0, duels = true, defense = 2, graine = graine, feminin = f}; var vu := []
			for rang in 2:
				jeu.jouer(true, 300.0, graine + rang, not f) # l'appareil sort d'un autre match
				var a := Autre.Bout.new(); var b := Autre.Bout.new(); a.autre = b; b.autre = a; var p := PartieEnLigne.new(null, a, rang, r)
				var salon := Salon.new(); salon.reglages = r; salon._invite = rang == 1; var dit := salon._resume(); salon.free() # l'invitation annonce les couleurs que la personne va porter
				jeu.commencer_ligne(p); vu.append(_affiche()); if not dit.ends_with("%s, en %s." % [["Hérons", "Atlas"][rang], jeu.tenues[rang]]): mal.append("annoncé « %s », porté « %s »" % [dit, jeu.tenues[rang]])
				p.manche += 1; jeu.commencer_ligne(p); vu.append(_affiche()); jeu.quitter()
			if vu[0] != vu[2] or vu[1] != vu[3]: mal.append("graine %d : couleurs différentes" % graine)
			vus[vu[0]] = true; vus[vu[1]] = true
	noter("en ligne, mêmes couleurs sur les deux appareils, annoncées dans l'invitation", mal.is_empty() and vus.size() > 4, "3 graines, hommes et femmes, match et revanche : %d affiches différentes" % vus.size() if mal.is_empty() else "; ".join(mal))
func _affiche() -> Array: return jeu.gens.map(func(g): return g.corps.get_shader_parameter("couleurs"))

## Joueurs, remplaçants et reflets : la même palette, dans chaque image.
func _partout() -> void:
	var mal := []; var n := 0
	for qualite in [jeu.NORMALE, jeu.LEGERE, jeu.TRES_LEGERE]:
		jeu._regler_qualite(qualite)
		for f in [true, false]:
			var noms := Tenues.toutes(f).values().map(func(x): return x.keys()[-1]); jeu.jouer(true, 300.0, 5, f, noms); jeu._avancer(DT); jeu._afficher(DT)
			for i in 16:
				var c := Tenues.palette(noms, Tenues.rang(jeu.s.p[i]), f); n += 1
				if jeu.gens[i].corps.get_shader_parameter("couleurs") != c: mal.append("joueur %d" % i)
				if jeu._maillots[i] != c[Tenues.BASE] or jeu._shorts[i] != c[Tenues.SHORT]: mal.append("reflet %d" % i)
				if jeu.gens[i].corps.shader.resource_path.begins_with(Allege.LEGER) != (qualite == jeu.TRES_LEGERE): mal.append("nuanceur %d" % i)
			for e in 2:
				for i in 8:
					n += 1; var m: ShaderMaterial = jeu.salle.public._tenues[e][i]
					if m.get_shader_parameter("couleurs") != Tenues.palette(noms, e + (2 if i == 0 else 0), f): mal.append("remplaçant %d" % i)
	jeu._regler_qualite(jeu.NORMALE)
	noter("joueurs, remplaçants et reflets suivent la palette", mal.is_empty(), "%d personnes vérifiées, images normale, légère et très légère" % n if mal.is_empty() else "; ".join(mal.slice(0, 6)))
