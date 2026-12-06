# Quel moteur et quel modèle LLM auto-héberger pour développer sur un portable Ryzen 7 7840U ?

Banc d'essai reproductible, entièrement sous Docker. Il compare plusieurs moteurs d'inférence et cinq modèles MoE sur un même portable, sur deux plans :
- la **vitesse**, mesurée par le banc ;
- le **niveau pour développer** : scores publiés, plus un test de dev noté automatiquement.

## Machine

| | |
|---|---|
| CPU | AMD Ryzen 7 7840U, 8 cœurs Zen 4 / 16 threads |
| GPU | Radeon 780M intégré (RDNA3, gfx1103), mémoire partagée avec la RAM : 512 Mio réservés + 15,4 Gio empruntés à la RAM (GTT) |
| RAM | 30 Gio |
| NPU | XDNA 1re génération, non utilisé (voir « Moteurs écartés ») |
| Système | Ubuntu, noyau 7.0, Mesa RADV, Docker 29 |

Sur un GPU intégré, la génération est limitée par la bande passante mémoire. Les modèles MoE, qui n'activent que 3 à 4 milliards de paramètres par token, sont donc les seuls à donner une vitesse confortable.

## Processus de test

### Moteurs

| Moteur | Accès au GPU | Fichier |
|---|---|---|
| llama.cpp (`llama-server`) | Vulkan | `compose.llamacpp-vulkan.yaml` |
| Ollama | Vulkan | `compose.ollama-vulkan.yaml` |
| Lemonade Server (AMD) | Vulkan | `compose.lemonade.yaml` |
| Colibri v2.3.0 | CPU seul, ou Vulkan | `compose.colibri.yaml` + `colibri/Dockerfile` |
| llama.cpp, Ollama, Lemonade | ROCm (`HSA_OVERRIDE_GFX_VERSION=11.0.2`) | `compose.*-rocm.yaml`, `compose.lemonade.yaml` |

`compose.ollama-rocm.yaml` reprend la configuration Ollama ROCm d'origine (`compose.yaml` + `compose.rocm.yaml`), en ne gardant que le service ollama.

Tous les moteurs partagent le durcissement de `compose.common.yaml` (repris par `extends`) :
- sans root ;
- système de fichiers en lecture seule ;
- aucune capacité Linux ;
- CPU et mémoire bornés ;
- sonde de santé.

Ils lisent le **même fichier GGUF** depuis `models/`. Seul Ollama le recopie dans son propre stockage (`ollama create`).

**Moteurs écartés :**
- **LocalAI, KoboldCpp, RamaLama, Docker Model Runner, LM Studio** : surcouches de llama.cpp, donc pas de gain de vitesse à attendre. LM Studio n'a pas non plus d'image Docker officielle.
- **vLLM, SGLang** : gfx1103 n'est pas validé, les images dépassent 20 Go, et ces moteurs sont faits pour servir beaucoup de requêtes en parallèle.
- **TensorRT-LLM** : Nvidia seulement.
- **ExLlamaV3** : pas de ROCm.
- **NPU** : le service d'AMD vise la génération XDNA 2.

### Modèles

| Modèle | GGUF | Taille | Échantillonnage du test de dev |
|---|---|---|---|
| gpt-oss-20b | `ggml-org/gpt-oss-20b-GGUF`, MXFP4 | 12,1 Go | temperature 1.0, top_p 1.0 |
| Gemma 4 26B-A4B | `google/gemma-4-26B-A4B-it-qat-q4_0-gguf`, Q4_0 QAT | 14,4 Go | 1.0 / 0.95 / top_k 64 |
| Qwen3-Coder-30B-A3B | `unsloth/…-Instruct-GGUF`, UD-Q4_K_XL | 17,7 Go | 0.7 / 0.8 / top_k 20 |
| Qwen3.6-35B-A3B | `unsloth/Qwen3.6-35B-A3B-GGUF`, UD-IQ4_XS | 17,7 Go | 0.6 / 0.95 / top_k 20 |
| Qwen4-35B-A3B | `unsloth/Qwen4-35B-A3B-GGUF`, UD-IQ3_XXS, en deux fichiers | 17,2 Go + 11,5 Go de table de n-grammes | 1.0 / 0.95 / top_k 20 |

La liste, avec les empreintes sha256 vérifiées après téléchargement, est dans `models.tsv`. Un GGUF coupé en plusieurs fichiers y figure sous forme de listes séparées par des virgules.

