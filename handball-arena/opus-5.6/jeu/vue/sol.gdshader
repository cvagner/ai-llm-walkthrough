shader_type spatial;
// Terrain aux cotes de la règle 1. Les lignes sont calculées, pas dessinées : elles restent nettes à toute distance.
// Toutes les lignes ont 5 cm et appartiennent à la surface qu'elles délimitent ; 8 cm entre les montants.
#include "res://vue/exposition.gdshaderinc"
uniform vec3 c_jeu : source_color = vec3(0.10, 0.335, 0.56);
uniform vec3 c_zone : source_color = vec3(0.84, 0.66, 0.34);
uniform vec3 c_bord : source_color = vec3(0.035, 0.07, 0.15);
uniform sampler2D marques : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D bandeau : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grains : filter_linear_mipmap_anisotropic, repeat_enable; // bruit fin, 4 m de côté ; ses réductions l'effacent au loin, sans scintiller
uniform float grain_sol = 0.05;  // relief du revêtement : 0 pour un sol parfaitement lisse
const vec3 GRADINS = vec3(0.05, 0.055, 0.07); // lueur des tribunes dans le reflet
uniform vec4 gens[16];           // x, hauteur des pieds, z, taille (0 : absent)
uniform vec3 maillots[16] : source_color;
uniform vec3 shorts[16] : source_color;
varying vec2 p;

float grain(vec2 q) { // bruit lisse
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(12.99, 78.23)), dot(i + vec2(1.0, 0.0), vec2(12.99, 78.23)), dot(i + vec2(0.0, 1.0), vec2(12.99, 78.23)), dot(i + vec2(1.0), vec2(12.99, 78.23)))) * 43758.55);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

vec3 panneau(float u, float y, float flou) { // panneau lumineux flou : u en répétitions de l'image, y de 0 à 0,9 m
	float h = smoothstep(-flou, flou, y) * (1.0 - smoothstep(0.9 - flou, 0.9 + flou, y));
	return textureLod(bandeau, vec2(u, clamp(1.0 - y / 0.9, 0.1, 0.9)), 4.6 + 5.0 * flou).rgb * h;
}

// Ce que voit le sol satiné dans la direction r : gradins, panneaux, lampes et joueurs. Tout est calculé, rien n'est rendu deux fois.
vec3 reflet(vec3 r, out float ombre) {
	vec3 c = GRADINS * smoothstep(0.02, 0.10, r.y) * (1.0 - smoothstep(0.25, 0.6, r.y));
	float t = r.x == 0.0 ? 99.0 : (sign(r.x) * 23.4 - p.x) / r.x; // derrière les buts
	float z = p.y + r.z * t;
	c += panneau(sign(r.x) * z / 12.0, r.y * t, 0.07 + 0.06 * t) * (1.0 - smoothstep(11.5, 12.5, abs(z)));
	if (r.z < 0.0) { // côté bancs
		t = (-13.0 - p.y) / r.z;
		float x = p.x + r.x * t;
		c += panneau(x / 44.0 * 3.0, r.y * t, 0.07 + 0.06 * t) * (1.0 - smoothstep(21.5, 22.5, abs(x)));
	}
	t = 13.6 / max(r.y, 0.02);
	vec2 h = p + r.xz * t; // point visé au plafond
	vec2 a = normalize(r.xz + vec2(1e-5));
	float large = 0.045 * t + 0.35;
	float longue = large * (1.0 + 1.6 / max(r.y, 0.12));
	float s = 0.0;
	float k0 = clamp(round((h.x + 21.0) / 7.0), 2.0, 4.0);
	for (int i = -2; i < 3; i++) {
		for (int j = -1; j < 2; j += 2) {
			vec2 e = h - vec2(-21.0 + 7.0 * (k0 + float(i)), 9.5 * float(j));
			vec2 g = vec2(dot(e, a) / longue, (e.x * a.y - e.y * a.x) / large);
			s += exp(-0.5 * dot(g, g));
		}
	}
	c += vec3(1.0, 0.985, 0.95) * s * smoothstep(0.06, 0.42, r.y); // en vue rasante, ce sont les gradins qui se reflètent
	ombre = 1.0;
	for (int i = 0; i < 16; i++) {
		vec2 d = gens[i].xz - p;
		float d2 = dot(d, d);
		if (gens[i].w == 0.0 || d2 > 30.0) {
			continue;
		}
		ombre *= 1.0 - 0.50 * exp(-d2 * 4.0) * (1.0 - smoothstep(0.0, 0.9, gens[i].y)); // la lumière d'ambiance arrive moins sous un corps
		float l = max(length(r.xz), 1e-4);
		float av = dot(d, r.xz) / l; // distance au sol jusqu'au joueur, le long du reflet
		if (av < -0.25) {
			continue;
		}
		float ec = (d.x * r.z - d.y * r.x) / l;
		float y = (max(av, 0.0) * r.y / l - gens[i].y) / gens[i].w;
		float fl = 0.03 + 0.10 * max(av, 0.0);
		float k = smoothstep(-0.02 - fl, 0.02 + fl, y) * (1.0 - smoothstep(1.80 - fl, 1.86 + fl, y));
		float demi = mix(0.17, 0.25, smoothstep(0.7, 1.2, y)) * (1.0 - 0.45 * smoothstep(1.45, 1.6, y));
		k *= 1.0 - smoothstep(demi - fl * 0.6, demi + 0.05 + fl, abs(ec));
		vec3 cj = mix(vec3(0.75), vec3(0.42, 0.26, 0.19), smoothstep(0.06, 0.22, y));
		cj = mix(cj, shorts[i], smoothstep(0.48, 0.62, y));
		cj = mix(cj, maillots[i], smoothstep(0.92, 1.02, y));
		cj = mix(cj, vec3(0.38, 0.24, 0.18), smoothstep(1.46, 1.56, y));
		c = mix(c, cj * 0.85, k * 0.95 * exp(-0.9 * max(av, 0.0))); // net aux pieds, perdu dans le satiné plus loin
	}
	return c;
}

