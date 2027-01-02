shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Stars, as points of light at no distance. Each is a card a few pixels across, whatever the lens, laid
// over the sky and behind everything solid. night.gd turns them all together.

const float SPREAD = 0.0012;         // how wide a point looks, as a share of the height of the view

varying vec3 shine;

void vertex() {
	vec3 way = normalize(mat3(MODEL_MATRIX) * VERTEX);
	// The air dims a star by an eighth of a magnitude overhead and more as it gets lower, and the haze
	// on the horizon hides it.
	float air = 1.0 / (max(way.y, 0.0) + 0.06);
	float magnitude = UV2.x + 0.13 * air;
	float clear = smoothstep(0.004, 0.07, way.y);
	float k = fract(UV2.x * 91.7 + VERTEX.x * 517.3 + VERTEX.z * 211.9);
	float twinkle = 1.0 + UV2.y * 0.05 * min(air, 7.0) * sin(TIME * (9.0 + 8.0 * k) + 40.0 * k) * sin(TIME * (3.7 + 5.0 * k));
	shine = COLOR.rgb * 6.0 * clear * twinkle * pow(10.0, -0.4 * magnitude);
	vec4 at = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * way, 1.0);
	float spread = max(SPREAD, 0.75 / VIEWPORT_SIZE.y);          // never finer than the pixels can hold
	at.xy += UV * 4.0 * 2.0 * spread * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * at.w;
	at.z = 0.0;                      // as far off as can be: Godot's depth runs from 1 down to 0
	POSITION = at;
}

void fragment() {
	ALBEDO = shine * exp(-8.0 * dot(UV, UV));
}
