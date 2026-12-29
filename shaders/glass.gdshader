shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never;
// Plexiglass: nearly invisible square on, mirroring the sky at a glancing angle. Fine scratches
// and wipe marks catch the light, so that it reads as a pane and not as a hole.

uniform vec3 tint : source_color = vec3(0.80, 0.90, 0.88);
uniform sampler2D marks : hint_default_black, filter_linear_mipmap, repeat_enable;

varying vec3 at;                    // in the pane's own axes, so the marks turn with a turret
varying vec3 way;

void vertex() {
	at = VERTEX * 2.0;              // the sheet covers half a metre
	way = NORMAL;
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
	EMISSION = vec3(0.50, 0.56, 0.62) * 0.16 * mark;      // daylight scattered through them
	METALLIC = 0.0;
	ROUGHNESS = 0.07;
	SPECULAR = 0.9;
	ALPHA = 0.07 + 0.35 * edge + 0.10 * mark;
	// blend_premul_alpha: reflections are added at full strength on top of what shows through
}
