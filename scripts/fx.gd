extends Node3D
## Smoke, fire, sparks and splashes: camera-facing quads drawn with two MultiMeshes
## (normal and additive blending). Billboarding is done here on the CPU.

const Geo = preload("res://scripts/geo.gd")
const MAX := 600

var _mm_n: MultiMesh
var _mm_a: MultiMesh
var _parts = []   # [pos, vel, color, size, grow, life, max_life, additive, opacity]
var _tex: Texture2D


func _ready() -> void:
	_tex = Geo.soft_texture(64, 1, 1, false)
	_mm_n = _make(false)
	_mm_a = _make(true)


func _make(additive: bool) -> MultiMesh:
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	var q = QuadMesh.new()
	var m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	mm.mesh = q
	var mi = MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # instances placed every frame
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	add_child(mi)
	return mm


func puff(pos: Vector3, vel: Vector3, color: Color, size: float, grow: float, life: float, additive: bool, opacity := 1.0) -> void:
	if _parts.size() >= MAX * 2:
		return
	_parts.append([pos, vel, color, size, grow, life, life, additive, opacity])


func boom(pos: Vector3, big: bool) -> void:
	for i in (14 if big else 8):
		var v = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
		puff(pos, v * (30.0 if big else 14.0), Color(1.0, 0.6, 0.25), 40.0 if big else 8.0, 50.0 if big else 20.0, randf_range(0.4, 0.9), true)
		puff(pos, Vector3(v.x, absf(v.y), v.z) * (14.0 if big else 6.0), Color(0.22, 0.22, 0.22), 30.0 if big else 6.0, 40.0 if big else 14.0, randf_range(1.5, 3.0), false, 0.8)


func shift(d: Vector3) -> void:
	for p in _parts:
		p[0] -= d


func update(dt: float, cam: Camera3D) -> void:
	var cb = cam.global_basis
	var nn = 0
	var na = 0
	for i in range(_parts.size() - 1, -1, -1):
		var p = _parts[i]
		p[5] -= dt
		if p[5] <= 0.0:
			_parts.remove_at(i)
			continue
		p[0] += p[1] * dt
		p[3] += p[4] * dt
		var s = p[3]
		var c: Color = p[2]
		c.a = p[8] * p[5] / p[6]
		var t = Transform3D(Basis(cb.x * s, cb.y * s, cb.z), p[0])
		if p[7]:
			if na < MAX:
				_mm_a.set_instance_transform(na, t)
				_mm_a.set_instance_color(na, c)
				na += 1
		elif nn < MAX:
			_mm_n.set_instance_transform(nn, t)
			_mm_n.set_instance_color(nn, c)
			nn += 1
	_mm_a.visible_instance_count = na
	_mm_n.visible_instance_count = nn
