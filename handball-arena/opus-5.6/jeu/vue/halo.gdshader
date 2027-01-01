shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Halo d'une lampe, toujours face à la caméra. Il ne fait qu'ajouter de la lumière.
#include "res://vue/exposition.gdshaderinc"
uniform float force = 0.10;
uniform vec3 teinte = vec3(1.0, 0.98, 0.94);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	// le fondu est dans la couleur : le moteur de la version navigateur ignore ici l'opacité, chaque halo y devenait un rectangle gris
	ALBEDO = teinte * force * EXPOSITION * pow(max(1.0 - length(UV - 0.5) * 2.0, 0.0), 2.6);
}
