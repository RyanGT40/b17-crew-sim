extends RefCounted
## Lights to be seen from far off. Each is a small card that lamp.gdshader turns to the eye, never
## too small to notice and dimmed by the murk in between.
const LAMP = preload("res://shaders/lamp.gdshader")


## lights: [position, size in metres, colour, true for one that shows how high you are, and how much
## bigger than the others it looks from far off].
static func make(lights: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.mesh.material = ShaderMaterial.new()
	mm.mesh.material.shader = LAMP
	mm.mesh.material.render_priority = -90   # behind intervening cloud
	mm.instance_count = lights.size()
	for i in lights.size():
		mm.set_instance_transform(i, Transform3D(Basis(), lights[i][0]))
		mm.set_instance_color(i, lights[i][2])
		var l: Array = lights[i]
		mm.set_instance_custom_data(i, Color(l[1], 1.0 if l.size() > 3 and l[3] else 0.0, l[4] if l.size() > 4 else 1.0, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	return node