Les modèles plus gros que la mémoire laissée au GPU n'y tiennent pas entièrement. llama.cpp répartit alors seul les experts entre GPU et CPU (`--fit`, actif par défaut), et Ollama fait de même.

Particularités :
- **Colibri** ne prend en charge que les deux modèles Qwen3.
- **Qwen4-35B-A3B** (publié le 4 décembre 2026) ajoute aux 35 milliards de paramètres une table de n-grammes de 20 milliards. C'est une simple recherche par ligne, que llama.cpp lit sur le disque à la demande. Il est pris en UD-IQ3_XXS pour occuper la même place que Qwen3.6 en IQ4_XS : en IQ4_XS, il dépasserait la RAM disponible. Il n'est pas testé sur Ollama, dont le seul tag pèse 36 Go, ni sur Colibri, qui ne le prend pas en charge.

### Marge laissée au bureau

Sur ce portable, la mémoire du GPU (GTT) est prise sur la RAM et partagée avec le bureau (gnome-shell, navigateur, IDE). Lors des premiers essais, le modèle a rempli toute la GTT : le noyau a écrit `amdgpu_vm_validate() failed` et `Not enough memory for command submission`, puis le GPU a été réinitialisé et la session graphique est tombée.

Chaque moteur laisse donc **3 Gio libres** sur le GPU :

| Moteur | Réglage |
|---|---|
| llama.cpp, Lemonade | `--fit-target 3072 --no-host` |
| Ollama | `OLLAMA_GPU_OVERHEAD` = 3 Gio |
| Colibri | `COLI_VK_TIER_GB=12` |

Sans `--no-host`, le tampon hôte épinglé des poids laissés au CPU compte aussi dans la GTT, et la marge n'est pas tenue : GTT pleine à 15 432 Mio sur 15 438, mesuré sur Gemma 4.

En plus de cette marge, un garde-fou de `run.sh` surveille la GTT toutes les demi-secondes. Au-delà du total moins 1,5 Gio, il tue le moteur et note le passage « arrêté par le garde-fou ». Un moteur qui ne respecte pas sa marge échoue donc proprement, sans faire tomber le bureau.

Les mesures faites avant la marge sont gardées dans `runs/sans-marge-gpu/`. Elles ne figurent pas dans les résultats.

### Taille de la GTT : paramètres du noyau

Le Radeon 780M n'a pas de mémoire propre. Il dispose de deux zones :
- **La VRAM réservée par le BIOS** : 512 Mio (`mem_info_vram_total`), retirés en permanence au système.
- **La GTT** : la part de la RAM que le GPU a le droit d'utiliser. Elle n'est pas réservée : elle ne prend de la RAM que lorsqu'un modèle s'y charge. Mais ce qui y est chargé reste fixé en RAM : le noyau ne peut ni l'envoyer en swap ni le libérer.

Deux paramètres du noyau fixent la taille de la GTT :

| Paramètre | Rôle | Valeur sur cette machine |
|---|---|---|
| `ttm.pages_limit` | Nombre maximal de pages de 4 Kio que le gestionnaire mémoire des GPU (TTM) peut allouer. Par défaut, la moitié de la RAM. | 3 952 247 pages, soit 15 438 Mio (15,1 Gio) |
| `amdgpu.gttsize` | Taille de la GTT annoncée par le pilote, en Mio (`-1` : automatique) | automatique |

Les valeurs se lisent dans `/sys/module/ttm/parameters/pages_limit`, `/sys/class/drm/card1/device/mem_info_gtt_total` (taille) et `mem_info_gtt_used` (occupation, que lit le garde-fou). `meta.json` enregistre la taille de la GTT de chaque passage (`gtt_total_mib`).

Avec la GTT par défaut et la marge de 3 Gio, il reste environ 12 Gio pour le modèle :
- **gpt-oss-20b** tient entièrement dans le GPU ;
- **Gemma 4** laisse environ 1 Gio d'experts au CPU ;
- **Qwen3-Coder, Qwen3.6 et Qwen4** en laissent environ 4 Gio.

Pour agrandir la GTT, on passe ces deux paramètres au démarrage du noyau. La contrepartie : plus la GTT est grande, plus un modèle peut fixer de RAM que le système ne pourra pas récupérer. C'est un risque pour Qwen4, qui ne se charge déjà qu'avec le swap.

