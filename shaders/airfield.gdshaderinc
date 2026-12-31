// Sable airfield, painted on the flat ground. The numbers are those in scripts/field.gd.
// q: metres along the runway from its middle, and to the right of it. w: how much ground one
// pixel covers in each of those directions. Everything here is averaged over the pixel, so
// that lines too fine to draw fade to the right shade instead of flickering.
const vec2 FIELD_AHEAD = vec2(-0.7660444, -0.6427876);   // heading 310, east and south
const float RUNWAY_HALF = 914.5;

vec2 field_local(vec2 from_centre) {
	return vec2(dot(from_centre, FIELD_AHEAD), dot(from_centre, vec2(-FIELD_AHEAD.y, FIELD_AHEAD.x)));
}

float field_box(vec2 q, vec2 middle, vec2 half_size) {
	vec2 d = abs(q - middle) - half_size;
	return max(d.x, d.y);
}

// The share of a pixel that lies within `reach` of the middle.
float band(float x, float reach, float w) {
	return max(0.0, min(x + 0.5 * w, reach) - max(x - 0.5 * w, -reach)) / w;
}

float slab(vec2 q, vec2 middle, vec2 reach, vec2 w) {
	return band(q.x - middle.x, reach.x, w.x) * band(q.y - middle.y, reach.y, w.y);
}

// The same for marks `wide` metres across, repeated every `period` metres.
float marks(float x, float period, float wide, float w) {
	vec2 e = (x + vec2(-0.5, 0.5) * w) / period + 0.5;
	float part = wide / period;
	vec2 filled = floor(e) * part + clamp(fract(e) - 0.5 + 0.5 * part, 0.0, part);
	return clamp((filled.y - filled.x) * period / w, 0.0, 1.0);
}

float field_paving(vec2 q, vec2 w) {
	vec2 end = vec2(abs(q.x), q.y);
	float c = slab(q, vec2(0.0), vec2(RUNWAY_HALF, 23.0), w);
	c = max(c, slab(q, vec2(0.0, 170.0), vec2(RUNWAY_HALF, 11.5), w));
	c = max(c, slab(end, vec2(RUNWAY_HALF - 11.5, 85.0), vec2(11.5, 85.0), w));
	c = max(c, slab(end, vec2(RUNWAY_HALF - 30.0, 161.0), vec2(30.0, 20.5), w));
	c = max(c, slab(end, vec2(RUNWAY_HALF - 30.0, 38.0), vec2(30.0, 20.0), w));
	return max(c, slab(q, vec2(0.0, 245.0), vec2(230.0, 75.0), w));
}

// White paint: a broken centreline, and bars at each threshold.
float field_paint(vec2 q, vec2 w) {
	float dash = marks(q.x, 60.0, 30.0, w.x) * band(q.y, 0.45, w.y);
	float bars = band(abs(q.x) - 893.0, 12.0, w.x) * band(abs(q.y) - 11.0, 8.0, w.y) * marks(q.y, 4.0, 2.0, w.y);
	return max(dash, bars) * band(q.x, RUNWAY_HALF, w.x);
}
