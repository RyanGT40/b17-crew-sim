shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A turning propeller as a fast shutter catches it: three blades, each smeared over the arc it
// turns through. An even blur is truer to the eye, but hardly shows against sea or cloud. The
// disc lies in the mesh's XY plane with a radius of 1.

const float SMEAR = 0.24;    // radians turned while the shutter is open. Chosen by eye

varying vec2 q;

void vertex() {
	q = VERTEX.xy;
}

void fragment() {
	float r = length(q);
	float a = atan(q.y, q.x);
	float chord = mix(0.075, 0.115, smoothstep(0.12, 0.45, r)) * (1.0 - 0.45 * smoothstep(0.6, 1.0, r));
	float width = chord / max(r, 0.08);                    // the angle a blade covers at this radius
	float off = abs(mod(a, TAU / 3.0) - TAU / 6.0);        // the angle from the middle of the nearest blade
	// solid where the blade was all the time the shutter was open, fading to where it only passed
	float blade = min(width / SMEAR, 1.0) * clamp((0.5 * (width + SMEAR) - off) / min(width, SMEAR), 0.0, 1.0);
	float tip = smoothstep(0.915, 0.945, r);
	ALBEDO = mix(vec3(0.030, 0.031, 0.033), vec3(0.62, 0.42, 0.05), tip);
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
	float rim = 1.0 - smoothstep(0.955, 1.0, r);
	ALPHA = clamp(blade, 0.04, 0.9) * rim * smoothstep(0.10, 0.14, r);
}
