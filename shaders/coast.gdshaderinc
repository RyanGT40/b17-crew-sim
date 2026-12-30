// East and south of the departure fix, in metres. The sea and printed chart share
// the same textures, wrapping, scale and shoreline. Neither follows the aircraft.
uniform sampler2D islands : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
const float ISLAND_LEVEL = 0.71;

float island_height(vec2 p) {
	return texture(islands, p / 24000.0).r + (texture(detail, p / 2400.0).r - 0.5) * 0.10;
}
