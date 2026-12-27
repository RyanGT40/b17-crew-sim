shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Tracer streaks: per-instance colour from the MultiMesh, pushed above 1.0 so glow picks them up.
void fragment() {
	ALBEDO = COLOR.rgb * 4.0;
}
