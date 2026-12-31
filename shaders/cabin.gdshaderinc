// Everything inside the bomber, and its guns. cabin.gdshader is for solid things;
// cabin_cut.gdshader defines CUTOUT, for sheets with holes in them, and cabin_decal.gdshader
// defines DECAL, for stencils laid over another surface. Kept apart because a shader that can
// be seen through costs more to draw even where it isn't.
//
// The engine lights a surface with the whole sky, even inside a closed hull, which turns
// bare aluminium blue and leaves no shadows. This works out what daylight really reaches a
// point: some through each window, by its size, distance and direction, plus a little that
// has bounced around the compartment. Outside the hull it hands back to the real sky.
//
// Positions and directions are in aircraft space (x right, y up, -z forward), found with
// cabin_from_world, which main.gd sets every frame.

#include "res://shaders/ggx.gdshaderinc"

global uniform mat4 cabin_from_world;
global uniform vec4 cabin_light;            // how much of the usual daylight there is, and murk between here and an eye outside
global uniform vec4 storm_light;            // the colour of that murk

uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D sheet : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float metal = 0.0;
uniform float rough = 0.7;
#ifdef CUTOUT
uniform float cut = 0.5;                    // alpha below this is a hole
#endif
uniform vec3 glow : source_color = vec3(0.0);
uniform float sheets = 0.0;                 // how far one sheet of the skin differs in tone from the next
uniform mat4 swing = mat4(1.0);             // for canvas gathered round a gun: how the gun has moved.
                                            // UV2.x is the share of that each point follows

const vec3 DAY = vec3(1.55, 1.60, 1.66);        // what comes in through a window
const vec3 SKY = vec3(0.86, 0.92, 0.98);        // what a window looks like mirrored in metal

// Each opening: centre and area in square metres, then the way it faces into the cabin.
const int N = 17;
const vec4 AT[N] = {
	vec4(0.0, -0.35, -10.95, 1.20), vec4(-0.96, -0.08, -9.35, 0.20), vec4(0.96, -0.08, -9.35, 0.20), vec4(0.0, 0.70, -9.33, 0.15),
	vec4(-0.34, 0.91, -8.04, 0.26), vec4(0.34, 0.91, -8.04, 0.26), vec4(-0.62, 0.88, -7.30, 0.40), vec4(0.62, 0.88, -7.30, 0.40),
	vec4(-0.34, 1.19, -7.59, 0.15), vec4(0.34, 1.19, -7.59, 0.15), vec4(0.0, 1.45, -6.05, 0.55),
	vec4(0.0, 1.10, -1.48, 0.50),
	vec4(-0.90, 0.28, 2.68, 0.62), vec4(0.90, 0.28, 2.68, 0.62), vec4(0.0, 0.95, -0.60, 0.05),
	vec4(-0.29, 0.82, 10.20, 0.18), vec4(0.29, 0.82, 10.20, 0.18)
};
const vec3 IN[N] = {
	vec3(0.0, 0.0, 1.0), vec3(1.0, 0.0, 0.0), vec3(-1.0, 0.0, 0.0), vec3(0.0, -1.0, 0.0),
	vec3(0.3, -0.35, 0.88), vec3(-0.3, -0.35, 0.88), vec3(0.98, -0.2, 0.0), vec3(-0.98, -0.2, 0.0),
	vec3(0.36, -0.93, 0.08), vec3(-0.36, -0.93, 0.08), vec3(0.0, -1.0, 0.0),
	vec3(0.0, -1.0, 0.0),
	vec3(0.97, -0.25, 0.0), vec3(-0.97, -0.25, 0.0), vec3(0.0, -1.0, 0.0),
	vec3(0.9, -0.44, 0.0), vec3(-0.9, -0.44, 0.0)
};
// The compartments, nose to tail: where each ends, and which openings light it (the first, and
// one past the last). The bomb bay has none of its own; a little comes in by its two doors.
const float ENDS[5] = { -8.47, -5.80, -4.25, -0.82, 7.61 };
const ivec2 LIT_BY[6] = { ivec2(0, 4), ivec2(4, 11), ivec2(4, 12), ivec2(11, 12), ivec2(12, 15), ivec2(15, 17) };
const int BOMB_BAY = 2;

varying vec3 at;
varying vec4 hull;                          // section() here, and outdoors(), for light()
varying float outside;

int room(float z) {
	int i = 0;
	while (i < 5 && z > ENDS[i]) {
		i++;
	}
	return i;
}

