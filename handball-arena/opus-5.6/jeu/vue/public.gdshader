shader_type spatial;
render_mode unshaded, shadows_disabled;
// Spectateurs : une planche commune, un vêtement teinté par personne (couleur d'instance, alpha = force), lumière tamisée des gradins.
#include "res://vue/foule.gdshaderinc"
#include "res://vue/exposition.gdshaderinc"
uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;
uniform float eclairage = 0.56;
uniform float penombre = 0.60; // part de lumière gardée en haut des gradins
varying vec2 corps; // hauteur, part de vêtement
varying vec3 lumiere;

void vertex() {
	corps = UV2;
	animer(VERTEX, NORMAL, CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3, INSTANCE_CUSTOM, UV2.x);
	float haut = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	// projecteurs de la salle, simplifiés et calculés par sommet : l'éclairage du moteur coûtait 3 ms par image pour trois mille personnes
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	lumiere = vec3(0.78, 0.86, 1.0) * 0.38 + vec3(1.0, 0.97, 0.92) * (1.15 * max(dot(n, vec3(0.191, 0.914, 0.359)), 0.0) + 0.55 * max(dot(n, vec3(-0.265, 0.848, -0.459)), 0.0));
	lumiere *= mix(1.0, penombre, smoothstep(1.2, 7.5, haut));
}

void fragment() {
	vec4 c = texture(planche, UV);
	if (c.a < 0.4) {
		discard;
	}
	float l = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	vec3 teint = COLOR.rgb * min(l * corps.y, 1.35);
	ALBEDO = EXPOSITION * lumiere * mix(c.rgb, teint, COLOR.a * smoothstep(0.3, 0.9, corps.y * 0.25 + step(0.4, corps.y) * 0.75)) * eclairage * mix(0.62, 1.0, smoothstep(0.15, 0.75, corps.x)); // les jambes sont dans l'ombre du rang de devant
}
