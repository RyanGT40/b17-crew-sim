extends Node3D
## Renders an imported model from several angles to _shots/ and quits.
## Run: Godot --path . res://tools/model_view.tscn -- --model=res://models/b17/scene.gltf

var model_path := "res://models/b17/scene.gltf"
var shots = []   # [name, camera position, look target, fov]
var cam: Camera3D
var _i := 0
var _t := 0.0
var holder: Node3D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--model="):
			model_path = a.substr(8)
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-35), 0)
	sun.shadow_enabled = true
	add_child(sun)
	holder = Node3D.new()
	holder.rotation.y = -PI / 2   # model's nose is -X; the game's nose is -Z
	add_child(holder)
	var m = load(model_path).instantiate()
	holder.add_child(m)
	var aabb = _aabb(holder)
	print("model AABB (game axes): ", aabb)
	var inside = OmniLight3D.new()
	inside.omni_range = 30
	inside.light_energy = 1.5
	inside.position = aabb.get_center()
	add_child(inside)
	cam = Camera3D.new()
	cam.near = 0.03
	add_child(cam)
	var c = aabb.get_center()
	shots = [
		["m0_front34", c + Vector3(-22, 6, -26), c, 50],
		["m1_side", c + Vector3(-40, 1, 0), c, 50],
		["m2_top", c + Vector3(0.1, 45, 0), c, 50],
		["m3_rear34", c + Vector3(20, 8, 24), c, 50],
		["m4_engine", c + Vector3(-9, 1, -14), c + Vector3(-7, 0, -6), 40],
	]
	# Interior: walk the fuselage centreline nose to tail, looking aft and forward.
	for z in [-9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0]:
		shots.append(["i_%+.0f_aft" % z, Vector3(0, 0.3, z), Vector3(0, 0.1, z + 5), 75])
	shots.append(["i_cockpit_fwd", Vector3(0, 0.9, -6.0), Vector3(0, 0.6, -12), 75])


func _aabb(n: Node) -> AABB:
	var out = AABB()
	var first = true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b = mi.global_transform * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


func _process(dt: float) -> void:
	_t += dt
	if _t < 0.4:
		return
	if _i > 0:
		var dir = ProjectSettings.globalize_path("res://_shots")
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png(dir + "/" + shots[_i - 1][0] + ".png")
	if _i >= shots.size():
		get_tree().quit()
		return
	var s = shots[_i]
	cam.position = s[1]
	cam.look_at(s[2], Vector3.UP)
	cam.fov = s[3]
	_i += 1
	_t = 0.0
