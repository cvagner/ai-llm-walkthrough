class_name CodePartie
## Codes que les deux personnes s'envoient par messagerie pour se relier sans serveur : l'invitation de l'hôte, puis la réponse de l'invité.
## Un code tient en 160 à 250 caractères : de quoi reconstruire la description de connexion du navigateur, plus les réglages du match.

const FORMAT := 1
const DUREES := [120.0, 300.0, 600.0, 1800.0]
const MODELE := "v=0\r\no=- %d 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\na=group:BUNDLE 0\r\nm=application 9 UDP/DTLS/SCTP webrtc-datachannel\r\nc=IN IP4 0.0.0.0\r\n%sa=ice-ufrag:%s\r\na=ice-pwd:%s\r\na=ice-options:trickle\r\na=fingerprint:sha-256 %s\r\na=setup:%s\r\na=mid:0\r\na=sctp-port:5000\r\na=max-message-size:65536\r\n"

## Empreinte des règles du jeu : deux versions différentes donneraient deux matchs différents.
static func version() -> int:
	var l := []
	for dossier in ["res://sim", "res://ligne"]:
		var noms := Array(DirAccess.get_files_at(dossier)).filter(func(n): return n.get_extension() in ["gd", "gdc"])
		noms.sort()
		for n in noms: l.append(hash(FileAccess.get_file_as_bytes(dossier + "/" + n)))
	return hash(l) & 0xffff

static func _ligne(sdp: String, cle: String) -> String:
	for l in sdp.split("\n"):
		if l.begins_with(cle): return l.substr(cle.length()).strip_edges()
	return ""

## sdp : description du navigateur ; candidats : lignes « candidate:… ». Vide si la description n'est pas comprise.
static func coder(invitation: bool, sdp: String, candidats: Array, r: Dictionary) -> String:
	var o := PackedByteArray([FORMAT << 4 | (1 if invitation else 0), 0, 0, 0, 0, 0, 0])
	o.encode_u16(1, version()); o.encode_u16(3, int(r.graine) & 0xffff); o[5] = int(r.graine) >> 16 & 0xff
	o[6] = int(r.ensemble) | int(r.duels) << 1 | maxi(0, DUREES.find(r.duree)) << 2 | int(r.defense) << 4 | int(r.get("feminin", false)) << 6 | int(r.get("entree", false)) << 7
	for cle in ["a=ice-ufrag:", "a=ice-pwd:"]:
		var t := _ligne(sdp, cle).to_ascii_buffer()
		if t.is_empty() or t.size() > 64: return ""
		o.append(t.size()); o.append_array(t)
	var doigt := _ligne(sdp, "a=fingerprint:sha-256 ").replace(":", "").hex_decode()
	if doigt.size() != 32: return ""
	o.append_array(doigt)
	var l := []
	for c: String in candidats:
		var m := c.trim_prefix("a=").split(" ", false) # candidate:F composant protocole priorité adresse port typ genre …
		if m.size() < 8 or m[2].to_lower() != "udp" or not m[7] in ["host", "srflx"]: continue
		var ou := _adresse(m[4])
		if ou.is_empty(): continue
		ou.append(int(m[5]) & 0xff); ou.append(int(m[5]) >> 8); ou[0] |= 4 if m[7] == "srflx" else 0
		if not l.has(ou): l.append(ou)
	l = l.slice(0, 8)
	o.append(l.size())
	for x in l: o.append_array(x)
	var ctl := hash(o) & 0xffff
	o.append(ctl & 0xff); o.append(ctl >> 8)
	return Marshalls.raw_to_base64(o).replace("+", "-").replace("/", "_").replace("=", "")

