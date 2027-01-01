extends SceneTree
## Match à deux machines : codes d'invitation, puis matchs entiers sur une connexion simulée (retard, irrégularité, pertes, désordre), en temps virtuel.
## godot --headless --path jeu --script res://tests/ligne.gd -- [codes|bonne|mobile|mauvaise|ensemble]
var ko := 0
func noter(nom: String, ok: bool, detail := "") -> void:
	print("| En ligne : %s | réseau | %s | %s |" % [nom, "réussi" if ok else "**ÉCHEC**", detail])
	if not ok: ko += 1

## Deux bouts d'un même fil.
class Bout extends RefCounted:
	var autre: Bout
	var boite: Array = []
	var ouvert := true
	func ouverte() -> bool: return ouvert
	func envoyer(o: PackedByteArray) -> void:
		if autre.ouvert: autre.boite.append(o)
	func recevoir() -> Array:
		var l := boite; boite = []
		return l
	func fermer() -> void: ouvert = false

## Une machine : sa partie, sa cadence d'affichage, une personne qui appuie au hasard.
class Machine extends RefCounted:
	var p: PartieEnLigne
	var lent: FilLent
	var bot := RandomNumberGenerator.new()
	var image := 16.7
	var suivante := 0.0
	var acc := 0.0
	var fige := 0.0          ## temps passé à attendre l'autre, en ms
	var total := 0.0
	var arret := false
	var limite := 1 << 40    ## pas où elle s'arrête, pour comparer les deux machines au même endroit
	func neuve() -> Simulation:
		var s := Simulation.new(); s.feminin = p.reglages.get("feminin", false); var a := Commande.new(); var b := Commande.new()
		b.team = 0 if p.reglages.ensemble else 1
		s.commandes.assign([a, b]); s.def_sys = [0, p.reglages.defense]; s.debuter(p.graine(), p.reglages.duree); s.preparer_duels(p.reglages.duels, p.graine())
		return s
	func jouer(t: float) -> void:
		p.horloge = t; lent.horloge = t
		p.recevoir()
		var c := p.s.commandes[p.moi]
		p.suivre(c)
		if bot.randi() % 20 == 0:
			var an := bot.randf() * TAU
			p.saisie.mx = cos(an); p.saisie.mz = sin(an)
		p.saisie.tir = bot.randi() % 90 < 50 if bot.randi() % 30 == 0 else p.saisie.tir
		if not p.saisie.passe and bot.randi() % 40 == 0: p.saisie.passe = true
		if bot.randi() % 60 == 0: p.saisie.feinte = true
		if bot.randi() % 300 == 0: p.saisie.combi = true
		if bot.randi() % 200 == 0: p.abreger = true
		acc += image * p.vitesse; total += image
		var n := 0
		while acc >= PartieEnLigne.PAS_MS and n < 6 and not arret and p.k < limite:
			if not p.avancer(): acc = PartieEnLigne.PAS_MS; fige += image; break
			p.s.pas(); p.s.sons.clear(); acc -= PartieEnLigne.PAS_MS; n += 1
		p.envoyer()

func couple(r: Dictionary, retard: float, gigue: float, pertes: float, images := [16.7, 16.7], graine := 3) -> Array:
	var a := Bout.new(); var b := Bout.new()
	a.autre = b; b.autre = a
	var l := []
	for i in 2:
		var m := Machine.new()
		m.lent = FilLent.new([a, b][i], retard, gigue, pertes); m.lent.alea.seed = graine + i
		m.p = PartieEnLigne.new(null, m.lent, i, r); m.p.horloge = 0.0; m.lent.horloge = 0.0
		m.p.commencer(m.neuve()); m.bot.seed = graine * 100 + i; m.image = images[i]; m.suivante = i * 7.0
		l.append(m)
	return l
func derouler(l: Array, t0: float, duree: float) -> float:
	var t := t0
	while t < t0 + duree:
		var m: Machine = l[0] if l[0].suivante <= l[1].suivante else l[1]
		t = m.suivante; m.jouer(t); m.suivante = t + m.image
	return t

