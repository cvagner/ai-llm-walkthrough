shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_always;
#include "res://vue/leger/tenue.gdshaderinc"
#include "res://vue/buste.gdshaderinc"

void vertex() {
	gonfler(VERTEX, NORMAL, TANGENT, BINORMAL, UV2);
	lumiere = eclairer(normalize(mat3(MODEL_MATRIX) * NORMAL));
}
