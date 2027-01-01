// Sable's buildings, vehicles and trees are lit as the ground round them is (ocean.gdshader). Under
// a bank of cumulus the sun is cut off, worked out from the same tile as the ground's shadows and
// tinted the same way. Deeper under the storm than the eye they are darker, and beyond what the
// engine's fog takes away, the rain hides them as it hides the ground. Per vertex is enough: a
// shadow's edge is hundreds of metres across, and so is the veil's. tools/pairs_check.gd compares
// the sums with the sea's.
#include "res://shaders/storm.gdshaderinc"
#include "res://shaders/banks.gdshaderinc"

// Cloud shadow, darkening under the storm and the rain's veil at a place, seen from the eye.
vec3 field_weather(vec3 world, vec3 eye) {
	vec2 from_eye = world.xz - eye.xz;
	float shadow = bank_shade(from_eye) * (1.0 - smoothstep(-1500.0, 200.0, storm_behind(from_eye)));
	float shade = smoothstep(-300.0, 1700.0, storm_behind(from_eye)) - smoothstep(-300.0, 1700.0, storm_edge.z);
	float veil = storm_veil(from_eye, length(vec3(from_eye, eye.y)));
	return vec3(shadow, max(shade, 0.0), veil);
}

vec3 field_shaded(vec3 albedo, vec3 weather) {
	return albedo * (1.0 - 0.6 * weather.y) * (1.0 - weather.z) * mix(vec3(1.0), vec3(0.46, 0.54, 0.62), weather.x);
}

float field_specular(float specular, vec3 weather) {
	return specular * (1.0 - weather.z) * (1.0 - 0.72 * weather.x);
}

vec3 field_veil(vec3 weather) {
	return storm_light.rgb * weather.z;
}
