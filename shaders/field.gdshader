shader_type spatial;
// Sable's plain solid things: the tower, the huts, the vehicles, the trees and the boards.
#include "res://shaders/field_shade.gdshaderinc"

uniform vec3 colour : source_color = vec3(0.5);
uniform float rough = 0.8;
uniform float metal = 0.0;

varying vec3 weather;

void vertex() {
	weather = field_weather((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	ALBEDO = field_shaded(colour, weather);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = field_specular(0.5, weather);
	EMISSION = field_veil(weather);
}
