shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_always, cull_disabled;
#include "res://vue/leger/meches.gdshaderinc"
#include "res://vue/leger/foule.gdshaderinc"
uniform vec4 perso = vec4(0.0);

void vertex() {
	animer(VERTEX, CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3, perso, UV2.x);
	lumiere = eclairer(normalize(mat3(MODEL_MATRIX) * NORMAL));
}
