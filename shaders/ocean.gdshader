shader_type spatial;

// Pacific ocean with islands. Sampled in world space plus a floating-origin offset,
// so the plane can follow the bomber while the pattern stays fixed to the world.
uniform sampler2D islands : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 origin_offset = vec2(0.0);
uniform float island_level = 0.71;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz + origin_offset;
	float h = texture(islands, p / 24000.0).r + (texture(detail, p / 2400.0).r - 0.5) * 0.10;
	float lvl = island_level;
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
	ALBEDO = mix(col, lc, land);
	ROUGHNESS = mix(0.06, 0.95, land);
	SPECULAR = mix(0.5, 0.2, land);
	vec3 n1 = texture(waves, p / 80.0 + vec2(TIME * 0.010, TIME * 0.006)).rgb;
	vec3 n2 = texture(waves, p / 40.0 - vec2(TIME * 0.008, -TIME * 0.011)).rgb;
	vec3 wn = normalize(n1 + n2 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP = mix(wn, vec3(0.5, 0.5, 1.0), land);
	NORMAL_MAP_DEPTH = 0.6;
}
