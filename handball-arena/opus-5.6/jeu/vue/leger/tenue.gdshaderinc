// Corps d'un joueur, image « Très légère » : mêmes peintures et même numéro que vue/tenue.gdshaderinc, sans relief ni reflet.
#include "res://vue/leger/lumiere.gdshaderinc"
#include "res://vue/tissu.gdshaderinc"
uniform vec3 teinte = vec3(1.0);
varying vec3 lumiere;

void fragment() {
	vec4 t = texture(tissu, UV);
	vec4 c = habit(UV, COLOR, t);
	c.rgb = numeroter(UV, c.rgb, 1.1); // un peu plus net qu'en image normale : l'écran agrandit déjà
	ALBEDO = lumiere * mix(min(chaussure(UV, COLOR, t.rgb) * mix(vec3(1.0), teinte, COLOR.a), vec3(1.0)) * TEINT, c.rgb, c.a);
	ALPHA = 1.0;
}
