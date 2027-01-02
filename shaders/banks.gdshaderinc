// Coordinates are metres relative to the eye; cloud_origin is already wrapped in the
// moving air mass. The third texture axis is height. Never wrap through the top.
global uniform vec4 cloud_origin;   // east, altitude, south, enabled
global uniform vec4 solar;          // towards the sun, intensity
global uniform vec4 cloud_deck;     // a solid layer instead: its base, its top, the radius of the gap, enabled
global uniform vec2 cloud_gap;      // the middle of the gap, east and south of the eye
uniform sampler3D banks : filter_linear, repeat_enable;

bool cloudy() {
	return cloud_origin.w > 0.5 || cloud_deck.w > 0.5;
}

// The same sum as layer() in weather.gd, which decides what the crew can see.
float deck_clearance(vec3 p) {
	float rim = 0.5 * (distance(p.xz - cloud_origin.xz, cloud_gap) - cloud_deck.z) - 0.25 * (p.y - cloud_deck.x);
	// The lumps are 130 m at the most. Beyond that and the widest fade they change nothing, so leave them out.
	float core = min(min(p.y - cloud_deck.x, cloud_deck.y - p.y), rim);
	if (core > 320.0 || core < -280.0) {
		return core;
	}
	vec2 a = p.xz * (6.283185307 / 25600.0);
	float h = 0.01 * p.y;
	float lumps = 45.0 * sin(11.0 * a.x + 1.7 * sin(7.0 * a.y)) + 40.0 * sin(13.0 * a.y + 1.9 * sin(5.0 * a.x))
		+ 25.0 * sin(31.0 * a.x + 17.0 * a.y + 2.0 * sin(19.0 * a.y) + h) + 20.0 * sin(37.0 * a.y - 23.0 * a.x + 2.0 * sin(29.0 * a.x) - h);
	return min(min(p.y - cloud_deck.x, cloud_deck.y + lumps - p.y), rim + lumps);
}

float clearance(vec3 p) {
	if (cloud_deck.w > 0.5) {
		return deck_clearance(p);
	}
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
	if (!cloudy() || solar.y < 0.01) {
		return 0.0;
	}
	vec3 up = solar.xyz / solar.y;
	vec3 p = vec3(cloud_origin.x + from_eye.x, 0.0, cloud_origin.z + from_eye.y);
	float thickness = 0.0;
	for (int i = 0; i < 10; i++) {
		float h = 800.0 + float(i) * 230.0;
		if (cloud_deck.w > 0.5 && h > cloud_deck.y + 240.0) {   // the lumps, and the fade beyond them
			break;
		}
		thickness += smoothstep(-110.0, 145.0, clearance(p + up * h));
	}
	return 1.0 - exp(-0.88 * thickness);
}
