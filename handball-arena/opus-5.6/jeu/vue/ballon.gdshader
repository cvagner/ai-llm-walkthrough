shader_type spatial;
// Ballon de 32 panneaux : 12 pentagones autour des sommets d'un icosaèdre, coutures en creux. Le motif rend la rotation lisible.
varying vec3 n;

void vertex() {
	n = normalize(VERTEX);
}

void fragment() {
	const float g = 1.618034;
	vec3 s[6] = {vec3(0.0, 1.0, g), vec3(0.0, 1.0, -g), vec3(1.0, g, 0.0), vec3(1.0, -g, 0.0), vec3(g, 0.0, 1.0), vec3(g, 0.0, -1.0)};
	vec3 v = normalize(n);
	float a = 0.0, b = 0.0;
	int k = 0;
	for (int i = 0; i < 6; i++) {
		float d = abs(dot(v, normalize(s[i])));
		if (d > a) { b = a; a = d; k = i; } else if (d > b) { b = d; }
	}
	float penta = smoothstep(0.932, 0.938, a);
	float couture = 1.0 - smoothstep(0.0, 0.010, min(abs(a - 0.935), max(abs(a - b), step(0.935, a))));
	vec3 c = mix(vec3(0.95, 0.80, 0.16), k < 3 ? vec3(0.05, 0.16, 0.48) : vec3(0.05, 0.42, 0.55), penta);
	ALBEDO = mix(c, c * 0.35, couture * 0.8);
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
}
