class_name Attente
## Lien avec l'écran de chargement de la page web (jeu/export/page.html) : lui dit ce que fait le jeu pendant son démarrage. Sans effet ailleurs.

static func suivie() -> bool:
	return OS.has_feature("web") and JavaScriptBridge.eval("!!window.hbAttente", true)
## part : poids de l'étape dans le temps de démarrage, une fois le téléchargement fini.
static func annoncer(texte: String, part: float) -> void:
	JavaScriptBridge.eval("hbAttente.etape(%s,%.3f)" % [JSON.stringify(texte), part], true)
static func finir() -> void:
	JavaScriptBridge.eval("hbAttente.fini()", true)
