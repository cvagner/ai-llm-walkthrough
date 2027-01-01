class_name PartieEnLigne extends RefCounted
## Match à deux machines, sans serveur. Chacune calcule le match entier ; seules les commandes des deux personnes voyagent.
## Un pas n'est joué que lorsque les deux commandes de ce pas sont là. Celles de la personne locale sont donc préparées `delai` pas à l'avance, le temps qu'elles arrivent en face.
## Le fil peut perdre, doubler ou mélanger les paquets : chacun répète toutes les commandes que l'autre n'a pas encore confirmées.

const OCTETS := 9          ## une commande
const ENTETE := 34
const GENRE := 0xA1        ## premier octet de chaque paquet : à changer si le format change
const PAS_MS := 1000.0 / 60.0
const MAX_AVANCE := 120    ## commandes d'avance acceptées de l'autre machine
const MAX_PAQUET := 100    ## commandes par paquet
const TOUR := 60           ## une empreinte de l'état du match tous les TOUR pas
enum { D_PAUSE = 1, D_REVANCHE = 2, D_QUITTE = 4, D_ABSENT = 8 }

var s: Simulation
var fil: Object                    ## transporte les paquets : envoyer(PackedByteArray), recevoir() -> Array, ouverte() -> bool
var moi := 0                       ## rang de la personne locale dans Simulation.commandes : 0 pour l'hôte, 1 pour l'invité
var reglages := {}                 ## ensemble, duree, duels, defense, graine, feminin, entree : les mêmes sur les deux machines
var saisie := Commande.new()       ## ce que la personne locale demande, lu à chaque image
var abreger := false               ## elle veut abréger la sanction montrée
var manche := 0                    ## numéro du match : la revanche a le suivant
var k := 0                         ## prochain pas à jouer
var delai := 6                     ## avance avec laquelle ses commandes sont préparées, en pas
var allure := 1.0                  ## vitesse du match affichée : au ralenti, un pas dure plus longtemps et l'avance diminue
var vitesse := 1.0                 ## légèrement moins de 1 quand cette machine est en avance sur l'autre
var rejeux := 0                    ## ralentis terminés
var en_pause := false
var revanche := false
var attentes := 0                  ## images passées à attendre une commande de l'autre
var patience := 12000.0            ## silence, en ms, au bout duquel on propose de finir seul ; cinq fois plus quand l'autre a prévenu de son absence ou mis en pause
var absent := false
var horloge := -1.0                ## temps en ms fourni par les tests ; négatif : temps réel
# ce que l'autre machine annonce
var sa_pause := false
var sa_revanche := false
var son_absence := false           ## son navigateur affiche autre chose : sa page est gelée jusqu'à son retour
var parti := false
var ses_rejeux := 0
var ecart := -1                    ## premier pas où les deux matchs ont divergé, -1 : jamais
var aller_retour := 0.0            ## en ms, lissé
var gigue := 0.0                   ## irrégularité des arrivées, en ms

var _miennes := {}                 ## commandes par pas
var _siennes := {}
var _fin_m := 0                    ## premier pas sans commande préparée
var _fin_s := 0                    ## premier pas dont la commande de l'autre manque
var _recu := 0                     ## premier pas que l'autre n'a pas encore confirmé
var _empreintes := {}
var _dernier := [0, 0]             ## dernière empreinte calculée : pas, valeur
var _a_verifier := {}
var _son_heure := 0
var _son_heure_a := -1.0
var _silence_de := -1.0
var _envoi_a := -1.0e9
var _reserve := 0                  ## pas d'avance ajoutés après une attente de l'autre
var _reserve_a := 0.0
var _ses_attentes := 0
var _avance := 0.0                 ## avance sur l'autre machine, en pas

func _init(sim: Simulation = null, transport: Object = null, rang := 0, r := {}) -> void:
	s = sim; fil = transport; moi = rang; reglages = r; saisie.aide = true