## Genre (0 IPv4, 1 IPv6, 2 nom local) puis octets.
static func _adresse(a: String) -> PackedByteArray:
	var o := PackedByteArray()
	if a.ends_with(".local"):
		var u := a.trim_suffix(".local").replace("-", "").hex_decode()
		if u.size() == 16: o.append(2); o.append_array(u)
	elif a.contains(":"):
		if not a.is_valid_ip_address(): return o
		var bouts := a.split("::")
		var g := bouts[0].split(":", false); var d := bouts[1].split(":", false) if bouts.size() > 1 else PackedStringArray()
		if a.contains("."): return o # IPv4 déguisée : l'adresse IPv4 figure déjà dans la liste
		var mots := Array(g)
		while mots.size() + d.size() < 8: mots.append("0")
		o.append(1)
		for m in mots + Array(d): var v: int = String(m).hex_to_int(); o.append(v >> 8 & 0xff); o.append(v & 0xff)
	elif a.is_valid_ip_address():
		o.append(0)
		for m in a.split("."): o.append(int(m))
	return o

## Retrouve un code dans un texte collé (lien entier, message, code seul). {} si rien d'utilisable, {erreur} si le code est refusé.
static func lire(texte: String) -> Dictionary:
	var e := RegEx.create_from_string("[A-Za-z0-9_-]{100,900}")
	var r := {}
	for m in e.search_all(texte.left(4000)):
		var t := m.get_string().replace("-", "+").replace("_", "/")
		while t.length() % 4: t += "="
		r = _decoder(Marshalls.base64_to_raw(t))
		if not r.is_empty(): break
	return r
static func _decoder(o: PackedByteArray) -> Dictionary:
	if o.size() < 60 or o[0] >> 4 != FORMAT: return {}
	var n := o.size() - 2
	if hash(o.slice(0, n)) & 0xffff != o.decode_u16(n): return {erreur = "Ce code est incomplet : copiez-le en entier."}
	if o.decode_u16(1) != version(): return {erreur = "Les deux jeux n'ont pas la même version : rechargez la page des deux côtés, puis recréez une partie."}
	var r := {invitation = o[0] & 1 == 1, graine = o.decode_u16(3) | o[5] << 16, ensemble = o[6] & 1 == 1, duels = o[6] & 2 == 2, duree = DUREES[o[6] >> 2 & 3], defense = mini(o[6] >> 4 & 3, 2), feminin = o[6] & 64 == 64, entree = o[6] & 128 == 128}
	var i := 7
	var textes := []
	for t in 2: # lettres, chiffres, + et / : rien d'autre n'est permis, donc rien ne peut s'ajouter à la description
		if i >= n or i + 1 + o[i] > n: return {}
		var mot := o.slice(i + 1, i + 1 + o[i]).get_string_from_ascii(); i += 1 + o[i]
		if RegEx.create_from_string("^[A-Za-z0-9+/]{4,64}$").search(mot) == null: return {}
		textes.append(mot)
	if i + 33 > n: return {}
	var doigt := PackedStringArray()
	for x in o.slice(i, i + 32): doigt.append("%02X" % x)
	i += 32
	var nb := mini(o[i], 8); i += 1
	var lignes := ""
	for c in nb:
		var genre := o[i] & 3 if i < n else 3
		var l := 4 if genre == 0 else 16
		if genre == 3 or i + 1 + l + 2 > n: return {}
		var a := o.slice(i + 1, i + 1 + l); var port := o.decode_u16(i + 1 + l); var ext := o[i] & 4 == 4
		i += l + 3
		var h := a.hex_encode()
		var ou := "%d.%d.%d.%d" % [a[0], a[1], a[2], a[3]] if genre == 0 else ":".join(range(8).map(func(j): return h.substr(j * 4, 4))) if genre == 1 else "-".join([h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20)]) + ".local"
		lignes += "a=candidate:%d 1 udp %d %s %d typ %s\r\n" % [c + 1, (1677729535 if ext else 2113937151) - c * 256, ou, port, "srflx raddr 0.0.0.0 rport 0" if ext else "host"]
	r.sdp = MODELE % [r.graine + 1, lignes, textes[0], textes[1], ":".join(doigt), "actpass" if r.invitation else "active"]
	return r