void vertex() {
	p = VERTEX.xz;
}

float bande(float d, float a, float b, float e) { // 1 entre a et b, bords adoucis sur la largeur d'un pixel
	return smoothstep(a - e, a + e, d) * (1.0 - smoothstep(b - e, b + e, d));
}

void fragment() {
	vec2 q = abs(p);
	float e = max(length(fwidth(p)) * 0.6, 0.0008);
	float u = 20.0 - q.x; // distance à la ligne de but
	float dz = max(q.y - 1.5, 0.0);
	float d = length(vec2(u, dz)); // distance au but : même forme que la ligne des 6 m
	float dedans = (1.0 - smoothstep(20.0 - e, 20.0 + e, q.x)) * (1.0 - smoothstep(10.0 - e, 10.0 + e, q.y));
	float zone = dedans * (1.0 - smoothstep(6.0 - e, 6.0 + e, d));
	float l = bande(q.y, 9.95, 10.0, e) * (1.0 - step(20.0, q.x));
	l = max(l, bande(q.x, q.y < 1.5 ? 19.92 : 19.95, 20.0, e) * (1.0 - step(10.0, q.y)));
	l = max(l, bande(d, 5.95, 6.0, e) * step(0.0, u));
	float s = q.y < 1.5 ? q.y : 1.5 + 9.0 * atan(dz, max(u, 0.001)); // abscisse le long de la ligne des 9 m
	float tiret = smoothstep(0.5 - e / 0.3, 0.5 + e / 0.3, abs(fract((s + 0.075) / 0.30) - 0.5) + 0.25);
	l = max(l, bande(d, 8.95, 9.0, e) * mix(0.5, tiret, clamp(1.0 - e * 9.0, 0.0, 1.0)) * step(0.0, u) * (1.0 - step(10.0, q.y)));
	l = max(l, bande(u, 6.95, 7.0, e) * (1.0 - smoothstep(0.5 - e, 0.5 + e, q.y)));
	l = max(l, bande(u, 3.95, 4.0, e) * (1.0 - smoothstep(0.075 - e, 0.075 + e, q.y)));
	l = max(l, bande(q.x, -0.025, 0.025, e) * dedans);
	l = max(l, bande(q.x, 4.475, 4.525, e) * bande(-p.y, 9.85, 10.15, e)); // lignes de changement, côté bancs
	vec3 c = mix(c_bord, mix(c_jeu, c_zone, zone), dedans);
	vec2 t = p; // rond central puis inscriptions : NORDIALE et KORVA, chacune des deux côtés
	vec2 k = vec2(0.0);
	float ici = step(max(q.x, q.y), 2.05);
	if (ici > 0.5) {
		k = vec2(p.x / 8.4 + 0.25, p.y / 4.2 + 0.5);
	} else {
		float s2 = sign(p.y);
		t = vec2(p.x - 7.2 * sign(p.x), p.y - 5.6 * s2) / vec2(4.4, 2.2); // 4,4 m de large, 2,2 m de haut
		ici = step(max(abs(t.x), abs(t.y)), 0.46);
		k = vec2(0.75 + t.x * 0.5, (p.x * s2 < 0.0 ? 0.25 : 0.75) + t.y * 0.5);
	}
	vec2 pas = ici > 0.5 && q.x < 2.1 && q.y < 2.1 ? vec2(1.0 / 8.4, 1.0 / 4.2) : vec2(0.5 / 4.4, 0.5 / 2.2); // dérivées continues, pour un filtrage anisotrope sans liseré
	vec4 m = textureGrad(marques, k, dFdx(p) * pas, dFdy(p) * pas);
	c = mix(c, m.rgb, m.a * ici);
	c *= 0.985 + 0.015 * step(0.5, fract(p.x / 4.0)); // lés de revêtement, à peine visibles
	ALBEDO = mix(c, vec3(0.93), l);
	ROUGHNESS = 0.75;
	SPECULAR = 0.10;
	// sol satiné
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float ombre;
	vec3 rf = reflet(normalize(vec3(-v.x, max(v.y, 0.03), -v.z)), ombre);
	float fr = 0.05 + 0.42 * pow(1.0 - clamp(v.y, 0.0, 1.0), 3.5);
	float usure = 0.82 + 0.26 * grain(p * 1.7) + 0.10 * grain(p * 9.0);
	vec2 bord = smoothstep(vec2(24.0, 14.0), vec2(8.0, 3.0), q); // un peu moins de lumière vers les angles
	ALBEDO *= mix(0.80, 1.0, bord.x * bord.y) * ombre * (0.985 + 0.03 * grain(p * 0.6));
	float relief = (texture(grains, p * 0.25).r - 0.5) * 1.5 + (texture(grains, p.yx * 0.043 + 0.37).r - 0.5) * 0.5; // grain du revêtement, puis nuances larges
	ALBEDO *= 1.0 + grain_sol * relief * 2.0;
	EMISSION = EXPOSITION * rf * fr * usure * mix(1.0, 0.8, l) * mix(1.0, ombre, 0.5) * (1.0 + grain_sol * relief * 5.0); // c'est surtout dans le satiné qu'il se voit
}
