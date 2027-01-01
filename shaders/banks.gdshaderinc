// Coordinates are metres relative to the eye; cloud_origin is already wrapped in the
// moving air mass. The third texture axis is height. Never wrap through the top.
global uniform vec4 cloud_origin;   // east, altitude, south, enabled
global uniform vec4 solar;          // towards the sun, intensity
uniform sampler3D banks : filter_linear, repeat_enable;

float clearance(vec3 p) {
	if (p.y < 64.0 || p.y > 3136.0) {
		return -1024.0;
	}
	return textureLod(banks, p.xzy / vec3(25600.0, 25600.0, 3200.0), 0.0).r * 2040.0 - 1024.0;
}

// Same two byte values (124, 145) as Cumulus.density(), which tools/pairs_check.gd compares,
// with the fade at the front's edge. Fine noise changes
// the light, never whether the crew can see a target near the edge.
float bank_density(float raw, vec2 from_eye) {
	return smoothstep(-32.0, 136.0, raw) * (1.0 - smoothstep(-1500.0, 200.0, storm_behind(from_eye)));
}

float ceiling_density(vec3 offset) {
	float deep = storm_depth(offset.xz);
	float base = mix(1500.0, 230.0, pow(deep, 0.7)) - 45.0 * deep * storm_eye.w;
	return smoothstep(0.15, 0.4, deep) * smoothstep(base - 35.0, base + 45.0, cloud_origin.y + offset.y);
}

// Soft-edged projection of the two decks along the actual sun direction. A sum, not
// the cover above the camera: islands several miles apart can be in different light.
float bank_shade(vec2 from_eye) {
	if (cloud_origin.w < 0.5 || solar.y < 0.01) {
		return 0.0;
	}
	vec3 up = solar.xyz / solar.y;
	vec3 p = vec3(cloud_origin.x + from_eye.x, 0.0, cloud_origin.z + from_eye.y);
	float thickness = 0.0;
	for (int i = 0; i < 10; i++) {
		float h = 800.0 + float(i) * 230.0;
		thickness += smoothstep(-110.0, 145.0, clearance(p + up * h));
	}
	return 1.0 - exp(-0.88 * thickness);
}