func graine() -> int:
	return (int(reglages.graine) + manche * 7919) & 0xffffff
func _ms() -> float:
	return horloge if horloge >= 0.0 else Time.get_ticks_usec() / 1000.0

## Repart du premier pas, avec une simulation neuve.
func commencer(sim: Simulation) -> void:
	s = sim; k = 0; _miennes = {}; _siennes = {}; _fin_m = 0; _fin_s = 0; _recu = 0; _empreintes = {}; _dernier = [0, 0]; _a_verifier = {}
	revanche = false; sa_revanche = false; rejeux = 0; ses_rejeux = 0; en_pause = false; sa_pause = false; absent = false; son_absence = false; abreger = false; allure = 1.0; vitesse = 1.0; _avance = 0.0; _ses_attentes = 0; attentes = 0
	saisie.vider(); _silence_de = _ms()

# ---------- commandes
static func coder(c: Commande, gestes: bool, sanction: bool) -> PackedByteArray:
	var o := PackedByteArray(); o.resize(OCTETS)
	o.encode_s8(0, roundi(clampf(c.mx, -1.0, 1.0) * 127.0)); o.encode_s8(1, roundi(clampf(c.mz, -1.0, 1.0) * 127.0))
	o.encode_s8(4, roundi(clampf(c.vise_h, -1.0, 1.0) * 127.0)); o.encode_u8(5, roundi(clampf(c.vise_v, 0.0, 1.0) * 255.0))
	var b := int(c.tir) | int(c.dribble) << 1 | int(c.vise_auto) << 2 | int(c.aide) << 3
	if gestes:
		o.encode_s8(2, roundi(clampf(c.vers_x, -1.0, 1.0) * 127.0)); o.encode_s8(3, roundi(clampf(c.vers_z, -1.0, 1.0) * 127.0))
		b |= int(c.passe) << 4 | int(c.feinte) << 5 | int(c.kungfu) << 6 | int(c.changer) << 7 | int(c.contre) << 8 | int(c.systeme) << 9 | int(c.temps_mort) << 10 | int(c.combi) << 11 | int(sanction) << 12
	o.encode_u16(6, b | int(c.validera) << 13 | int(gestes and c.valide) << 14)
	o.encode_u8(8, clampi(c.geste + 1, 0, 15) | (clampi(c.combinaison + 1, 0, 15) if gestes else 0) << 4)
	return o
## Pose une commande reçue ou préparée sur celle que lit la simulation. Vrai si elle demande d'abréger la sanction.
static func poser(o: PackedByteArray, c: Commande) -> bool:
	var b := o.decode_u16(6)
	c.mx = o.decode_s8(0) / 127.0; c.mz = o.decode_s8(1) / 127.0
	c.tir = b & 1; c.dribble = b & 2; c.aide = b & 8; c.validera = b & 1 << 13
	if b & 1 << 14: c.valide = true
	if c.arme: # la direction ne sert à viser que pendant l'armé, comme dans Entrees.lire
		c.vise_auto = b & 4; c.vise_h = o.decode_s8(4) / 127.0; c.vise_v = o.decode_u8(5) / 255.0
	if b & 0x1f0: c.vers_x = o.decode_s8(2) / 127.0; c.vers_z = o.decode_s8(3) / 127.0
	for i in 8: # demandes : gardées jusqu'à ce que la simulation les lise
		if b & 16 << i: c.set(["passe", "feinte", "kungfu", "changer", "contre", "systeme", "temps_mort", "combi"][i], true)
	c.geste = mini((o[8] & 15) - 1, Gestes.TIRS.size() - 1)
	if o[8] >> 4: c.combinaison = mini((o[8] >> 4) - 1, Combinaisons.LISTE.size() - 1)
	return b & 0x1000

## À appeler avant de lire les appareils : la saisie voit le même joueur dirigé et le même armé que la simulation.
func suivre(c: Commande) -> void:
	saisie.team = c.team; saisie.joueur = c.joueur; saisie.arme = c.arme; saisie.charge = c.charge
	if not c.arme: saisie.vise_auto = true; saisie.vise_h = 1.0; saisie.vise_v = 0.5

