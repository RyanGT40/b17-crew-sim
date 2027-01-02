// East and south of the departure fix, in metres. The sea and printed chart share
// the same textures, wrapping, scale and shoreline. Neither follows the aircraft.
uniform sampler2D islands : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
const float ISLAND_LEVEL = 0.71;
uniform vec3 strait = vec3(0.0);      // where its middle is, and how far out its islands go. 0: on for ever

float island_height(vec2 p) {
	return texture(islands, p / 24000.0).r + (texture(detail, p / 2400.0).r - 0.5) * 0.10;
}

// How much lower the bottom lies out in the open sea. The pattern of islands repeats every 24 km, which
// would fill an ocean with them. field.gd has the same sum.
float sunk(vec2 at) {
	return strait.z > 0.0 ? 0.6 * smoothstep(strait.z, strait.z + 4000.0, distance(at, strait.xy)) : 0.0;
}
