// Image « Très légère » : la lumière de la salle calculée par sommet, sans lampe du moteur ni ombre projetée. Mêmes lampes et même plafond que Salle._lumiere.
// Chaque matériau écrit ALPHA = 1.0 avec depth_draw_always : le moteur le dessine alors une seule fois. Dans un navigateur, il dessine sinon deux fois tout ce qui est opaque (passe de profondeur).
// Valeurs ajustées sur l'image légère, à la caméra du match.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
const vec3 FORCES = vec3(0.76, 0.45, 0.60); // rampe principale, rampe croisée, appoint
const float PLAFOND = 1.20;
const vec3 AU_SOL = vec3(1.36, 1.40, 1.44); // lumière reçue par le terrain
#else
const vec3 FORCES = vec3(0.60, 0.36, 0.45); // exposition 1,05 au lieu de 0,76
const float PLAFOND = 0.85;
const vec3 AU_SOL = vec3(0.98, 1.01, 1.04);
#endif
const vec3 TEINT = vec3(0.94, 0.83, 0.75); // la peau perd avec ses reflets un peu de chaleur

vec3 eclairer(vec3 n) { // n : normale dans la salle
	vec3 l = max(vec3(dot(n, vec3(0.203, 0.866, 0.457)), dot(n, vec3(-0.181, 0.848, -0.498)), dot(n, vec3(0.0, 0.375, 0.927))), 0.0);
	vec3 ciel = vec3(0.28, 0.335, 0.41) + n.y * vec3(0.295, 0.285, 0.285) + n.y * n.y * vec3(0.115, 0.12, 0.13); // ciel.gdshader, intégré sur la demi-sphère
	return dot(l, FORCES) * vec3(1.0, 0.985, 0.96) + ciel * PLAFOND;
}
