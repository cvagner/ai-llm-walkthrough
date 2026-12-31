# AI walkthrough : LLM & intégration

Cette page fournit quelques informations sur la **découverte d'outils en lien avec l'intelligence artificielle**, sur le volet utilisation et intégration de **Large Language Models** (LLMs).

Un LLM est un modèle d'apprentissage profond entraîné sur un gros volume de données capable de comprendre et générer des informations en langage avancé : langage naturel, traduction de texte, résolution de problèmes, etc.

## Handball Arena

### Claude code et modèle Opus 5.6, moteur Godot

Reprise de la version Fable 5.2 avec le moteur de jeu [Godot](https://godotengine.org) : personnages détaillés, duels, commandes tactiles sur téléphone, et deux joueurs, sur le même écran ou **en ligne**, chacun sur son appareil.

Cf. [handball-arena/opus-5.6/README.md](handball-arena/opus-5.6/README.md)

* [Jouer ici !](https://cvagner.github.io/ai-llm-walkthrough/handball-arena/opus-5.6/) (ordinateur ou téléphone, environ 45 Mo à charger)

![Handball Arena](handball-arena/opus-5.6/handball-arena.gif)

### Claude code et modèle Fable 5.2, méthode `Abyssal Garden`

Méthode d'[Abyssal Garden](https://github.com/Noniv/abyssal-garden) : un cahier des charges structuré, des contraintes dures, et des critiques indépendants qui ne voient que les rendus et les références.

Cf. [handball-arena/fable-5.2/README.md](handball-arena/fable-5.2/README.md)

* [Jouer ici !](https://raw.githack.com/cvagner/ai-llm-walkthrough/main/handball-arena/fable-5.2/index.html)

![Handball Arena](handball-arena/fable-5.2/handball-arena.gif)

### Opencode et modèle [Ox Alpha](https://oxalpha.com/)

Cf. [handball-arena/glm-5.3-flash/README.md](handball-arena/glm-5.3-flash/README.md)

* [Jouer ici !](https://raw.githack.com/cvagner/ai-llm-walkthrough/main/handball-arena/glm-5.3-flash/index.html)

![Handball Arena](handball-arena/glm-5.3-flash/handball-arena.gif)

## Banc LLM auto-hébergés sur un portable (Ryzen 7 7840U, Radeon 780M)

Quel moteur (llama.cpp, Ollama, Lemonade, Colibri) et quel modèle MoE (gpt-oss-20b, Gemma 4, Qwen3-Coder, Qwen3.6, Qwen4) choisir pour développer sur un GPU intégré, entièrement sous Docker : vitesse mesurée, test de dev noté automatiquement et scores publiés.

Cf. [run-model-perf/README.md](run-model-perf/README.md)

## Open WebUI et Ollama (`docker` et intégration)

Cf. [openwebui-with-ollama-in-docker/README.md](openwebui-with-ollama-in-docker/README.md)

**Interface utilisateur d'Open WebUI :**
* ![Open WebUI Chat](openwebui-with-ollama-in-docker/openwebui_chat.png)

**Exemple de développement (intégration) :**
* ![LangChain Chat](openwebui-with-ollama-in-docker/langchain_chat.png)

## Chat local avec PostgreSQL/PostGIS (Open WebUI, Ollama et MCP)

Discuter en langage naturel avec une base PostGIS : le modèle local interroge la base par le serveur MCP [postgres-mcp](https://github.com/crystaldba/postgres-mcp), exposé à Open WebUI par [mcpo](https://github.com/open-webui/mcpo). Tout est configuré par `docker compose up -d`, sans clic.

Cf. [local-chat-with-postgres/README.md](local-chat-with-postgres/README.md)

## Langchain et LMStudio (intégration)

Cf. [langchain-with-lmstudio/README.md](langchain-with-lmstudio/README.md)

**Interface utilisateur de LMStudio :**
* ![Open WebUI Chat](langchain-with-lmstudio/lmstudio.png)

**Exemple de développement (intégration) :**

* ![LangChain Chat](langchain-with-lmstudio/langchain_chat.png)
