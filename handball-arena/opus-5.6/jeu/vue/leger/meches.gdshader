shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_always, cull_disabled;
#include "res://vue/leger/meches.gdshaderinc"

void vertex() {
	lumiere = eclairer(normalize(mat3(MODEL_MATRIX) * NORMAL));
}
