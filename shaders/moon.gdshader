shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The moon, lit from where the sun is, so that its phase comes out right. It is added to the sky, so the
// dark part of the disc is the colour of the sky in front of it. Round it is its glare. A screen shows the
// moon no whiter than a bright star, and it is tens of thousands of times brighter: this is what tells the eye.
uniform vec3 sunward = vec3(0.0, 1.0, 0.0);
uniform float reach = 42.0;         // how many times wider than the disc the card is

// The seas, near enough: longitude and latitude on the moon in degrees, radius, and how dark.
const vec4 SEAS[11] = vec4[](
	vec4(-16.0, 33.0, 19.0, 1.0), vec4(18.0, 28.0, 11.0, 1.0), vec4(31.0, 9.0, 14.0, 1.0), vec4(59.0, 17.0, 8.0, 1.0),
	vec4(51.0, -8.0, 12.0, 0.8), vec4(35.0, -15.0, 6.0, 0.8), vec4(-17.0, -21.0, 12.0, 0.8), vec4(-39.0, -24.0, 7.0, 1.0),
	vec4(-57.0, 18.0, 22.0, 0.9), vec4(-45.0, -3.0, 14.0, 0.9), vec4(-26.0, 4.0, 11.0, 0.8));

varying vec3 right;
varying vec3 up;
varying vec3 way;

void vertex() {
	right = normalize(MODEL_MATRIX[0].xyz);
	up = normalize(MODEL_MATRIX[1].xyz);
	way = -MODEL_MATRIX[2].xyz;
	vec4 at = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * (way + MODEL_MATRIX[0].xyz * VERTEX.x + MODEL_MATRIX[1].xyz * VERTEX.y), 1.0);
	at.z = 0.0;
	POSITION = at;
}

// The face itself: how bright it is at a place on it, from the sun's side to the dark one.
float disc(vec2 p, float r2, float edge) {
	vec3 face = vec3(p, sqrt(max(0.0, 1.0 - r2)));       // on the moon: right, north, towards us
	float lit = smoothstep(-0.03, 0.30, dot(face.x * right + face.y * up - face.z * way, sunward));
	float dark = 0.0;
	for (int i = 0; i < 11; i++) {
		vec2 a = radians(SEAS[i].xy);
		float off = degrees(acos(clamp(dot(face, vec3(cos(a.y) * sin(a.x), sin(a.y), cos(a.y) * cos(a.x))), -1.0, 1.0)));
		dark = max(dark, SEAS[i].w * (1.0 - smoothstep(0.75 * SEAS[i].z, 1.15 * SEAS[i].z, off)));
	}
	return 1.5 * lit * (1.0 - 0.5 * dark) * (1.0 - smoothstep(1.0 - edge, 1.0, sqrt(r2)));
}

void fragment() {
	vec2 p = (UV * vec2(2.0, -2.0) + vec2(-1.0, 1.0)) * reach;
	float r2 = dot(p, p);
	float edge = fwidth(p.x) * 2.0;
	float low = exp(-0.10 / (max(way.y, 0.0) + 0.06)) * smoothstep(-0.01, 0.03, way.y);
	vec3 tint = mix(vec3(1.0, 0.66, 0.38), vec3(1.0, 0.96, 0.88), smoothstep(0.02, 0.35, way.y));
	// Veiling glare falls off about as the square of the angle, here in moon's radii.
	ALBEDO = 1.1 * tint * low * pow(r2 + 3.5, -0.85) * (1.0 - smoothstep(0.55 * reach, reach, sqrt(r2)));
	if (r2 < 1.3) {
		ALBEDO += tint * low * disc(p, r2, edge);
	}
}
