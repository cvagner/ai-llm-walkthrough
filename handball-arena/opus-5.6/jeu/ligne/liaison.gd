class_name Liaison extends RefCounted
## Connexion directe entre deux navigateurs (WebRTC). Les paquets vont au plus vite : ni ordre garanti, ni répétition ; PartieEnLigne s'en charge.
## Un serveur STUN public n'intervient qu'à l'ouverture : il dit à chaque machine sous quelle adresse Internet la voit. Aucune donnée du jeu n'y passe.

const STUN := "stun:stun.cloudflare.com:3478"
const RECHERCHE := 8.0     ## secondes laissées au navigateur pour trouver ses adresses, s'il ne dit pas qu'il a fini
const SILENCE := 5000.0    ## ms sans rien recevoir avant de rappeler l'autre appareil
const ESSAI := 3000.0      ## ms entre deux appels

var pc := WebRTCPeerConnection.new()
var canal: WebRTCDataChannel
var sdp := ""
var candidats: Array[String] = []
var _cherche := 0.0
var horloge := -1.0        ## temps en ms fourni par les tests ; négatif : temps réel
var _siennes: Array = []   ## adresses de l'autre appareil, lignes « candidate:… »
var _recu_a := -1.0
var _essai_a := -1.0e9
var _generation := 0

## Sans invitation : l'hôte. Avec celle de l'hôte : l'invité, qui prépare sa réponse.
func ouvrir(invitation := "") -> bool:
	if pc.initialize({iceServers = [{urls = [STUN]}]}) != OK: return false
	pc.session_description_created.connect(func(type: String, texte: String): sdp = texte; pc.set_local_description(type, texte))
	pc.ice_candidate_created.connect(func(_m: String, _i: int, c: String): candidats.append(c))
	canal = pc.create_data_channel("jeu", {negotiated = true, id = 1, ordered = false, maxRetransmits = 0})
	if canal == null: return false
	_noter(invitation)
	return (pc.create_offer() if invitation == "" else pc.set_remote_description("offer", invitation)) == OK
## La réponse de l'invité, collée par l'hôte.
func accepter(reponse: String) -> bool:
	_noter(reponse)
	return pc.set_remote_description("answer", reponse) == OK
func _noter(description: String) -> void:
	for l in description.split("\r\n"):
		if l.begins_with("a=candidate:"): _siennes.append(l.trim_prefix("a="))
## Le navigateur a-t-il fini de chercher ses adresses ? Le temps se compte en images : pendant le chargement du jeu, la page est figée et aucune réponse n'arrive.
func decrite(dt: float) -> bool:
	pc.poll(); _cherche += minf(dt, 0.05)
	return sdp != "" and not candidats.is_empty() and (pc.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE or _cherche > RECHERCHE)
func ouverte() -> bool:
	pc.poll()
	if canal == null: return false
	canal.poll()
	return canal.get_ready_state() == WebRTCDataChannel.STATE_OPEN
func etat() -> String:
	return "canal %s, liaison %s" % [["en ouverture", "ouvert", "en fermeture", "fermé"][clampi(canal.get_ready_state(), 0, 3)] if canal != null else "absent", ["neuve", "en cours", "établie", "interrompue", "en échec", "fermée"][clampi(pc.get_connection_state(), 0, 5)]]
func envoyer(o: PackedByteArray) -> void:
	if ouverte(): canal.put_packet(o)
func recevoir() -> Array:
	var l := []
	if ouverte():
		while canal.get_available_packet_count() > 0 and l.size() < 400: l.append(canal.get_packet())
		_rappeler(not l.is_empty())
	return l
## Une liaison muette une vingtaine de secondes (écran éteint, appel, autre application) est abandonnée par le navigateur : il n'appelle plus l'autre appareil.
## Lui redonner les mêmes adresses n'y change rien, sauf avec un numéro de génération plus grand : il rappelle alors, et la liaison revient telle quelle.
## Les deux appareils doivent appeler, et sans cesser : chaque box ne laisse entrer que ceux que l'on vient soi-même de contacter.
func _rappeler(recu: bool) -> void:
	var t := horloge if horloge >= 0.0 else Time.get_ticks_usec() / 1000.0
	if recu or _recu_a < 0.0: _recu_a = t
	if t - _recu_a < SILENCE or t - _essai_a < ESSAI: return
	_essai_a = t; _generation += 1
	for c in _siennes: _appeler("%s generation %d" % [c, _generation])
func _appeler(candidat: String) -> void:
	pc.add_ice_candidate("0", 0, candidat)
## La page revient à l'écran : l'horloge a pu s'arrêter avec l'appareil, inutile d'attendre encore tout le délai.
func reveil() -> void:
	_recu_a -= SILENCE - 1000.0; _essai_a = -1.0e9
func fermer() -> void:
	if canal != null: canal.close()
	pc.close()
