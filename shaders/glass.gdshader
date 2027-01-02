shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never;
// Plexiglass: nearly invisible square on, mirroring the sky at a glancing angle. Fine scratches
// and wipe marks catch the light, so that it reads as a pane and not as a hole.

uniform vec3 tint : source_color = vec3(0.80, 0.90, 0.88);
uniform sampler2D marks : hint_default_black, filter_linear_mipmap, repeat_enable;
global uniform float storm_rain;
global uniform vec4 storm_light;
global uniform vec3 sky_light;

varying vec3 at;                    // in the pane's own axes, so the marks turn with a turret
varying vec3 way;

void vertex() {
	at = VERTEX * 2.0;              // the sheet covers half a metre
	way = NORMAL;
}

vec3 dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

// The pilots' windscreens each have a wiper: the blade's pivot in the middle of the lower edge, and
// the directions across and up the pane, for the port one. The other is its mirror image.
const vec3 WIPER = vec3(-8.176, 0.7715, 0.330);
const vec3 WIPER_U = vec3(0.5637, -0.1274, 0.8156);
const vec3 WIPER_V = vec3(0.517, 0.825, -0.228);
const float SWEEP = 1.0;
const float REACH = 0.33;

// x: how much of the rain is still on the glass here. y: the blade itself.
vec2 wiped(vec3 p, vec3 n) {
	if (p.x < -8.45 || p.x > -7.65 || n.x > -0.5 || n.y < 0.5 || n.y > 0.65 || p.y < 0.7) {
		return vec2(1.0, 0.0);
	}
	vec3 q = vec3(p.xy, abs(p.z)) - WIPER;
	vec2 m = vec2(dot(q, WIPER_U), dot(q, WIPER_V));
	float beat = TIME / 1.5;
	bool on = storm_rain > 0.05;
	float turn = on ? SWEEP * sin(TAU * beat) : 1.48;       // parked along the lower edge
	vec2 along = vec2(sin(turn), cos(turn));
	float out_ = dot(m, along);
	float off = abs(dot(m, vec2(along.y, -along.x)));
	float blade = step(0.0, out_) * step(out_, REACH) * step(off, out_ > 0.09 ? 0.0055 : 0.003);
	float at_angle = atan(m.x, m.y);
	if (!on || abs(at_angle) > SWEEP || length(m) > REACH) {
		return vec2(1.0, blade);
	}
	// It passes twice in each beat. The glass is clearest just behind it.
	float first = asin(at_angle / SWEEP) / TAU;
	float since = 1.5 * min(fract(beat - first), fract(beat - 0.5 + first));
	return vec2(min(0.32, since * 0.4), blade);
}

// Drops on the outside of the pane, x along the way the slipstream drives them. Each cell holds one
// that lands, clings and is blown off in a streak. Returns its shape, and which side of it is lit.
vec2 drops(vec2 p, float cell, float hurry, float amount) {
	vec2 q = p / cell;
	vec2 id = floor(q);
	vec3 h = dice(id);
	float age = fract(TIME * hurry * (0.6 + 0.8 * h.x) + h.z);
	float gone = smoothstep(0.55, 1.0, age);
	vec2 at_ = vec2(-0.25 + 0.5 * h.x + gone * 0.55, (h.y - 0.5) * 0.6);
	vec2 d = fract(q) - 0.5 - at_;
	d.x = d.x < 0.0 ? d.x / (1.0 + 7.0 * gone) : d.x;        // the tail it leaves
	float size = (0.09 + 0.13 * h.y) * smoothstep(0.0, 0.05, age) * (1.0 - 0.6 * gone);
	float body = 1.0 - smoothstep(size * 0.6, size, length(d));
	return vec2(body * step(h.z, amount * 0.62), d.y / max(size, 0.01));
}

void fragment() {
	float facing = abs(dot(normalize(VIEW), NORMAL));
	float edge = pow(1.0 - facing, 4.0);
	vec3 w = abs(way);              // laid on from the side the pane faces most
	vec3 dx = dFdx(at);             // measured before choosing, or a line would show where the side changes
	vec3 dy = dFdy(at);
	vec2 st = at.xy;
	vec2 sx = dx.xy;
	vec2 sy = dy.xy;
	if (w.y > max(w.x, w.z)) {
		st = at.xz;
		sx = dx.xz;
		sy = dy.xz;
	} else if (w.x > w.z) {
		st = at.zy;
		sx = dx.zy;
		sy = dy.zy;
	}
	float mark = textureGrad(marks, st, sx, sy).r;
	ALBEDO = tint * (0.015 + 0.10 * mark);
	EMISSION = sky_light * vec3(0.50, 0.56, 0.62) * 0.16 * mark;      // daylight scattered through them
	METALLIC = 0.0;
	ROUGHNESS = 0.07;
	SPECULAR = 0.9;
	ALPHA = 0.07 + 0.35 * edge + 0.10 * mark;
	vec2 wipe = wiped(at * 0.5, normalize(way));
	if (storm_rain > 0.0) {
		vec2 flow = w.x > max(w.y, w.z) ? st.yx : st;         // up a windscreen, back along the rest
		float amount = storm_rain * wipe.x;
		vec2 d = drops(flow, 0.050, 0.8, amount) + 0.8 * drops(flow + 7.31, 0.024, 1.5, amount);
		// Up close a drop is a little lens: the sky in its lower half, dark sea in the upper.
		float body = min(d.x, 1.0);
		EMISSION += storm_light.rgb * body * (0.05 + 0.50 * smoothstep(0.1, 0.9, -d.y));
		ALPHA = min(1.0, ALPHA + 0.24 * body);
	}
	if (wipe.y > 0.0) {
		ALBEDO = vec3(0.012);
		EMISSION = vec3(0.0);
		SPECULAR = 0.2;
		ROUGHNESS = 0.6;
		ALPHA = 1.0;
	}
	// blend_premul_alpha: reflections are added at full strength on top of what shows through
}
