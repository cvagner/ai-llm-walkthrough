// Tenue teinte par le jeu : un dessin à deux masques, une palette (vue/tenues.gd), l'ombre des plis. Commun à l'image normale et à la « Très légère ».
// Couleur des sommets : part de maillot, de short, de chaussettes, puis 1 là où la peau peut se voir ; sur le short des joueuses, jusqu'à un demi : part d'aplat du relief.
#ifndef FILTRE
#define FILTRE filter_linear_mipmap
#endif
uniform sampler2D tissu : source_color, FILTRE, repeat_disable; // peau et chaussures, ou ombre des plis ; transparence : limite du tissu
uniform sampler2D motif : FILTRE, repeat_disable;               // rouge : seconde couleur ; vert : accent ; les deux : seconde foncée
uniform vec3 couleurs[7] : source_color;                        // base, seconde, accent, short, chaussettes, numéro, seconde foncée
uniform bool longue = false;                                    // gardiens : manches et jambes couvertes, le rouge dit jusqu'où
uniform sampler2D chiffres : filter_linear_mipmap, repeat_disable;
uniform int numero = 0;
// (x, hauteur) au repos = matrice * (u, v, 1)
uniform vec3 dos_x;
uniform vec3 dos_y;
uniform vec3 torse_x;
uniform vec3 torse_y;
// L'ombre des plis est rangée divisée par 1,3. Le moteur du navigateur calcule sur des couleurs non converties : le même facteur s'y écrit 1,123, sinon les tenues pâlissent.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
const float PLEIN = 1.123;
#else
const float PLEIN = 1.3;
#endif
const float PORTEE = 0.0117; // largeur des dégradés autour de chaque limite, en part de l'image

// Couleur de la tenue, et part de tissu (0 : peau ou chaussure).
vec4 habit(vec2 uv, vec4 zone, vec4 t) {
	float pente = max(PORTEE / max(max(length(dFdx(uv)), length(dFdy(uv))) * 1.3, 1e-5), 1.0); // limites nettes à toute distance
	vec2 m = clamp((texture(motif, uv).rg - 0.5) * pente + 0.5, 0.0, 1.0);
	float part = clamp((t.a - 0.5) * pente + 0.5, 0.0, 1.0);
	float membre = longue ? step(0.75, zone.a) : 0.0;
	part = mix(part, m.r, membre);
	m.r *= 1.0 - membre;
	vec3 c = couleurs[0] * zone.r + couleurs[3] * zone.g + couleurs[4] * zone.b;
	c = c * (1.0 - max(m.r, m.g)) + couleurs[1] * max(m.r - m.g, 0.0) + couleurs[2] * max(m.g - m.r, 0.0) + couleurs[6] * min(m.r, m.g);
	return vec4(mix(c * t.rgb * PLEIN, c, membre), part);
}

// Chaussures : leur texture, et un liseré de la couleur d'accent.
vec3 chaussure(vec2 uv, vec4 zone, vec3 c) {
	return mix(c, couleurs[2] * (0.35 + c), step(zone.r + zone.g + zone.b + zone.a, 0.01) * smoothstep(0.4, 0.6, texture(motif, uv).g));
}

float nombre(vec2 q, float niv) { // q : 0 à 1 sur la largeur de deux chiffres
	float x = numero < 10 ? q.x * 2.0 - 0.5 : q.x * 2.0;
	if (x <= 0.0 || x >= (numero < 10 ? 1.0 : 2.0) || q.y <= 0.0 || q.y >= 1.0) {
		return 0.0;
	}
	int c = numero < 10 || x >= 1.0 ? numero % 10 : (numero / 10) % 10;
	vec2 cel = vec2(float(c % 5), float(c / 5));
	return textureLod(chiffres, (cel + clamp(vec2(fract(x), q.y), vec2(0.02), vec2(0.98))) / vec2(5.0, 2.0), niv).r;
}

// Numéro dans le dos et sur la poitrine ; le dessin du maillot lui laisse la place (outils/fabrique/15_tenues.py).
vec3 numeroter(vec2 uv, vec3 c, float flou) {
	float px = max(length(dFdx(uv)), length(dFdy(uv))) * flou; // taille d'un pixel sur le maillot, en mètres
	if (numero == 0 || uv.x < 0.37 || uv.x > 0.63 || (uv.y > 0.44 && uv.y < 0.50)) {
		return c;
	}
	vec3 k = vec3(uv, 1.0);
	bool dos = uv.y < 0.47;
	vec2 q = dos ? vec2(-dot(dos_x, k), 1.235 - dot(dos_y, k)) / 0.25 + 0.5 : vec2(dot(torse_x, k), 1.115 - dot(torse_y, k)) / 0.12 + 0.5;
	float niv = log2(max(px / (dos ? 0.25 : 0.12) * 512.0, 1.0));
	return mix(c, couleurs[5], nombre(q, niv));
}
