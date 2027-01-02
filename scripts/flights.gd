extends RefCounted
## Every flight on the title screen, as data. A mission is one more entry here: where it
## starts, the weather, the load and what goes wrong. Nothing else needs to know its name.
##
## start: "runway" lined up, "apron" at the hangars, "final" six kilometres out, "cruise".
## height: optional cruise starting altitude in metres above the sea. course: the true heading there.
## at: where a cruise starts, when it isn't the departure point, in metres east and south of it.
## estimate: where the crew thinks that is, already marked in the navigator's log. power: throttle and mph,
## for a slower cruise.
## variation: what the navigator's compass was left set to, when that isn't right for the strait.
## wind: where the air is going, metres a second east and south. load: weight over 55,000 lb.
## fighters: seconds of flight above 300 m before the first. Leave it out for none.
## fail: an engine stops during the take-off run. cold: engines stopped. coach: show advice.
## sun: height and bearing at zero on the flight clock. clouds: drift of broken cloud aloft,
## metres a second east and south. Training without a front or clouds has an open sky.
## deck: a solid layer of cloud instead: its base, its top, and the radius of the gap over Sable, metres.
## beacons: the radio beacons that are working, when it isn't all of them.
## night: moonlight and stars, over cloud or a clear sea but with no front. hour: what the clocks say at the start,
## when it isn't 0800. open: an ocean round the strait, and a chart of it. weave: how far the autopilot's hunting banks
## the aircraft, degrees. deviation: how much the compass reads high, whatever its variation is set to.
## front: weather that moves. way: the bearing it moves on. reach: how far along that its edge is
## when the brakes come off, in metres from the departure point. pace: metres a second. width: from
## the edge to the worst of it. ahead and astern: the wind either side of it.
## clock: how many seconds of that weather have already gone by.
## bombs: how many are aboard, when it isn't a full load.
## nets: the radio stations, when they aren't the usual ones in radio.gd. One that "answers" sends
## nothing until it is called: "course" gives the way home, "fix" takes the aircraft's position.
## dinghy: where one is drifting. orders: what the crew is told before they go, a heading and a
## paragraph each. log: what is pencilled at the top of the navigator's log.
const FRONT := {"way": 30.0, "reach": -3920.0, "pace": 22.0, "width": 5000.0, "ahead": Vector2(2.34, -1.35), "astern": Vector2(10.8, 2.9)}
const LIST := {
	"storm": {"name": "Mission · Storm over Mercer Strait", "start": "runway", "load": 0.909, "sun": Vector2(27, 115),
		"front": FRONT, "bombs": 0, "dinghy": Vector2(3571, -8849), "beacons": ["MERCER"],
		"nets": [
			{"name": "RED CROWN", "kc": 5350, "start": 20, "period": 60, "message": "RED CROWN DINGHY 2 MILES EAST OF GATE I"},
			{"name": "CASTLE", "kc": 4825, "answers": "fix"},
			{"name": "SABLE D/F", "kc": 3750, "answers": "course"},
			{"name": "MERCER", "kc": 325, "start": 0, "period": 10, "message": "MR", "dash": true},
		],
		"orders": [
			["SITUATION", "A crew ditched in the strait this morning. One dinghy was seen. Find it, and bring the bomber home before the weather shuts the field."],
			["RADIO", "Red Crown, 5350 kc, sends the dinghy's position at 20 past each minute. Pass it to the navigator."],
			["NAVIGATOR", "Plot it from Sable. Give the pilot a course."],
			["ALL HANDS", "Search below 1,000 ft. Look for green dye on the water and a red flare."],
			["OVER THE DINGHY", "Radio: tune to Castle, 4825 kc, and hold the key down for ten seconds. Its stations take bearings on you and send a launch to the spot."],
			["WEATHER", "A front from the south-west reaches Sable four minutes after you leave. Behind it: cloud at 600 ft, rain, one to two miles' visibility, gusts of 35 mph."],
			["GOING HOME", "Radio: Sable D/F, 3750 kc. Hold the key the same way. It answers QUJ and the true course to Sable in still air, sent twice. QFG means you are over the field."],
			["LANDING", "Land heading 310°. Stay under the cloud. A ring of white lights circles the field and leads to the approach."],
		],
		"log": ["Rescue patrol", "Red Crown has the dinghy's position.", "Plot to it from Sable.", "Call the course before take-off.", "Keep the log. You'll need it in cloud."],
		"about": "Find a ditched crew, then bring the bomber home through the weather. For a pilot, a navigator and a radio operator, or one player doing all three."},
	"foul": {"name": "Landing in the storm", "start": "final", "coach": true, "load": 0.909, "sun": Vector2(27, 115), "front": FRONT, "clock": 700.0, "beacons": ["MERCER"],
		"about": "The end of the storm mission by itself: low cloud, rain and gusts on the approach."},
	"runway": {"name": "Free flight · start on the runway", "start": "runway", "fighters": 60.0, "clouds": Vector2(5, -2),
		"about": "Take off from Sable and go where you like. Fighters find you once you've climbed."},
	"cruise": {"name": "Free flight · start in cruise", "start": "cruise", "fighters": 30.0, "clouds": Vector2(5, -2),
		"about": "Begin at 7,900 ft with the gear up. Fighters arrive after half a minute."},
	"banks": {"name": "Cloud flight · through the banks", "start": "cruise", "height": 1450.0, "clouds": Vector2(5, -2),
		"about": "Hold north at 4,760 ft. Watch the horizon disappear, then fly on the gauges until you break clear. No fighters."},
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
	"wind": {"name": "Navigation practice · wind and drift", "start": "cruise", "course": 301.0, "wind": Vector2(12.60, -4.59), "variation": 0,
		"log": ["Anvil, Fish Hook, Sable", "Left D.P. on 301 true for Anvil.", "No wind known, so none allowed for.", "Set the variation on your compass.", "Read the drift on two headings."],
		"about": "Three legs in a wind nobody has measured. Find it with the drift meter and allow for it. No fighters."},
	"bearings": {"name": "Navigation practice · radio bearings", "start": "cruise", "at": Vector2(-11000, -13000), "course": 95.0, "power": Vector2(0.6, 195),
		"wind": Vector2(-5.59, -9.68), "estimate": Vector2(-6500, -9000), "deck": {"base": 650.0, "top": 1500.0, "gap": 2600.0},
		"log": ["Home to Sable, by radio", "An hour over cloud since the last fix.", "DR is where we should be by now.", "Take bearings on three beacons.", "The cloud is open over Sable."],
		"about": "Lost above solid cloud. Find yourself by the radio beacons, then find the gap over Sable. No fighters."},
	"stars": {"name": "Navigation practice · star sights", "start": "cruise", "at": Vector2(-95000, -20000), "course": 79.0, "height": 3400.0, "power": Vector2(0.6, 195),
		"night": true, "hour": 2, "open": true, "wind": Vector2(6.0, -9.0), "clouds": Vector2(6.0, -9.0), "estimate": Vector2(-62000, 14000), "deviation": 6, "weave": 0.4,
		"beacons": [], "nets": [],
		"log": ["Home to Sable, by the stars", "Nine hours out. No radio, no land.", "Shoot three stars, well apart.", "Check the compass by one of them.", "Sable flashes SB in red."],
		"about": "Over the Atlantic by night, out of reach of any radio. Find yourself by the stars, then find Sable's light. No fighters."},
	"radio": {"name": "Radio practice", "start": "cruise", "radio": true,
		"about": "Copy a message and pass it on. One fighter attacks while you work."},
}


static func of(id: String) -> Dictionary:
	return LIST.get(id, LIST.cruise)
