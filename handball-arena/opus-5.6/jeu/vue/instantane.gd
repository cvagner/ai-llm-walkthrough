class_name Instantane
## Photographie de la simulation à un pas donné : tout ce que l'affichage doit savoir, et rien d'autre.
## L'affichage interpole entre deux instantanés ; le ralenti en rejoue une suite.

enum { X, Y, Z, CAP, VX, VZ, PHASE, POSTURE, ACTION, AT, AD, TIR, G_X, G_Y, G_Z, D_X, D_Y, D_Z, BRAS, PORTE, HORS, SIGNE, CONTACT, VY, R_X, R_Y, R_Z, DU_X, DU_Z, DU_CAP, DU_M, ZERO, DEHORS, P_T, P_J, P_B, T_X, T_Y, T_Z, FG_X, FG_Y, FG_Z, FD_X, FD_Y, FD_Z, FG_C, FD_C, CRIE,
	VEILLE, ## garde du gardien
	FE_AV, ## avance du geste due à une feinte (s)
	FE_K, ## feinte d'un jet de 7 m : où elle en est (Gestes.BOUCLE)
	CH_T, CH_F, CH_G, CH_X, CH_Z, CH_COTE, GE, GE_T, GE_F, ## contact subi, puis geste fait (Chocs)
	GE_V, GE_H, ## à qui (rang + 1 ; sans geste, celui qu'il va toucher), et de combien l'autre est plus haut
	JET, ## lanceur d'un jet : un pied reste au sol
	N }
const JOUEURS := 16
const BALLON := N * JOUEURS       ## x, y, z, quaternion (4), état, porteur
## suite : position du ballon s'il était dans la main du porteur (3), part du trajet main-sol pendant un dribble
const MAIN := BALLON + 9
const TRAJET := BALLON + 12
## ce qui anime les visages (Visage) : heure, dernier fait marquant (nature, âge, camp qui s'en réjouit, tireur, gardien ou contreur, graine), puis âge du dernier coup de sifflet, -1 : aucun (il reste à 0,2 s pendant plusieurs coups de suite)
const TEMPS := BALLON + 13
const FAIT := BALLON + 14
const FAIT_T := BALLON + 15
const FAIT_E := BALLON + 16
const FAIT_J := BALLON + 17
const FAIT_G := BALLON + 18
const FAIT_S := BALLON + 19
const SIFFLE := BALLON + 20
const SIFFLEUR := BALLON + 21 ## arbitre qui a sifflé, -1 : le plus proche du ballon
const TAILLE := BALLON + 22
enum { AUCUN_FAIT, UN_BUT, UN_ARRET, UN_CONTRE, MANQUE }
const MEMOIRE := 8.0 ## s : au-delà, un fait est oublié
const CRI := 1.3     ## s : durée d'une annonce (Joueur.crie)

