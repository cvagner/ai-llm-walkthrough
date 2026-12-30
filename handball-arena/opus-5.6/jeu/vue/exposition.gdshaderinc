// Matériaux sans éclairage du moteur : la version navigateur règle son exposition à 0,76 au lieu de 1,05 (Salle._lumiere), il faut la compenser ici.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
const float EXPOSITION = 1.46;
#else
const float EXPOSITION = 1.0;
#endif
