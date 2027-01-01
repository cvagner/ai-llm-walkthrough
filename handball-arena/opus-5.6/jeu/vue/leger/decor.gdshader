shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_always;
// Décor fixe, réuni en quelques objets par vue/allege.gd. Couleur du sommet : teinte ; UV2.x : 1 si l'élément ne reçoit pas la lumière de la salle ; UV2.y : lumière qu'il émet.
#include "res://vue/leger/lumiere.gdshaderinc"
uniform sampler2D image : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool gradins = false; // teinte donnée par objet : le moteur ne la convertit pas quand il écrit directement en sRGB (navigateur)
varying vec3 teinte;

void vertex() {
	teinte = (gradins && OUTPUT_IS_SRGB ? COLOR.rgb : COLOR.rgb * (COLOR.rgb * (COLOR.rgb * 0.3053 + 0.6822) + 0.0125)) * (eclairer(normalize(mat3(MODEL_MATRIX) * NORMAL)) * (1.0 - UV2.x) + UV2.y) + 0.012 * (1.0 - UV2.x); // et un peu du reflet du plafond
}

void fragment() {
	ALBEDO = teinte * texture(image, UV).rgb;
	ALPHA = 1.0;
}
