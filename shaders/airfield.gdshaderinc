// Sable airfield, painted on the flat ground. The numbers are those in scripts/field.gd, and
// tools/pairs_check.gd compares them.
// q: metres along the runway from its middle, and to the right of it. w: how much ground one
// pixel covers in each of those directions. Everything here is averaged over the pixel, so
// that lines too fine to draw fade to the right shade instead of flickering.
const vec2 FIELD_AHEAD = vec2(-0.7660444, -0.6427876);   // heading 310, east and south
const float RUNWAY_HALF = 914.5;
const float DRAIN = 1.8288;             // porous tarmac along each edge of the runway, 6 ft
const float PIT_EVERY = 30.48;          // a catch pit in it every 100 ft
const float HANGAR_0 = -60.0;           // the middle of each hangar, along the runway
const float HANGAR_1 = 40.0;
const vec2 HANGAR_APRON = vec2(20.0, 17.0);   // half the paving in front of each, out to the apron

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
	c = max(c, slab(q, vec2(HANGAR_0, 337.0), HANGAR_APRON, w));
	c = max(c, slab(q, vec2(HANGAR_1, 337.0), HANGAR_APRON, w));
	return max(c, slab(q, vec2(0.0, 245.0), vec2(230.0, 75.0), w));
}

// How far a place is outside the paving that vehicles and taxiing aircraft use: the taxiway, its
// corners, the apron and the hangars' aprons. The grass along their edges is worn away.
float field_worn_edge(vec2 q) {
	vec2 end = vec2(abs(q.x), q.y);
	float d = field_box(q, vec2(0.0, 170.0), vec2(RUNWAY_HALF, 11.5));
	d = min(d, field_box(end, vec2(RUNWAY_HALF - 11.5, 85.0), vec2(11.5, 85.0)));
	d = min(d, field_box(end, vec2(RUNWAY_HALF - 30.0, 161.0), vec2(30.0, 20.5)));
	d = min(d, field_box(end, vec2(RUNWAY_HALF - 30.0, 38.0), vec2(30.0, 20.0)));
	d = min(d, field_box(q, vec2(HANGAR_0, 337.0), HANGAR_APRON));
	d = min(d, field_box(q, vec2(HANGAR_1, 337.0), HANGAR_APRON));
	return min(d, field_box(q, vec2(0.0, 245.0), vec2(230.0, 75.0)));
}

// Porous tarmac along each edge of the runway over a French drain, with catch pits in it: how
// much of the pixel is the strip (x) and how much a pit's grating (y).
vec2 field_drain(vec2 q, vec2 w) {
	float along = band(q.x, RUNWAY_HALF, w.x);
	float beyond = abs(q.y) - 23.0 - 0.5 * DRAIN;
	float strip = band(beyond, 0.5 * DRAIN, w.y) * along;
	float pit = marks(q.x + RUNWAY_HALF - 0.5 * PIT_EVERY, PIT_EVERY, 0.61, w.x) * band(beyond, 0.305, w.y) * along;
	return vec2(strip, pit);
}

// Two ruts 1.7 m apart worn into the grass from a to b, with the turf between them trodden down.
float field_track(vec2 q, vec2 w, vec2 a, vec2 b) {
	vec2 d = b - a;
	float len = length(d);
	vec2 t = d / len;
	vec2 n = vec2(-t.y, t.x);
	vec2 r = q - a;
	float wn = max(abs(n.x) * w.x + abs(n.y) * w.y, 1e-3);
	float wt = max(abs(t.x) * w.x + abs(t.y) * w.y, 1e-3);
	float across = dot(r, n);
	float ruts = band(across - 0.85, 0.22, wn) + band(across + 0.85, 0.22, wn);
	float trodden = 0.3 * band(across, 1.4, wn);
	return min(1.0, max(ruts, trodden)) * band(dot(r, t) - 0.5 * len, 0.5 * len + 0.8, wt);
}

// The tracks in field.gd's TRACKS, in the same order. Written out one by one: a loop over a table
// costs integrated graphics far more (AGENTS.md). They all lie in one box, and beyond it, and a
// pixel further, there is nothing to draw.
float field_tracks(vec2 q, vec2 w) {
	vec2 pad = w + 3.0;
	if (q.x < -876.0 - pad.x || q.x > 252.0 + pad.x || q.y < 198.0 - pad.y || q.y > 376.0 + pad.y) {
		return 0.0;
	}
	float t = field_track(q, w, vec2(252.0, 372.0), vec2(224.0, 322.0));
	t = max(t, field_track(q, w, vec2(64.0, 362.0), vec2(214.0, 376.0)));
	t = max(t, field_track(q, w, vec2(-232.0, 300.0), vec2(-300.0, 198.0)));
	t = max(t, field_track(q, w, vec2(-300.0, 198.0), vec2(-838.0, 198.0)));
	t = max(t, field_track(q, w, vec2(-838.0, 198.0), vec2(-876.0, 214.0)));
	return max(t, field_track(q, w, vec2(150.0, 345.0), vec2(150.0, 322.0)));
}

// White paint: a broken centreline, and bars at each threshold.
float field_paint(vec2 q, vec2 w) {
	float dash = marks(q.x, 60.0, 30.0, w.x) * band(q.y, 0.45, w.y);
	float bars = band(abs(q.x) - 893.0, 12.0, w.x) * band(abs(q.y) - 11.0, 8.0, w.y) * marks(q.y, 4.0, 2.0, w.y);
	return max(dash, bars) * band(q.x, RUNWAY_HALF, w.x);
}
