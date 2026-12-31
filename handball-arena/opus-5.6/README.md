# Handball Arena — version Claude Opus 5.6

![Handball Arena](handball-arena.gif)

Un match de handball à 7 en 3D, fait avec [Godot 4.8](https://godotengine.org). Suite de la [version Fable 5.2](../fable-5.2) : mêmes règles et mêmes combinaisons, avec des personnages détaillés, des déplacements issus de captures de mouvement et une version native.

**État : les huit lots sont livrés, mode mobile compris.** Le suivi est dans [ECHANGES.md](ECHANGES.md).

## Jouer

**En ligne** : <https://cvagner.github.io/ai-llm-walkthrough/handball-arena/opus-5.6/>, sur ordinateur ou téléphone. Environ 100 Mo à charger la première fois.

Les deux versions sont produites dans `livraison/`, qui n'est pas suivi par git (voir « Produire les deux versions »).

- **Linux** : `livraison/linux/handball-arena.x86_64`. Il faut Vulkan. F11 quitte ou rétablit le plein écran.
- **Navigateur** : la page doit être servie, elle ne s'ouvre pas par un double-clic. Il faut WebGL2.

  ```bash
  python3 -m http.server 8791 --bind 127.0.0.1 --directory livraison/web
  ```

  Puis ouvrir <http://127.0.0.1:8791/>.

- **Téléphone ou tablette** : `outils/essai-telephone.sh` ouvre la version navigateur aux appareils du même Wi-Fi et affiche l'adresse à taper. Ctrl+C l'arrête. Environ 100 Mo à charger la première fois.

On joue seul, ou à deux (face à face ou dans la même équipe), au clavier et à la manette ou avec deux manettes. Les commandes sont listées à l'accueil et dans le menu de pause. N coupe et rétablit le son, F3 affiche les temps de calcul.

**Au doigt** : un téléphone affiche les commandes tactiles de lui-même. Le pouce gauche déplace. À droite, TIR, PASSE et DUEL se font du même geste : appuyer, glisser vers la direction voulue, relâcher. Le détail est dans « Comment jouer », à l'accueil. Une touche du clavier ou un bouton de manette efface les boutons.

**Duel au tir** : de temps en temps, sur un tir à 6 m, la vue passe dans les yeux du tireur, au ralenti. Tenir une direction, ou une diagonale pour un coin. À deux face à face, le second joueur tient la direction où le gardien plonge. Se règle à l'accueil et se travaille dans le menu Entraînement.

**Bloc du pivot** : garder le ballon et avancer vers le défenseur, le pivot vient se coller à lui. Partir alors du côté du pivot : le défenseur bute dans son dos. Si un autre défenseur ferme, passer au pivot.

## Produire les deux versions

Le moteur n'est pas dans le dépôt. Depuis la [page de la version 4.8](https://github.com/godotengine/godot/releases/tag/4.8-stable), placer :

- l'exécutable Linux dans `outils/godot/godot`, avec un fichier vide `outils/godot/._sc_` à côté (Godot garde alors ses réglages dans ce dossier) ;
- depuis `Godot_v4.8-stable_export_templates.tpz`, les fichiers `linux_release.x86_64`, `web_nothreads_release.zip` et `version.txt` dans `outils/godot/editor_data/export_templates/4.8.stable/`.

```bash
outils/exporter.sh          # les deux versions ; « linux » ou « web » pour une seule
jeu/tests/lancer.sh         # tests des règles, des gestes, des taux de réussite, de l'interface et de la salle
```

## Publier

Chaque fusion dans `main` qui touche au jeu l'exporte et le publie sur GitHub Pages ([handball-arena-pages.yml](../../.github/workflows/handball-arena-pages.yml)). On peut aussi lancer la publication à la main, depuis l'onglet Actions. Il faut avoir choisi une fois « GitHub Actions » dans Settings > Pages > Source.

## Organisation

| Dossier | Contenu |
|---|---|
| `jeu/sim/` | Simulation : règles, ballon, tactique, gestes de tir (`gestes.gd`), duels décrits appui par appui (`duels.gd`), jeu sans ballon (`appels.gd`) et duel au tir (`duel_tir.gd`). Pas fixe de 1/60 s, sans lien avec l'affichage ; une même graine redonne le même match. |
| `jeu/vue/` | Personnages, salle, public (`public.gd`), humeur de la salle (`ambiance.gd`), sons (`son.gd`) et matériaux. |
| `jeu/jeu.gd`, `affichage.gd`, `entrees.gd` | Boucle de jeu, caméras et ralentis ; score et menus ; clavier, souris et manettes. |
| `jeu/tactile.gd`, `menu_tactile.gd` | Commandes et menus pour les doigts. |
| `jeu/tests/` | Tests des règles et de l'interface ; scènes de capture et de mesure. |
| `outils/fabrique/` | Fabrication à partir des sources ci-dessous : personnages, tenues et allures (étapes 0 à 6), public et bancs (7 et 8), sons (9). |

## Sources

| Élément | Origine | Licence |
|---|---|---|
| Moteur | [Godot](https://godotengine.org) | MIT |
| Corps, têtes, courses et marches vers l'avant, spectateurs | [Microsoft Rocketbox](https://github.com/microsoft/Microsoft-Rocketbox) | MIT |
| Déplacements arrière et latéraux | [The 100STYLE Dataset](https://zenodo.org/record/8127870), Ian Mason et al., adaptés au squelette de Rocketbox | CC BY 4.0 |
| Sons du public | [Wikimedia Commons](https://commons.wikimedia.org), Beeld en Geluid et Amada44 | CC BY-SA 3.0 et CC0 (`jeu/assets/sons/LICENCES.md`) |
| Sifflet | [Wikimedia Commons](https://commons.wikimedia.org), SpliceSound | CC0 |
| Autres sons | Calculés par `outils/fabrique/9_sons.py` | |
| Police | [Barlow Condensed](https://github.com/jpt/barlow) | OFL 1.1 (`jeu/assets/polices/OFL.txt`) |
| Règles | Livret de l'arbitrage FFHandball fourni avec le projet | |

Les tenues, les équipes et les marques sont inventées.
