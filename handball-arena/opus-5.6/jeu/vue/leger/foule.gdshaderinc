// Public et bancs en image « Très légère » : les poses de vue/foule.gdshaderinc, avec quatre sinus au lieu d'une quinzaine et sans refaire les normales.
global uniform float salle_temps;
global uniform vec4 salle_liesse; // debout Hérons, debout Atlas, applaudissements Hérons, applaudissements Atlas

void animer(inout vec3 v, vec4 ouvert, vec4 joint, vec4 leve, vec4 mi, vec4 p, float haut) {
	float fixe = step(0.6, p.w);
	float a1 = fract(p.x * 7.31 + p.y * 3.17);
	float a2 = fract(p.x * 13.7 + p.y * 5.9);
	float t = salle_temps + p.x * 60.0;
	float debout = max(smoothstep(p.y * 0.8, p.y * 0.8 + 0.2, mix(salle_liesse.x, salle_liesse.y, p.z)), fixe);
	float tape = step(0.02 + a1 * 0.86, mix(salle_liesse.z, salle_liesse.w, p.z));
	v = mix(v, mix(ouvert.xyz, joint.xyz, 0.5 + 0.5 * sin(t * mix(14.5, 29.0, a2))), tape);
	v = mix(v, mix(leve.xyz, mi.xyz, (0.5 + 0.5 * sin(t * mix(4.4, 8.6, a2))) * (1.0 - fixe)), debout);
	v.y += debout * (1.0 - fixe) * step(p.y, 0.4) * 0.10 * abs(sin(t * mix(4.3, 6.1, a1)));
	v.xz += haut * 0.016 * sin(t * 0.75);
}
