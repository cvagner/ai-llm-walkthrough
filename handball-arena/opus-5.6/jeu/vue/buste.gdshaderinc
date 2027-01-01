// Poitrine des joueuses : le maillage porte la plus menue, chacune y ajoute sa part (« poitrine » dans joueuses.json). Un seul maillage, et l'ombre suit.
// UV2.y, sur trois octets : part du volume, puis pente ajoutée à la normale selon la tangente et la binormale (outils/fabrique/14_coupes.py).
uniform float buste = 0.0; // 0 : maillage tel quel ; 1 : la plus forte
const float BUSTE_MAX = 0.018; // en mètres

vec3 octets(float c) {
	c = floor(c + 0.5);
	return vec3(mod(c, 256.0), mod(floor(c / 256.0), 256.0), floor(c / 65536.0));
}

// devant : direction de la poussée, dans le repère de la surface, pour suivre le squelette.
void gonfler(inout vec3 v, inout vec3 n, vec3 t, vec3 b, vec2 code) {
	vec3 k = octets(code.y);
	if (buste > 0.0 && k.x > 0.0) {
		vec2 d = (octets(code.x).xy - 128.0) / 127.0;
		v += (t * d.x + b * d.y + n * sqrt(max(1.0 - dot(d, d), 0.0))) * (k.x / 255.0 * BUSTE_MAX * buste);
		n = normalize(n + (t * (k.y - 128.0) + b * (k.z - 128.0)) * (0.7 / 127.0 * buste));
	}
}

// Sur le banc, la pose n'a pas de tangente à elle : le torse y reste de face, la poussée suit la surface sans s'écarter sur les côtés.
void gonfler_assise(inout vec3 v, inout vec3 n, vec3 t, vec3 b, float code) {
	vec3 k = octets(code);
	if (buste > 0.0 && k.x > 0.0) {
		v += normalize(vec3(0.0, n.y, n.z)) * (k.x / 255.0 * BUSTE_MAX * buste);
		n = normalize(n + (t * (k.y - 128.0) + b * (k.z - 128.0)) * (0.7 / 127.0 * buste));
	}
}
