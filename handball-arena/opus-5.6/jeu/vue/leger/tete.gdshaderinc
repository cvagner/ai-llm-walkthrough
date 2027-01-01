#include "res://vue/leger/lumiere.gdshaderinc"
uniform sampler2D couleur : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 lumiere;

void fragment() {
	ALBEDO = lumiere * texture(couleur, UV).rgb * TEINT;
	ALPHA = 1.0;
}
