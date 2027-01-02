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
global uniform vec4 cabin_light;            // sky fill, exterior fog, direct beam, land under the aircraft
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
uniform float joints = 1.0;                 // 0 leaves out the shade that skin() draws under stringers and frames
uniform float painted = 0.0;                // 1 if the orm sheet is a painted one: see paint() in textures.py
uniform mat4 swing = mat4(1.0);             // for canvas gathered round a gun: how the gun has moved.
                                            // UV2.x is the share of that each point follows

uniform float proud = 0.0;                  // metres nearer your eye than it is. A crewman's harness has a few
                                            // millimetres, so that his jacket can't show through as he bends

const vec3 DAY = vec3(1.55, 1.60, 1.66);        // what comes in through a window
const vec3 SKY = vec3(0.86, 0.92, 0.98);        // what a window looks like mirrored in metal
const vec3 BARED = vec3(0.36, 0.36, 0.35);      // aluminium where the paint has gone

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
// Where each compartment ends, nose to tail. Openings 0 to 3 light the nose, 4 to 10 the flight
// deck, 11 the radio room, 12 to 14 the waist, and 15 and 16 the tail. The bomb bay has none of its
// own; a little comes in by its two doors.
// Always read these tables with a number written in the code, as below. Looked up in a loop, they
// cost integrated graphics another 2 to 3 ms a frame.
const float ENDS[5] = { -8.47, -5.50, -3.95, -0.82, 7.61 };

varying vec3 at;
varying vec4 hull;                          // section() here, and outdoors(), for light()
varying float outside;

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

// Metres from p to the skin in direction d, looking along the hull's axis.
float across(vec3 p, vec3 d, vec4 s) {
	vec2 size = vec2(s.x, d.y > 0.0 ? s.z : s.w);
	vec2 c = vec2(p.x, p.y - s.y) / size;
	vec2 l = d.xy / size;
	float a = max(dot(l, l), 1e-3);
	float b = dot(c, l);
	return (-b + sqrt(max(b * b - a * (dot(c, c) - 1.0), 0.0))) / a;
}

// Whether a ray from p toward l goes out by one opening.
float through(vec4 from, vec3 facing, vec3 p, vec3 l) {
	float t = dot(from.xyz - p, facing) / min(dot(l, facing), -0.05);
	return 1.0 - smoothstep(1.0, 1.4, distance(p + l * t, from.xyz) / sqrt(from.w / 3.14));
}
#define SHINES(i) open = max(open, through(AT[i], IN[i], p, l))

// Can the sun reach p from direction l? The shadow map settles that for most of the cabin,
// but not for a stringer a centimetre inside the skin, where its bias lets light leak
// through. There, only sun that comes in by an opening counts.
float sunlit(vec3 p, vec3 l, vec4 s) {
	float open = max(smoothstep(0.35, 0.60, across(p, l, s)), outside);
	if (open < 1.0) {
		if (p.z > ENDS[3]) {
			if (p.z > ENDS[4]) {
				SHINES(15); SHINES(16);
			} else {
				SHINES(12); SHINES(13); SHINES(14);
			}
		} else if (p.z > ENDS[2]) {
			SHINES(11);
		} else if (p.z > ENDS[0]) {
			SHINES(4); SHINES(5); SHINES(6); SHINES(7); SHINES(8); SHINES(9); SHINES(10);
			if (p.z > ENDS[1]) {
				SHINES(11);
			}
		} else {
			SHINES(0); SHINES(1); SHINES(2); SHINES(3);
		}
	}
	return open;
}

// What one opening adds at p: light on a surface facing n, its picture in one that mirrors r, and
// what it sends bouncing round the compartment.
void opening(vec4 from, vec3 facing, vec3 p, vec3 n, vec3 r, float sharp, inout float lit, inout float shine, inout float fill) {
	vec3 d = from.xyz - p;
	float q = dot(d, d);
	vec3 l = d * inversesqrt(q + 1e-4);
	float face = clamp(dot(-l, facing) * 1.2 + 0.05, 0.0, 1.0);
	lit += from.w * face / (q + 0.35) * clamp(dot(n, l) * 0.8 + 0.2, 0.0, 1.0);
	shine += face * pow(max(dot(r, l), 0.0), sharp) * clamp(from.w * 1.6 / (q * 0.5 + 0.25), 0.0, 1.0);
	fill += from.w / (q * 0.6 + 1.2);
}
#define OPENING(i) opening(AT[i], IN[i], p, n, r, sharp, lit, shine, fill)

