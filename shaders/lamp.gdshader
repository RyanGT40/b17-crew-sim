shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// A lamp seen from a distance. Murk dims it, but less than it hides what the lamp stands on, which
// is why an airfield is lit in daylight when the weather is bad.
global uniform vec4 storm_eye;            // the third number is the murk round the eye for each metre
uniform float power = 1.0;
uniform sampler2D scene : hint_depth_texture, filter_nearest, repeat_disable;

// Angle of approach lights: red too low, green about right, amber too high. Set for the approach
// that landing.gd coaches, not for the four and a half degrees of the real ones.
const float LOW = 0.042;
const float HIGH = 0.070;

varying vec3 shine;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 v = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float away = length(to_eye);
	// Never less than a fiftieth of the height of the view, glow and all, or it would be lost.
	// (The projection can be upside down, so take its scale without the sign.)
	float size = max(INSTANCE_CUSTOM.x * 4.0, 0.022 * INSTANCE_CUSTOM.z * 2.0 * max(-v.z, 0.0) / abs(PROJECTION_MATRIX[1][1]));
	shine = COLOR.rgb * power * exp(-0.5 * storm_eye.z * away);
	// The glow is in the eye, not round the lamp. It shows whole for as long as the lamp itself can be
	// seen, and goes when something hides the lamp. Tested point by point, the sea cut it in half.
	vec4 spot = PROJECTION_MATRIX * vec4(v, 1.0);
	vec2 flat_spot = spot.xy / spot.w;
	vec4 found = INV_PROJECTION_MATRIX * vec4(flat_spot, textureLod(scene, flat_spot * 0.5 + 0.5, 0.0).x, 1.0);
	shine *= step(0.97 * -v.z, -found.z / found.w);
	if (INSTANCE_CUSTOM.y > 0.5) {
		float climb = atan(to_eye.y, length(to_eye.xz));
		vec3 col = mix(vec3(3.0, 0.10, 0.05), vec3(0.15, 2.4, 0.45), smoothstep(LOW - 0.0015, LOW + 0.0015, climb));
		col = mix(col, vec3(3.0, 1.35, 0.10), smoothstep(HIGH - 0.0015, HIGH + 0.0015, climb));
		vec3 back = normalize(MODEL_MATRIX[2].xyz);           // towards the aircraft coming in
		shine *= col * smoothstep(0.80, 0.92, dot(normalize(vec3(to_eye.x, 0.0, to_eye.z)), back));
	}
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = v + vec3((UV - 0.5) * vec2(size, -size), 0.0);
}

void fragment() {
	float r = 2.0 * length(UV - 0.5);
	float core = 1.0 - smoothstep(0.16, 0.40, r);
	float halo = pow(max(0.0, 1.0 - r), 2.5);
	ALBEDO = shine * (core + 0.30 * halo);
	ALPHA = clamp(core * max(shine.r, max(shine.g, shine.b)), 0.0, 1.0);      // a red flare has to hide a blue sky
}
