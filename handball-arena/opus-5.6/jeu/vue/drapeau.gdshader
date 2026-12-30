shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
// Drapeau de supporter : hampe et toile d'un seul maillage. UV2.x = 0 hampe, 1 toile ; UV.x = distance à la hampe.
#include "res://vue/exposition.gdshaderinc"
global uniform vec2 salle_vagues; // phase cumulée de chaque camp
global uniform vec4 salle_liesse;
varying vec3 c;
varying vec3 raies;

void vertex() {
	vec4 p = INSTANCE_CUSTOM;
	float a = 0.35 + 0.65 * mix(salle_liesse.x, salle_liesse.y, p.z);
	float t = mix(salle_vagues.x, salle_vagues.y, p.z) + p.x * 40.0;
	VERTEX.z += UV2.x * UV.x * 0.16 * sin(UV.x * 7.0 - t * 3.0) ;
	VERTEX.y -= UV2.x * UV.x * UV.x * 0.10;
	float g = a * 0.62 * sin(t); // la hampe se balance autour des mains
	VERTEX.xy = mat2(vec2(cos(g), sin(g)), vec2(-sin(g), cos(g))) * VERTEX.xy;
	vec3 fond = mix(vec3(0.0, 0.42, 0.40), vec3(0.55, 0.02, 0.05), p.z);
	vec3 bande = mix(vec3(0.85, 0.88, 0.9), vec3(0.90, 0.55, 0.05), p.z);
	c = UV2.x > 0.5 ? (p.y > 0.5 ? fond : bande) : vec3(0.35);
	raies = p.y > 0.5 ? bande : fond;
}

void fragment() {
	float raie = smoothstep(0.30, 0.32, UV.y) * (1.0 - smoothstep(0.68, 0.70, UV.y));
	ALBEDO = mix(c, raies, raie * UV2.x) * 0.85 * EXPOSITION;
}
