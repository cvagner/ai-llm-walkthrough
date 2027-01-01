// Corps d'un joueur, image « Très légère » : mêmes peintures et même numéro que vue/tenue.gdshaderinc, sans relief ni reflet.
#include "res://vue/leger/lumiere.gdshaderinc"
uniform sampler2D tenue : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D peau : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D chiffres : filter_linear_mipmap, repeat_disable;
uniform vec3 teinte = vec3(1.0);
uniform vec3 encre : source_color = vec3(0.0);
uniform int numero = 0;
uniform vec3 dos_x;
uniform vec3 dos_y;
uniform vec3 torse_x;
uniform vec3 torse_y;
varying vec3 lumiere;

float nombre(vec2 q, float niv) { // q : 0 à 1 sur la largeur de deux chiffres
	float x = numero < 10 ? q.x * 2.0 - 0.5 : q.x * 2.0;
	if (x <= 0.0 || x >= (numero < 10 ? 1.0 : 2.0) || q.y <= 0.0 || q.y >= 1.0) {
		return 0.0;
	}
	int c = numero < 10 || x >= 1.0 ? numero % 10 : (numero / 10) % 10;
	vec2 cel = vec2(float(c % 5), float(c / 5));
	return textureLod(chiffres, (cel + clamp(vec2(fract(x), q.y), vec2(0.02), vec2(0.98))) / vec2(5.0, 2.0), niv).r;
}

void fragment() {
	vec4 t = texture(tenue, UV);
	vec3 s = texture(peau, UV).rgb;
	vec3 c = t.rgb;
	float px = max(length(dFdx(UV)), length(dFdy(UV))) * 1.1; // un peu plus net qu'en image normale : l'écran agrandit déjà
	if (UV.x > 0.37 && UV.x < 0.63 && numero > 0) {
		vec3 h = vec3(UV, 1.0);
		if (UV.y < 0.44) {
			c = mix(c, encre, nombre(vec2(-dot(dos_x, h) / 0.25 + 0.5, 0.5 - (dot(dos_y, h) - 1.235) / 0.25), log2(max(px / 0.25 * 512.0, 1.0))));
		} else if (UV.y > 0.50) {
			c = mix(c, encre, nombre(vec2(dot(torse_x, h) / 0.12 + 0.5, 0.5 - (dot(torse_y, h) - 1.115) / 0.12), log2(max(px / 0.12 * 512.0, 1.0))));
		}
	}
	ALBEDO = lumiere * mix(min(s * teinte, vec3(1.0)) * TEINT, c, t.a);
	ALPHA = 1.0;
}
