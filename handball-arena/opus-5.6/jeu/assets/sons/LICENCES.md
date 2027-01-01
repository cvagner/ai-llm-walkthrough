# Sons : origine et licences

Quatre origines, à ne pas confondre : leurs conditions de réutilisation diffèrent.

## Calculés par `outils/fabrique/9_sons.py`

Aucun enregistrement : `rebond_*`, `main_*`, `tir_*`, `parade_*`, `poteau_*`, `filet_*`, `crissement_*`, `corne`, `tambours`.

## Enregistrements CC0 (domaine public, sans obligation)

| Fichiers du jeu | Source | Auteur |
|---|---|---|
| `sifflet_long`, `sifflet_court` | [218318 splicesound referee-whistle-blow-gymnasium](https://commons.wikimedia.org/wiki/File:218318_splicesound_referee-whistle-blow-gymnasium.wav) | SpliceSound |
| `applaudissements` | [Sound Effects - Applause after a concert](https://commons.wikimedia.org/wiki/File:Sound_Effects_-_Applause_after_a_concert.ogg) | Amada44 |

## Enregistrements CC BY-SA 3.0

Auteur : Beeld en Geluid, par Wikimedia Commons. Licence : [Creative Commons Attribution - Partage dans les mêmes conditions 3.0](https://creativecommons.org/licenses/by-sa/3.0). Modifications : extraits, filtrés, égalisés, mis en boucle ou en fondu. **Les fichiers ci-dessous restent sous CC BY-SA 3.0** : quiconque les redistribue doit citer l'auteur, indiquer les modifications et garder cette licence.

| Fichiers du jeu | Source |
|---|---|
| `but_0` | [Wielerstadion Amsterdam, algemene sfeer van een wielerwedstrijd](https://commons.wikimedia.org/wiki/File:Wielerstadion_Amsterdam,_algemene_sfeer_van_een_wielerwedstrijd_-_SoundCloud_-_Beeld_en_Geluid.ogg) |
| `but_1` | [Circuit Zandvoort, algemene sfeer van een wielerwedstrijd](https://commons.wikimedia.org/wiki/File:Circuit_Zandvoort,_algemene_sfeer_van_een_wielerwedstrijd_-_SoundCloud_-_Beeld_en_Geluid.ogg) |
| `pression`, `gronde`, `oh_*` | [Wielerstadion Amsterdam, afkeurende reacties bij een wielerwedstrijd](https://commons.wikimedia.org/wiki/File:Wielerstadion_Amsterdam,_afkeurende_reacties_bij_een_wielerwedstrijd_-_SoundCloud_-_Beeld_en_Geluid.ogg) |
| `murmure` | [Concertgebouw Amsterdam, applaus en geroezemoes](https://commons.wikimedia.org/wiki/File:Concertgebouw_Amsterdam,_applaus_en_geroezemoes_-_SoundCloud_-_Beeld_en_Geluid.ogg) |
| `bravo` | [Applaus en juichen in de Kleine Doelenzaal](https://commons.wikimedia.org/wiki/File:Applaus_en_juichen_in_de_Kleine_Doelenzaal_-_SoundCloud_-_Beeld_en_Geluid.ogg) |

## Voix de synthèse CC BY-SA 4.0

`cri_*` : annonces des enclenchements, dites par la voix de synthèse [Piper `fr_FR-upmc-medium`](https://huggingface.co/rhasspy/piper-voices/tree/main/fr/fr_FR/upmc/medium), locuteur Pierre pour les hommes (`cri_*`), Jessica pour les femmes (`cri_f_*`), puis transformées par `outils/fabrique/10_cris.py` (voix montée, serrée, écho de salle). Corpus : [UPMC Pierre](https://github.com/marytts/upmc-pierre-data) et [UPMC Jessica](https://github.com/marytts/upmc-jessica-data), enregistrés en 2013 par Pierre Chauvin et Jessica Durand à l'ISIR, Université Pierre et Marie Curie. Licence : [Creative Commons Attribution - Partage dans les mêmes conditions 4.0](https://creativecommons.org/licenses/by-sa/4.0). **Ces fichiers restent sous CC BY-SA 4.0**, aux mêmes conditions que ci-dessus. Le modèle part lui-même d'une voix anglaise apprise sur [Hi-Fi TTS](https://www.openslr.org/109/) (CC BY 4.0).
