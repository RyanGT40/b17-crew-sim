extends CharacterBody3D
## A crew member walking inside the aircraft.
##
## The body lives in an "interior proxy": a stationary copy of the cabin's collision,
## parked far below the world. Because the proxy never moves, ordinary character
## physics works with no moving-platform problems, however fast the plane flies or
## banks. The camera maps this local position onto the real, moving aircraft.
## For multiplayer, every crew member of a bomber shares the same proxy, and only
## their local positions need replicating.

var yaw := PI
var pitch := 0.0
var eye := 0.65
var bob := 0.0
var moving := false


func _ready() -> void:
	var cs = CollisionShape3D.new()
	var cap = CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 0.8
	cs.shape = cap
	add_child(cs)
	collision_layer = 2
	collision_mask = 2
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.3


## move: x = strafe right, y = forward. ceiling_at(z) gives the cabin ceiling height.
func walk(dt: float, move: Vector2, ceiling_at: Callable) -> void:
	var f = Vector3(-sin(yaw), 0, -cos(yaw))
	var r = Vector3(cos(yaw), 0, -sin(yaw))
	var dir = f * move.y + r * move.x
	if dir.length() > 1.0:
		dir = dir.normalized()
	var crawl = ceiling_at.call(position.z) - (position.y - 0.4) < 1.4   # low headroom: crouch and crawl
	var sp = 1.4 if crawl else 2.4
	velocity.x = dir.x * sp
	velocity.z = dir.z * sp
	velocity.y -= 9.8 * dt
	move_and_slide()
	if is_on_floor():
		velocity.y = 0.0
	var floor_y = position.y - 0.4
	# Hull.walk() in tools/blender/hull.py repeats these sums to check that the eye stays clear,
	# and tools/pairs_check.gd compares the two
	var target = minf(floor_y + 1.55, maxf(ceiling_at.call(position.z) - 0.2, floor_y + 0.35))
	eye = lerpf(eye, target, minf(1.0, dt * 12.0))
	moving = dir.length() > 0.1
	if moving:
		bob += dt * (5.0 if crawl else 8.0)


func place(local: Vector3, facing: float) -> void:
	position = local
	velocity = Vector3.ZERO
	yaw = facing
	pitch = 0.0
	eye = local.y - 0.4 + 1.5
