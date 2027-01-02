# Handball Arena — version Claude Opus 5.6

![Handball Arena](handball-arena.gif)

Un match de handball à 7 en 3D, fait avec [Godot 4.8](https://godotengine.org). Suite de la [version Fable 5.2](../fable-5.2) : mêmes règles, les mêmes combinaisons et quelques autres, avec des personnages détaillés, des déplacements issus de captures de mouvement et une version native.

**On peut y jouer en ligne à deux**, chacun sur son ordinateur ou son téléphone : [comment faire](#jouer-en-ligne-à-deux).

**État : les huit lots sont livrés, mode mobile compris, puis le jeu en ligne.** Le suivi est dans [ECHANGES.md](ECHANGES.md).

## Jouer

**Dans le navigateur** : <https://cvagner.github.io/ai-llm-walkthrough/handball-arena/opus-5.6/>, sur ordinateur ou téléphone. Environ 45 Mo à charger la première fois ; un écran d'attente indique l'étape en cours et l'avancement.

Les deux versions sont produites dans `livraison/`, qui n'est pas suivi par git (voir « Produire les deux versions »).

- **Linux** : `livraison/linux/handball-arena.x86_64`. Il faut Vulkan. F11 quitte ou rétablit le plein écran.
- **Navigateur, depuis cet ordinateur** : la page doit être servie, elle ne s'ouvre pas par un double-clic. Il faut WebGL2.

  ```bash
  python3 -m http.server 8791 --bind 127.0.0.1 --directory livraison/web
  ```

  Puis ouvrir <http://127.0.0.1:8791/>.

- **Téléphone ou tablette** : `outils/essai-telephone.sh` ouvre la version navigateur aux appareils du même Wi-Fi et affiche l'adresse à taper. Ctrl+C l'arrête. Environ 100 Mo à charger la première fois.

On joue seul, ou à deux sur le même écran (face à face ou dans la même équipe), au clavier et à la manette ou avec deux manettes. Les commandes sont listées à l'accueil et dans le menu de pause. N coupe et rétablit le son, F3 affiche les temps de calcul.

**Au doigt** : un téléphone affiche les commandes tactiles de lui-même. Le pouce gauche déplace. À droite, TIR, PASSE et DUEL se font du même geste : appuyer, glisser vers la direction voulue, relâcher. Le détail est dans « Comment jouer », à l'accueil. Une touche du clavier ou un bouton de manette efface les boutons.

**Image sur téléphone** : quatre niveaux dans les Réglages, de « Très légère » à « Élevée ». Un téléphone démarre en « Très légère », la plus fluide : résolution 3D réduite, éclairage simplifié, public moins détaillé, visages figés. Un appareil puissant peut monter d'un niveau ou plus : le choix est gardé d'un lancement à l'autre. Si l'image ralentit pendant un match, le jeu redescend de lui-même.

**Duel au tir** : de temps en temps, sur un tir à 6 m, la vue passe dans les yeux du tireur, au ralenti. Un cercle jaune montre le point visé.

- **Au clavier** : les flèches déplacent le cercle, il reste où on le laisse. TIR (J) valide et le ballon part.
- **À la manette** : le stick place le cercle, X valide.
- **Au doigt** : le cercle suit le pouce, le ballon part tout seul.

Sans validation, le ballon part au bout d'environ trois secondes. À deux face à face sur le même écran, pas de cercle, il trahirait le tireur : tenir une direction, puis TIR ; le second joueur tient la direction où le gardien plonge. Le duel se règle à l'accueil et se travaille dans le menu Entraînement.

**Jet franc, touche, corner, engagement** : le lanceur garde un pied au sol jusqu'au lâcher (règle 15.1). Il peut passer ou tirer directement (15.2), sans sauter : le tir part en appui ou à la hanche, quel que soit le geste choisi.

**Jeu passif** : une équipe qui garde le ballon sans tirer est avertie (règles 7.11 et 7.12). Les deux arbitres lèvent le bras et le gardent levé, et l'écran compte les passes : il en reste quatre, et l'arbitre siffle un jet franc pour l'adversaire à la cinquième reçue. L'avertissement vient après 12 secondes d'attaque en 2 × 2 minutes, 15 en 2 × 5, 18 en 2 × 10 et 24 en 2 × 30. Après un jet franc ou une touche, l'équipe déjà avertie le reste ; un arrêt du gardien, un montant ou une sanction contre la défense, même reportée par un avantage, efface l'avertissement.

**Feintes** : les joueurs dirigés par l'ordinateur feintent une passe ou un tir à l'aile deux à trois fois par match de 4 minutes, et deux fois en moyenne sur un jet de 7 m. Pour feinter soi-même :

- **Jet de 7 m** : tenir TIR, le tireur feinte à fond, ballon jusqu'aux genoux ; relâcher, il réarme et tire.
- **Tir d'ailier** : appuyer de nouveau sur TIR, ou sur DUEL, pendant le saut.
- **Passe** : PASSE et DUEL ensemble, le ballon reste dans la main. Au doigt : glisser vers un partenaire, puis revenir avant de relâcher.

**Bloc du pivot** : garder le ballon et avancer vers le défenseur, le pivot vient se coller à lui. Partir alors du côté du pivot : le défenseur bute dans son dos. Si un autre défenseur ferme, passer au pivot.

**Enclenchements** : de temps en temps, le demi-centre lève le bras et annonce « Croisé », « Double croisé », « Yago », « Espagnole », « Croisé ailier », « Ailier, rentre » ou « Arrière, rentre ». Les partenaires partent. L'anneau jaune montre à qui donner le ballon : PASSE l'envoie à ce joueur. Pour jouer autre chose, pousser franchement vers un autre partenaire, ou tirer. On peut aussi en demander un avec la touche de combinaison (M, Y à la manette, COMBI au doigt). Ils se travaillent un par un dans le menu Entraînement.

**Hommes ou femmes** : le réglage « Équipes » (accueil ; page « Réglages » au doigt) propose « Au hasard », « Masculin » et « Féminin ». Au hasard, chaque match est tiré à pile ou face ; un choix forcé est gardé d'un lancement à l'autre. Au féminin, le ballon est celui de la règle 3.2 (taille 2, 54 à 56 cm), les tailles sont celles des joueuses de l'EHF EURO 2024, tirs, courses et sauts sont un peu moins rapides, et les textes et les annonces s'accordent. En ligne, la personne qui invite décide pour les deux.

**Tenues** : la coupe diffère entre les femmes (col en V, manches courtes, short court) et les hommes (col rond, manches longues, short ample). Chaque équipe a trois jeux de couleurs au masculin et trois au féminin, tirés à chaque match : toujours des bleus et turquoises pour les Hérons, des rouges pour les Atlas. En ligne, les deux appareils montrent les mêmes.

**Courses au sol** : à l'annonce, les courses prévues de son équipe se dessinent en jaune sur le terrain, avec une flèche au bout, puis s'effacent. Le réglage « Courses au sol » (accueil et pause ; « Courses annoncées » dans les Réglages au doigt) les coupe. Elles ne sont jamais montrées pour l'adversaire, ni à deux face à face sur le même écran.

**Contre-attaque** : après une récupération, l'ailier opposé file dans son couloir et le pivot se place au centre en relais. PASSE sans direction lance l'ailier s'il est joignable, sinon le pivot.

**Défense 1-5** : tout dépend du côté où joue le pivot. L'avancé tient l'axe à 9 ou 10 m du but, sans suivre le ballon d'une aile à l'autre, et met son effort à l'opposé du pivot, où il gêne les passes entre arrières. Le numéro 2 de ce côté monte s'aligner avec lui ; l'autre s'aligne en bas avec le numéro 3, autour du pivot. Le pivot change de côté pour de bon, les rôles s'inversent ; un deuxième pivot rentre, les deux numéros 2 redescendent. Si on dirige l'avancé et qu'on l'emmène loin de l'axe, le numéro 2 redescend aussi.

**À un de moins** : après une exclusion, l'équipe joue sans pivot. Il prend le poste laissé vide, et l'attaque garde deux ailiers et trois arrières ; les enclenchements qui passent par un pivot ne sont plus proposés. En défense, les joueurs restants se resserrent en une seule ligne. Chacun reprend sa place au retour de l'exclu.

**Entrée des équipes** : au premier match après l'ouverture du jeu, les deux équipes entrent ensemble, chacune dans sa moitié. Les joueurs arrivent un par un, tapent dans la main de ceux déjà en rang, du poing ou paume contre paume, saluent le public, puis se croisent, chacun à son rythme, en tapant dans la main de chaque adversaire. L'entrée dure un peu plus de 20 secondes ; n'importe quelle touche, bouton ou toucher l'abrège. En ligne, elle a lieu si c'est le premier match de la personne qui invite.

**Ralentis** : les buts et les fautes à deux minutes se revoient au ralenti. De temps en temps, pendant un arrêt de jeu, la caméra passe sur le public. Une passe ou un doigt abrège.

**Vidéo à partager** (navigateur) : le menu de pause et celui de fin de match proposent la « Vidéo des 10 dernières secondes » ; après un but, un bouton en haut à gauche propose celle du but pendant quelques secondes (touche I au clavier). Le match se met en pause, le passage est rejoué puis enregistré avec le son et le score, ralenti autour du but, et se termine par le résultat et les sources. Il reste à la partager ou à la télécharger : 4 à 5 Mo, en MP4 ou en WebM selon le navigateur. Elle ne quitte pas l'appareil tant qu'on ne l'envoie pas. Garder le jeu à l'écran pendant l'enregistrement, une quinzaine de secondes.

### Jouer en ligne à deux

Chacun sur son appareil, dans le navigateur, face à face ou dans la même équipe contre l'ordinateur :

1. L'un choisit « Jouer en ligne » à l'accueil, crée la partie et envoie le lien par messagerie.
2. L'autre ouvre le lien et renvoie le code affiché.
3. Le premier colle ce code, puis chacun touche « Commencer ».

La connexion est directe, sans serveur de jeu :

- un serveur public (STUN, de Cloudflare) indique seulement à chaque appareil son adresse sur Internet ;
- les codes contiennent cette adresse : ne les envoyer qu'à la personne invitée ;
- certains réseaux mobiles ou d'entreprise bloquent les connexions directes : la partie ne s'ouvre alors pas ;
- pendant une partie, l'écran reste allumé. Si un appareil se tait quand même (appel, autre application), l'autre l'attend et le match reprend à son retour. Il faut Chrome des deux côtés : Firefox abandonne la liaison après une longue absence ;
- passer du Wi-Fi à la 4G en cours de match coupe la partie.

Ce qui circule, et par où :

```mermaid
---
title: Une partie en ligne, sans serveur de jeu
config:
  sequence:
    actorMargin: 20
    width: 120
    mirrorActors: false
---
sequenceDiagram
    participant H as Jeu de l'hôte
    participant I as Jeu de l'invité
    participant S as Serveur STUN<br/>public

    H->>S: Adresse ?
    S-->>H: Adresse
    H->>I: Lien, par messagerie :<br/>adresses et réglages du match
    I->>S: Adresse ?
    S-->>I: Adresse
    I->>H: Code, par messagerie :<br/>adresses
    Note over H,I: Connexion directe (WebRTC)<br/>Chacun touche « Commencer »
    loop 60 fois par seconde
        H->>I: Commandes de l'hôte
        I->>H: Commandes de l'invité
        Note over H,I: Chacun calcule le match entier<br/>avec les deux commandes
    end
    Note over H,I: Une fois par seconde, vérification :<br/>les deux matchs sont identiques
```

## Produire les deux versions

Le moteur n'est pas dans le dépôt. Depuis la [page de la version 4.8](https://github.com/godotengine/godot/releases/tag/4.8-stable), placer :

- l'exécutable Linux dans `outils/godot/godot`, avec un fichier vide `outils/godot/._sc_` à côté (Godot garde alors ses réglages dans ce dossier) ;
- depuis `Godot_v4.8-stable_export_templates.tpz`, les fichiers `linux_release.x86_64`, `web_nothreads_release.zip` et `version.txt` dans `outils/godot/editor_data/export_templates/4.8.stable/`.

```bash
outils/exporter.sh          # les deux versions ; « linux » ou « web » pour une seule
jeu/tests/lancer.sh         # tests des règles, des gestes, des taux de réussite, de l'interface et de la salle
```

Les images de l'écran de chargement sont prises dans le jeu. Pour les refaire après un changement visible des joueurs ou de la salle (`nom=arret` à la fin pour une seule ; si les règles ont changé entre-temps, un match ne se déroule plus pareil et le moment est à choisir de nouveau dans `affiches.gd`) :

```bash
outils/godot/godot --path jeu --windowed --resolution 320x180 res://tests/affiches.tscn -- "$PWD/jeu/export"
```

## Publier

Chaque fusion dans `main` qui touche au jeu l'exporte et le publie sur GitHub Pages ([handball-arena-pages.yml](../../.github/workflows/handball-arena-pages.yml)). On peut aussi lancer la publication à la main, depuis l'onglet Actions. Il faut avoir choisi une fois « GitHub Actions » dans Settings > Pages > Source.

## Organisation

```mermaid
---
title: Des commandes à l'image
config:
  flowchart:
    nodeSpacing: 20
    rankSpacing: 45
---
flowchart TB
    %% ===== Palette architecture v1 =====
    classDef person   fill:#08427B,color:#FFFFFF,stroke:#052E56
    classDef app      fill:#E3F2FD,color:#0D47A1,stroke:#1565C0
    classDef gateway  fill:#FFEBEE,color:#B71C1C,stroke:#C62828
    classDef iam      fill:#F3E5F5,color:#4A148C,stroke:#8E24AA
    classDef data     fill:#E8F5E9,color:#1B5E20,stroke:#2E7D32
    classDef job      fill:#FFF3E0,color:#BF360C,stroke:#E65100
    classDef obs      fill:#ECEFF1,color:#263238,stroke:#546E7A
    classDef infra    fill:#FAFAFA,color:#212121,stroke:#616161
    classDef external fill:#FFFFFF,color:#424242,stroke:#757575,stroke-dasharray:5 3
    classDef level1   fill:#F5F5F5,color:#212121,stroke:#E0E0E0
    classDef level2   fill:#FFFFFF,color:#424242,stroke:#FFFFFF
    classDef level3   fill:#F5F5F5,color:#424242,stroke:#F5F5F5
    %% ===== Fin palette =====

    entrees["<b>Clavier, souris,<br/>manettes, doigts</b>"]:::app
    autre["<b>Jeu de l'autre<br/>appareil</b><br/>partie en ligne"]:::external

    commandes["<b>Commandes</b><br/>une par personne"]:::app
    simulation["<b>Simulation</b><br/>jeu/sim/"]:::app

    image["<b>Image</b><br/>personnages,<br/>salle, caméras"]:::app
    score["<b>Score, menus</b><br/>affichage.gd"]:::app
    son["<b>Son</b><br/>public, ballon,<br/>sifflet"]:::app

    entrees -->|"direction, gestes"| commandes
    autre <-.->|"commandes,<br/>par jeu/ligne/"| commandes
    commandes -->|"60 fois par seconde"| simulation
    simulation -->|"positions, gestes"| image
    simulation -->|"score, temps"| score
    simulation -->|"événements"| son

    linkStyle default stroke:#757575,stroke-width:1.5px
```

La simulation n'accède ni à l'écran, ni au clavier, ni au réseau : elle lit des commandes et calcule la suite du match. Avec la même graine et les mêmes commandes, deux navigateurs calculent donc le même match, et il suffit d'échanger les commandes pour jouer en ligne.

| Dossier | Contenu |
|---|---|
| `jeu/sim/` | Simulation : règles, ballon, tactique, gestes de tir (`gestes.gd`), duels décrits appui par appui (`duels.gd`), enclenchements (`combinaisons.gd`), jeu sans ballon (`appels.gd`), défense 1-5 (`defense_avancee.gd`), contre-attaques (`contre_attaque.gd`), changements de rythme (`rythme.gd`), feintes de tir et de passe (`feintes.gd`), contacts et chutes (`chocs.gd`), jeu passif (`jeu_passif.gd`), parades du gardien (`parades.gd`) et duel au tir (`duel_tir.gd`). Pas fixe de 1/60 s, sans lien avec l'affichage ; une même graine redonne le même match. |
| `jeu/vue/` | Personnages, salle, public (`public.gd`), humeur de la salle (`ambiance.gd`), entrée des équipes (`entree.gd`), passages de la caméra sur le public (`realisation.gd`), vue de derrière (`suivi.gd`), ralenti des fautes (`ralenti_faute.gd`), joueur bousculé (`desequilibre.gd`), mains et buste de celui qui le pousse (`contact.gd`), appuis au sol (`appuis.gd`), poids du corps (`posture.gd`), expressions (`visage.gd`), queues de cheval (`queue_cheval.gd`), couleurs des tenues (`tenues.gd`), courses dessinées au sol (`traces.gd`), sons (`son.gd`) et matériaux. Ceux de l'image « Très légère » sont dans `leger/`, mis en place par `allege.gd`. |
| `jeu/jeu.gd`, `affichage.gd`, `accord.gd`, `mire.gd`, `entrees.gd` | Boucle de jeu, caméras et ralentis ; score et menus ; textes accordés au féminin ; cercle de visée du duel au tir ; clavier, souris et manettes. |
| `jeu/tactile.gd`, `menu_tactile.gd` | Commandes et menus pour les doigts. |
| `jeu/partage.gd` | Vidéo des dix dernières secondes : passage rejoué depuis le film des ralentis, enregistrement et partage par le navigateur. |
| `jeu/ligne/` | Match à deux appareils : échange des commandes pas par pas (`partie.gd`), codes d'invitation (`code_partie.gd`), connexion WebRTC (`liaison.gd`), fenêtre des codes (`salon.gd`), connexion dégradée pour les essais (`fil_lent.gd`, avec `?retard=30,25,2` dans l'adresse : ms, irrégularité, % de pertes). |
| `jeu/export/`, `jeu/attente.gd` | Écran de chargement du navigateur : page, images, et annonce de chaque étape par le jeu pendant son démarrage. |
| `jeu/tests/` | Tests des règles, de l'interface et du jeu en ligne ; scènes de capture et de mesure ; images de l'écran de chargement (`affiches.gd`). |
| `outils/fabrique/` | Fabrication à partir des sources ci-dessous : personnages, tenues et allures (étapes 0 à 6, dont 5b pour les épaules), public et bancs (7 et 8), sons (9), annonces criées (10), joueuses et remplaçants (11 à 13), coupes et dessins des tenues (14 et 15). Changer une coupe : 14, 15, 6, puis 13. |

## Sources

| Élément | Origine | Licence |
|---|---|---|
| Moteur | [Godot](https://godotengine.org) | MIT |
| Corps, têtes, courses et marches vers l'avant, spectateurs | [Microsoft Rocketbox](https://github.com/microsoft/Microsoft-Rocketbox) | MIT |
| Déplacements arrière et latéraux | [The 100STYLE Dataset](https://zenodo.org/record/8127870), Ian Mason et al., adaptés au squelette de Rocketbox | CC BY 4.0 |
| Sons du public | [Wikimedia Commons](https://commons.wikimedia.org), Beeld en Geluid et Amada44 | CC BY-SA 3.0 et CC0 (`jeu/assets/sons/LICENCES.md`) |
| Sifflet | [Wikimedia Commons](https://commons.wikimedia.org), SpliceSound | CC0 |
| Annonces des enclenchements | Voix de synthèse [Piper](https://huggingface.co/rhasspy/piper-voices/tree/main/fr/fr_FR/upmc/medium), d'après les corpus [UPMC Pierre](https://github.com/marytts/upmc-pierre-data) et [UPMC Jessica](https://github.com/marytts/upmc-jessica-data) | CC BY-SA 4.0 (`jeu/assets/sons/LICENCES.md`) |
| Autres sons | Calculés par `outils/fabrique/9_sons.py` | |
| Police | [Barlow Condensed](https://github.com/jpt/barlow) | OFL 1.1 (`jeu/assets/polices/OFL.txt`) |
| Règles | Livret de l'arbitrage FFHandball fourni avec le projet | |
| Tailles et vitesses au féminin | [Listes officielles](https://www.eurohandball.com/media/zkkbh53s/official-squad-lists-womens-ehf-euro-2024.pdf) et [analyse](https://shop.eurohandball.com/media/jiomedeu/qualitative-analysis-womens-ehf-euro-2024.pdf) de l'EHF EURO 2024 féminin, comparées à celles des hommes | |

Les tenues, les équipes et les marques sont inventées.
