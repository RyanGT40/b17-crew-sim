// One opaque surface for all the dials, legends and lenses. See tools/blender/instruments.py.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 flight;     // mph, feet, feet/min, heading clockwise from north
uniform vec4 attitude;   // bank (left positive), pitch, turn rate (right positive), rudder
uniform vec4 power;      // throttle for each running engine, -1 for a stopped one
uniform bool gear_down;
uniform float flaps;
uniform float direction;

const vec3 IVORY = vec3(1.0, 0.95, 0.76);
const vec3 AMBER = vec3(1.0, 0.51, 0.09);

// Face coordinates: y down, radius 1, clockwise from 12 o'clock.
vec2 local(vec2 p, float angle) {
	float c = cos(angle), s = sin(angle);
	return vec2(c * p.x + s * p.y, c * p.y - s * p.x);
}

float ink(float d, float aa) {
	return 1.0 - smoothstep(-aa, aa, d);
}

float hand(vec2 p, float angle, float reach, float width, float aa) {
	vec2 q = local(p, angle);
	float taper = clamp((q.y + reach) * 5.0, 0.0, 1.0);
	return ink(max(abs(q.x) - width * taper, max(q.y - 0.15, -reach - q.y)), aa);
}

// Approximate indications, not a simulation of a constant-speed propeller or oil pump.
// The training manual gives 46 inches Hg and 2500 rpm at maximum power.
float engine_angle(int id, float t) {
	float value;
	if (id < 8) {
		float ambient = 29.92 * pow(max(0.0, 1.0 - flight.y / 145442.0), 5.256);
		value = (t < 0.0 ? ambient : 10.0 + t * 36.0) / 60.0;
	} else if (id < 10) {
		value = t < 0.0 ? 0.0 : (800.0 + t * 1700.0) / 3000.0;
	} else if (id < 12) {
		value = t < 0.0 ? 0.0 : (12.0 + t * 5.0) / 24.0;
	} else {
		value = t < 0.0 ? 0.0 : (40.0 + t * 40.0) / 180.0;
	}
	return radians(-135.0 + 270.0 * value);
}

void fragment() {
	vec2 st = abs(UV.x) + abs(UV.y) < 4.0 ? UV : vec2(0.0);
	vec2 tile = floor(st * 8.0);
	int id = int(tile.y * 8.0 + tile.x);
	vec2 p = (st * 8.0 - tile - 0.5) * (64.0 / 30.0);
	float r = length(p);
	float aa = clamp(length(fwidth(st)) * 5.0, 0.002, 0.20);
	// Turn the compass card under the fixed lubber line, not the other way around.
	vec2 uv = id == 0 ? (tile + 0.5 + local(p, -flight.w) * (30.0 / 64.0)) / 8.0 : st;
	vec3 c = texture(sheet, uv).rgb;
	if (id == 0) {
		c = mix(c, AMBER, ink(max(abs(p.x) - 0.036, p.y + 0.65), aa));
		c = mix(c, IVORY, ink(min(max(abs(p.x) - 0.03, abs(p.y) - 0.27), max(abs(p.y) - 0.03, abs(p.x) - 0.25)), aa));
	} else if (id == 1) {
		// A pale horizon bar against the dark drum. The miniature airplane stays level with the panel.
		vec2 q = local(p, attitude.x);
		float h = q.y - clamp(attitude.y * 2.0, -0.68, 0.68);
		vec3 drum = mix(vec3(0.016, 0.013, 0.010), vec3(0.070, 0.135, 0.18), ink(h, aa));
		drum = mix(drum, IVORY, ink(abs(h) - 0.024, aa));
		c = mix(c, drum, ink(r - 0.73, aa));
		c = mix(c, IVORY, ink(max(abs(q.x) + 0.5 * (q.y + 0.92), max(-q.y - 0.92, q.y + 0.76)) - 0.08, aa));
		float wing = abs(p.y - max(0.0, 0.13 - abs(p.x)));
		c = mix(c, AMBER, ink(max(wing - 0.039, abs(p.x) - 0.51), aa));
	} else if (id == 2) {
		c = mix(c, IVORY, hand(p, TAU * flight.y / 10000.0, 0.54, 0.078, aa));
		c = mix(c, IVORY, hand(p, TAU * flight.y / 1000.0, 0.93, 0.035, aa));
		vec2 q = local(p, TAU * flight.y / 100000.0);
		c = mix(c, AMBER, ink(max(abs(q.x) - 0.075, abs(q.y + 0.88) - 0.05), aa));
	} else if (id == 3) {
		float a = mix(30.0, 336.0, clamp((flight.x - 50.0) / 350.0, 0.0, 1.0));
		c = mix(c, IVORY, hand(p, radians(a), 0.92, 0.044, aa));
	} else if (id == 4) {
		c = mix(c, IVORY, hand(p, clamp(attitude.z * 5.0, -0.81, 0.81), 0.85, 0.056, aa));
		float x = -attitude.w * 0.51;
		c = mix(c, vec3(0.006), ink(length(p - vec2(x, 0.4 - x * x / 3.0)) - 0.10, aa));
	} else if (id == 5) {
		float a = -90.0 + clamp(flight.z * 0.04, -160.0, 160.0);
		c = mix(c, IVORY, hand(p, radians(a), 0.93, 0.043, aa));
	} else if (id >= 6 && id < 14) {
		int n = (id % 2) * 2;
		// A broad, short hand stays visible behind the long one at matching settings.
		c = mix(c, AMBER, hand(p, engine_angle(id, power[n+1]), 0.73, 0.084, aa));
		c = mix(c, IVORY, hand(p, engine_angle(id, power[n]), 0.94, 0.035, aa));
	} else if (id == 17 || id == 19) {
		float angle = id == 17 ? mix(-135.0, 135.0, flaps) : direction * 65.0;
		c = mix(c, IVORY, hand(p, radians(angle), 0.89, 0.05, aa));
	} else if (id == 27) {
		c = (gear_down ? vec3(0.10, 1.4, 0.29) : vec3(0.005, 0.045, 0.011)) * (1.3 - r * 0.75);
	}
	if ((id >= 2 && id < 14) || id == 17 || id == 19) {
		c = mix(c, vec3(0.024), ink(r - 0.10, aa));
		c = mix(c, vec3(0.32), ink(r - 0.049, aa));
	}
	if (id < 32) {
		// Rim shadow and a soft window reflection that slides across the convex glass.
		float shine = max(0.0, 1.0 - abs(p.y + 0.58 - 0.24 * p.x + VIEW.y * 0.55));
		c = c * (1.0 - 0.42 * smoothstep(0.80, 1.0, r)) + vec3(0.024, 0.032, 0.042) * shine * shine;
	}
	ALBEDO = c * 0.9;
}
