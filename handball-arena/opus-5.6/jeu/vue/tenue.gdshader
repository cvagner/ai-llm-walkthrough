shader_type spatial;
#include "res://vue/tenue.gdshaderinc"
#include "res://vue/buste.gdshaderinc"

void vertex() {
	gonfler(VERTEX, NORMAL, TANGENT, BINORMAL, UV2);
}
