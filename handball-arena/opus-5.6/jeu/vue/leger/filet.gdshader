shader_type spatial;
// Filet, image « Très légère » : mêmes mailles que vue/filet.gdshader.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://vue/leger/lumiere.gdshaderinc"
uniform vec2 taille = vec2(3.0, 2.0);
uniform float maille = 0.10;
uniform float choc = 0.0;
uniform vec2 impact = vec2(0.5);

varying flat vec3 devant;
varying flat vec3 derriere;

void vertex() {
	float r = length((UV - impact) * taille);
	VERTEX += NORMAL * choc * 0.35 * exp(-r * r * 2.2);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	devant = eclairer(n); derriere = eclairer(-n);
}

void fragment() {
	vec2 g = UV * taille / maille;
	vec2 w = fwidth(g);
	vec2 f = 1.0 - smoothstep(vec2(0.035), vec2(0.035) + w, 0.5 - abs(fract(g) - 0.5));
	ALBEDO = 0.92 * (FRONT_FACING ? devant : derriere);
	ALPHA = mix(max(f.x, f.y), 0.16, clamp(max(w.x, w.y) * 1.6 - 0.35, 0.0, 1.0)) * 0.85;
}
