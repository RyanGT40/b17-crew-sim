// The front, as the shaders see it. The sums are those in scripts/weather.gd, and storm.gd sets
// the numbers every frame. In fine weather the edge is so far off that none of this shows.
global uniform vec4 storm_edge;    // the way it moves (east, south), metres the eye is behind its edge, metres from there to the worst
global uniform vec4 storm_eye;     // the eye's height and place along the front, murk round it for each metre, how heavy this squall is
global uniform vec4 storm_light;   // the colour of the murk, and lightning
global uniform float storm_rain;
global uniform vec3 sky_light;      // all the light there is out of doors, against a day's. 1 by day

// How much a low sun reddens the haze. The moon does too, but the eye sees no colour that faint.
float sunset(float up) {
	return sky_light.g < 0.5 ? 0.0 : 1.0 - smoothstep(0.08, 0.5, up);
}

// The distant sea and the sky above it have to tend to the same colour.
vec3 horizon_haze(float scatter, float low) {
	vec3 blue = mix(vec3(0.54, 0.69, 0.83), vec3(0.85, 0.85, 0.82), scatter);
	return sky_light * mix(blue, vec3(0.91, 0.58, 0.32), low * (0.3 + 0.7 * scatter));
}

float storm_behind(vec2 from_eye) {
	return storm_edge.z - dot(from_eye, storm_edge.xy);
}

float storm_depth(vec2 from_eye) {
	return smoothstep(0.0, storm_edge.w, storm_behind(from_eye));
}

float storm_murk_to(float behind) {
	float c = clamp(behind / storm_edge.w, 0.0, 1.0);
	return 0.25 * storm_edge.w * c * c * c * c + max(behind - storm_edge.w, 0.0);
}

// Murk between the eye and a point, as an exponent: exp(-this) is what still shows through. The
// engine's own fog only knows how thick it is at the eye. This knows where it lies.
float storm_murk(vec2 from_eye, float away) {
	float here = storm_edge.z;
	float there = storm_behind(from_eye);
	float across = abs(here - there);
	float c = clamp(here / storm_edge.w, 0.0, 1.0);
	float even = across < 1.0 ? c * c * c : abs(storm_murk_to(here) - storm_murk_to(there)) / across;
	return 0.0014 * even * away;
}

// The part of that the engine's fog leaves out.
float storm_veil(vec2 from_eye, float away) {
	return 1.0 - exp(-max(0.0, storm_murk(from_eye, away) - storm_eye.z * away));
}
