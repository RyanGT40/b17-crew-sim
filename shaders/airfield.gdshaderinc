// Sable airfield, painted on the flat ground. The numbers are those in scripts/field.gd.
// q: metres along the runway from its middle, and to the right of it.
const vec2 FIELD_AHEAD = vec2(-0.7660444, -0.6427876);   // heading 310, east and south
const float RUNWAY_HALF = 914.5;

vec2 field_local(vec2 from_centre) {
	return vec2(dot(from_centre, FIELD_AHEAD), dot(from_centre, vec2(-FIELD_AHEAD.y, FIELD_AHEAD.x)));
}

float field_box(vec2 q, vec2 middle, vec2 half_size) {
	vec2 d = abs(q - middle) - half_size;
	return max(d.x, d.y);
}

// Distance outside the paving, negative on it.
float field_paving(vec2 q) {
	float d = field_box(q, vec2(0.0), vec2(RUNWAY_HALF, 23.0));
	d = min(d, field_box(q, vec2(0.0, 170.0), vec2(RUNWAY_HALF, 11.5)));
	d = min(d, field_box(vec2(abs(q.x), q.y), vec2(RUNWAY_HALF - 11.5, 85.0), vec2(11.5, 85.0)));
	d = min(d, field_box(vec2(abs(q.x), q.y), vec2(RUNWAY_HALF - 30.0, 161.0), vec2(30.0, 20.5)));
	d = min(d, field_box(vec2(abs(q.x), q.y), vec2(RUNWAY_HALF - 30.0, 38.0), vec2(30.0, 20.0)));
	return min(d, field_box(q, vec2(0.0, 245.0), vec2(230.0, 75.0)));
}
