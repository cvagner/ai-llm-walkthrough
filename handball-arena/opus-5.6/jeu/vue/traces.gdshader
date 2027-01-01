shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled, fog_disabled;
// Courses prévues, posées au sol (vue/traces.gd). Le bord est adouci sur un pixel : le trait reste net sans anticrénelage. Un liseré sombre le détache de la surface claire.
#include "res://vue/exposition.gdshaderinc"
uniform vec3 jaune : source_color = vec3(1.0, 0.87, 0.03);
uniform vec3 sombre : source_color = vec3(0.02, 0.06, 0.16);
uniform float demi = 0.09;    // demi-largeur du trait (m)
uniform float avance = 2.0;   // part déjà dessinée
uniform float reste[6];       // opacité de chaque course
varying flat float opacite;
void vertex() {
	opacite = reste[int(UV2.x + 0.5)];
}

void fragment() {
	float e = max(fwidth(UV.y), 0.0005);          // m au sol par pixel
	float lisere = max(0.032, 0.7 * e);
	float d = UV.y + max(0.0, e + lisere - demi); // jamais moins de trois pixels de large, liseré compris : au fond, sur un téléphone, il se fragmenterait
	float coeur = smoothstep(lisere - 0.5 * e, lisere + 0.5 * e, d);
	ALBEDO = mix(sombre, jaune * mix(1.0, EXPOSITION, 0.6), coeur);
	ALPHA = opacite * smoothstep(0.0, e, d) * mix(0.70, 0.90, coeur) * (1.0 - smoothstep(avance - 0.02, avance, UV.x));
}