**Changer la taille** (Ubuntu, GRUB). On donne la même taille aux deux paramètres : `amdgpu.gttsize` en Mio, `ttm.pages_limit` en pages de 4 Kio, soit la taille en Mio × 256. Pour 20 Gio : 20 480 Mio et 5 242 880 pages.

```bash
echo 'GRUB_CMDLINE_LINUX_DEFAULT="$GRUB_CMDLINE_LINUX_DEFAULT amdgpu.gttsize=20480 ttm.pages_limit=5242880"' \
  | sudo tee /etc/default/grub.d/gtt-llm.cfg
sudo update-grub
systemctl reboot
```

Un fichier dans `/etc/default/grub.d/` laisse `/etc/default/grub` intact : le réglage s'annule en supprimant ce seul fichier.

**Vérifier après le redémarrage :**

```bash
cat /proc/cmdline                                   # les deux paramètres apparaissent
cat /sys/module/ttm/parameters/pages_limit          # 5242880
echo $(( $(cat /sys/class/drm/card1/device/mem_info_gtt_total) / 1048576 ))   # 20480 (Mio)
```

**Revenir aux valeurs par défaut** : il suffit de retirer les paramètres. Le noyau reprend alors la moitié de la RAM pour `ttm.pages_limit` et le mode automatique pour `amdgpu.gttsize`.

```bash
sudo rm /etc/default/grub.d/gtt-llm.cfg
sudo update-grub
systemctl reboot
```

Après le redémarrage, `pages_limit` doit revenir à 3952247 et la GTT à 15438 Mio.

### Mesure de vitesse (`bench/bench.py`)

- **Client** : bibliothèque standard Python, dans un conteneur. Il interroge l'API compatible OpenAI de chaque moteur en streaming.
- **Scénarios** : relecture d'un code Python réel (bibliothèque standard), avec un prompt d'environ 500 puis d'environ 8 000 tokens, et 256 tokens générés à température 0. Contexte de 16 384 tokens et un seul slot partout.
- **Répétitions** : un tour de chauffe qui charge le modèle, puis 3 mesures par scénario, dont on retient la médiane. Chaque prompt commence par un identifiant aléatoire, pour qu'aucun moteur ne réutilise son cache.
- **Mesures** :
  - délai avant le premier token ;
  - vitesse de lecture du prompt (tokens du prompt / délai avant le premier token) ;
  - vitesse de génération (tokens / durée entre le premier et le dernier token).
- **Recoupement** : avec les chiffres du serveur quand il en donne (llama.cpp, Lemonade). L'écart constaté reste sous 2 %.

### Test de dev (`bench/devtest.py`, `bench/devtasks/`)

Dix tâches courtes, notées sans intervention humaine :