static func prendre(s: Regles) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(TAILLE)
	var o := 0
	for i in JOUEURS:
		var q := s.p[i]
		var tenu := s.b.etat == Regles.B_TENU and s.b.porteur == i
		a[o + X] = q.x; a[o + Y] = q.y; a[o + Z] = q.z; a[o + CAP] = q.yaw; a[o + VX] = q.vx; a[o + VZ] = q.vz; a[o + PHASE] = q.ph; a[o + VY] = q.vy
		a[o + POSTURE] = q.stance; a[o + ACTION] = q.act; a[o + AT] = q.at; a[o + AD] = q.ad; a[o + TIR] = q.shot
		if q.act == Joueur.TIR: a[o + DU_M] = 1.0 if q.arme0 else 0.0; a[o + FE_AV] = q.fe_av; a[o + FE_K] = q.fe_k
		if tenu and i < 14 and s.en_appui(q): a[o + JET] = 1.0
		if q.act == Joueur.DUEL:
			a[o + TIR] = q.duel; a[o + DU_X] = q.du_x; a[o + DU_Z] = q.du_z; a[o + DU_CAP] = q.du_cap; a[o + DU_M] = q.du_m
		a[o + G_X] = q.mg_l.x; a[o + G_Y] = q.mg_l.y; a[o + G_Z] = q.mg_l.z; a[o + D_X] = q.md_l.x; a[o + D_Y] = q.md_l.y; a[o + D_Z] = q.md_l.z
		a[o + BRAS] = 1.0 if tenu or q.act != 0 or q.recv or q.stance > 0 else 0.0
		if q.role == 0 and not q.arbitre:
			a[o + VEILLE] = q.veille; a[o + BRAS] = maxf(a[o + BRAS], smoothstep(0.0, 0.35, q.veille))
		a[o + PORTE] = (2.0 if q.drib else 1.0) if tenu else 0.0
		a[o + HORS] = 2.0 if q.assis else 1.0 if q.off else 0.0; a[o + SIGNE] = q.sig; a[o + CONTACT] = q.contact; a[o + ZERO] = q.zero_t; a[o + DEHORS] = 1.0 if q.tenu_dehors else 0.0; a[o + CRIE] = q.crie
		var r := s.regard_de(q)
		a[o + R_X] = r.x; a[o + R_Y] = r.y; a[o + R_Z] = r.z
		if q.pt > 0.0: # parade : part de la pose (buste et bras, jambes), bassin, buste, pieds dans la salle et leurs pointes
			a[o + P_T] = q.pt; a[o + P_J] = q.pj; a[o + P_B] = q.baisse; a[o + T_X] = q.tronc.x; a[o + T_Y] = q.tronc.y; a[o + T_Z] = q.tronc.z
			for c in 2:
				a[o + FG_X + 3 * c] = q.pieds[c].x; a[o + FG_Y + 3 * c] = q.pieds[c].y; a[o + FG_Z + 3 * c] = q.pieds[c].z; a[o + FG_C + c] = q.cap_p[c]
		if q.ch_t > 0.0: a[o + CH_T] = q.ch_t; a[o + CH_F] = q.ch_f; a[o + CH_G] = q.ch_g; a[o + CH_X] = q.ch_d.x; a[o + CH_Z] = q.ch_d.y; a[o + CH_COTE] = q.ch_cote
		if q.ge_t > 0.0: a[o + GE] = q.ge; a[o + GE_T] = q.ge_t; a[o + GE_F] = q.ge_f; a[o + GE_V] = q.ge_v + 1; a[o + GE_H] = q.ge_h
		elif i < 14: a[o + GE_V] = Chocs.vise(s, q) + 1
		if q.act == Joueur.CHUTE: a[o + TIR] = q.ch_type
		if q.ch_t > 0.0 or q.ge_t > 0.0 and q.ge_t < Chocs.DUREE_GESTE[q.ge]: a[o + BRAS] = 1.0
		o += N
	a[o] = s.b.x; a[o + 1] = s.b.y; a[o + 2] = s.b.z
	a[o + 3] = s.b.q.x; a[o + 4] = s.b.q.y; a[o + 5] = s.b.q.z; a[o + 6] = s.b.q.w
	a[o + 7] = s.b.etat; a[o + 8] = s.b.porteur
	var h := s.porteur()
	if h != null:
		var m := s.main_ballon(h)
		a[MAIN] = m.x; a[MAIN + 1] = m.y; a[MAIN + 2] = m.z
		a[TRAJET] = s.b.trajet
	_faits(s, a)
	return a

## Relit les derniers événements du match, du plus récent au plus ancien.
static func _faits(s: Regles, a: PackedFloat32Array) -> void:
	a[TEMPS] = s.t; a[FAIT_J] = -1.0; a[FAIT_G] = -1.0; a[SIFFLE] = -1.0
	for i in range(s.ev.size() - 1, -1, -1):
		var e: Dictionary = s.ev[i]; var age: float = s.t - e.t
		if age > MEMOIRE or age < 0.0: return
		var c: String = e.c
		if a[SIFFLE] < 0.0 and c in ["sifflet", "but", "arret-temps", "reprise:jf", "reprise:7m", "reprise:touche"]:
			var x := maxf(0.0, age - 0.30) if c == "but" else age; var tient := 0.32 if c == "but" else 0.60 if c == "arret-temps" else 0.0 # mêmes coups que Son : deux pour un but, trois pour arrêter le temps, sans quitter le sifflet
			a[SIFFLE] = minf(x, 0.2) if x < 0.2 + tient else x - tient
			a[SIFFLEUR] = float(s.proces.arb) if c == "arret-temps" and not s.proces.is_empty() else 14.0 if s.p[14].sig > Regles.PASSIF else 15.0 if s.p[15].sig > Regles.PASSIF else -1.0 # le bras levé d'un avertissement ne dit pas qui siffle
		if c.begins_with("tir:"): # l'auteur du tir ; un renvoi bien plus tard n'a rien à voir avec lui
			if a[FAIT] == MANQUE and age - a[FAIT_T] > 3.0: a[FAIT] = 0.0
			a[FAIT_J] = e.a; return
		if a[FAIT] == 0.0 or a[FAIT] == MANQUE: # tir arrêté puis sorti : c'est l'arrêt qui compte
			var n := UN_BUT if c == "but" else UN_ARRET if c == "arret" else UN_CONTRE if c == "contre" else MANQUE if c == "poteau" or c == "reprise:renvoi" else AUCUN_FAIT
			if n == AUCUN_FAIT: continue
			a[FAIT] = n; a[FAIT_T] = age; a[FAIT_E] = 1 - e.team if c == "poteau" else e.team; a[FAIT_S] = fposmod(float(e.t) * 0.618, 1.0)
			a[FAIT_G] = (1 - int(e.team)) * 7 if n == UN_BUT else int(e.a) if n != MANQUE else -1
