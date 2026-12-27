extends SceneTree
## Poses the landing gear and control surfaces and saves close-up screenshots to _shots/,
## to check the moving parts after rebuilding the model. Needs a display.
## Run: godot --path . -s res://tools/parts_check.gd

const Model = preload("res://scripts/b17_model.gd")

## [name, gear (0 down, 1 up), pitch, roll, yaw]
const POSES := [
	["down", 0.0, 0.0, 0.0, 0.0],
	["half", 0.5, 1.0, 1.0, 1.0],
	["up", 1.0, -1.0, -1.0, -1.0],
]
## [name, camera position, look-at point], aircraft space (-Z forward, +X right).
const VIEWS := [
	["gear_left", Vector3(-4.7, -1.5, -5.9), Vector3(0.0, -1.5, -5.9), 75.0],
	["tail", Vector3(9.0, 3.5, 22.0), Vector3(0.0, 1.0, 7.5), 45.0],
	["left_wing", Vector3(-10.0, 5.0, 8.0), Vector3(-11.0, 0.0, -2.0), 50.0],
]

var b: Node3D
var cam: Camera3D
var step := 0
var wait := 0
var ready := false


func _initialize() -> void:
	await process_frame   # the root joins the tree after _initialize starts
	var root = Node3D.new()
	get_root().add_child(root)
	var env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	root.add_child(env)
	var sun = DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	root.add_child(sun)
	b = Node3D.new()
	root.add_child(b)
	b.set_meta("parts", Model.build(b))
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	var p: Dictionary = b.get_meta("parts")
	print("gear sides: ", p.gear.keys(), "  surfaces: ", p.surfaces.size())
	# Numeric check: how each surface's centre moves for +1 input (+pitch nose up,
	# +roll left wing down, +yaw left). Expected: elevators up, left aileron up,
	# right aileron down, rudder to the left (-x).
	for c in p.surfaces:
		var before = _centre(c.node)
		Model.pose(p, 0.0, 1.0, 1.0, 1.0)
		var after = _centre(c.node)
		Model.pose(p, 0.0, 0.0, 0.0, 0.0)
		print("%s moves %s for +input" % [c.node.name, (after - before).snapped(Vector3.ONE * 0.01)])
	for s in ["L", "R"]:
		var leg = p.gear[s].leg.node
		var down = _centre(leg)
		Model.pose(p, 1.0, 0.0, 0.0, 0.0)
		print("Gear_%s wheel+leg centre %s down -> %s up" % [s, down.snapped(Vector3.ONE * 0.01), _centre(leg).snapped(Vector3.ONE * 0.01)])
		Model.pose(p, 0.0, 0.0, 0.0, 0.0)
	ready = true


## A mesh's bounding-box centre in aircraft space.
func _centre(mi: MeshInstance3D) -> Vector3:
	return b.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb().get_center()


func _process(_dt: float) -> bool:
	if not ready:
		return false
	if wait > 0:
		wait -= 1
		return false
	var n = POSES.size() * VIEWS.size()
	if step > 0:
		var i = step - 1
		var name = "parts_%s_%s.png" % [VIEWS[i % VIEWS.size()][0], POSES[i / VIEWS.size()][0]]
		get_root().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://_shots/" + name))
		print("shot ", name)
	if step >= n:
		return true
	var pose = POSES[step / VIEWS.size()]
	var view = VIEWS[step % VIEWS.size()]
	Model.pose(b.get_meta("parts"), pose[1], pose[2], pose[3], pose[4])
	cam.fov = view[3]
	cam.look_at_from_position(view[1], view[2])
	step += 1
	wait = 3
	return false
