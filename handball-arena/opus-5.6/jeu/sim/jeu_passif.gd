class_name JeuPassif
## Refus de jeu : règles 7:11 et 7:12, et interprétation n° 4 de l'IHF (édition du 1er juillet 2025).
## L'attaque a un temps pour tirer, plus court quand le match l'est. Passé ce temps, les deux arbitres lèvent le bras et le gardent levé :
## il reste quatre passes. À la cinquième reçue, jet franc pour l'adversaire.
## Le temps ne court que ballon en jeu : attendre qu'un jet se remette en place ne coûte rien à l'attaque.

const PASSES := 4
const COURT := 6.0     ## s : temps laissé au moins après un jet franc, une touche ou un tir contré : de quoi refaire quatre à six passes
const PATIENCE := 4.0  ## s : action lancée au moment d'avertir, l'arbitre la laisse se finir, mais pas plus longtemps
const ATTENTE := 14.0  ## s : averti, garder le ballon sans passer ni tirer ne mène nulle part (7:12)
const FIN := 4.0       ## s : plus d'avertissement juste avant la fin d'une période

## Temps d'attaque avant l'avertissement (s), d'après la durée d'une mi-temps : 12 s en 2 × 2 min, 15 s en 2 × 5, 18 s en 2 × 10 et 24 s en 2 × 30.
## Calé sur les attaques du jeu, trois fois plus courtes que les vraies, pour que l'avertissement se voie environ une fois par match :
## une attaque sur dix d'une personne qui joue dépasse 12 s, une sur vingt 15 s, une sur cinquante 18 s, une sur cent 24 s.
static func temps(mi_temps: float) -> float:
	return roundf(12.0 * pow(mi_temps / 120.0, 0.26))

## Passes qu'il reste à l'équipe avertie ; 0 : il faut tirer.
static func reste(s: Regles) -> int:
	return maxi(0, PASSES - s.passif_n)
## Ce que montre le bandeau tant que le bras est levé ; -1 : rien.
static func affiche(s: Regles) -> int:
	return reste(s) if s.passif else -1
static func texte(n: int) -> String:
	return "JEU PASSIF — " + ("0 passe, il faut tirer" if n == 0 else "%d passe%s" % [n, "s" if n > 1 else ""])

## Nouvelle attaque, ou ballon revenu du gardien ou d'un montant, ou défenseur sanctionné : tout repart de zéro, l'arbitre baisse le bras.
static func effacer(s: Regles) -> void:
	s.passif_t = 0.0; s.passif = false; s.passif_n = 0; s.passif_c = false
## L'attaque garde le ballon après une interruption ou un contre : elle se réorganise, moins longtemps qu'au début. Averti, le décompte continue.
static func relancer(s: Regles) -> void:
	if not s.passif: s.passif_t = minf(s.passif_t, maxf(0.0, s.passif_max - COURT))

## Jet franc ou touche pour l'équipe qui attaquait déjà : il n'arrête pas le décompte. Après la quatrième passe, il en donne une de plus pour conclure.
static func jet(s: Regles) -> void:
	relancer(s); s.passif_c = false
	s.passif_n = mini(s.passif_n, PASSES - 1)

## Passe ou tir contré par un joueur de champ : s'il revient à l'attaque, il compte pour une passe ; sorti du terrain, non.
static func contre(s: Regles) -> void:
	s.passif_c = true
static func recuperer(s: Regles) -> void:
	if not s.passif_c: return
	s.passif_c = false; relancer(s)
	if s.passif: s.passif_n = s.passif_n + 1 if s.passif_n < PASSES else PASSES - 1

## Passe reçue. Vrai si c'est celle de trop : l'arbitre siffle.
static func passe(s: Regles, q: Joueur) -> bool:
	if not s.passif: return false
	s.passif_n += 1
	if s.passif_n <= PASSES: return false
	if not s.fa.is_empty() and s.fa.team == q.team: s._siffler_faute(); return true # bousculé en passant : c'est cette faute qui est sifflée
	siffler(s, q)
	return true
static func siffler(s: Regles, q: Joueur) -> void:
	s.evt("jeu-passif", q.team, q.id); s.jet_franc(1 - q.team, q.x, q.z, "Jeu passif")
	for a in [s.p[14], s.p[15]]: # il montre d'abord le sens du jeu, puis pourquoi : avant-bras croisés au-dessus de la tête
		if a.sig == Regles.DIRECTION or a.sig == Regles.DIRECTION_G: a.sig_t = 1.0; a.sig_puis = Regles.PASSIF_SIFFLE

## À chaque pas, ballon en jeu. passif_t : temps d'attaque, puis temps écoulé depuis l'avertissement.
static func suivre(s: Regles, h: Joueur) -> void:
	if s.b.etat == Regles.B_FILET or s.b.kind == Regles.K_TIR or not s.entr.is_empty(): return
	s.passif_t += Regles.DT
	if h == null or h.act != 0 or h.y > 0.02 or s.coup_jete or not s.fa.is_empty(): return # le geste se fait quand un joueur maîtrise le ballon
	if s.passif:
		if s.passif_t > ATTENTE: siffler(s, h)
	elif s.passif_t > s.passif_max and s.half_len * (s.half + 1) - s.clock > FIN and (s.passif_t > s.passif_max + PATIENCE or not _action(s, h)):
		s.passif = true; s.passif_n = 0; s.passif_t = 0.0; s.evt("avertissement-passif", h.team)

## Bras levés : par l'arbitre de champ d'abord, aussitôt imité par l'autre, et jusqu'à la fin de l'avertissement ; leurs autres gestes passent devant.
static func signaler(s: Regles, champ: Joueur) -> void:
	for a in [s.p[14], s.p[15]]:
		if s.passif and a.sig == Regles.AUCUN and (a == champ or s.passif_t > 0.3): a.sig = Regles.PASSIF; a.sig_t = 0.0
		elif not s.passif and a.sig == Regles.PASSIF: a.sig = Regles.AUCUN

## Changement de rythme, enclenchement ou course vers le but : pas le moment de lever le bras.
static func _action(s: Regles, h: Joueur) -> bool:
	return not s.tm[h.team].combo.is_empty() or s.tm[h.team].tempo == 1 or h.ctrl < 0 and h.ai_mode >= Simulation.PERCE or s.dir[h.team] * h.vx > 3.5
