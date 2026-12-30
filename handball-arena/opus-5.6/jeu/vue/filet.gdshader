shader_type spatial;
// Filet : mailles calculées, avec une opacité moyenne constante quand elles deviennent plus fines qu'un pixel.
render_mode cull_disabled, shadows_disabled, depth_draw_never;
uniform vec2 taille = vec2(3.0, 2.0);
uniform float maille = 0.10;
uniform float choc = 0.0;       // 0 à 1 : creux laissé par le ballon
uniform vec2 impact = vec2(0.5);

void vertex() {
	float r = length((UV - impact) * taille);
	VERTEX += NORMAL * choc * 0.35 * exp(-r * r * 2.2);
}

void fragment() {
	vec2 g = UV * taille / maille;
	vec2 w = fwidth(g);
	vec2 a = abs(fract(g) - 0.5);
	vec2 f = 1.0 - smoothstep(vec2(0.035), vec2(0.035) + w, 0.5 - a);
	float m = max(f.x, f.y);
	ALBEDO = vec3(0.92);
	ROUGHNESS = 0.9;
	ALPHA = mix(m, 0.16, clamp(max(w.x, w.y) * 1.6 - 0.35, 0.0, 1.0)) * 0.85;
}
