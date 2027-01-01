class_name Commande extends RefCounted
## Entrées d'une personne (clavier ou manette), lues par la simulation à chaque pas. Une instance par personne.

var team := 0
var source := ""       ## appareils lus : "" tous, "c_" clavier et souris, "a_" première manette, "b_" seconde
var aide := false      ## dribble et visée automatiques, pas de marcher ni d'entrée en zone par mégarde, défenseur choisi seul
var mx := 0.0          ## direction demandée, dans le repère de la salle
var mz := 0.0
var vers_x := 0.0      ## direction propre à la passe ou au duel demandé, choisie en glissant sur l'écran tactile ; nulle : celle du déplacement
var vers_z := 0.0
var tir := false       ## maintenu : armer, relâché : tirer ; en défense : monter au contact
var dribble := false
var vise_h := 0.0      ## -1 premier poteau, +1 second poteau
var vise_v := 0.5      ## 0 au sol, 1 sous la barre
var vise_auto := false ## aucune direction tenue pendant l'armé : avec l'aide, le coin le plus ouvert
var geste := -1        ## -1 : choisi selon la situation
# impulsions, remises à zéro par la simulation
var passe := false     ## en défense : contrer
var feinte := false    ## duel ; en défense : changer de défenseur
var duel_t := 0.0      ## temps pendant lequel PASSE, pressée juste après DUEL, fait encore une passe feintée (s)
var kungfu := false
var changer := false
var contre := false
var systeme := false   ## défense suivante : 0-6, 1-5, 3-2-1
var temps_mort := false
var combi := false     ## combinaison choisie selon le porteur ; en défense : changer de système
var combinaison := -1
var valide := false    ## duel au tir : TIR vient d'être pressé, la mire est bonne
# duel au tir
var validera := false  ## clavier ou manette : la mire se déplace et TIR la valide ; au doigt, elle suit le pouce et le ballon part tout seul
var mire := 0          ## tenu par l'affichage. 0 : pas de duel à viser ; 1 : les directions déplacent la mire ; 2 : de même, mais celles qui servaient à courir attendent d'être relâchées ; 3 : sans mire, une direction vaut un coin
var mire_de := Vector2.ZERO ## directions tenues pour courir quand la vue a changé
var mire_elan := -1.0  ## depuis combien de temps elle se déplace, de 0 à 1 ; -1 : duel pas encore commencé
# état tenu par la simulation
var choisi := -1       ## joueur retenu : défenseur, ou attaquant quand deux personnes jouent ensemble
var joueur := -1       ## joueur dirigé
var meneur := false    ## à deux dans la même équipe : dernière personne à avoir eu le ballon
var charge := 0.0
var arme := false
var immobile := 0.0    ## temps écoulé sans direction tenue
var vu := -1           ## dernier porteur adverse suivi par l'aide

## Gestes demandés pendant un arrêt de jeu : oubliés, sinon ils partiraient tout seuls à la reprise. Temps mort, système et combinaison restent demandés.
func oublier_gestes() -> void:
	passe = false; contre = false; feinte = false; kungfu = false; vers_x = 0.0; vers_z = 0.0; duel_t = 0.0
func vider() -> void:
	passe = false; feinte = false; kungfu = false; changer = false; contre = false; systeme = false; temps_mort = false; combi = false; combinaison = -1; valide = false; vers_x = 0.0; vers_z = 0.0
## Direction de la passe ou du duel demandé.
func vers() -> Vector2:
	return Vector2(mx, mz) if vers_x == 0.0 and vers_z == 0.0 else Vector2(vers_x, vers_z)
