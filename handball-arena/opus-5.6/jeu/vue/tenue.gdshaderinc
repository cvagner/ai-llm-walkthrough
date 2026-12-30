// Corps d'un joueur : peau (teintée selon la tête) sous la tenue de l'équipe, et numéro posé dans le dos et sur la poitrine.
uniform sampler2D tenue : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D peau : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D chiffres : filter_linear_mipmap, repeat_disable;
uniform vec3 teinte = vec3(1.0);
uniform vec3 encre : source_color = vec3(0.0);
uniform int numero = 0;
// (x, hauteur) au repos = matrice * (u, v, 1)
uniform vec3 dos_x;
uniform vec3 dos_y;
uniform vec3 torse_x;
uniform vec3 torse_y;

float chiffre(int c, vec2 q, float niv) {
	vec2 cel = vec2(float(c % 5), float(c / 5));
	return textureLod(chiffres, (cel + clamp(q, vec2(0.02), vec2(0.98))) / vec2(5.0, 2.0), niv).r;
}

float nombre(vec2 q, float niv) { // q : 0 à 1 sur la largeur de deux chiffres
	if (q.x <= 0.0 || q.x >= 1.0 || q.y <= 0.0 || q.y >= 1.0) {
		return 0.0;
	}
	if (numero < 10) {
		float x = q.x * 2.0 - 0.5;
		return x > 0.0 && x < 1.0 ? chiffre(numero, vec2(x, q.y), niv) : 0.0;
	}
	float x = q.x * 2.0;
	return x < 1.0 ? chiffre((numero / 10) % 10, vec2(x, q.y), niv) : chiffre(numero % 10, vec2(x - 1.0, q.y), niv);
}

void fragment() {
	vec4 t = texture(tenue, UV);
	vec3 c = t.rgb;
	float n = 0.0;
	float px = max(length(dFdx(UV)), length(dFdy(UV))) * 1.6; // taille d'un pixel sur le maillot, en mètres
	if (numero > 0 && UV.x > 0.37 && UV.x < 0.63) {
		vec3 h = vec3(UV, 1.0);
		if (UV.y < 0.44) {
			vec2 p = vec2(dot(dos_x, h), dot(dos_y, h));
			n = nombre(vec2(-p.x / 0.25 + 0.5, 0.5 - (p.y - 1.235) / 0.25), log2(max(px / 0.25 * 512.0, 1.0)));
		} else if (UV.y > 0.50) {
			vec2 p = vec2(dot(torse_x, h), dot(torse_y, h));
			n = nombre(vec2(p.x / 0.12 + 0.5, 0.5 - (p.y - 1.115) / 0.12), log2(max(px / 0.12 * 512.0, 1.0)));
		}
	}
	c = mix(c, encre, n);
	ALBEDO = mix(min(texture(peau, UV).rgb * teinte, vec3(1.0)), c, t.a);
	NORMAL_MAP = texture(relief, UV).xyz;
	NORMAL_MAP_DEPTH = mix(0.8, 1.25, t.a);
	ROUGHNESS = mix(0.52, 0.86, t.a);
	SPECULAR = mix(0.42, 0.22, t.a);
	RIM = 0.25;
	RIM_TINT = 0.6;
}