func _match(nom: String, r: Dictionary, retard: float, gigue: float, pertes: float, images: Array, sec: float, fige_max: float) -> void:
	var l := couple(r, retard, gigue, pertes, images)
	derouler(l, 0.0, sec * 1000.0)
	var a: Machine = l[0]; var b: Machine = l[1]
	var pire := maxf(a.fige / a.total, b.fige / b.total) * 100.0
	# les deux machines s'arrêtent au même pas pour comparer l'état entier
	var but := maxi(a.p.k, b.p.k)
	for i in 3000:
		if a.p.k == but and b.p.k == but: break
		for m: Machine in l: m.limite = but
		derouler(l, minf(a.suivante, b.suivante), 20.0)
	var egal := a.p.k == b.p.k and a.p.empreinte() == b.p.empreinte()
	if not egal: print("  arrêt aux pas %d et %d (visé %d), écart signalé %d et %d" % [a.p.k, b.p.k, but, a.p.ecart, b.p.ecart])
	noter(nom + " : mêmes matchs", egal and a.p.ecart < 0 and b.p.ecart < 0 and a.p.k > sec * 45.0, "%d pas, score %d-%d, retard aller %d à %d ms, %d %% de pertes, images de %d et %d ms" % [a.p.k, a.p.s.score[0], a.p.s.score[1], roundi(retard), roundi(retard + gigue), roundi(pertes * 100), roundi(images[0]), roundi(images[1])])
	noter(nom + " : fluidité", pire <= fige_max, "%.1f %% du temps figé (au plus %.0f %%) ; commandes prêtes %d et %d pas à l'avance, soit %d ms" % [pire, fige_max, a.p.delai, b.p.delai, roundi(maxi(a.p.delai, b.p.delai) * PartieEnLigne.PAS_MS)])

const R := {ensemble = false, duree = 120.0, duels = true, defense = 2, graine = 7}

