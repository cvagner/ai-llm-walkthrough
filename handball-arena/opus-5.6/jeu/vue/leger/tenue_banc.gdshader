shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_always;
#include "res://vue/leger/tenue.gdshaderinc"
#include "res://vue/leger/foule.gdshaderinc"
#include "res://vue/buste.gdshaderinc"
uniform vec4 perso = vec4(0.0);

void vertex() {
	animer(VERTEX, CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3, perso, UV2.x);
	gonfler_assise(VERTEX, NORMAL, TANGENT, BINORMAL, UV2.y);
	lumiere = eclairer(normalize(mat3(MODEL_MATRIX) * NORMAL));
}
