shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_always;
#include "res://vue/leger/tenue.gdshaderinc"

void vertex() {
	lumiere = eclairer(normalize(mat3(MODEL_MATRIX) * NORMAL));
}