func codes() -> void:
	var sdp := "v=0\r\no=- 1 2 IN IP4 127.0.0.1\r\na=ice-ufrag:0cJ9\r\na=ice-pwd:en2m91+uDKBYAstV1S7V1y1x\r\na=fingerprint:sha-256 FA:D4:0D:A9:E5:FC:F2:B6:19:EA:5A:F0:11:FA:19:08:80:F7:8C:4E:E8:C2:B4:31:1B:EF:52:26:A8:4C:A7:55\r\n"
	var cand := ["candidate:1 1 udp 2113937151 1e86292b-4521-40d2-82f1-1256eba04be2.local 45191 typ host generation 0", "candidate:2 1 udp 1677729535 203.0.113.7 39408 typ srflx raddr 0.0.0.0 rport 0", "candidate:3 1 UDP 1677729535 2001:db8::a1:7 65000 typ srflx raddr :: rport 0", "candidate:4 1 tcp 2105458943 203.0.113.7 9 typ host tcptype active"]
	var r := {ensemble = true, duree = 600.0, duels = true, defense = 2, graine = 0xabcdef}
	var code := CodePartie.coder(true, sdp, cand, r)
	var x := CodePartie.lire("Tu joues ? https://exemple.fr/jeu/#j=" + code + " à tout de suite")
	var ok: bool = x.get("invitation", false) and x.graine == r.graine and x.ensemble and x.duels and x.duree == 600.0 and x.defense == 2
	noter("invitation relue dans un message", ok, "%d caractères" % code.length())
	var d: String = x.get("sdp", "")
	noter("description de connexion reconstruite", ["a=ice-ufrag:0cJ9\r\n", "a=ice-pwd:en2m91+uDKBYAstV1S7V1y1x\r\n", "FA:D4:0D:A9:E5:FC", "1e86292b-4521-40d2-82f1-1256eba04be2.local 45191 typ host", "203.0.113.7 39408 typ srflx", "2001:0db8:0000:0000:0000:0000:00a1:0007 65000 typ srflx", "a=setup:actpass"].all(func(m): return d.contains(m)) and d.count("a=candidate") == 3, "adresse locale, IPv4 et IPv6 ; TCP écarté")
	noter("code coupé refusé avec une explication", CodePartie.lire(code.left(code.length() - 6)).has("erreur"))
	noter("texte sans code ignoré", CodePartie.lire("bonjour, on joue ?").is_empty() and CodePartie.lire("a".repeat(400)).is_empty())
	var alea := RandomNumberGenerator.new(); alea.seed = 1
	var pris := 0
	for i in 3000: # octets changés : jamais accepté comme bon, jamais d'erreur de script
		var o := Marshalls.base64_to_raw(code.replace("-", "+").replace("_", "/") + "=".repeat((4 - code.length() % 4) % 4))
		o[alea.randi() % o.size()] ^= 1 + alea.randi() % 255
		if CodePartie._decoder(o).has("sdp"): pris += 1
	noter("codes abîmés refusés", pris <= 1, "%d acceptés sur 3000" % pris)
	var mal := CodePartie.coder(true, sdp.replace("0cJ9", "0c J9"), cand, r)
	noter("description suspecte refusée", mal == "" or CodePartie.lire(mal).is_empty(), "un espace dans l'identifiant")
	var a := Commande.new(); a.mx = -1.0; a.mz = 0.5; a.vers_x = 0.25; a.vers_z = -1.0; a.tir = true; a.aide = true; a.vise_h = -1.0; a.vise_v = 1.0; a.passe = true; a.combi = true; a.validera = true; a.valide = true; a.geste = 8; a.combinaison = 2
	var b := Commande.new(); b.arme = true
	var saute := PartieEnLigne.poser(PartieEnLigne.coder(a, true, true), b)
	noter("commande relue telle quelle", saute and b.mx == -1.0 and absf(b.mz - 0.5) < 0.005 and b.vers_z == -1.0 and b.tir and b.aide and not b.dribble and b.vise_h == -1.0 and b.vise_v == 1.0 and b.passe and b.combi and b.validera and b.valide and not b.feinte and b.geste == 8 and b.combinaison == 2, "%d octets" % PartieEnLigne.OCTETS)
	var l := couple(R, 0.0, 0.0, 0.0)
	derouler(l, 0.0, 2000.0)
	var avant: int = l[0].p._fin_s
	for i in 4000: # paquets fabriqués : aucune erreur de script, et jamais plus de commandes gardées que prévu
		var o := PackedByteArray(); o.resize(alea.randi() % 400)
		for j in o.size(): o[j] = alea.randi() % 256
		if i % 2 and o.size() > PartieEnLigne.ENTETE:
			o[0] = PartieEnLigne.GENRE; o[1] = 0; o[33] = (o.size() - PartieEnLigne.ENTETE) / PartieEnLigne.OCTETS; o.resize(PartieEnLigne.ENTETE + o[33] * PartieEnLigne.OCTETS); o[2] = 0
			if i % 4 == 1: o.encode_u32(29, l[0].p._fin_s)
		l[0].p._lire(o)
	noter("paquets fabriqués sans danger", l[0].p._siennes.size() <= PartieEnLigne.MAX_AVANCE, "%d commandes gardées" % l[0].p._siennes.size())