void daylight(vec3 p, vec3 n, vec3 r, float gloss, vec4 s, out vec3 diffuse, out vec3 mirror) {
	float sharp = mix(48.0, 2.5, sqrt(gloss));
	float lit = 0.0;
	float shine = 0.0;
	float fill = 0.0;
	float g = 1.0;
	if (p.z > ENDS[3]) {
		if (p.z > ENDS[4]) {
			OPENING(15); OPENING(16);
		} else {
			OPENING(12); OPENING(13); OPENING(14);
		}
	} else if (p.z > ENDS[2]) {
		OPENING(11);
	} else if (p.z > ENDS[0]) {
		OPENING(4); OPENING(5); OPENING(6); OPENING(7); OPENING(8); OPENING(9); OPENING(10);
		if (p.z > ENDS[1]) {
			OPENING(11);
			g = 0.055;                                             // the bomb bay
		} else {
			g = mix(0.035, 1.0, smoothstep(-0.42, -0.24, p.y));    // the crawlway is under the flight deck
		}
	} else {
		OPENING(0); OPENING(1); OPENING(2); OPENING(3);
	}
	fill *= g;
	// A window that faces down in a bank sees sea or grass, not blue sky. Keep
	// the local floor and frame reflections in the aircraft's frame of reference.
	vec3 up = mat3(cabin_from_world) * vec3(0.0, 1.0, 0.0);
	vec3 ground = mix(vec3(0.30, 0.53, 0.65), vec3(0.62, 0.64, 0.39), cabin_light.w);
	diffuse = DAY * (g * lit) * mix(ground, vec3(1.0), smoothstep(-1.0, 0.45, dot(n, up)));
	mirror = SKY * (g * shine) * mix(ground, vec3(1.0), smoothstep(-0.28, 0.22, dot(r, up)));
	vec3 bounce = vec3(0.052, 0.050, 0.046) + vec3(0.34, 0.335, 0.315) * fill;
	diffuse += bounce * (0.72 + 0.28 * n.y);
	// What bare metal mirrors where there is no window: a dark floor, a pale roof, and a frame
	// every half metre. Without them it looks like grey paint.
	vec3 far = p + r * min(across(p, r, s), 4.0);
	float rib = abs(fract(far.z * 2.0) - 0.5) * 2.0;
	float crisp = 1.0 - smoothstep(0.15, 0.60, gloss);
	mirror += bounce * mix(0.40, 1.70, smoothstep(-0.95, 0.75, far.y)) * (1.0 - 0.20 * joints * crisp * smoothstep(0.35, 0.95, rib));
	diffuse *= cabin_light.x;
	mirror *= cabin_light.x;
}

void vertex() {
	VERTEX = mix(VERTEX, (swing * vec4(VERTEX, 1.0)).xyz, UV2.x);
	NORMAL = normalize(mix(NORMAL, mat3(swing) * NORMAL, UV2.x));
	at = (cabin_from_world * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (proud > 0.0) {
		VERTEX += normalize((inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX) * proud;
	}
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
	float shade = mix(1.0, m.r, joints);
	if (painted > 0.0) {
		// chips and scratches, and bevelled edges where enough hands have been
		float bared = max(m.b, 0.85 * smoothstep(0.64, 0.92, (1.0 - COLOR.g) * m.r));
		c.rgb = mix(c.rgb, BARED, bared);
		m.g = mix(m.g, 0.42, bared);
		m.b = 0.92 * bared;
		shade = 1.0;
	}
	ALBEDO = c.rgb;
	METALLIC = m.b * metal;
	ROUGHNESS = clamp(m.g * rough, 0.05, 1.0);
	vec3 bump = texture(relief, st).rgb;
	NORMAL_MAP = bump;
	AO = shade * COLOR.r;                      // see tools/blender/shade.py
	EMISSION = glow;
	FOG = vec4(storm_light.rgb, 1.0 - exp(-length(VERTEX) * cabin_light.y));      // none of it gets indoors

	mat3 turn = mat3(cabin_from_world) * mat3(INV_VIEW_MATRIX);
	// the engine puts the relief on after this function, too late for daylight()
	bump.xy = bump.xy * 2.0 - 1.0;
	vec3 rough_n = normalize(TANGENT * bump.x + BINORMAL * bump.y + NORMAL * sqrt(max(1.0 - dot(bump.xy, bump.xy), 0.0)));
	vec3 n = normalize(turn * rough_n);
	vec3 r = normalize(turn * reflect(-VIEW, rough_n));
	hull = section(at.z);
	outside = outdoors(at, n, hull);
	if (outside < 1.0) {
		vec3 diffuse, mirror;
		daylight(at, n, r, ROUGHNESS, hull, diffuse, mirror);
		IRRADIANCE = vec4(diffuse, 1.0 - outside);
		RADIANCE = vec4(mirror, 1.0 - outside);
	}

	// nothing valid to interpolate here: make the pixel dull. The men in the dinghy wear this shader too, and
	// can be kilometres from the cabin
	if (!(dot(NORMAL, NORMAL) > 0.1 && dot(at, at) < 1e10)) {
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
			power *= cabin_light.z * sunlit(at, normalize(turn * LIGHT), hull);
		}
		DIFFUSE_LIGHT += power * nl / PI;
		SPECULAR_LIGHT += power * nl * SPECULAR_AMOUNT * ggx(NORMAL, VIEW, LIGHT, ROUGHNESS, mix(vec3(0.04), ALBEDO, METALLIC));
	}
}
