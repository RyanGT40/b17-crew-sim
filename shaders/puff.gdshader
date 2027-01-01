shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/storm.gdshaderinc"
#include "res://shaders/banks.gdshaderinc"
uniform sampler2D soft_edge;
uniform bool additive;
varying vec4 tint;

// Smoke and sparks are transparent: they don't leave depth for the cloud pass to
// read. Trace to the centre of the puff in the vertex shader, not to the sky behind it.
void vertex() {
	vec3 delta = MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD;
	float away = length(delta);
	float optical = max(storm_eye.z * away, storm_murk(delta.xz, away));    // as solid things get
	if (cloud_origin.w > 0.5 && away > 12.0 && max(cloud_origin.y, MODEL_MATRIX[3].y) > 150.0) {
		int count = int(min(ceil(away / 40.0), 96.0));
		vec3 stride = delta / float(count);
		float depth = length(stride) / 30.0;
		for (int i = 0; i < count && optical < 7.0; i++) {
			vec3 offset = (float(i) + 0.5) * stride;
			float raw = clearance(cloud_origin.xyz + offset);
			optical += depth * max(bank_density(raw, offset.xz), ceiling_density(offset));
		}
	}
	tint = vec4(COLOR.rgb, COLOR.a * exp(-optical));
}

void fragment() {
	float amount = tint.a * texture(soft_edge, UV).a;
	ALBEDO = tint.rgb * amount;
	ALPHA = additive ? 0.0 : amount;
}
