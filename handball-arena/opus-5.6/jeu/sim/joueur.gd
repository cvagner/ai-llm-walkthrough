class_name Joueur extends RefCounted
## État d'un joueur dans la simulation : position au sol, allure, action, mains.

enum { RIEN, TIR, PASSE, CONTRE, PARADE, FEINTE, RAMASSE, DUEL, RELEVE, CHUTE }

var id: int
var team: int
var role: int          ## poste tenu en attaque ; seul le pivot en change, quand un partenaire est exclu (Simulation._tenir_postes)
var num: int
var lefty: bool
var h: float        ## échelle de taille (1 = 1,88 m)
var build: float    ## carrure
var arbitre: bool
var femme := false
var x := 0.0
var y := 0.0
var z := 0.0
var vx := 0.0
var vy := 0.0
var vz := 0.0
var yaw := 0.0
var tour := 0.0     ## rotation récente cumulée, en radians
var vire := 0.0     ## la même, sur la dernière demi-seconde
var tx := 0.0       ## point visé
var tz := 0.0
var tsp := 0.0      ## allure voulue (0 : allure maximale)
var face := 0.0
var face_on := false
var vmax: float
var acc: float
# action en cours
var act := 0
var at := 0.0
var ad := 0.0
var shot := 0
var released := false
var aim := Vector3.ZERO
var power := 1.0
var pass_to := -1
var rebond := false    ## passe à rebond : le ballon touche le sol avant le receveur
var pdx := 0.0
var pdz := 0.0
var kf := false
# feinte de tir ou de passe (Feintes)
var fe_n := 0        ## feintes qu'il lui reste à faire avant de lâcher le ballon
var fe_t := 0.0      ## temps écoulé dans celle en cours
var fe_v := 1.0      ## sa vitesse : plus vive quand il reste peu de temps avant de retomber
var fe_de := 0.0     ## instant du geste d'où elle est partie
var fe_k := 0.0      ## jet de 7 m : où en est la feinte (Gestes.BOUCLE), 0 : bras armé
var fe_arret := 0.1  ## et combien de temps il la garde en bas (s)
var fe_av := 0.0     ## de combien elle a avancé le geste (s) : les jambes, elles, ne feintent pas
var fe_seul := false ## le geste s'arrête là : rien n'est lâché ensuite
var fe_vu := false   ## ceux d'en face y ont déjà réagi
var fe_nb := 0       ## feintes faites pendant ce geste
var fe_cote := 0.0   ## gardien parti de l'autre côté : coin à viser
var fe_pris := false ## son vis-à-vis s'y est laissé prendre
var fe_sens := 0     ## côté de la passe feinte, le long de la défense
var fe_fini := false ## passe feinte terminée à l'instant : il enchaîne
# duel (Duels.LISTE) : départ, axe, sens, issue
var duel := 0
var du_x := 0.0
var du_z := 0.0
var du_cap := 0.0
var du_m := 1.0
var du_yaw := 0.0   ## écart de cap au départ
var du_t := 0.0     ## instant du geste où il commence
var du_ok := true   ## le défenseur est trompé
var du_vise := Vector2.INF ## tir déjà visé par la personne aux commandes : (hauteur, écart latéral)
var dedans := false ## ailier rentré : il joue deuxième pivot
var retenu := 0.0   ## défenseur contre qui un bloc est posé : temps restant
var bute := 0.0     ## défenseur qui bute dans le dos du bloqueur : temps restant avant de retrouver son allure
var crie := 0.0     ## il annonce un enclenchement, un bras levé : temps restant
var essai := false  ## un duel a déjà été envisagé sur cette prise de balle
# défenseur trompé : endroit où la feinte l'emmène, durée, délai avant de sauter au contre
var leurre := Vector2.ZERO
var leurre_t := 0.0
var saut_t := 0.0
# ballon et règles
var drib := false
var dribbled := false
var steps := 0
var ph := 0.0       ## phase de foulée, 0 à 1 : appui gauche à 0, appui droit à 0,5
var ff := 0         ## appuis posés depuis le début
var ff_vu := 0
var zero_step := false
var hold_t := 0.0
var zero_t := 0.0      ## petite impulsion à deux pieds avant de recevoir (appui zéro) : temps écoulé, 0 sinon
var du_sol := false     ## ballon ramassé au sol sur cette prise
var armed := false
var arme0 := false     ## bras déjà armé au départ du tir : le ballon ne redescend pas
var contact := 0.0
var foul_cd := 0.0
## Vrai du saut d'un tir ou d'un contre jusqu'à ce qu'il soit ressorti de la surface : il a le droit d'y retomber (règle 6.3a).
var retombe := false
var tenu_dehors := false ## ses pieds se posent devant la ligne des 6 m : lu par la vue
var zone_t := 0.0
# posture, lue par la vue
var stance := 0
var recv := false
var sig := 0
var sig_t := 0.0
var sig_puis := 0   ## geste d'arbitre à faire ensuite
var touch := -1
# parade du gardien
var sv := Vector3.ZERO
var sv_t := 0.0
var sv_d := 0.0
var sv_r := 0.0
var sv_on := false
var bit := false
# geste et pose du gardien (Parades), lus par les chocs et par la vue
var geste := 0
var gc := 1.0               ## côté du ballon, 1 à sa droite
var lu := 0.0               ## temps qu'il lui reste pour comprendre qu'il est trompé, ou lobé ; 0 : rien à comprendre
var lit := 0.0              ## instant du geste où il voit où va le ballon
var suit := false           ## la main poursuit le ballon
var manque := Vector3.ZERO  ## erreur de sa main sur un ballon poursuivi
var sv_j := -1.0            ## instant du saut, -1 : aucun
var sv_v := 0.0
var but := Vector2.ZERO     ## où va son corps
var cap := 0.0              ## où il fait face
var garde := false          ## il se remet en garde
var pt := 0.0               ## part de la pose dans le buste et les bras, 0 à 1, puis dans les jambes
var pj := 0.0
var tronc := Vector3(0.14, 0.0, 0.0) ## tangage, lacet et roulis, vers la droite
var baisse := 0.0           ## bassin descendu sous la garde (m)
var pieds: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## gauche, droit, dans la salle
var cap_p: Array[float] = [0.0, 0.0] ## pointes ouvertes vers l'extérieur (rad)
var cale: Array[bool] = [false, false] ## pied posé : il ne bouge plus
# pose au départ du geste
var de_tronc := Vector3.ZERO
var de_baisse := 0.0
var de_mg := Vector3.ZERO
var de_md := Vector3.ZERO
var de_pieds: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
# sanctions
var veille := 0.0    ## gardien : 0, bras au repos ; 1, en garde, prêt à parer
var va := 0          ## arbitre : 0, il reste là ; 1, il se replace face au jeu ; 2, il court
var pivote := false  ## arbitre arrêté, en train de se tourner vers le ballon
var attend := false  ## sanctionné, encore sur le terrain : l'arbitre lui montre sa sanction
var place := 0       ## sa place au bout du banc, 0 à 2
var assis := false   ## exclu, assis au bout de son banc
var exclu := 0      ## 0 : non ; 1 : il attend la prochaine attaque adverse ; 2 : elle est en cours, il rentre quand elle se termine
var exclu_t := 0.0  ## chronomètre au début de cette attaque
var exclu_b := 0    ## buts adverses à ce moment
var jaune := false
var deux_min := 0
var off := false
var disq := false
var ctrl := -1      ## indice de la commande qui le dirige, -1 : jeu automatique
# contact subi, puis geste fait à un adversaire (Chocs), lus par la vue
var ch_t := 0.0      ## temps depuis la poussée ; 0 : d'aplomb
var ch_f := 0        ## force
var ch_d := Vector2.ZERO ## sens de la poussée, dans la salle
var ch_g := 0        ## geste subi
var ch_cote := 1.0   ## côté touché, 1 : à sa droite
var ch_tir := false  ## touché pendant son tir
var ch_tombe := false ## il va tomber, si le jeu s'arrête ou si son tir est parti
var ch_type := 0     ## chute : sur les mains ou sur les fesses
var ch_cap := 0.0    ## axe de la chute
var ch_v := Vector2.ZERO ## élan au début de la chute
var ge := 0          ## geste du défenseur : il pousse, tire ou ceinture
var ge_t := 0.0
var ge_v := -1       ## à qui
var ge_f := 0
var ge_h := 0.0      ## hauteur de l'autre au-dessus de lui à cet instant (m)
# mains : cible lissée dans le repère du joueur, puis position dans la salle
var mg_l := Vector3(0.1, 0.9, -0.26)
var md_l := Vector3(0.1, 0.9, 0.26)
var mg := Vector3.ZERO
var md := Vector3.ZERO
# mémoire de l'intelligence de jeu
var ai_tx := 0.0
var ai_tz := 0.0
var ai_t := 0.0
var ai_mode := 0
var ai_cd := 0.0
var ai_bk := true
var ai_mort := false

func _init(i: int, t: int, r: int, n: int, g: bool, taille: float, carrure: float) -> void:
	id = i; team = t; role = r; num = n; lefty = g; h = taille; build = carrure; arbitre = t < 0
	var ailier := r == Terrain.ALG or r == Terrain.ALD
	vmax = 5.4 if r == Terrain.GB else 6.1 if r == Terrain.PVT else 7.9 if ailier else 7.0
	acc = 12.5 if r == Terrain.PVT else 21.0 if ailier else 15.0

func vitesse() -> float:
	return sqrt(vx * vx + vz * vz)