// The hull's cross-section every metre from z = -11.5: half width, height of the widest
// point, and how far it reaches above and below that. Fitted to the cabin shell; the few
// centimetres of error don't show.
const int CUTS = 24;
const vec4 CUT[CUTS] = {
	vec4(0.52, -0.29, 0.56, 0.62), vec4(0.84, -0.42, 0.89, 0.78), vec4(1.06, -0.45, 1.10, 0.92), vec4(1.18, -0.40, 1.15, 1.02),
	vec4(1.15, -0.30, 1.55, 1.12), vec4(1.13, -0.28, 1.53, 1.15), vec4(1.11, -0.26, 1.51, 1.15), vec4(1.11, -0.28, 1.53, 1.14),
	vec4(1.13, -0.25, 1.50, 1.15), vec4(1.14, -0.23, 1.45, 1.11), vec4(1.15, -0.22, 1.39, 1.08), vec4(1.16, -0.20, 1.03, 1.05),
	vec4(1.13, -0.18, 0.98, 1.02), vec4(1.10, -0.16, 0.94, 0.99), vec4(1.07, -0.15, 0.90, 0.95), vec4(0.99, -0.13, 0.85, 0.89),
	vec4(0.91, -0.11, 0.79, 0.84), vec4(0.83, -0.12, 0.77, 0.75), vec4(0.77, -0.10, 0.69, 0.68), vec4(0.70, -0.10, 0.68, 0.58),
	vec4(0.67, -0.04, 1.09, 0.55), vec4(0.61, -0.05, 1.15, 0.50), vec4(0.55, -0.04, 1.16, 0.42), vec4(0.47, 0.12, 0.35, 0.34)
};

vec4 section(float z) {
	float k = clamp(z + 11.5, 0.0, float(CUTS) - 1.001);
	int i = int(k);
	vec4 a = CUT[i];
	vec4 b = CUT[i + 1];
	vec4 s = mix(a, b, k - float(i));
	if (i == 3) {
		s.z = mix(a.z, b.z, min(2.0 * (k - float(i)), 1.0));      // the windscreen rises over half a metre
	}
	if (i == 10) {
		s.z = z < -0.82 ? a.z : b.z;      // the radio room's roof stops at its rear bulkhead
	}
	if (i == 19) {
		s.z = z < 7.59 ? a.z : b.z;       // and the tail reaches up into the fin
	}
	return s;
}

// 0 inside the hull, 1 outside it. n settles it for the canvas that closes the tail, which has
// one face on each side.
float outdoors(vec3 p, vec3 n, vec4 s) {
	float d = length(vec2(p.x / s.x, (p.y - s.y) / (p.y > s.y ? s.z : s.w)));
	return max(smoothstep(1.03, 1.11, d), smoothstep(11.05, 11.25, p.z + 0.2 * n.z));
}

// Can the sun reach p from direction l? The shadow map settles that for most of the cabin,
// but not for a stringer a centimetre inside the skin, where its bias lets light leak
// through. There, only sun that comes in by an opening counts.
float sunlit(vec3 p, vec3 l, vec4 s) {
	vec2 size = vec2(s.x, l.y > 0.0 ? s.z : s.w);
	vec2 c = vec2(p.x, p.y - s.y) / size;
	vec2 d = l.xy / size;
	float a = max(dot(d, d), 1e-3);
	float b = dot(c, d);
	float way = (-b + sqrt(max(b * b - a * (dot(c, c) - 1.0), 0.0))) / a;      // metres to the skin
	float open = max(smoothstep(0.35, 0.60, way), outside);
	ivec2 own = LIT_BY[room(p.z)];
	for (int i = own.x; i < own.y && open < 1.0; i++) {
		float t = dot(AT[i].xyz - p, IN[i]) / min(dot(l, IN[i]), -0.05);
		float off = distance(p + l * t, AT[i].xyz);
		open = max(open, 1.0 - smoothstep(1.0, 1.4, off / sqrt(AT[i].w / 3.14)));
	}
	return open;
}

