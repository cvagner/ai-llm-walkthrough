shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
// Ombre douce sous une semelle : ovale, plus dense au centre.
void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	ALBEDO = vec3(0.0, 0.015, 0.05);
	ALPHA = COLOR.a * smoothstep(1.0, 0.1, dot(q, q));
}
