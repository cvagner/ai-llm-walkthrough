shader_type sky;
// Plafond de la salle : jamais affiché, il ne sert qu'aux reflets et à la lumière d'ambiance.
void sky() {
	vec3 c = mix(vec3(0.030, 0.038, 0.055), vec3(0.055, 0.065, 0.085), smoothstep(-0.3, 0.2, EYEDIR.y));
	if (EYEDIR.y > 0.04) {
		vec2 h = EYEDIR.xz / EYEDIR.y; // rampes d'éclairage au-dessus du terrain
		vec2 r = vec2(abs(fract(h.x * 1.4) - 0.5), abs(abs(h.y) - 0.75));
		float k = (1.0 - smoothstep(0.26, 0.34, r.x)) * (1.0 - smoothstep(0.05, 0.11, r.y)) * (1.0 - smoothstep(1.4, 2.4, abs(h.x)));
		c += vec3(9.0, 9.4, 10.0) * k;
		c += vec3(0.30, 0.33, 0.38) * smoothstep(0.1, 0.8, EYEDIR.y);
	} else if (EYEDIR.y < -0.02) {
		c = vec3(0.10, 0.17, 0.26);
	}
	COLOR = c;
}
