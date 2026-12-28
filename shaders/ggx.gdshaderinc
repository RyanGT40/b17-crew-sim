// The specular part of the engine's own lighting, for shaders that need a light() of their own.
// f0: reflectance head on. Returns the share of light mirrored, before the cosine term.
vec3 ggx(vec3 n, vec3 v, vec3 l, float roughness, vec3 f0) {
	vec3 h = normalize(v + l);
	float nl = max(dot(n, l), 1e-3);
	float nv = max(dot(n, v), 1e-3);
	float nh = clamp(dot(n, h), 0.0, 1.0);
	float lh = clamp(dot(l, h), 0.0, 1.0);      // rounding can take either past 1, and pow() of less than 0 is undefined
	float a2 = pow(roughness, 4.0);
	float d = nh * nh * (a2 - 1.0) + 1.0;
	float k = (roughness + 1.0) * (roughness + 1.0) / 8.0;
	vec3 f = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0);
	return f * a2 / (PI * d * d) * 0.25 / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k));
}
