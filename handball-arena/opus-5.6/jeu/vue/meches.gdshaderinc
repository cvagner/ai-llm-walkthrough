uniform sampler2D couleur : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec4 c = texture(couleur, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL); // l'envers d'une mèche reçoit la même lumière que l'endroit
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
}
