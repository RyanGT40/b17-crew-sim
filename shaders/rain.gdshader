shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Rain driving past the aircraft. Each streak has a fixed place in a box round the eye, which
// slides by with the air and wraps. Nothing falls inside the hull.
global uniform mat4 cabin_from_world;
uniform vec3 slid;        // how far the rain has moved past the eye, metres, wrapped to the box
uniform vec3 streak;      // how far it moves while the eye takes it in
uniform float amount;
uniform vec3 tint : source_color = vec3(0.75);
const float BOX = 44.0;

varying vec3 at;
varying float seen;

void vertex() {
	vec3 centre = (fract(INSTANCE_CUSTOM.xyz + slid / BOX) - 0.5) * BOX;
	vec3 p = centre + streak * (UV.y - 0.5);
	vec3 world = CAMERA_POSITION_WORLD + p;
	vec3 v = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	vec3 lie = mat3(VIEW_MATRIX) * streak;
	vec3 across = cross(lie, v);
	across /= max(length(across), 1e-4);
	float pixel = -v.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float wide = max(0.004, pixel);           // never thinner than a pixel: fainter instead
	v += across * (UV.x - 0.5) * wide;
	at = (cabin_from_world * vec4(world, 1.0)).xyz;
	seen = 0.004 / wide * (1.0 - smoothstep(0.3 * BOX, 0.5 * BOX, length(centre))) * step(INSTANCE_CUSTOM.w, amount);
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = v;
}

void fragment() {
	if (abs(at.x) < 1.35 && at.y > -2.0 && at.y < 1.9 && at.z > -11.9 && at.z < 11.9) {
		discard;
	}
	ALBEDO = tint;
	ALPHA = clamp(0.95 * seen * (1.0 - abs(UV.y * 2.0 - 1.0)), 0.0, 0.5);
}
