shader_type spatial;

// Pacific ocean with islands. Sampled in world space plus a floating-origin offset,
// so the plane can follow the bomber while the pattern stays fixed to the world.
#include "res://shaders/coast.gdshaderinc"
#include "res://shaders/airfield.gdshaderinc"
uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 origin_offset = vec2(0.0);
uniform vec2 field_centre = vec2(1.0e6);   // from the floating origin. There is only one, so this doesn't wrap

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz + origin_offset;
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
	float near = 1.0 - smoothstep(250.0, 1800.0, length(VERTEX));
	float blades = texture(detail, p / 17.0).r * 0.6 + texture(detail, p / 3.7).r * 0.4;
	lc *= mix(1.0, 0.62 + 0.76 * blades, near);

	vec2 q = field_local(wpos.xz - field_centre);
	float w = max(0.02, fwidth(q.x) + fwidth(q.y));
	float mown = field_box(q, vec2(0.0), vec2(1120.0, 400.0));
	vec3 lawn = vec3(0.23, 0.36, 0.13) * (0.94 + 0.06 * step(0.5, fract(q.y / 24.0))) * mix(1.0, 0.7 + 0.6 * blades, near);
	lc = mix(lawn, lc, smoothstep(-15.0, 15.0, mown));
	float paving = field_paving(q);
	if (paving < w) {
		float strip = field_box(q, vec2(0.0), vec2(RUNWAY_HALF, 23.0));
		vec3 slab = vec3(0.44, 0.43, 0.40) * (0.86 + 0.28 * texture(detail, p / 60.0).r);
		slab *= 0.93 + 0.14 * texture(detail, p / 5.0).r;
		// Poured in bays six metres across, with tar in the joints.
		vec2 bay = abs(fract(q / 6.0) - 0.5) * 6.0;
		float joint = 1.0 - smoothstep(0.04, 0.10 + w, 3.0 - max(bay.x, bay.y));
		slab *= 1.0 - 0.45 * joint * (1.0 - smoothstep(0.3, 1.5, w));
		if (strip < 0.0) {
			// Rubber where they touch down, and a broken white centreline.
			float used = exp(-pow((abs(q.x) - 640.0) / 170.0, 2.0)) * exp(-pow(q.y / 7.5, 2.0));
			slab *= 1.0 - 0.45 * used * (0.55 + 0.45 * texture(detail, vec2(q.x / 90.0, q.y / 3.0)).r);
			float dash = max(abs(q.y) - 0.45, 15.0 - abs(fract(q.x / 60.0) - 0.5) * 60.0);
			float bars = max(abs(abs(q.x) - 893.0) - 12.0, max(abs(abs(q.y) - 11.0) - 8.0, 1.0 - abs(fract(q.y / 4.0) - 0.5) * 4.0));
			slab = mix(slab, vec3(0.80, 0.79, 0.74), 0.85 * (1.0 - smoothstep(-w * 0.5, w * 0.5, min(dash, bars))));
		}
		lc = mix(slab, lc, smoothstep(-w, w, paving));
	}
	land = max(land, 1.0 - smoothstep(-15.0, 15.0, mown));
	ALBEDO = mix(col, lc, land);
	ROUGHNESS = mix(0.06, 0.95, land);
	SPECULAR = mix(0.5, 0.2, land);
	vec3 n1 = texture(waves, p / 80.0 + vec2(TIME * 0.010, TIME * 0.006)).rgb;
	vec3 n2 = texture(waves, p / 40.0 - vec2(TIME * 0.008, -TIME * 0.011)).rgb;
	vec3 wn = normalize(n1 + n2 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP = mix(wn, vec3(0.5, 0.5, 1.0), land);
	NORMAL_MAP_DEPTH = 0.6;
}
