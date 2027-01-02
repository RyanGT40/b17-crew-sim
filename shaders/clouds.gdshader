shader_type spatial;
render_mode unshaded, blend_mix, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
// Draw between solid objects and the aircraft's glazing. Reversed Z, Forward+.
#include "res://shaders/storm.gdshaderinc"
#include "res://shaders/banks.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler3D puffs : filter_linear, repeat_enable;
uniform int quality = 2;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// Ripples below the voxel spacing affect how light catches the edge. The host and
// all graphics presets use the same larger shapes, extinction and empty air.
float detail_at(vec3 p) {
	float a = textureLod(puffs, p / 1280.0, 0.0).r - 0.5;
	float b = textureLod(puffs, p / 400.0 + 0.31, 0.0).r - 0.5;
	return a * 145.0 + b * 88.0;
}

vec3 scatter(vec3 p, float edge, float distance_m, float facing) {
	// The core receives diffuse sky and light scattered back up through the base.
	// Short steps towards the sun resolve silver edges, long ones catch other lobes.
	float height = smoothstep(850.0, 2420.0, p.y);
	float first = clearance(p + solar.xyz * 76.0);
	float second = clearance(p + solar.xyz * 210.0);
	float third = clearance(p + solar.xyz * 520.0);
	if (quality >= 2) {
		first += detail_at(p + solar.xyz * 76.0);
	}
	float optical = 0.9 * smoothstep(-34.0, 110.0, first) + 1.55 * smoothstep(-50.0, 145.0, second)
		+ 2.1 * smoothstep(-85.0, 175.0, third);
	if (quality == 3) {
		optical += 1.1 * smoothstep(-90.0, 160.0, clearance(p + solar.xyz * 990.0));
	}
	float direct = exp(-optical);
	float forward = pow(max(facing, 0.0), 9.0);
	float rim = 1.0 - smoothstep(0.0, 82.0, edge);
	vec3 fill = mix(vec3(0.085, 0.124, 0.17), vec3(0.225, 0.30, 0.393), height);
	// The slope towards the first probe gives a softer terminator than a hard normal.
	float slope = smoothstep(-58.0, 78.0, edge - first);
	float sun = (0.15 + 0.20 * slope + 0.14 * forward + rim * (0.085 + 0.71 * forward)) * direct;
	sun += 0.12 * exp(-optical * 0.39);
	vec3 lit = fill + solar.w * vec3(1.0, 0.954, 0.87) * sun;
	vec3 haze = mix(vec3(0.47, 0.61, 0.73), vec3(0.68, 0.72, 0.78), forward);
	return sky_light * mix(haze, lit, exp(-distance_m * 0.000079));
}

// Premultiplied sunlight, sky fill and coverage along the ray up to the first solid surface.
vec4 trace_banks(vec3 d, float limit) {
	float dy = abs(d.y) < 0.00001 ? 0.00001 : d.y;
	bool solid = cloud_deck.w > 0.5;
	float reach = solid ? 60000.0 : 23000.0;
	vec2 ends = ((solid ? cloud_deck.xy + vec2(-40.0, 140.0) : vec2(500.0, 3160.0)) - cloud_origin.y) / dy;
	float t = max(12.0, min(ends.x, ends.y));
	float stop = min(min(limit, reach), max(ends.x, ends.y));
	// 200 m behind the front's edge the banks have gone into its cloud (bank_density).
	// March only the part of the ray in front of that.
	float toward = dot(d.xz, storm_edge.xy);
	if (abs(toward) > 0.00001) {
		float edge_at = (storm_edge.z - 200.0) / toward;
		if (toward > 0.0) {
			t = max(t, edge_at);
		} else {
			stop = min(stop, edge_at);
		}
	} else if (storm_edge.z >= 200.0) {
		return vec4(0.0);
	}
	float facing = dot(d, solar.xyz);
	float clear = 1.0;
	vec3 light = vec3(0.0);
	float opacity = 0.0;
	float step_m = quality == 0 ? 48.0 : (quality == 1 ? 39.0 : (quality == 2 ? 26.0 : 16.0));
	float spread = quality < 2 ? 0.005 : 0.003;
	for (int i = 0; i < 160; i++) {
		if (t >= stop || clear < 0.007) {
			break;
		}
		float stride = min(step_m + t * spread, stop - t);
		float at = t + 0.5 * stride;
		vec3 p = cloud_origin.xyz + d * at;
		float raw = clearance(p);
		if (raw < -128.0) {
			t += max(stride, (-raw - 88.0) * 0.70);
			continue;
		}
		float density = bank_density(raw, d.xz * at);
		if (density > 0.0) {
			float cover = 1.0 - exp(-stride * density / 30.0);
			// Fade the whole bank into the distance, not each step independently.
			float weight = clear * cover * (1.0 - smoothstep(0.65 * reach, reach, at));
			light += weight * scatter(p, raw + detail_at(p), at, facing);
			opacity += weight;
			clear *= 1.0 - cover;
		}
		t += stride;
	}
	// What is left when the march gives up is too little to see through, except at a star, a lamp or the sun,
	// which are all drawn brighter than white.
	if (clear < 0.007) {
		light /= 1.0 - clear;
		opacity /= 1.0 - clear;
	}
	return vec4(light, opacity);
}

// The front is in the sky shader. Solid geometry in front of the sky needs the
// intervening part of the ceiling too, especially looking down from clear air.
float ceiling_veil(vec3 d, float away) {
	if (storm_edge.z < -1e8 || max(cloud_origin.y, cloud_origin.y + d.y * away) < 150.0) {
		return 0.0;
	}
	float optical = 0.0;
	float step_m = away / 16.0;
	for (int i = 0; i < 16; i++) {
		vec3 offset = d * (float(i) + 0.5) * step_m;
		optical += ceiling_density(offset);
	}
	return 1.0 - exp(-optical * step_m / 30.0);
}

// Under the front, banks are only in the clear air beyond its edge, so the rain and cloud
// on the way out are the same for every one on the ray. Fraction of them still seen.
float storm_clear(vec3 d) {
	float toward = dot(d.xz, storm_edge.xy);
	if (toward <= 0.00001) {
		return 0.0;
	}
	float leave = min(storm_edge.z / toward, 23000.0);
	return exp(-storm_murk(d.xz * leave, leave)) * (1.0 - ceiling_veil(d, leave));
}

void fragment() {
	float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float away = length(v.xyz) / max(v.w, 1e-8);
	if (away <= 12.0) {
		discard;
	}
	vec3 ray = mat3(INV_VIEW_MATRIX) * normalize(v.xyz);
	vec4 layer = trace_banks(ray, away);
	if (layer.a > 0.0 && storm_edge.z > 0.0) {
		layer *= storm_clear(ray);
	}
	if (z > 0.0) {
		float veil = ceiling_veil(ray, away) * (1.0 - smoothstep(6500.0, 15000.0, away));
		layer += (1.0 - layer.a) * vec4(storm_light.rgb * veil, veil);
	}
	ALBEDO = layer.rgb / max(layer.a, 0.00001);
	ALPHA = layer.a;
}
