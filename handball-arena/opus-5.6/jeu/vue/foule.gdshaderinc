// Public et bancs : cinq poses enregistrées dans chaque maillage (outils/fabrique/8_public.gd), mélangées ici, sans squelette.
global uniform float salle_temps;
global uniform vec4 salle_liesse; // debout Hérons, debout Atlas, applaudissements Hérons, applaudissements Atlas
global uniform float salle_cadence; // phase du tambour (0 à 1) quand la foule tape des mains en rythme, sinon -1

vec3 normale_tassee(float w) {
	vec2 p = vec2(floor(w) / 4095.0, fract(w) / 0.9995) * 2.0 - 1.0;
	vec3 n = vec3(p, 1.0 - abs(p.x) - abs(p.y));
	if (n.z < 0.0) {
		n.xy = (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
	}
	return normalize(n);
}

// p : phase propre, seuil de réaction (0 = part au quart de tour), camp (0 Hérons, 1 Atlas), profil (0 spectateur, 0.3 meneur du kop, 1 toujours debout)
void animer(inout vec3 v, inout vec3 n, vec4 ouvert, vec4 joint, vec4 leve, vec4 mi, vec4 p, float haut) {
	float fixe = step(0.6, p.w);
	float meneur = step(0.2, p.w) * (1.0 - fixe);
	float a1 = fract(p.x * 7.31 + p.y * 3.17); // quatre tirages propres à la personne
	float a2 = fract(p.x * 13.7 + p.y * 5.9);
	float a3 = fract(p.x * 23.1 + p.y * 11.3);
	float a4 = fract(p.x * 41.9 + p.y * 17.7);
	float t = salle_temps + p.x * 60.0;
	float debout = max(smoothstep(p.y * 0.8, p.y * 0.8 + 0.2, mix(salle_liesse.x, salle_liesse.y, p.z)), fixe);
	// salle_liesse.zw est la part du camp qui applaudit : chacun commence et s'arrête à son propre seuil, les meneurs les premiers
	float qa = mix(a1 * 0.86, a1 * 0.18, meneur);
	float tape = smoothstep(qa, qa + mix(0.14, 0.05, meneur), mix(salle_liesse.z, salle_liesse.w, p.z));
	// cadence propre (2,3 à 4,6 battements par seconde) qui flotte, frappe brève, force inégale, pauses
	float phi = t * mix(14.5, 29.0, a2) + 1.4 * sin(t * 0.9 + a3 * 6.3) + 0.8 * sin(t * 2.3 + a4 * 6.3);
	float frappe = pow(0.5 + 0.5 * sin(phi), 1.5);
	float force = mix(0.45, 1.0, a3) * smoothstep(-0.75, -0.35, sin(t * mix(0.5, 1.3, a4) + a2 * 6.3));
	float libre = mix(mix(0.55, 0.85, a4), frappe, force);
	// tambour : les meneurs le suivent à une cinquantaine de millisecondes près, chacun la sienne
	float temps_fort = fract(salle_cadence + (a2 - 0.5) * 0.22 + 0.05 * sin(t * 1.7) + 1.0);
	float rythme = 1.0 - mix(0.6, 1.0, a3) * smoothstep(0.0, mix(0.2, 0.4, a4), min(temps_fort, 1.0 - temps_fort) * 2.0);
	float mains = salle_cadence >= 0.0 && meneur > 0.5 ? rythme : libre;
	n = normalize(mix(n, mix(normale_tassee(ouvert.w), normale_tassee(joint.w), mains), tape));
	v = mix(v, mix(ouvert.xyz, joint.xyz, mains), tape);
	float balance = 0.5 + 0.5 * sin(t * mix(4.4, 8.6, a2) + 0.9 * sin(t * 1.1));
	if (fixe > 0.5) { // entraîneurs : gestes rares et lents
		balance = smoothstep(0.62, 0.86, 0.5 + 0.5 * sin(t * 0.55)) * (0.75 + 0.25 * sin(t * 6.0));
	}
	else {
		balance = mix(balance, 0.72 + 0.28 * balance, step(0.45, p.y)); // les moins expansifs gardent les poings devant eux
	}
	n = normalize(mix(n, mix(normale_tassee(leve.w), normale_tassee(mi.w), balance), debout));
	v = mix(v, mix(leve.xyz, mi.xyz, balance), debout);
	v.y += debout * (1.0 - fixe) * step(p.y, 0.4) * mix(0.06, 0.15, a4) * abs(sin(t * mix(4.3, 6.1, a3))); // les plus fervents sautent
	v.x += haut * 0.014 * sin(t * 0.83);
	v.z += haut * 0.020 * sin(t * 0.61 + 1.0);
}
