extends RefCounted
## The radio beacons of Mercer Strait, as they're printed on the chart. Each sends its call and then a
## long dash to take a bearing on, over and over. The carrier underneath never stops, so a needle
## holds still through the call while the ear hears the tone break up.
const Radio = preload("res://scripts/radio.gd")
const CYCLE := 10        # seconds from one call to the next
const LIST := {
	"MERCER": {"at": Vector2(-8800, -11750), "kc": 325, "call": "MR"},
	"ANVIL": {"at": Vector2(-8977, -5629), "kc": 290, "call": "AL"},
	"EAST BANK": {"at": Vector2(8650, -6750), "kc": 378, "call": "EB"},
}
## On the air a long way off, and on nobody's card.
const STRANGER := {"at": Vector2(46000, -52000), "kc": 316, "call": "MK"}


## The beacons that are working on this flight.
static func on_air(flight: Dictionary) -> Array:
	if flight.has("beacons"):
		return flight.beacons.map(func(name): return LIST[name])
	return LIST.values() + [STRANGER]


## Every station the radio operator can find: the ones on his card, with Mercer among them, and then the
## other beacons.
static func nets(flight: Dictionary) -> Array:
	return flight.get("nets", Radio.NETS) + on_air(flight).filter(func(b): return b != LIST.MERCER).map(func(b):
		return {"name": b.call, "kc": b.kc, "start": 0, "period": CYCLE, "message": b.call, "dash": true, "card": false})


## The name printed beside a beacon, or a field's direction finder.
static func name_at(at: Vector2) -> String:
	for name in LIST:
		if LIST[name].at == at:
			return name
	return "SABLE" if at.is_finite() else ""
