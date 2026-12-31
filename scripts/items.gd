extends RefCounted
## Things in the cabin that a crew member could pick up. Nobody can yet. This is what a later
## version would work from: a name for the prompt, what the thing is for, and a way to tell which
## one a player is looking at. docs/interior.md says where each one was kept, and how to go on.
##
## Each is a node of its own in the interior model, Item_<kind>_<place>. They are modelled in
## tools/blender/items.py. The brackets they hang in are separate, and stay behind.

## Metres from the eyes: a standing man bending down or leaning over. The interior's builder reads
## this too, and fails if an item can't be both seen and reached from the way through the aircraft.
const REACH := 1.75

## hands: how many it takes to carry. While both are full a man can't work a gun.
const KINDS := {
	"firstaid": {"name": "First aid kit", "use": "Dress a wound, or give morphine", "hands": 1},
	"o2": {"name": "Walk-around oxygen bottle", "use": "Breathe away from your station", "hands": 1},
	"co2": {"name": "Carbon dioxide extinguisher", "use": "Put out a fire at close range", "hands": 2},
	"ctc": {"name": "Carbon tetrachloride extinguisher", "use": "Put out a fire. The fumes are poisonous", "hands": 2},
	"pistol": {"name": "Flare pistol", "use": "Fire a signal", "hands": 1},
	"signals": {"name": "Signal flares", "use": "Load the flare pistol", "hands": 1},
	"crank": {"name": "Hand crank", "use": "Wind down the wheels, flaps or bomb doors", "hands": 1},
	"extension": {"name": "Crank extension", "use": "Reach the sockets for the hand crank", "hands": 1},
	"radio578": {"name": "Emergency radio", "use": "Call for rescue from a dinghy", "hands": 2},
	"chute": {"name": "Parachute pack", "use": "Clip on before you jump", "hands": 1},
	"octant": {"name": "Octant", "use": "Measure the height of a star", "hands": 2},
	"ammo": {"name": "Box of .50 calibre", "use": "Refill a waist gun", "hands": 2},
}


## Every item in the aircraft, sorted by id. The order is the same on every machine, so a number in
## this list can stand for an item in a network message. home: where it belongs, in aircraft space.
static func gather(inner: Node, to_b: Transform3D) -> Array:
	var out := []
	for n: MeshInstance3D in inner.find_children("Item_*", "MeshInstance3D", true, false):
		var id := str(n.name).trim_prefix("Item_")
		out.append({"id": id, "kind": id.get_slice("_", 0), "place": id.substr(id.find("_") + 1),
			"node": n, "home": to_b * n.global_transform, "box": n.mesh.get_aabb()})
	out.sort_custom(func(a, b): return a.id < b.id)
	return out


## The item in reach along a line of sight, or -1. eye and dir are in aircraft space. Small things
## get a little room round them, so that a player needn't point at a flare pistol exactly. Where
## several are in line, such as the two hand cranks, it is the one looked at most squarely.
static func looked_at(items: Array, eye: Vector3, dir: Vector3) -> int:
	var best := -1
	var least := INF
	dir = dir.normalized()
	for i in items.size():
		var item: Dictionary = items[i]
		if not item.node.visible:
			continue
		var back: Transform3D = item.home.affine_inverse()
		if item.box.grow(0.03).intersects_segment(back * eye, back * (eye + dir * REACH)) == null:
			continue
		var to: Vector3 = item.home * item.box.get_center() - eye
		var off := to.cross(dir).length() + 0.25 * to.length()
		if off < least:
			least = off
			best = i
	return best
