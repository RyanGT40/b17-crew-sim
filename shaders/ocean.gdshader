shader_type spatial;

// Sea with islands, and the airfield painted on the flat ground.
#include "res://shaders/coast.gdshaderinc"
#include "res://shaders/airfield.gdshaderinc"
#include "res://shaders/storm.gdshaderinc"
#include "res://shaders/banks.gdshaderinc"
uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 origin_offset = vec2(0.0);    // the floating origin, wrapped to the island pattern's 24 km
uniform vec2 fine_offset = vec2(0.0);      // and to 240 m, which every small pattern below divides into
uniform vec2 field_centre = vec2(1.0e6);   // from the floating origin. There is only one, so this doesn't wrap
uniform vec2 dye_at = vec2(1.0e7);         // and where a ditched crew has put dye in the water

void fragment() {
	// Where does this pixel's line of sight meet the ground? Asked of the camera, not interpolated
	// from the corners of the sheet: over tens of kilometres that is wrong by half a metre, by a
	// different amount whenever the sheet follows the bomber, and the runway shook.
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * (v.xyz / v.w));
	vec2 from_eye = ray.xz * (CAMERA_POSITION_WORLD.y / max(-ray.y, 1.0e-5));
	float away = length(vec3(from_eye, CAMERA_POSITION_WORLD.y));
	vec2 ground = CAMERA_POSITION_WORLD.xz + from_eye;
	vec2 dx = dFdx(from_eye);
	vec2 dy = dFdy(from_eye);
	LIGHT_VERTEX = (VIEW_MATRIX * vec4(ground.x, 0.0, ground.y, 1.0)).xyz;

	vec2 p = ground + origin_offset;
	vec2 s = ground + fine_offset;
	float h = island_height(p);
	float lvl = ISLAND_LEVEL;
	vec3 deep = vec3(0.02, 0.13, 0.27);
	vec3 mid = vec3(0.04, 0.30, 0.45);
	vec3 shallow = vec3(0.16, 0.62, 0.66);
	vec3 col = mix(deep, mid, smoothstep(lvl - 0.25, lvl - 0.08, h));
	col = mix(col, shallow, smoothstep(lvl - 0.07, lvl, h));
	float land = smoothstep(lvl, lvl + 0.004, h);
	float g = texture(detail, p / 300.0).r;
	vec3 sand = vec3(0.86, 0.80, 0.60);
	vec3 grass = mix(vec3(0.20, 0.36, 0.13), vec3(0.11, 0.25, 0.08), g);
	vec3 lc = mix(sand, grass, smoothstep(lvl + 0.006, lvl + 0.02, h));
	lc = mix(lc, vec3(0.10, 0.20, 0.07), smoothstep(lvl + 0.07, lvl + 0.14, h) * 0.7);
	// Close up the land needs something finer than the noise drawn from cruise height.
	float near = 1.0 - smoothstep(250.0, 1800.0, away);
	float blades = textureGrad(detail, s / 16.0, dx / 16.0, dy / 16.0).r * 0.6 + textureGrad(detail, s / 4.0, dx / 4.0, dy / 4.0).r * 0.4;
	lc *= mix(1.0, 0.62 + 0.76 * blades, near);

	float deep_in = storm_depth(from_eye);     // the front, over this spot and not over the eye
	float wet = smoothstep(0.45, 0.9, deep_in);
	if (deep_in > 0.0) {
		// White horses, running before the wind. Far off they are only a paler sea.
		vec2 run = TIME * vec2(0.035, 0.012);
		float crest = 0.6 * texture(detail, s / 48.0 - run).r + 0.4 * textureGrad(detail, s / 15.0 - 2.0 * run, dx / 15.0, dy / 15.0).r;
		float caps = smoothstep(0.64, 0.72, crest) * smoothstep(0.35, 0.6, texture(detail, s / 240.0 - 0.2 * run).r);
		col = mix(col, vec3(dot(col, vec3(0.3, 0.5, 0.2))) * vec3(0.92, 1.03, 1.0), 0.55 * deep_in);
		col = mix(col, vec3(0.74, 0.78, 0.79), deep_in * mix(caps, 0.07, smoothstep(500.0, 2500.0, away)));
	}

	vec2 dye = ground - dye_at;
	if (dot(dye, dye) < 9.0e4) {
		// A slick two hundred metres long, drawn out down wind of the dinghy.
		dye = vec2(dot(dye, vec2(0.866, -0.5)), dot(dye, vec2(0.5, 0.866)));
		float torn = texture(detail, s / 120.0).r - 0.5;
		float slick = 1.0 - smoothstep(0.45, 1.0, length(vec2((dye.x - 75.0) / 125.0, dye.y / (38.0 + 0.10 * dye.x))) + 0.9 * torn);
		col = mix(col, vec3(0.26, 0.74, 0.07), 0.9 * slick);
	}

	vec2 q = field_local(ground - field_centre);
	vec2 w = max(abs(field_local(dx)) + abs(field_local(dy)), vec2(0.01));
	float mown = field_box(q, vec2(0.0), vec2(1120.0, 400.0));
	vec3 lawn = vec3(0.23, 0.36, 0.13) * (0.94 + 0.06 * marks(q.y + 6.0, 24.0, 12.0, w.y)) * mix(1.0, 0.7 + 0.6 * blades, near);
	lc = mix(lawn, lc, smoothstep(-15.0, 15.0, mown));
	// White boards along both edges, painted where field.gd stands real ones up close by.
	lc = mix(lc, vec3(0.80, 0.79, 0.74), marks(q.x + RUNWAY_HALF, RUNWAY_HALF / 18.0, 1.6, w.x) * band(abs(q.y) - 26.0, 0.4, w.y) * band(q.x, RUNWAY_HALF + 1.0, w.x));
	float paving = field_paving(q, w);
	if (paving > 0.0) {
		vec3 bay = vec3(0.44, 0.43, 0.40) * (0.86 + 0.28 * textureGrad(detail, s / 60.0, dx / 60.0, dy / 60.0).r);
		bay *= 0.93 + 0.14 * textureGrad(detail, s / 5.0, dx / 5.0, dy / 5.0).r;
		// Poured in bays six metres across, with tar in the joints.
		bay *= 1.0 - 0.45 * max(marks(q.x + 3.0, 6.0, 0.13, w.x), marks(q.y + 3.0, 6.0, 0.13, w.y));
		// Rubber where they touch down.
		float used = exp(-pow((abs(q.x) - 640.0) / 170.0, 2.0)) * exp(-pow(q.y / 7.5, 2.0));
		bay *= 1.0 - 0.45 * used * (0.55 + 0.45 * texture(detail, vec2(q.x / 90.0, q.y / 3.0)).r);
		bay = mix(bay, vec3(0.80, 0.79, 0.74), 0.85 * field_paint(q, w));
		bay *= 1.0 - 0.42 * wet;
		lc = mix(lc, bay, paving);
	}
	land = max(land, 1.0 - smoothstep(-15.0, 15.0, mown));
	lc = mix(lc, vec3(dot(lc, vec3(0.3, 0.55, 0.15))), 0.35 * deep_in) * (1.0 - 0.3 * deep_in);
	ALBEDO = mix(col, lc, land);
	// Rain makes the concrete shine, more so where it stands.
	float sheen = wet * paving;
	float pool = smoothstep(0.25, 0.85, 0.6 * texture(detail, s / 120.0).r + 0.4 * texture(detail, s / 30.0).r);
	ROUGHNESS = mix(mix(0.06, 0.22, deep_in), mix(0.95, 0.42 - 0.16 * pool, sheen), land);
	SPECULAR = mix(0.5, mix(0.2, 0.3 + 0.08 * pool, sheen), land);
	vec3 n1 = texture(waves, s / 80.0 + vec2(TIME * 0.010, TIME * 0.006)).rgb;
	vec3 n2 = texture(waves, s / 40.0 - vec2(TIME * 0.008, -TIME * 0.011)).rgb;
	vec3 swell = normalize(n1 + n2 - 1.0) * (0.6 + 0.9 * deep_in) * (1.0 - land);
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(vec3(swell.x, mix(1.0, swell.z, 0.6), -swell.y)));

	// Under the cloud there is no sun, and beyond the edge of the rain not much shows at all.
	float shade = smoothstep(-300.0, 1700.0, storm_behind(from_eye)) - smoothstep(-300.0, 1700.0, storm_edge.z);
	float veil = storm_veil(from_eye, away);
	float shadow = 0.0;
	if (away < 24000.0 && deep_in < 0.1) {
		shadow = bank_shade(from_eye) * (1.0 - smoothstep(14500.0, 24000.0, away));
		shadow *= 1.0 - smoothstep(-1500.0, 200.0, storm_behind(from_eye));
	}
	ALBEDO *= (1.0 - 0.6 * max(shade, 0.0)) * (1.0 - veil) * mix(vec3(1.0), vec3(0.46, 0.54, 0.62), shadow);
	SPECULAR *= (1.0 - veil) * (1.0 - 0.72 * shadow);
	EMISSION = storm_light.rgb * veil;
	// The camera clips the ocean at 42 km. Lose its edge in the colour of the sky just above it
	// before then. Not through FOG: writing that turns the engine's own fog off for the sea.
	if (away > 24000.0 && storm_edge.z < -1e8) {
		float scatter = pow(max(0.0, dot(solar.xyz, ray)), 6.0);
		float low = 1.0 - smoothstep(0.08, 0.50, solar.y);
		vec3 mist = horizon_haze(scatter, low) * (1.0 - 0.24 * low) + 0.18 * scatter;
		float far = smoothstep(24000.0, 40000.0, away);
		ALBEDO *= 1.0 - far;
		SPECULAR *= 1.0 - far;
		EMISSION = mix(EMISSION, mist, far);
	}
}
