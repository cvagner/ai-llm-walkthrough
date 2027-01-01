shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_always;
// Spectateurs, image « Très légère » : même lumière et mêmes couleurs que vue/public.gdshader, presque tout calculé par sommet.
#include "res://vue/leger/foule.gdshaderinc"
#include "res://vue/exposition.gdshaderinc"
uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;
uniform float eclairage = 0.56;
uniform float penombre = 0.60;
varying vec3 lumiere;
varying vec4 teinte; // couleur du vêtement, et sa part à cet endroit du corps

void vertex() {
	animer(VERTEX, CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3, INSTANCE_CUSTOM, UV2.x);
	float haut = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	lumiere = vec3(0.78, 0.86, 1.0) * 0.38 + vec3(1.0, 0.97, 0.92) * (1.15 * max(dot(n, vec3(0.191, 0.914, 0.359)), 0.0) + 0.55 * max(dot(n, vec3(-0.265, 0.848, -0.459)), 0.0));
	lumiere *= mix(1.0, penombre, smoothstep(1.2, 7.5, haut)) * EXPOSITION * eclairage * mix(0.62, 1.0, smoothstep(0.15, 0.75, UV2.x));
	teinte = vec4(COLOR.rgb * UV2.y, COLOR.a * smoothstep(0.3, 0.9, UV2.y * 0.25 + step(0.4, UV2.y) * 0.75));
}

void fragment() {
	vec4 c = texture(planche, UV);
	if (c.a < 0.4) {
		discard;
	}
	ALBEDO = lumiere * mix(c.rgb, teinte.rgb * dot(c.rgb, vec3(0.3, 0.59, 0.11)), teinte.a);
	ALPHA = 1.0;
}
