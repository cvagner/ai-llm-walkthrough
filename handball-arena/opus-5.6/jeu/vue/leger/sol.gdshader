shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_always;
// Terrain, image « Très légère » : mêmes lignes et mêmes inscriptions que vue/sol.gdshader. Le satiné ne garde que les panneaux et la lampe la plus proche ;
// l'ombre des corps vient des taches posées sous les joueurs (jeu.gd), au lieu de seize joueurs examinés pour chaque pixel.
#include "res://vue/leger/lumiere.gdshaderinc"
#include "res://vue/exposition.gdshaderinc"
uniform vec3 c_jeu : source_color = vec3(0.10, 0.335, 0.56);
uniform vec3 c_zone : source_color = vec3(0.84, 0.66, 0.34);
uniform vec3 c_bord : source_color = vec3(0.035, 0.07, 0.15);
uniform sampler2D marques : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D bandeau : source_color, filter_linear_mipmap, repeat_enable;
varying vec2 p;
varying vec3 vers; // du sol vers la caméra
varying vec3 lumiere;

vec3 panneau(float u, float y, float flou) {
	float h = smoothstep(-flou, flou, y) * (1.0 - smoothstep(0.9 - flou, 0.9 + flou, y));
	return textureLod(bandeau, vec2(u, clamp(1.0 - y / 0.9, 0.1, 0.9)), 4.6 + 5.0 * flou).rgb * h;
}

vec3 reflet(vec3 r) {
	vec3 c = vec3(0.05, 0.055, 0.07) * smoothstep(0.02, 0.10, r.y) * (1.0 - smoothstep(0.25, 0.6, r.y));
	float cote = r.x < 0.0 ? -1.0 : 1.0;
	float t = (cote * 23.4 - p.x) / (r.x + cote * 1e-4);
	float z = p.y + r.z * t;
	c += panneau(cote * z / 12.0, r.y * t, 0.07 + 0.06 * t) * (1.0 - smoothstep(11.5, 12.5, abs(z)));
	if (r.z < 0.0) {
		t = (-13.0 - p.y) / r.z;
		float x = p.x + r.x * t;
		c += panneau(x / 44.0 * 3.0, r.y * t, 0.07 + 0.06 * t) * (1.0 - smoothstep(21.5, 22.5, abs(x)));
	}
	t = 13.6 / max(r.y, 0.02);
	vec2 h = p + r.xz * t;
	vec2 a = normalize(r.xz + vec2(1e-5));
	float large = 0.045 * t + 0.35;
	vec2 e = h - vec2(-21.0 + 7.0 * clamp(round((h.x + 21.0) / 7.0), 0.0, 6.0), h.y < 0.0 ? -9.5 : 9.5);
	vec2 g = vec2(dot(e, a) / (1.0 + 1.6 / max(r.y, 0.12)), e.x * a.y - e.y * a.x) / large;
	return c + vec3(0.6, 0.59, 0.57) * exp(-0.5 * dot(g, g)) * smoothstep(0.06, 0.42, r.y);
}

void vertex() {
	p = VERTEX.xz;
	vers = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lumiere = AU_SOL;
}

float bande(float d, float a, float b, float e) {
	return smoothstep(a - e, a + e, d) * (1.0 - smoothstep(b - e, b + e, d));
}

void fragment() {
	vec2 q = abs(p);
	float e = max(length(fwidth(p)) * 0.6, 0.0008);
	float u = 20.0 - q.x;
	float dz = max(q.y - 1.5, 0.0);
	float d = length(vec2(u, dz));
	float dedans = (1.0 - smoothstep(20.0 - e, 20.0 + e, q.x)) * (1.0 - smoothstep(10.0 - e, 10.0 + e, q.y));
	float zone = dedans * (1.0 - smoothstep(6.0 - e, 6.0 + e, d));
	float l = bande(q.y, 9.95, 10.0, e) * (1.0 - step(20.0, q.x));
	l = max(l, bande(q.x, q.y < 1.5 ? 19.92 : 19.95, 20.0, e) * (1.0 - step(10.0, q.y)));
	if (u > -0.1 && u < 9.2) { // le reste des lignes est devant un but
		float s = q.y < 1.5 ? q.y : 1.5 + 9.0 * atan(dz, max(u, 0.001));
		float tiret = smoothstep(0.5 - e / 0.3, 0.5 + e / 0.3, abs(fract((s + 0.075) / 0.30) - 0.5) + 0.25);
		l = max(l, bande(d, 5.95, 6.0, e) * step(0.0, u));
		l = max(l, bande(d, 8.95, 9.0, e) * mix(0.5, tiret, clamp(1.0 - e * 9.0, 0.0, 1.0)) * step(0.0, u) * (1.0 - step(10.0, q.y)));
		l = max(l, bande(u, 6.95, 7.0, e) * (1.0 - smoothstep(0.5 - e, 0.5 + e, q.y)));
		l = max(l, bande(u, 3.95, 4.0, e) * (1.0 - smoothstep(0.075 - e, 0.075 + e, q.y)));
	}
	l = max(l, bande(q.x, -0.025, 0.025, e) * dedans);
	l = max(l, bande(q.x, 4.475, 4.525, e) * bande(-p.y, 9.85, 10.15, e));
	vec3 c = mix(c_bord, mix(c_jeu, c_zone, zone), dedans);
	vec2 t = p;
	vec2 k = vec2(0.0);
	float ici = step(max(q.x, q.y), 2.05);
	if (ici > 0.5) {
		k = vec2(p.x / 8.4 + 0.25, p.y / 4.2 + 0.5);
	} else {
		float s2 = sign(p.y);
		t = vec2(p.x - 7.2 * sign(p.x), p.y - 5.6 * s2) / vec2(4.4, 2.2);
		ici = step(max(abs(t.x), abs(t.y)), 0.46);
		k = vec2(0.75 + t.x * 0.5, (p.x * s2 < 0.0 ? 0.25 : 0.75) + t.y * 0.5);
	}
	vec4 m = textureLod(marques, k, log2(max(e * 220.0, 1.0)) - 0.5);
	c = mix(mix(c, m.rgb, m.a * ici), vec3(0.93), l);
	vec3 v = normalize(vers);
	float fr = 0.05 + 0.42 * pow(1.0 - clamp(v.y, 0.0, 1.0), 3.5);
	vec2 bord = smoothstep(vec2(24.0, 14.0), vec2(8.0, 3.0), q);
	ALBEDO = lumiere * c * mix(0.80, 1.0, bord.x * bord.y) + EXPOSITION * reflet(vec3(-v.x, max(v.y, 0.03), -v.z)) * fr;
	ALPHA = 1.0;
}
