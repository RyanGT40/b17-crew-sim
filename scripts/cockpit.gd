extends RefCounted
## Pick the moving handles in the same interpolated view the pilot sees. No screen zones.
const KEYS := {
	KEY_G: "gear", KEY_BRACKETLEFT: "flaps_up", KEY_BRACKETRIGHT: "flaps_down",
	KEY_COMMA: "trim_down", KEY_PERIOD: "trim_up", KEY_P: "autopilot",
	KEY_L: "tail_lock", KEY_H: "park", KEY_1: "start1", KEY_2: "start2", KEY_3: "start3", KEY_4: "start4",
}
const LABELS := {
	"gear": "Landing gear  [G]", "flaps_up": "Raise flaps ¼  [", "flaps_down": "Lower flaps ¼  ]",
	"trim_up": "Trim nose up  .", "trim_down": "Trim nose down  ,", "autopilot": "Altitude hold  [P]",
	"throttle": "All throttles  ·  drag up or down",
}
var grabbing := false
var target := 0.0


func pick(cam: Camera3D, parts: Dictionary, mouse: Vector2) -> String:
	# Distance to the lever in metres on a plane facing the camera. This keeps the
	# hit area aligned at different zooms, window sizes and aircraft attitudes.
	var ray := cam.project_ray_normal(mouse)
	var closest := 0.026
	var action := ""
	for key in parts.switches:
		var handle: MeshInstance3D = parts.switches[key].node
		var xf := handle.get_global_transform_interpolated()
		var to_handle: Vector3 = xf * handle.get_aabb().get_center() - cam.global_position
		var d := ray.cross(to_handle).length()
		if ray.dot(to_handle) > 0.0 and d < closest:
			closest = d
			action = key
	if not action.is_empty():
		return action
	# The two rows of throttle crossbars share one pivot. Pick the tips, not the
	# empty space around the lower linkage (which lies in front of other controls).
	var r = parts.controls.Throttle
	var pose: Transform3D = r.node.get_global_transform_interpolated() * r.rest.affine_inverse()
	var arm := Vector3(0, 0.62, 0.785).normalized()
	for sign_y in [-1, 1]:
		var tip: Vector3 = r.rest.origin + arm * 0.215 + arm.cross(Vector3.RIGHT) * 0.026 * sign_y
		var centre: Vector3 = pose * tip - cam.global_position
		var across: Vector3 = pose.basis.x.normalized()
		var x := clampf((ray * centre.dot(ray) - centre).dot(across), -0.104, 0.104)
		if ray.dot(centre) > 0.0 and ray.cross(centre + across * x).length() < 0.025:
			return "throttle"
	return ""


func drag(delta_y: float, height: float) -> void:
	target = clampf(target - delta_y * 3.0 / height, 0.0, 1.0)


func input(throttle: float) -> float:
	return clampf((target - throttle) * 60.0 / 0.35, -1, 1)


static func settings(b) -> String:
	var gear = "UP" if b.gear == 1.0 else "DOWN" if b.gear == 0.0 else "RAISING" if b.gear_up else "LOWERING"
	var flap = "%d%%" % roundi(b.flaps * 100)
	if not is_equal_approx(b.flaps, b.flap_target):
		flap += " → %d%%" % roundi(b.flap_target * 100)
	if b.down:
		return "BRAKES %s     TAIL WHEEL %s     FLAPS %s     POWER %d%%     ENGINES %d" % ["PARKED" if b.parked else "OFF",
			"LOCKED" if b.tail_lock else "FREE", flap, roundi(b.throttle * 100), b.engines_alive()]
	return "GEAR %s     FLAPS %s     TRIM %+.0f%%     POWER %d%%     A.P. %s" % [gear, flap, b.trim * 100, roundi(b.throttle * 100), "ON" if b.autopilot else "OFF"]
