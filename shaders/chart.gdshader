shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/coast.gdshaderinc"

uniform vec2 centre;
uniform vec2 extent;

// Survey tint, not a satellite picture. The same threshold as the sea defines
// the inked coastline. The lighter blue and ochre washes pick out shoals and land.
void fragment() {
	vec2 p = centre + (UV - 0.5) * extent;
	float h = island_height(p) - sunk(p) - ISLAND_LEVEL;
	float w = max(0.001, fwidth(h));
	vec3 water = mix(vec3(0.74, 0.81, 0.79), vec3(0.60, 0.74, 0.74), smoothstep(-0.14, -0.03, h));
	vec3 land = mix(vec3(0.92, 0.86, 0.68), vec3(0.77, 0.76, 0.55), smoothstep(0.03, 0.11, h));
	vec3 ink = vec3(0.22, 0.29, 0.24);
	vec3 col = mix(water, land, smoothstep(-w, w, h));
	col = mix(col, ink, 0.87 * (1.0 - smoothstep(0.0, w * 1.07, abs(h))));
	col = mix(col, ink, 0.22 * (1.0 - smoothstep(0.0, w * 0.7, abs(h - 0.057))));
	// A paper crease and the rough grain left by the press, fixed to the sheet.
	vec2 fold = fract(p / 8000.0 + vec2(0.53, 0.25)) - 0.5;
	float c = abs(fold.x) < abs(fold.y) ? fold.x : fold.y;
	float grain = fract(52.982 * fract(dot(floor(p / 16.0), vec2(0.06711, 0.00584))));
	col += (grain - 0.5) * 0.055 + sign(c) * 0.06 * exp(-abs(c) * 85.0);
	col *= 1.0 - 0.09 * dot(UV - 0.5, UV - 0.5);
	COLOR = vec4(col, 1.0);
}
