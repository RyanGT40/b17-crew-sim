shader_type spatial;
// Corrugated iron on Sable's T2 hangars, painted black as the wartime ones were. UV runs across the
// corrugations (x) and along them (y), in metres. The sheet is the usual 3 in profile, 3/4 in deep.
// The slopes a pixel can show are drawn as ribs and the rest go into the roughness, so a wall seen
// from across the field is a soft sheen instead of a flicker, as the sea does with its waves.
#include "res://shaders/airfield.gdshaderinc"
#include "res://shaders/field_shade.gdshaderinc"

uniform vec3 paint : source_color = vec3(0.060, 0.062, 0.058);
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float sheet = 3.048;        // 10 ft sheets, lapped where they meet
uniform float bay = 0.0;            // stanchions this far apart behind the sheeting, 0 for none
uniform float weathered = 0.0;      // 1 on the roof, which sun and rain have greyed
uniform vec2 leaf = vec2(0.0);      // a door leaf's width and height, for its frame and bracing

const float RIB_PITCH = 0.0762;
const float RIB_DEPTH = 0.019;

varying vec3 weather;

void vertex() {
	weather = field_weather((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX[3].xyz);
}

// The share of a pixel covered by a straight bar `wide` across, from a to b, all in metres.
float bar(vec2 p, vec2 a, vec2 b, float wide, vec2 w) {
	vec2 d = b - a;
	float len = length(d);
	vec2 t = d / len;
	vec2 n = vec2(-t.y, t.x);
	float wn = max(abs(n.x) * w.x + abs(n.y) * w.y, 1e-4);
	float wt = max(abs(t.x) * w.x + abs(t.y) * w.y, 1e-4);
	return band(dot(p - a, n), 0.5 * wide, wn) * band(dot(p - a, t) - 0.5 * len, 0.5 * len, wt);
}

void fragment() {
	// A sliver of a triangle seen edge-on can leave nothing valid to interpolate (airframe.gdshader).
	vec2 uv = abs(UV.x) + abs(UV.y) < 1e4 ? UV : vec2(0.0);
	vec2 w = clamp(fwidth(uv), vec2(1e-5), vec2(50.0));
	float fu = w.x / RIB_PITCH;                              // corrugations one pixel spans
	float keep = fu < 1.0 ? sin(PI * fu) / (PI * fu) : 0.0;  // a sine averaged over the pixel
	float steep = PI * RIB_DEPTH / RIB_PITCH;                // the steepest slope, 0.78
	float slope = steep * keep * cos(TAU * uv.x / RIB_PITCH);

	float grime = texture(detail, vec2(uv.x / 3.1, uv.y / 23.0)).r;   // streaks run down the ribs
	vec3 col = paint * (0.82 + 0.36 * grime);
	col = mix(col, vec3(0.15, 0.15, 0.14) * (0.8 + 0.4 * grime), 0.5 * weathered);
	// Laps where one sheet overlaps the next, and the lines of the stanchions behind.
	col *= 1.0 - 0.45 * marks(uv.y, sheet, 0.03, w.y);
	if (bay > 0.0) {
		col *= 1.0 - 0.30 * marks(uv.x, bay, 0.06, w.x);
		col *= mix(0.72, 1.0, smoothstep(0.0, 0.7, uv.y));     // splashed from the ground
	}
	float brace = 0.0;
	if (leaf.x > 0.0) {
		// Each leaf is framed, with a rail across the middle and a cross brace above and below it.
		vec2 p = UV2 * leaf;
		vec2 pw = clamp(fwidth(p), vec2(1e-5), vec2(50.0));
		float h = 0.5 * leaf.y;
		float frame = 1.0 - band(p.x - 0.5 * leaf.x, 0.5 * leaf.x - 0.14, pw.x) * band(p.y - 0.5 * leaf.y, 0.5 * leaf.y - 0.14, pw.y);
		brace = max(frame, band(p.y - h, 0.08, pw.y));
		brace = max(brace, bar(p, vec2(0.0, 0.0), vec2(leaf.x, h), 0.11, pw));
		brace = max(brace, bar(p, vec2(leaf.x, 0.0), vec2(0.0, h), 0.11, pw));
		brace = max(brace, bar(p, vec2(0.0, h), vec2(leaf.x, leaf.y), 0.11, pw));
		brace = max(brace, bar(p, vec2(leaf.x, h), vec2(0.0, leaf.y), 0.11, pw));
		col = mix(col, paint * 1.7, brace);
		slope *= 1.0 - brace;
	}
	ALBEDO = field_shaded(col, weather);
	// What the ribs can't show spreads the reflection instead: GGX alpha 1.24 times the rms slope.
	float lost = 0.5 * steep * steep * (1.0 - keep * keep) * (1.0 - brace);
	float paint_alpha = mix(0.40, 0.62, weathered);
	ROUGHNESS = sqrt(sqrt(paint_alpha * paint_alpha + 1.54 * lost));
	SPECULAR = field_specular(0.5, weather);
	EMISSION = field_veil(weather);
	vec3 bent = normalize(vec3(-slope, 0.0, 1.0));
	NORMAL_MAP = vec3(bent.xy * 0.5 + 0.5, 1.0);
}