## Prépare les commandes locales jusqu'à `delai` pas d'avance. Un geste demandé ne part que dans la première.
func _preparer() -> void:
	var neuf := true
	while _fin_m <= k + delai:
		_miennes[_fin_m] = coder(saisie, neuf, neuf and abreger)
		_fin_m += 1
		if neuf: saisie.vider(); abreger = false
		neuf = false

## Les deux commandes du pas suivant sont-elles là ? Si oui, elles sont posées et la simulation peut avancer d'un pas.
func avancer() -> bool:
	if k % TOUR == 0 and _dernier[0] != k: _marquer()
	_preparer()
	if ecart >= 0 or not _siennes.has(k):
		attentes += 1
		return false
	var toutes := [_miennes[k], _siennes[k]]
	if moi == 1: toutes.reverse()
	for i in 2:
		if poser(toutes[i], s.commandes[i]): s.abreger_sanction()
	_siennes.erase(k)
	k += 1
	return true

# ---------- empreinte : les deux machines comparent l'état du match une fois par seconde
func empreinte() -> int:
	var l := [s.b.x, s.b.y, s.b.z, s.b.etat, s.b.porteur, s.clock, s.score[0], s.score[1], s.phase, s.poss, s.alea.state, s.vs_alea.state]
	for q in s.p: l.append_array([q.x, q.y, q.z, q.vx, q.vz, q.yaw, q.act, q.at, q.ph, q.mg.x, q.md.y])
	return hash(l)
func _marquer() -> void:
	_dernier = [k, empreinte()]; _empreintes[k] = _dernier[1]; _empreintes.erase(k - TOUR * 10)
	if _a_verifier.has(k): _comparer(k, _a_verifier[k]); _a_verifier.erase(k)
func _comparer(pas: int, valeur: int) -> void:
	if _empreintes.has(pas): if _empreintes[pas] != valeur and ecart < 0: ecart = pas
	elif pas > k and pas <= k + MAX_AVANCE: _a_verifier[pas] = valeur

# ---------- paquets
func recevoir() -> void:
	if _silence_de < 0.0: _silence_de = _ms()
	for o: PackedByteArray in fil.recevoir():
		_lire(o)
	_regler()
func _lire(o: PackedByteArray) -> void:
	if o.size() < ENTETE or o[0] != GENRE or o.size() != ENTETE + o[33] * OCTETS: return # rien de ce qui vient du réseau n'est cru sur parole
	var t := _ms()
	_silence_de = t
	_son_heure = o.decode_u16(23); _son_heure_a = t
	if o.decode_u16(27) != 0xffff:
		var ar := float(int(t) - o.decode_u16(25) - o.decode_u16(27) & 0xffff)
		if ar < 5000.0:
			if aller_retour == 0.0: aller_retour = ar
			gigue += (absf(ar - aller_retour) - gigue) * 0.06; aller_retour += (ar - aller_retour) * 0.06
	if o[2] & D_QUITTE: parti = true
	if o[1] == (manche + 1) & 0xff: sa_revanche = true # il a déjà commencé la revanche
	if o[1] != manche & 0xff: return
	son_absence = o[2] & D_ABSENT; sa_pause = o[2] & D_PAUSE; sa_revanche = sa_revanche or o[2] & D_REVANCHE; ses_rejeux = o[3]
	_recu = clampi(o.decode_u32(4), _recu, _fin_m)
	for i in _miennes.keys():
		if i < _recu and i < k: _miennes.erase(i)
	var ses_attentes := o.decode_u16(13)
	if ses_attentes != _ses_attentes and not sa_pause and not en_pause:
		if t - _reserve_a > 300.0: _reserve = mini(_reserve + 1, 8); _reserve_a = t
	_ses_attentes = ses_attentes
	var son_k := o.decode_u32(8)
	_avance += (k - son_k - aller_retour * 0.5 * allure / PAS_MS - _avance) * 0.05
	_comparer(o.decode_u32(15), o.decode_u32(19))
	var de := o.decode_u32(29)
	for i in o[33]:
		if de + i == _fin_s and _fin_s < k + MAX_AVANCE:
			_siennes[_fin_s] = o.slice(ENTETE + i * OCTETS, ENTETE + (i + 1) * OCTETS); _fin_s += 1
