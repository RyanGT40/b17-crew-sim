shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A turning propeller: what three blades smear into over one frame. The disc lies in the
// mesh's XY plane with a radius of 1.

varying vec2 q;

void vertex() {
	q = VERTEX.xy;
}

void fragment() {
	float r = length(q);
	float a = atan(q.y, q.x);
	// how much of the circle the blades cover at this radius: wide in the middle, less at the tip
	float chord = mix(0.075, 0.115, smoothstep(0.12, 0.45, r)) * (1.0 - 0.45 * smoothstep(0.6, 1.0, r));
	float cover = 1.7 * 3.0 * chord / (6.2832 * max(r, 0.08));     // a little over the true share, to read at a distance
	float beat = 1.0 + 1.5 * pow(0.5 + 0.5 * cos(a * 3.0), 2.0);      // three soft streaks where the blades are
	float tip = smoothstep(0.915, 0.945, r);
	ALBEDO = mix(vec3(0.030, 0.031, 0.033), vec3(0.62, 0.42, 0.05), tip);
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
	float rim = 1.0 - smoothstep(0.955, 1.0, r);
	ALPHA = min(mix(cover, 0.12, tip) * beat, 0.8) * rim * smoothstep(0.10, 0.14, r);
}