| # | Tâche | Notation |
|---|---|---|
| 01 | Implémenter `slugify` depuis une spécification | tests cachés |
| 02 | Corriger un bug (fusion d'intervalles) | tests cachés |
| 03 | Écrire les tests d'une fonction | les tests doivent passer, puis détecter au moins 4 mutants sur 5 |
| 04 | Refactoriser sans changer le comportement | 3 000 cas aléatoires comparés à l'original |
| 05 | Parser un format de configuration | tests cachés |
| 06 | Requête SQL (SQLite, fonctions de fenêtrage) | comparaison avec le résultat attendu sur 3 jeux de données |
| 07 | Cache LRU avec expiration | tests cachés, horloge simulée |
| 08–10 | Appels d'outils d'agent (`read_file`, `grep`, savoir ne pas appeler d'outil) | outil et arguments attendus |

- **Déroulement** : une seule tentative, avec l'échantillonnage recommandé par la fiche de chaque modèle et 8 192 tokens au plus, raisonnement compris. Une seule tentative varie d'un passage à l'autre : gpt-oss-20b a obtenu 9/10, 8/10 puis 7/10 sur trois passages. Un écart d'une tâche entre deux modèles n'est donc pas significatif.
- **Isolation** : le modèle est interrogé par le conteneur `devtest`. Son code est exécuté à part, dans `devtest-sandbox` : sans réseau, en lecture seule, 2 CPU et 1 Go.
- **Moteur** : le niveau dépend du modèle et du GGUF, pas du moteur. Le test tourne donc une fois par modèle, sur llama.cpp Vulkan.

### Déroulé et traces

```bash
./run.sh                     # phase Vulkan et CPU, tous les modèles
./run.sh --phase rocm        # phase ROCm (voir l'avertissement ci-dessous)
./run.sh gpt-oss-20b         # un seul modèle
ENGINE_MEMORY=20G ./run.sh qwen4-35b-a3b   # Qwen4 : conteneur plafonné à 20 Gio (voir Résultats)
ENGINES="llamacpp-vulkan" ./run.sh
docker compose -f compose.bench.yaml run --rm summary   # refaire results/RESULTS.md
```

Variables reconnues par `run.sh` et les fichiers compose :

| Variable | Défaut | Rôle |
|---|---|---|
| `ENGINES` | tous ceux de la phase | Moteurs à passer, séparés par des espaces |
| `DEVTEST_ENGINE` | `llamacpp-vulkan` | Moteur qui passe le test de dev ; `aucun` pour mesurer la vitesse seulement |
| `RUNS_ROOT` | `runs` | Dossier des traces ; un dossier à part garde les mesures hors de la synthèse, `runs/_…` les garde hors de git |
| `RUNS` | 3 | Mesures par scénario |
| `COOLDOWN` | 60 | Pause entre deux moteurs, en secondes |
| `KEEP_GGUF` | vide | `1` : garder le GGUF après le modèle, pour enchaîner plusieurs passages |
| `ENGINE_MEMORY` | `26G` | Plafond mémoire du conteneur moteur |
| `GPU_MARGIN_MIB` | 3072 | Marge laissée au bureau (voir « Marge laissée au bureau ») |
| `CTX` | 16384 | Taille du contexte |

Pour chaque modèle, `run.sh` procède ainsi :
1. Il télécharge le GGUF et vérifie son empreinte.
2. Pour chaque moteur :
   - il démarre le moteur et attend qu'il soit sain, sous la surveillance du garde-fou de mémoire GPU ;
   - il lance la mesure, plus le test de dev sur le moteur de référence ;
   - il enregistre les journaux ;
   - il arrête et supprime le conteneur, puis l'image si le banc l'avait téléchargée lui-même ;
   - il laisse refroidir une minute.
3. Il supprime le GGUF.

Les images présentes avant le banc sont conservées.

Tout ce que produit un couple modèle/moteur est versionné dans `runs/<modèle>/<moteur>/<horodatage>/` :
- `meta.json` : image et empreinte, version du moteur, GGUF, profil d'alimentation, mémoire GPU utilisée, état du conteneur en fin de passage ;
- `server.log` ;
- `bench-*.jsonl` : mesures brutes ;
- `devtest/<tâche>/` : prompt, réponse complète avec le raisonnement, code extrait et sortie des tests.

`results/RESULTS.md` est régénéré à partir de ces dossiers.

### Lancer un long passage

Un passage complet dure plusieurs heures. Lancé dans une unité systemd utilisateur, il ne dépend plus du terminal : le fermer ne l'arrête pas. Depuis `run-model-perf/` :

```bash
systemd-run --user -u banc-llm -G -d ./run.sh
systemd-run --user -u banc-llm -G -d env ENGINE_MEMORY=20G ./run.sh qwen4-35b-a3b   # variables : passer par env
systemctl --user status banc-llm      # en cours ?
systemctl --user stop banc-llm        # arrêter
```

`-d` garde le dossier courant. `-G` décharge l'unité à la fin, même en échec, pour que le nom `banc-llm` serve de nouveau. Tant que l'unité tourne, un second `systemd-run` sous le même nom est refusé (`Unit banc-llm.service was already loaded`). `run.sh` empêche lui-même la mise en veille (`systemd-inhibit`).

Pour suivre le passage depuis un autre terminal, `bench/surveille.sh` affiche les lignes d'état des journaux, le manque de RAM et les erreurs GPU du noyau. Il relève aussi la RAM disponible et la GTT occupée toutes les 2 s, puis donne leur minimum et leur maximum :

```bash
bench/surveille.sh 20261206T092000 1   # journaux créés depuis cet horodatage, 1 fin de phase attendue
```

> **Avertissement ROCm.** Sur cette machine, ROCm bloque le GPU : voir « ROCm » dans les résultats. Les moteurs ROCm sont donc isolés dans une phase lancée à part, en dernier, une fois le travail en cours enregistré. Une réinitialisation du GPU peut fermer la session graphique, et l'unité systemd utilisateur s'arrête avec elle, sauf si on autorise les unités à survivre à la déconnexion : `loginctl enable-linger` avant, `loginctl disable-linger` après.
>
> ```bash
> loginctl enable-linger
> systemd-run --user -u banc-llm -G -d ./run.sh --phase rocm
> # une fois le passage terminé :
> loginctl disable-linger
> ```

### Mesures rangées à part

Trois séries sont gardées hors de la synthèse, chacune dans son dossier :

| Dossier | Ce qui change | Commande |
|---|---|---|
| `runs/sans-marge-gpu/` | Aucune marge pour le bureau | Mesures faites avec une version de `run.sh` et des fichiers compose antérieure à l'ajout de la marge (commit `5a8f8a6`). Pour repartir de cette version : `git worktree add <dossier> 5a8f8a6~1` |
| `runs/qwen4-remesure-vitesse/` | Seconde mesure de Qwen4, sans test de dev | `DEVTEST_ENGINE=aucun ENGINES=llamacpp-vulkan ENGINE_MEMORY=20G KEEP_GGUF=1 RUNS_ROOT=runs/qwen4-remesure-vitesse ./run.sh qwen4-35b-a3b` |
| `runs/gtt-20gio/` | GTT de 20 Gio (réglage du noyau, voir « Taille de la GTT ») | Voir ci-dessous |

Pour le test de la GTT à 20 Gio, la seule différence doit être la taille de la GTT. On retélécharge donc d'abord l'image llama.cpp des mesures de référence, par son empreinte enregistrée dans leur `meta.json`, et on lui redonne le tag attendu par `compose.llamacpp-vulkan.yaml`. Compose ne retélécharge pas une image déjà présente, et `run.sh` conserve à la fin les images présentes avant son lancement : il faut donc la supprimer à la main.

```bash
docker pull ghcr.io/ggml-org/llama.cpp@sha256:9546dd0cc7a76963eb794407d915f461f1201ab9eee0a567a4461e49281ca1bf
docker tag ghcr.io/ggml-org/llama.cpp@sha256:9546dd0cc7a76963eb794407d915f461f1201ab9eee0a567a4461e49281ca1bf \
  ghcr.io/ggml-org/llama.cpp:server-vulkan
systemd-run --user -u banc-llm -G -d env DEVTEST_ENGINE=aucun ENGINES=llamacpp-vulkan RUNS_ROOT=runs/gtt-20gio \
  ./run.sh gemma-4-26b-a4b qwen3-coder-30b-a3b qwen3.6-35b-a3b
python3 -I bench/compare.py runs runs/gtt-20gio gemma-4-26b-a4b qwen3-coder-30b-a3b qwen3.6-35b-a3b
docker rmi ghcr.io/ggml-org/llama.cpp:server-vulkan   # à la fin
```

`bench/compare.py` compare, modèle par modèle, le dernier passage de chaque série : médianes de vitesse, GTT occupée, et si l'image est bien la même. Il n'utilise que la bibliothèque standard de Python.

## Résultats

Tous les chiffres, ainsi que l'état de chaque passage, sont dans [`results/RESULTS.md`](results/RESULTS.md). Les mesures ont été faites le 5 décembre 2026, sur secteur, avec la marge de 3 Gio.

Qwen4 a été mesuré avec le conteneur moteur plafonné à 20 Gio (`ENGINE_MEMORY=20G`, au lieu de 26 Gio). Son chargement laissait sinon le système presque sans RAM. Les quatre autres modèles ont été mesurés avec le plafond par défaut de 26 Gio.

### Vitesse (tokens/s, médiane de 3 mesures)

Génération sur un prompt d'environ 500 tokens, puis d'environ 8 000 tokens, et lecture du prompt de 8 000 tokens :

| Modèle | llama.cpp Vulkan | Lemonade Vulkan | Ollama Vulkan | Colibri CPU |
|---|---|---|---|---|
| gpt-oss-20b | **14,7** / 13,8 / **438** | 14,7 / 13,7 / 371 | 14,6 / 13,6 / 357 | — |
| Gemma 4 26B-A4B | **12,6** / 11,5 / **244** | 12,6 / 11,5 / 223 | garde-fou | — |
| Qwen3-Coder-30B-A3B | **12,7** / 10,3 / **158** | 12,6 / 10,1 / 149 | garde-fou | 11,1 / 7,2 / 32 |
| Qwen3.6-35B-A3B | **11,2** / 10,6 / **192** | 10,8 / 10,5 / 186 | garde-fou | 8,8 / 7,2 / 79 |
| Qwen4-35B-A3B | 10,1 / 9,9 / **166** | **11,6** / **12,0** / 148 | non testé | non pris en charge |

Ce qu'on en retient :
- **llama.cpp et Lemonade génèrent à la même vitesse.** Lemonade embarque llama.cpp, et l'écart reste sous 4 % sur les quatre premiers modèles. llama.cpp lit le prompt 3 à 18 % plus vite et charge le modèle en 1 à 2 s, contre 20 à 142 s pour Lemonade.
- **Qwen4 fait exception : Lemonade y génère 15 à 21 % plus vite que llama.cpp.**
  - **Ce n'est pas un hasard de mesure :** une seconde mesure de llama.cpp redonne 10,2 et 10,0 tokens/s en génération, et 170 tokens/s en lecture du prompt. Elle est rangée dans `runs/qwen4-remesure-vitesse/`, hors de la synthèse.
  - **Deux versions de llama.cpp :** Lemonade installe son propre `llama-server` en version b12973, l'image `server-vulkan` est en build 13004.
  - **Cause non établie :** un recul entre ces deux versions sur Qwen4, ou des options par défaut différentes chez Lemonade.
- **Ollama ne tient la marge que sur gpt-oss-20b.** Sur Gemma 4 (tag officiel `gemma4:26b`, l'import du GGUF de Google ayant échoué), Qwen3-Coder et Qwen3.6, il a dépassé la GTT autorisée malgré `OLLAMA_GPU_OVERHEAD`, et le garde-fou l'a arrêté. Sur gpt-oss, il génère aussi vite que llama.cpp mais lit le prompt 18 % moins vite.
- **Colibri CPU fonctionne sans GPU, mais sa lecture du prompt est lente.** Il faut de 107 à 242 s avant le premier token sur 8 000 tokens, contre 44 à 49 s pour llama.cpp.
- **Colibri Vulkan n'a donné aucune mesure.** Sur Qwen3-Coder, il a dépassé la marge malgré `COLI_VK_TIER_GB=12`. Sur Qwen3.6, le serveur cesse de répondre (connexion refusée) dès le premier prompt long, deux passages sur deux. Le conteneur reste en vie, sans manque de mémoire ni erreur du noyau.
- **Les MoE à 3 milliards de paramètres actifs restent entre 10 et 15 tokens/s** sur cet iGPU. La bande passante mémoire, partagée avec le CPU, fixe ce plafond.

### GTT agrandie à 20 Gio

Les mesures ci-dessus ont été faites avec la GTT par défaut, 15,1 Gio. Le test suivant reprend llama.cpp Vulkan sur les trois modèles qui ne tenaient pas entièrement dans le GPU, avec la GTT portée à 20 Gio (`amdgpu.gttsize=20480 ttm.pages_limit=5242880`, voir « Taille de la GTT »).

Tout le reste est identique : même image, `llama.cpp@sha256:9546dd0c…` en build 13004, retéléchargée par son empreinte ; même contexte ; même marge de 3 Gio ; 3 mesures par scénario. Les traces sont dans `runs/gtt-20gio/`, hors de la synthèse.

| Modèle | Génération, ~500 tokens | Génération, ~8 000 tokens | Lecture du prompt de 8 000 tokens | Avant le 1er token, 8 000 tokens | GTT occupée |
|---|---|---|---|---|---|
| Gemma 4 26B-A4B | 12,6 → 14,0 (+11 %) | 11,5 → 12,9 (+12 %) | 244 → 329 (+35 %) | 38,2 → 28,3 s | 12 825 → 15 272 Mio |
| Qwen3-Coder-30B-A3B | 12,7 → **17,1 (+34 %)** | 10,3 → 13,2 (+28 %) | 158 → **262 (+66 %)** | 49,1 → 29,5 s | 13 319 → 18 402 Mio |
| Qwen3.6-35B-A3B | 11,2 → 13,3 (+18 %) | 10,6 → 12,6 (+19 %) | 192 → 256 (+34 %) | 43,6 → 32,7 s | 12 844 → 17 352 Mio |

Ce qu'on en retient :
- **Le gain grandit avec la part du modèle qui passe du CPU au GPU.** Gemma 4 ne prend que 2,4 Gio de GTT en plus et gagne 11 à 12 % en génération. Qwen3.6 et Qwen3-Coder en prennent 4,4 et 5,0 Gio de plus et gagnent 18 à 34 %. La lecture du prompt progresse plus encore, de 34 à 66 %.
- **La RAM n'a pas manqué** : jamais moins de 6,2 Gio disponibles (relevé toutes les 2 s), ni manque de mémoire ni réinitialisation du GPU dans le journal du noyau.
- **Qwen3-Coder passe juste** : 18 402 Mio occupés bureau compris, à 542 Mio du seuil du garde-fou (18 944 Mio). Agrandir encore la GTT laisserait plus de marge, mais fixerait davantage de RAM.
- **Qwen4 n'a pas été repris.** Avec la GTT par défaut, il ne se chargeait déjà qu'avec le swap. En fixant plus de ses poids en RAM, une GTT plus grande augmenterait ce risque.

### ROCm : le GPU se bloque

ROCm ne reconnaît pas officiellement le gfx1103. Il tourne en se faisant passer pour un gfx1102 (`HSA_OVERRIDE_GFX_VERSION=11.0.2`), et cela n'a pas tenu :

| Essai | Ce qui s'est passé |
|---|---|
| Lemonade ROCm, gpt-oss-20b (essai préparatoire) | GPU bloqué, puis réinitialisé ; session graphique perdue |
| Ollama ROCm, gpt-oss-20b (5 décembre, 23 h 47) | Modèle chargé entièrement sur le GPU (25 couches sur 25), puis blocage à la première requête : HTTP 500, GPU réinitialisé, session graphique perdue |
| llama.cpp ROCm, gpt-oss-20b (6 décembre, 8 h 58, build 13024) | Modèle chargé (11 974 Mio de GTT), puis blocage à la première requête : GPU réinitialisé, `llama-server` arrêté par une erreur de segmentation (code 139). La session graphique a tenu cette fois |

Les trois fois, le noyau écrit la même chose : `MES failed to respond to msg=REMOVE_QUEUE`, puis `MES might be in unrecoverable state, issue a GPU reset`. Les deux premières fois, la session graphique s'est fermée. Pour l'essai Ollama, le journal montre gnome-shell perdant son contexte GPU (`The CS has cancelled because the context is lost`) juste avant.

Les trois moteurs ROCm bloquent le GPU dès la première requête, sur le plus petit modèle : la phase s'est arrêtée là. **Sur cette machine, ROCm n'est pas utilisable.** Vulkan donne déjà la pleine vitesse de l'iGPU sans ce risque.

### Test de dev (llama.cpp Vulkan)

| Modèle | Réussies | Durée des 10 tâches | Échecs |
|---|---|---|---|
| Gemma 4 26B-A4B | 8/10 | 60 min | 01 slugify, 04 refactorisation |
| gpt-oss-20b | 7/10 | 15 min | 01, 03 tests par mutation, 04 |
| Qwen3-Coder-30B-A3B | 7/10 | 4 min | 01, 04, 09 arguments d'outil |
| Qwen3.6-35B-A3B | 7/10 | 64 min | 01, 05 (plafond de 8 192 tokens atteint en raisonnant), 07 cache LRU |
| Qwen4-35B-A3B | **9/10** | 40 min | 04 refactorisation |

- **Les quatre premiers modèles sont à une tâche près**, ce qui reste dans la variance d'une seule tentative.
- **Qwen4 se détache avec 9/10.** Il réussit les trois appels d'outils et la seule tâche que tous les autres ratent. Ce résultat reste à confirmer, car il repose sur une seule tentative.
- **La durée sépare les modèles.** Qwen3-Coder répond sans raisonner et boucle le test en 4 minutes. Gemma 4 et Qwen3.6 raisonnent longuement, jusqu'à 13 minutes pour une seule tâche à 10 tokens/s.
- **Qwen4 est le seul à réussir la tâche 01** (`slugify`). Les autres échouent, et pas tous pour la même raison :
  - gpt-oss-20b et Qwen3-Coder rendent `"groe"` pour `"Größe"`, alors que l'énoncé écarte ce cas en toutes lettres (« ß » doit devenir « ss ») ;
  - Qwen3.6 casse en plus les accents (`"e-quipe"`) ;
  - Gemma 4 atteint le plafond de 8 192 tokens sans rendre de code.

## Scores publiés

Ces scores sont ceux des éditeurs ou de classements tiers. Ils ont été mesurés sur les modèles d'origine, pas sur les GGUF quantifiés testés ici, sauf pour gpt-oss-20b, publié directement en MXFP4. Les benchmarks diffèrent d'un éditeur à l'autre et ne se comparent qu'à benchmark égal.

| Modèle | Code et agents | Source |
|---|---|---|
| Qwen3.6-35B-A3B | SWE-bench Verified 73,4 ; Terminal-Bench 2.0 51,5 ; LiveCodeBench v6 80,4 | fiche `Qwen/Qwen3.6-35B-A3B` |
| Gemma 4 26B-A4B | LiveCodeBench v6 77,1 ; Codeforces 1718 ; τ²-bench 68,2 ; SWE-bench Verified 17,4 selon la fiche de Qwen3.6 | fiche `google/gemma-4-26B-A4B-it` |
| gpt-oss-20b | SWE-bench Verified 60,7, valeur annoncée par OpenAI et contestée | arXiv 2508.10925 |
| Qwen3-Coder-30B-A3B | SWE-bench Verified 51,6 selon Qwen, 60,4 sur le classement llmrun.dev | fiche `Qwen/Qwen3-Coder-30B-A3B-Instruct`, llmrun.dev |
| Qwen4-35B-A3B | DeepSWE v1.1 61,8 ; Terminal Bench 4.1 21,2 ; NL2Repo 51,7. Aucun benchmark commun avec les autres modèles, ni comparaison avec Qwen3.6 | fiche `Qwen/Qwen4-35B-A3B` (graphique des scores) |

## Recommandation

_Vulkan seulement : en ROCm, le GPU se bloque sur cette machine (voir « ROCm »)._

### Moteur : llama.cpp (`llama-server`) en Vulkan

- **Le plus rapide sur 4 modèles sur 5** : génération au moins égale à Lemonade, prompt lu 3 à 18 % plus vite.
- **Chargement en 1 à 2 s**, contre jusqu'à 142 s pour Lemonade.
- **Reste sous la limite du garde-fou sur tous les modèles**, grâce à `--fit-target` et `--no-host` : au plus 13 319 Mio de GTT, bureau compris, pour une limite de 13 902 Mio.
- **Lemonade est une alternative valable**, la plus rapide en génération sur Qwen4. Il charge plus lentement et ajoute une couche de plus.
- **À éviter sur cette machine :**
  - **Ollama**, qui dépasse la mémoire GPU allouée sur 3 modèles sur 4. Sans le garde-fou, il aurait fait tomber le bureau.
  - **Colibri Vulkan**, qui n'a produit aucune mesure.
  - **Colibri CPU**, qui reste une solution de repli sans GPU : de 1 min 47 à 4 min avant le premier token sur un prompt de 8 000 tokens.

### Réglage du noyau : GTT à 20 Gio

Avec 30 Gio de RAM, porter la GTT à 20 Gio fait gagner 11 à 34 % en génération, et 34 à 66 % en lecture du prompt, aux modèles de 14 à 18 Go : voir « GTT agrandie à 20 Gio ». Pour le mettre en place, le vérifier ou revenir aux valeurs par défaut, voir « Taille de la GTT : paramètres du noyau ». Les vitesses du tableau ci-dessous sont celles de la GTT par défaut.

### Modèle, selon l'usage

| Usage | Modèle | Pourquoi |
|---|---|---|
| Meilleur niveau, si la RAM le permet | **Qwen4-35B-A3B** (UD-IQ3_XXS) | 9/10 au test de dev, le seul à réussir les 3 appels d'outils et `slugify`. 10 à 12 tokens/s. Mais il ne laisse qu'environ 1,3 Gio de RAM au reste du système et s'appuie sur le swap : il faut fermer les applications gourmandes. Un `swapoff` lancé pendant son chargement a épuisé la mémoire, et le noyau a tué les processus du terminal (session, shells, banc). |
| Agent de code au quotidien, réactif | **Qwen3-Coder-30B-A3B** | 12,7 tokens/s, sans raisonnement : les 10 tâches en 4 minutes, 7/10. Le plus agréable en interactif. |
| Machine chargée, mémoire comptée | **gpt-oss-20b** | Le plus rapide (14,7 tokens/s, 438 tokens/s en lecture du prompt) et le moins gourmand (environ 12 Gio de GTT). 7/10 en 15 minutes. |
| Meilleur score publié | Qwen3.6-35B-A3B | 73,4 sur SWE-bench Verified annoncé, mais seulement 7/10 ici, et un raisonnement long : 64 minutes pour les 10 tâches. |

Gemma 4 26B-A4B obtient 8/10, mais raisonne aussi longtemps que Qwen3.6 (60 minutes pour les 10 tâches). Le seul SWE-bench Verified disponible pour lui, 17,4, est celui que cite la fiche de Qwen3.6.
