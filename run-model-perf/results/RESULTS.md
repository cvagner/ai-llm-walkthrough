# Résultats

Généré par `bench/summary.py` à partir de `runs/` (passage le plus récent de chaque couple).
Valeurs : médiane des mesures. « — » : non mesuré ou en échec (voir l'état).

## Génération (tokens/s), prompt d'environ 500 tokens

| Modèle | llamacpp-vulkan | ollama-vulkan | lemonade-vulkan | colibri-vulkan | colibri-cpu | llamacpp-rocm | ollama-rocm |
|---|---|---|---|---|---|---|---|
| gpt-oss-20b | 14.7 | 14.6 | 14.7 |  |  | échec | échec |
| gemma-4-26b-a4b | 12.6 | échec | 12.6 |  |  |  |  |
| qwen3-coder-30b-a3b | 12.7 | échec | 12.6 | échec | 11.1 |  |  |
| qwen3.6-35b-a3b | 11.2 | échec | 10.8 | échec | 8.8 |  |  |
| qwen4-35b-a3b | 10.1 |  | 11.6 |  |  |  |  |

## Génération (tokens/s), prompt d'environ 8k tokens

| Modèle | llamacpp-vulkan | ollama-vulkan | lemonade-vulkan | colibri-vulkan | colibri-cpu | llamacpp-rocm | ollama-rocm |
|---|---|---|---|---|---|---|---|
| gpt-oss-20b | 13.8 | 13.6 | 13.7 |  |  | échec | échec |
| gemma-4-26b-a4b | 11.5 | échec | 11.5 |  |  |  |  |
| qwen3-coder-30b-a3b | 10.3 | échec | 10.1 | échec | 7.2 |  |  |
| qwen3.6-35b-a3b | 10.6 | échec | 10.5 | échec | 7.2 |  |  |
| qwen4-35b-a3b | 9.9 |  | 12.0 |  |  |  |  |

## Lecture du prompt (tokens/s), prompt d'environ 8k tokens

Approchée par nombre de tokens du prompt / délai avant le premier token.

| Modèle | llamacpp-vulkan | ollama-vulkan | lemonade-vulkan | colibri-vulkan | colibri-cpu | llamacpp-rocm | ollama-rocm |
|---|---|---|---|---|---|---|---|
| gpt-oss-20b | 438 | 357 | 371 |  |  | échec | échec |
| gemma-4-26b-a4b | 244 | échec | 223 |  |  |  |  |
| qwen3-coder-30b-a3b | 158 | échec | 149 | échec | 32 |  |  |
| qwen3.6-35b-a3b | 192 | échec | 186 | échec | 79 |  |  |
| qwen4-35b-a3b | 166 |  | 148 |  |  |  |  |

## Délai avant le premier token (s), prompt d'environ 8k tokens

| Modèle | llamacpp-vulkan | ollama-vulkan | lemonade-vulkan | colibri-vulkan | colibri-cpu | llamacpp-rocm | ollama-rocm |
|---|---|---|---|---|---|---|---|
| gpt-oss-20b | 17.8 | 21.9 | 21.1 |  |  | échec | échec |
| gemma-4-26b-a4b | 38.2 | échec | 41.9 |  |  |  |  |
| qwen3-coder-30b-a3b | 49.1 | échec | 52.0 | échec | 242.1 |  |  |
| qwen3.6-35b-a3b | 43.6 | échec | 45.1 | échec | 106.7 |  |  |
| qwen4-35b-a3b | 50.4 |  | 56.8 |  |  |  |  |

## Chargement du modèle et première réponse (s)

| Modèle | llamacpp-vulkan | ollama-vulkan | lemonade-vulkan | colibri-vulkan | colibri-cpu | llamacpp-rocm | ollama-rocm |
|---|---|---|---|---|---|---|---|
| gpt-oss-20b | 2 | 2 | 20 |  |  | échec | échec |
| gemma-4-26b-a4b | 2 | échec | 34 |  |  |  |  |
| qwen3-coder-30b-a3b | 1 | échec | 33 | échec | 4 |  |  |
| qwen3.6-35b-a3b | 2 | échec | 142 | échec | 5 |  |  |
| qwen4-35b-a3b | 4 |  | 43 |  |  |  |  |

## Test de dev

| Modèle (moteur) | Réussies | Temps total (min) | 01 | 02 | 03 | 04 | 05 | 06 | 07 | 08 | 09 | 10 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| gemma-4-26b-a4b (llamacpp-vulkan) | 8/10 | 60 | ❌ | ✅ | ✅ | ❌ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| gpt-oss-20b (llamacpp-vulkan) | 7/10 | 15 | ❌ | ✅ | ❌ | ❌ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| qwen3-coder-30b-a3b (llamacpp-vulkan) | 7/10 | 4 | ❌ | ✅ | ✅ | ❌ | ✅ | ✅ | ✅ | ✅ | ❌ | ✅ |
| qwen3.6-35b-a3b (llamacpp-vulkan) | 7/10 | 64 | ❌ | ✅ | ✅ | ✅ | ❌ | ✅ | ❌ | ✅ | ✅ | ✅ |
| qwen4-35b-a3b (llamacpp-vulkan) | 9/10 | 40 | ✅ | ✅ | ✅ | ❌ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |

Tâches : 01 Implémenter une fonction à partir d'une spécification ; 02 Corriger un bug ; 03 Écrire les tests d'une fonction (notés par mutation) ; 04 Refactoriser sans changer le comportement ; 05 Parser un format de configuration ; 06 Écrire une requête SQL (SQLite) ; 07 Implémenter une structure de données (cache LRU avec expiration) ; 08 Appel d'outil : lire le bon fichier ; 09 Appel d'outil : arguments structurés ; 10 Appel d'outil : savoir ne pas appeler d'outil.

## État des passages

| Modèle | Moteur | État | Version | Source du modèle | Mémoire GPU après chargement (Mio) | Dossier |
|---|---|---|---|---|---|---|
| gemma-4-26b-a4b | llamacpp-vulkan | ok | version: 1.1.1-dev (build 13004, commit a105b1924) | gguf | 12825 | `runs/gemma-4-26b-a4b/llamacpp-vulkan/20261205T165914` |
| gemma-4-26b-a4b | ollama-vulkan | arrêté par le garde-fou (GTT 14366 Mio) | — | — | — | `runs/gemma-4-26b-a4b/ollama-vulkan/20261205T180434` |
| gemma-4-26b-a4b | lemonade-vulkan | ok | lemond version 2026.50.5 | gguf | 12838 | `runs/gemma-4-26b-a4b/lemonade-vulkan/20261205T180822` |
| gpt-oss-20b | llamacpp-vulkan | ok | version: 1.1.1-dev (build 13004, commit a105b1924) | gguf | 11993 | `runs/gpt-oss-20b/llamacpp-vulkan/20261205T162744` |
| gpt-oss-20b | ollama-vulkan | ok | ollama version is 0.40.21 | gguf importé | 11998 | `runs/gpt-oss-20b/ollama-vulkan/20261205T164700` |
| gpt-oss-20b | lemonade-vulkan | ok | lemond version 2026.50.5 | gguf | 11997 | `runs/gpt-oss-20b/lemonade-vulkan/20261205T165352` |
| gpt-oss-20b | llamacpp-rocm | échec de la mesure | version: 1.1.1-dev (build 13024, commit 2ed8d0971) | gguf | 11974 | `runs/gpt-oss-20b/llamacpp-rocm/20261206T085804` |
| gpt-oss-20b | ollama-rocm | échec de la mesure | ollama version is 0.40.21 | gguf importé | 11991 | `runs/gpt-oss-20b/ollama-rocm/20261205T234704` |
| qwen3-coder-30b-a3b | llamacpp-vulkan | ok | version: 1.1.1-dev (build 13004, commit a105b1924) | gguf | 13319 | `runs/qwen3-coder-30b-a3b/llamacpp-vulkan/20261205T181540` |
| qwen3-coder-30b-a3b | ollama-vulkan | arrêté par le garde-fou (GTT 13926 Mio) | — | — | — | `runs/qwen3-coder-30b-a3b/ollama-vulkan/20261205T182555` |
| qwen3-coder-30b-a3b | lemonade-vulkan | ok | lemond version 2026.50.5 | gguf | 13298 | `runs/qwen3-coder-30b-a3b/lemonade-vulkan/20261205T183150` |
| qwen3-coder-30b-a3b | colibri-vulkan | arrêté par le garde-fou (GTT 13928 Mio) | — | — | — | `runs/qwen3-coder-30b-a3b/colibri-vulkan/20261205T185521` |
| qwen3-coder-30b-a3b | colibri-cpu | ok | colibri 2.3.0 | gguf | 411 | `runs/qwen3-coder-30b-a3b/colibri-cpu/20261205T183843` |
| qwen3.6-35b-a3b | llamacpp-vulkan | ok | version: 1.1.1-dev (build 13004, commit a105b1924) | gguf | 12844 | `runs/qwen3.6-35b-a3b/llamacpp-vulkan/20261205T191145` |
| qwen3.6-35b-a3b | ollama-vulkan | arrêté par le garde-fou (GTT 14006 Mio) | — | — | — | `runs/qwen3.6-35b-a3b/ollama-vulkan/20261205T222227` |
| qwen3.6-35b-a3b | lemonade-vulkan | ok | lemond version 2026.50.5 | gguf | 12807 | `runs/qwen3.6-35b-a3b/lemonade-vulkan/20261205T202320` |
| qwen3.6-35b-a3b | colibri-vulkan | échec de la mesure | colibri 2.3.0 | gguf | 14519 | `runs/qwen3.6-35b-a3b/colibri-vulkan/20261205T222626` |
| qwen3.6-35b-a3b | colibri-cpu | ok | colibri 2.3.0 | gguf | 368 | `runs/qwen3.6-35b-a3b/colibri-cpu/20261205T203147` |
| qwen4-35b-a3b | llamacpp-vulkan | ok | version: 1.1.1-dev (build 13004, commit a105b1924) | gguf | 12677 | `runs/qwen4-35b-a3b/llamacpp-vulkan/20261205T211835` |
| qwen4-35b-a3b | lemonade-vulkan | ok | lemond version 2026.50.5 | gguf | 13008 | `runs/qwen4-35b-a3b/lemonade-vulkan/20261205T220523` |
