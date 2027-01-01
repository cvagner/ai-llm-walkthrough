// Corps d'un joueur : peau (teintée selon la tête) sous la tenue de l'équipe, et numéro posé dans le dos et sur la poitrine.
#define FILTRE filter_linear_mipmap_anisotropic
#include "res://vue/tissu.gdshaderinc"
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 teinte = vec3(1.0);
uniform float doux = 0.0; // joueuses : part du relief de la peau effacée, il vient des joueurs
void fragment() {
	vec4 t = texture(tissu, UV);
	vec4 h = habit(UV, COLOR, t);
	h.rgb = numeroter(UV, h.rgb, 1.6);
	ALBEDO = mix(min(chaussure(UV, COLOR, t.rgb) * mix(vec3(1.0), teinte, COLOR.a), vec3(1.0)), h.rgb, h.a);
	float plat = COLOR.a < 0.75 ? COLOR.g * COLOR.a * 2.0 : doux * (1.0 - h.a) * (1.0 - smoothstep(0.62, 0.66, UV.y));
	NORMAL_MAP = mix(texture(relief, UV).xyz, vec3(0.5, 0.5, 1.0), plat);
	NORMAL_MAP_DEPTH = mix(0.8, 1.25, h.a);
	ROUGHNESS = mix(0.52, 0.86, h.a);
	SPECULAR = mix(0.42, 0.22, h.a);
	RIM = 0.25;
	RIM_TINT = 0.6;
}