func incidents() -> void:
	var l := couple(R, 40.0, 10.0, 0.02)
	var a: PartieEnLigne = l[0].p; var b: PartieEnLigne = l[1].p
	var t := derouler(l, 0.0, 5000.0)
	l[0].arret = true; a.en_pause = true
	t = derouler(l, t, 3000.0)
	var k := b.k
	t = derouler(l, t, 3000.0)
	noter("pause de l'un : l'autre s'arrête aussi", b.sa_pause and b.k == k and b.k - a.k <= 30, "au pas %d et au pas %d" % [a.k, b.k])
	l[0].arret = false; a.en_pause = false
	t = derouler(l, t, 4000.0)
	noter("reprise après la pause", a.k > k + 150 and b.k > k + 150 and a.ecart < 0 and b.ecart < 0, "%d pas plus loin" % (a.k - k))
	l[0].lent.pertes = 1.0; l[1].lent.pertes = 1.0
	t = derouler(l, t, 6000.0)
	k = a.k
	noter("coupure de six secondes : attente", not a.perdue() and a.silence() > 5000.0, "silence %.1f s" % (a.silence() / 1000.0))
	l[0].lent.pertes = 0.02; l[1].lent.pertes = 0.02
	t = derouler(l, t, 5000.0)
	noter("la connexion revient : le match reprend", a.k > k + 200 and a.ecart < 0 and b.ecart < 0, "%d pas plus loin" % (a.k - k))
	b.s.p[3].x += 0.001 # une machine calcule autre chose
	t = derouler(l, t, 4000.0)
	noter("matchs différents : signalé", a.ecart >= 0 and b.ecart >= 0, "au pas %d" % a.ecart)
	# revanche
	for m: Machine in l: m.p.revanche = true
	t = derouler(l, t, 1000.0)
	noter("revanche demandée des deux côtés", a.sa_revanche and b.sa_revanche)
	for m: Machine in l: m.p.manche += 1; m.p.ecart = -1; m.p.commencer(m.neuve())
	t = derouler(l, t, 5000.0)
	noter("revanche : un match neuf et identique", a.k > 200 and a.ecart < 0 and b.ecart < 0 and a.graine() == b.graine() and a.graine() != 7, "%d pas" % a.k)
	b.quitter()
	t = derouler([l[0], l[0]], t, 300.0)
	noter("départ de l'autre : signalé", a.parti and a.perdue())

## Une liaison qui note ses appels au lieu de les confier au navigateur.
class Rappels extends Liaison:
	var l: Array = []
	func _appeler(c: String) -> void: l.append(c)
func silences() -> void:
	var x := Rappels.new()
	x._noter(CodePartie.MODELE % [1, "a=candidate:1 1 udp 2113937151 192.0.2.7 4000 typ host\r\na=candidate:2 1 udp 1677729279 2001:db8::7 4001 typ srflx raddr 0.0.0.0 rport 0\r\n", "abcd", "efgh", "00", "active"])
	var passer := func(de: float, a: float, recu: bool) -> void:
		for t in range(int(de), int(a), 16): x.horloge = t; x._rappeler(recu)
	passer.call(0.0, 60000.0, true)
	noter("tant que l'autre parle, aucun rappel", x.l.is_empty() and x._siennes.size() == 2)
	passer.call(60000.0, 64900.0, false)
	noter("ni pour un court silence", x.l.is_empty())
	passer.call(64900.0, 360000.0, false)
	noter("silence de cinq minutes : rappels jusqu'au bout, génération croissante", x.l.size() >= 190 and x.l[0].ends_with(" generation 1") and x.l[-1].ends_with(" generation %d" % (x.l.size() / 2)) and x.l[1].contains("2001:db8::7 4001 typ srflx"), "%d rappels vers 2 adresses" % (x.l.size() / 2))
	x.l.clear(); passer.call(360000.0, 361000.0, true); passer.call(361000.0, 361500.0, false); x.reveil(); passer.call(361500.0, 361900.0, false)
	noter("l'autre revient : les rappels cessent", x.l.is_empty())
	passer.call(361900.0, 362600.0, false)
	noter("page revenue à l'écran : rappel au bout d'une seconde", x.l.size() == 2)

func _init() -> void:
	var quoi := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	if quoi in ["", "codes"]: codes(); incidents(); silences()
	if quoi in ["", "bonne"]: _match("fibre et Wi-Fi", R, 15.0, 10.0, 0.005, [16.7, 16.7], 150.0, 1.0)
	if quoi in ["", "mobile"]: _match("téléphone en 4G, au féminin", R.merged({feminin = true}), 45.0, 30.0, 0.02, [16.7, 33.4], 150.0, 2.0)
	if quoi in ["", "mauvaise"]: _match("mauvaise connexion", R, 90.0, 60.0, 0.08, [16.7, 25.0], 150.0, 5.0)
	if quoi in ["", "ensemble"]: _match("même équipe", R.merged({ensemble = true, graine = 5}, true), 30.0, 15.0, 0.01, [16.7, 16.7], 150.0, 1.0)
	quit(1 if ko else 0)
