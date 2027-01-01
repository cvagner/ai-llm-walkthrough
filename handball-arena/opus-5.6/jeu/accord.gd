class_name Accord
## Textes au féminin. La simulation et les menus gardent un seul texte, accordé au moment de l'afficher.
## « Joueur 1 », « 2 joueurs » ou « l'autre joueur » désignent les personnes aux commandes : ils ne changent pas.

const REGLES := [["\\bLe gardien est parti\\b", "La gardienne est partie"], ["\\ble tireur feinte ; relâcher, il tire\\b", "la tireuse feinte ; relâcher, elle tire"],
	["\\bdu (?=(gardien|tireur|porteur|pivot)\\b)", "de la "], ["\\bau (?=(gardien|tireur|porteur|pivot)\\b)", "à la "], ["\\b([Ll])e (?=(gardien|tireur|porteur|pivot|demi-centre)\\b)", "$1a "],
	["\\bun coéquipier\\b", "une coéquipière"], ["\\bson défenseur\\b", "sa défenseuse"], ["\\bdéfenseur\\b", "défenseuse"], ["\\b(gardien)\\b", "$1ne"], ["\\b(tir|port)eur\\b", "$1euse"],
	["\\b([Aa])ilier\\b", "$1ilière"], ["\\b(arrière|ailière) droit\\b", "$1 droite"], ["\\best servi\\b", "est servie"], ["\\bexclu\\b", "exclue"], ["\\bJOUEUR(?= :|$)", "JOUEUSE"]]
static var _regles := []
static var _faits := {} ## textes déjà accordés : certains sont redemandés à chaque image

static func feminin(t: String) -> String:
	if _faits.has(t): return _faits[t]
	if _regles.is_empty():
		for r in REGLES: _regles.append([RegEx.create_from_string(r[0]), r[1]])
	var f := t
	for r in _regles: f = r[0].sub(f, r[1], true)
	if _faits.size() > 400: _faits.clear()
	_faits[t] = f
	return f
