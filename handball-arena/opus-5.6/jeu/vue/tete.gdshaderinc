// Tête : peau légèrement brillante, cheveux plus mats.
uniform sampler2D couleur : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 cheveux : source_color = vec3(1.0);

void fragment() {
	vec3 c = texture(couleur, UV).rgb;
	float som = 1.0 - smoothstep(0.02, 0.07, dot(c, vec3(0.299, 0.587, 0.114)));
	ALBEDO = mix(c, c * cheveux, som);
	NORMAL_MAP = texture(relief, UV).xyz;
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = mix(0.50, 0.72, som);
	SPECULAR = mix(0.42, 0.25, som);
	RIM = 0.2;
	if (UV.y > 0.62 && UV.x < (UV.y > 0.8 ? 0.2 : 0.14)) { // dents, langue et palais, à la même place sur les dix têtes : la bouche ouverte reste dans l'ombre
		ALBEDO *= 0.7; SPECULAR = 0.08; RIM = 0.0;
	}
	RIM_TINT = 0.5;
}
