shader_type spatial;
// Remplaçant sur le banc : même peinture que les joueurs, poses de la foule.
#include "res://vue/tenue.gdshaderinc"
#include "res://vue/foule.gdshaderinc"
uniform vec4 perso = vec4(0.0);

void vertex() {
	animer(VERTEX, NORMAL, CUSTOM0, CUSTOM1, CUSTOM2, CUSTOM3, perso, UV2.x);
}
