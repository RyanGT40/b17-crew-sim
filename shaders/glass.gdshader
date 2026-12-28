shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never;
// Plexiglass: nearly invisible square on, mirroring the sky at a glancing angle.

uniform vec3 tint : source_color = vec3(0.80, 0.90, 0.88);

void fragment() {
	float facing = abs(dot(normalize(VIEW), NORMAL));
	float edge = pow(1.0 - facing, 4.0);
	ALBEDO = tint * 0.015;
	METALLIC = 0.0;
	ROUGHNESS = 0.07;
	SPECULAR = 0.9;
	ALPHA = 0.07 + 0.35 * edge;
	// blend_premul_alpha: reflections are added at full strength on top of what shows through
}
