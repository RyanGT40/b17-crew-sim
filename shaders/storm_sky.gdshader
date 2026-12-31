shader_type sky;
render_mode use_debanding, use_quarter_res_pass;
// The sky on a day with a front: the same clear sky the other flights have, with the storm
// standing in it. The cloud is a body with a leading face, a crown and a base that slopes down
// from its edge. Each line of sight steps through it, so the storm grows, passes overhead and
// closes in as the aircraft and the front move. That part is drawn at quarter resolution.
#include "res://shaders/storm.gdshaderinc"

uniform sampler3D puffs : filter_linear, repeat_enable;
uniform vec3 sunward = vec3(0.0, 1.0, 0.0);
uniform vec3 sunlight = vec3(1.3);
// The colour of the murk without its lightning, for the reflections and the light from the sky. They
// are worked out again whenever this is set, which is too slow for a flash. Don't use LIGHT0 here: its
// slightest change would set them off again.
uniform vec3 daylight = vec3(0.12, 0.15, 0.18);

const float CEILING = 1500.0;      // as in weather.gd
const float SCUD = 230.0;
const float FRINGE = 1100.0;       // how far the ragged face leans out ahead of the edge

// The engine's ProceduralSkyMaterial, with main.gd's colours and the tint its fog adds.
vec3 clear_sky(vec3 d) {
	float c = 1.0 - acos(clamp(d.y, -1.0, 1.0)) / (PI * 0.5);
	vec3 top = vec3(0.0232, 0.1144, 0.3916);
	vec3 horizon = vec3(0.5029, 0.6724, 0.8228);
	vec3 col = mix(horizon, top, clamp(1.0 - pow(1.0 - max(c, 0.0), 6.667), 0.0, 1.0));
	float off = acos(clamp(dot(sunward, d), -1.0, 1.0)) / radians(30.0);
	if (off < 1.0) {
		col = mix(sunlight, col, clamp(1.0 - pow(1.0 - off, 6.667), 0.0, 1.0));
	}
	return mix(col, vec3(0.4851, 0.6514, 0.8069), 0.37);
}

float under(float behind) {
	float deep = smoothstep(0.0, storm_edge.w, behind);
	return mix(CEILING, SCUD, pow(deep, 0.7)) - 45.0 * deep * storm_eye.w;
}

// How far inside the cloud a point is, in metres, negative outside it. The point is given along
// the front, up, and back from its edge. The tiles all divide the 57,600 m that storm.gd wraps at.
float within(vec3 p, bool fine) {
	float big = textureLod(puffs, p / 9600.0, 0.0).r - 0.5;
	float mid = textureLod(puffs, p / 3200.0 + 0.37, 0.0).r - 0.5;
	float bumps = 2300.0 * big + 1050.0 * mid;
	if (fine) {
		bumps += 420.0 * (textureLod(puffs, p / 960.0 + 0.71, 0.0).r - 0.5);
	}
	float base = under(p.z);
	float low = p.y - base;
	float face = p.z + 0.35 * low + bumps * smoothstep(-100.0, 900.0, low);
	float crown = 0.55 * (2300.0 + 1.1 * max(p.z, 0.0) - p.y) + bumps;
	return min(min(face, crown), 1.6 * (low + 0.07 * bumps));
}

vec4 storm(vec3 d, bool rough_look) {
	vec3 murky = rough_look ? daylight : storm_light.rgb;
	float flash = rough_look ? 0.0 : storm_light.a;
	vec2 across = vec2(-storm_edge.y, storm_edge.x);
	vec3 at = vec3(storm_eye.y, storm_eye.x, storm_edge.z);
	vec3 way = vec3(dot(d.xz, across), d.y, -dot(d.xz, storm_edge.xy));
	vec3 sun = vec3(dot(sunward.xz, across), sunward.y, -dot(sunward.xz, storm_edge.xy));
	float t = 0.0;
	if (at.z < -FRINGE) {
		if (way.z <= 0.001) {
			return vec4(0.0);
		}
		t = (-FRINGE - at.z) / way.z;
	}
	vec3 light = vec3(0.0);
	float clear = 1.0;
	int steps = rough_look ? 22 : 56;
	for (int i = 0; i < steps; i++) {
		vec3 p = at + way * t;
		if (t > 45000.0 || p.y < -50.0 || (p.y > 9500.0 && way.y > 0.0) || (p.z < -FRINGE && way.z < 0.0)) {
			break;
		}
		float e = within(p, !rough_look);
		if (e <= 0.0) {
			t += clamp(-0.65 * e, 50.0 + 0.012 * t, 2500.0) * (rough_look ? 1.8 : 1.0);
			continue;
		}
		float stride = (70.0 + 0.012 * t) * (rough_look ? 2.5 : 1.0);
		float cover = (1.0 - exp(-clamp(e / 160.0, 0.0, 1.0) * stride / 110.0)) * (1.0 - smoothstep(28000.0, 45000.0, t));
		// Daylight comes down through the cloud, and the sun's across it.
		float height = p.y - under(p.z);
		float sky_lit = smoothstep(100.0, 4600.0, height + 0.25 * p.y);
		float shadow = 0.65 * exp(-max(0.0, within(p + sun * 420.0, false)) / 330.0) + 0.35 * exp(-max(0.0, within(p + sun * 1500.0, false)) / 800.0);
		vec3 grey = mix(murky * 0.85, vec3(0.34, 0.41, 0.52), sky_lit);
		vec3 shade = grey + vec3(0.74, 0.69, 0.60) * shadow * smoothstep(150.0, 2600.0, height);
		// A torn underside: thin places let more down.
		shade *= mix(0.62 + 0.9 * textureLod(puffs, p / vec3(1920.0, 1200.0, 1920.0), 0.0).r, 1.0, smoothstep(50.0, 700.0, height));
		shade += vec3(0.55, 0.62, 0.78) * flash * 0.55 * (1.0 - smoothstep(0.0, 4500.0, height));
		shade = mix(shade, murky, 1.0 - exp(-max(0.0, max(storm_murk(d.xz * t, t), (storm_eye.z - 0.00007) * t))));
		shade = mix(vec3(0.47, 0.60, 0.72), shade, exp(-t / 42000.0));
		light += clear * cover * shade;
		clear *= 1.0 - cover;
		if (clear < 0.015) {
			clear = 0.0;
			break;
		}
		t += stride;
	}
	return vec4(light, 1.0 - clear);
}

void sky() {
	vec3 d = EYEDIR;
	if (AT_CUBEMAP_PASS && d.y < 0.015) {
		d = normalize(vec3(d.x, 0.015, d.z));       // the sea's haze takes its colour from here
	}
	if (AT_QUARTER_RES_PASS) {
		vec4 s = storm(d, AT_CUBEMAP_PASS);
		COLOR = s.rgb;
		ALPHA = s.a;
	} else {
		vec3 col = clear_sky(d);
		// Rain and haze below the cloud. They lie low, so a steep line of sight is soon out of them.
		float through = min(60000.0, 1600.0 / max(abs(d.y), 0.001));
		float murk = max(storm_murk(d.xz * through, through), (storm_eye.z - 0.00007) * through);
		col = mix(col, AT_CUBEMAP_PASS ? daylight : storm_light.rgb, 1.0 - exp(-max(0.0, murk)));
		vec4 s = QUARTER_RES_COLOR;
		COLOR = col * (1.0 - s.a) + s.rgb;
	}
}
