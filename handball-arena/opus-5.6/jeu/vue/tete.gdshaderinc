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
	RIM_TINT = 0.5;
}