func envoyer() -> void:
	if silence() > 1000.0 and _ms() - _envoi_a < 250.0: return # personne n'écoute : quatre paquets par seconde suffisent pour renouer
	_envoi_a = _ms()
	var de := maxi(_recu, _fin_m - MAX_PAQUET * 2) # celles que l'autre n'a pas confirmées, les plus anciennes d'abord
	var n := clampi(_fin_m - de, 0, MAX_PAQUET)
	var o := PackedByteArray(); o.resize(ENTETE)
	o[0] = GENRE; o[1] = manche & 0xff; o[3] = rejeux & 0xff; o[12] = delai; o[33] = n
	o[2] = (D_PAUSE if en_pause else 0) | (D_REVANCHE if revanche else 0) | (D_ABSENT if absent else 0)
	o.encode_u32(4, _fin_s); o.encode_u32(8, k); o.encode_u16(13, attentes & 0xffff); o.encode_u32(15, _dernier[0]); o.encode_u32(19, _dernier[1])
	var t := _ms()
	o.encode_u16(23, int(t) & 0xffff); o.encode_u16(25, _son_heure); o.encode_u16(27, 0xffff if _son_heure_a < 0.0 else mini(int(t - _son_heure_a), 0xfffe)); o.encode_u32(29, de)
	for i in n: o.append_array(_miennes[de + i])
	fil.envoyer(o)
## Avance et vitesse suivent la connexion mesurée.
func _regler() -> void:
	var t := _ms()
	if t - _reserve_a > 10000.0 and _reserve > 0: _reserve -= 1; _reserve_a = t
	delai = clampi(ceili((aller_retour * 0.5 + gigue * 2.0) * allure / PAS_MS) + 1 + _reserve, 2, 30)
	vitesse = 1.0 - clampf((_avance - 0.5) * 0.02, 0.0, 0.1)
## La page va être gelée, ou revient : l'annoncer tout de suite, il n'y aura peut-être pas d'image suivante.
func absenter(oui: bool) -> void:
	absent = oui; _envoi_a = -1.0e9
	for i in 3: envoyer(); _envoi_a = -1.0e9
func quitter() -> void:
	var o := PackedByteArray(); o.resize(ENTETE)
	o[0] = GENRE; o[1] = manche & 0xff; o[2] = D_QUITTE; o.encode_u16(27, 0xffff)
	for i in 5: fil.envoyer(o) # des paquets peuvent se perdre

# ---------- ce que la personne doit savoir
func silence() -> float:
	return 0.0 if _silence_de < 0.0 else _ms() - _silence_de
func muette() -> bool:
	return silence() > patience * (5.0 if son_absence or sa_pause else 1.0)
func perdue() -> bool:
	return parti or not fil.ouverte() or muette()
## Pour comprendre une perte de connexion : une photo de l'écran suffit.
func rapport() -> String:
	return "Détail : pas %d, silence %d s, %s, aller-retour %d ms, attentes %d%s%s%s" % [k, roundi(silence() / 1000.0), fil.etat() if fil.has_method("etat") else "", roundi(aller_retour), attentes, ", absence annoncée" if son_absence else "", ", départ annoncé" if parti else "", ", écart au pas %d" % ecart if ecart >= 0 else ""]
func bilan() -> String:
	return "aller-retour %d ms ± %d · avance %d pas (%d ms) · attentes %d" % [roundi(aller_retour), roundi(gigue), delai, roundi(delai * PAS_MS), attentes]
