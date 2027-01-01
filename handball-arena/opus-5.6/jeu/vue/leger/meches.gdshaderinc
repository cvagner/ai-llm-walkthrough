#include "res://vue/leger/lumiere.gdshaderinc"
uniform sampler2D couleur : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 lumiere;

void fragment() {
	vec4 c = texture(couleur, UV);
	if (c.a < 0.35) {
		discard;
	}
	ALBEDO = lumiere * c.rgb;
	ALPHA = 1.0;
}