void daylight(vec3 p, vec3 n, vec3 r, float gloss, out vec3 diffuse, out vec3 mirror) {
	float sharp = mix(48.0, 2.5, sqrt(gloss));
	float fill = 0.0;
	diffuse = vec3(0.0);
	mirror = vec3(0.0);
	int here = room(p.z);
	float g = 1.0;
	if (here == BOMB_BAY) {
		g = 0.055;
	} else if (here == 1) {
		g = mix(0.035, 1.0, smoothstep(-0.42, -0.24, p.y));    // the crawlway is under the flight deck
	}
	for (int i = LIT_BY[here].x; i < LIT_BY[here].y; i++) {
		vec3 d = AT[i].xyz - p;
		float q = dot(d, d);
		vec3 l = d * inversesqrt(q + 1e-4);
		float face = clamp(dot(-l, IN[i]) * 1.2 + 0.05, 0.0, 1.0);
		float e = g * AT[i].w * face / (q + 0.35);
		diffuse += DAY * e * clamp(dot(n, l) * 0.8 + 0.2, 0.0, 1.0);
		mirror += SKY * g * face * pow(max(dot(r, l), 0.0), sharp) * clamp(AT[i].w * 1.6 / (q * 0.5 + 0.25), 0.0, 1.0);
		fill += g * AT[i].w / (q * 0.6 + 1.2);
	}
	vec3 bounce = vec3(0.052, 0.050, 0.046) + vec3(0.34, 0.335, 0.315) * fill;
	diffuse += bounce * (0.72 + 0.28 * n.y);
	mirror += bounce * (1.00 + 0.70 * r.y);         // the roof mirrors a lit floor less than the floor a lit roof
	diffuse *= cabin_light.x;
	mirror *= cabin_light.x;
}

void vertex() {
	VERTEX = mix(VERTEX, (swing * vec4(VERTEX, 1.0)).xyz, UV2.x);
	NORMAL = normalize(mix(NORMAL, mat3(swing) * NORMAL, UV2.x));
	at = (cabin_from_world * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 st = abs(UV.x) + abs(UV.y) < 1e4 ? UV : vec2(0.0);       // see airframe.gdshader
	vec4 c = texture(sheet, st) * tint;
#ifdef CUTOUT
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	ALPHA_ANTIALIASING_EDGE = 0.3;             // soft edges, for small lettering
	ALPHA_TEXTURE_COORDINATE = st * vec2(textureSize(sheet, 0));
#endif
#ifdef DECAL
	ALPHA = c.a;
#endif
	vec3 m = texture(orm, st).rgb;
	if (sheets > 0.0) {
		vec2 q = floor(st - vec2(0.25, 0.0833));      // the joints that skin() in textures.py draws
		float h = fract(sin(dot(q, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
		c.rgb *= 1.0 + sheets * h;
		m.g *= 1.0 - 1.5 * sheets * h;
	}
	ALBEDO = c.rgb;
	METALLIC = m.b * metal;
	ROUGHNESS = clamp(m.g * rough, 0.05, 1.0);
	NORMAL_MAP = texture(relief, st).rgb;
	AO = m.r;
	EMISSION = glow;
	FOG = vec4(storm_light.rgb, 1.0 - exp(-length(VERTEX) * cabin_light.y));      // none of it gets indoors

	mat3 turn = mat3(cabin_from_world) * mat3(INV_VIEW_MATRIX);
	vec3 n = normalize(turn * NORMAL);
	vec3 r = normalize(turn * reflect(-VIEW, NORMAL));
	hull = section(at.z);
	outside = outdoors(at, n, hull);
	if (outside < 1.0) {
		vec3 diffuse, mirror;
		daylight(at, n, r, ROUGHNESS, diffuse, mirror);
		IRRADIANCE = vec4(diffuse, 1.0 - outside);
		RADIANCE = vec4(mirror, 1.0 - outside);
	}

	// nothing valid to interpolate here: make the pixel dull
	if (!(dot(NORMAL, NORMAL) > 0.1 && dot(at, at) < 1e6)) {
		NORMAL = vec3(0.0, 0.0, 1.0);
		TANGENT = vec3(1.0, 0.0, 0.0);
		BINORMAL = vec3(0.0, 1.0, 0.0);
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
		ALBEDO = vec3(0.1);
		METALLIC = 0.0;
		ROUGHNESS = 1.0;
		EMISSION = vec3(0.0);
		FOG = vec4(0.0);
		IRRADIANCE = vec4(vec3(0.3), 1.0);
		RADIANCE = vec4(vec3(0.0), 1.0);
	}
}

// The engine's usual lighting (Lambert and GGX), with sunlit() added.
void light() {
	float nl = dot(NORMAL, LIGHT);
	if (nl > 0.0 && ATTENUATION > 0.0) {
		vec3 power = LIGHT_COLOR * ATTENUATION;
		if (LIGHT_IS_DIRECTIONAL) {
			mat3 turn = mat3(cabin_from_world) * mat3(INV_VIEW_MATRIX);
			power *= sunlit(at, normalize(turn * LIGHT), hull);
		}
		DIFFUSE_LIGHT += power * nl / PI;
		SPECULAR_LIGHT += power * nl * SPECULAR_AMOUNT * ggx(NORMAL, VIEW, LIGHT, ROUGHNESS, mix(vec3(0.04), ALBEDO, METALLIC));
	}
}
