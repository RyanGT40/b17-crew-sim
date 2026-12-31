extends RefCounted
## Every flight on the title screen, as data. A mission is one more entry here: where it
## starts, the weather, the load and what goes wrong. Nothing else needs to know its name.
##
## start: "runway" lined up, "apron" at the hangars, "final" six kilometres out, "cruise".
## wind: where the air is going, metres a second east and south. load: weight over 55,000 lb.
## fighters: seconds of flight above 300 m before the first. Leave it out for none.
## fail: an engine stops during the take-off run. cold: engines stopped. coach: show advice.
const LIST := {
	"runway": {"name": "Free flight · start on the runway", "start": "runway", "fighters": 60.0,
		"about": "Take off from Sable and go where you like. Fighters find you once you've climbed."},
	"cruise": {"name": "Free flight · start in cruise", "start": "cruise", "fighters": 30.0,
		"about": "Begin at 7,900 ft with the gear up. Fighters arrive after half a minute."},
	"circuit": {"name": "Circuits and landings", "start": "runway", "coach": true,
		"about": "Take off, fly round and land again, with advice on speeds. No fighters."},
	"final": {"name": "Landing practice", "start": "final", "coach": true, "load": 0.909,
		"about": "Start on the approach to Sable with the gear up. No fighters."},
	"crosswind": {"name": "Crosswind landing", "start": "final", "coach": true, "load": 0.909, "wind": Vector2(4.95, -5.91),
		"about": "The same approach with 17 mph of wind across the runway from the left."},
	"engine": {"name": "Engine failure on take-off", "start": "runway", "coach": true, "fail": true,
		"about": "One engine will stop during the run. Stop on the runway or carry on with three."},
	"cold": {"name": "Cold start and taxi", "start": "apron", "coach": true, "cold": true,
		"about": "Start the engines on the apron, taxi to the runway and take off. No fighters."},
	"nav": {"name": "Navigation practice", "start": "cruise",
		"about": "Two legs across Mercer Strait from the navigator's table. No fighters."},
	"radio": {"name": "Radio practice", "start": "cruise", "radio": true,
		"about": "Copy a message and pass it on. One fighter attacks while you work."},
}


static func of(id: String) -> Dictionary:
	return LIST.get(id, LIST.cruise)
