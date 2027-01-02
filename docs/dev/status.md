# Where it stands

What works and what doesn't. [The handoff](../../AGENTS.md) has the date it was last brought up
to date and the next steps. Update this page whenever you finish a piece of work.

Playable prototype. The host/client game has only been tested on one PC, with simulated lag.

## Working

- Flight (`bomber.gd`): the flight path lags the nose, banking turns the aircraft, and there is
  stall, trim, drag from gear and flaps, and yaw towards a dead engine. Take-off, climb, stall and
  landing roll are fitted to the wartime B-17G chart, all within 15%
- [Take-off and landing](../flying.md): wheels, brakes, tail wheel lock, bounces, burst tyres,
  collapsed gear, belly landings, ditching, starters and taxiing. Sable airfield (`field.gd`) has
  a tower, and `landing.gd` writes a landing report. Ground handling is tuned by feel
- Flights are data (`flights.gd`): free flight from the runway or in cruise, a cloud flight,
  circuits, landing, crosswind, engine failure, cold start, navigation practice by day and by night,
  radio practice, the storm mission and its landing by itself
- [Storm over Mercer Strait](../storm.md), the first mission (`mission.gd`, `orders.gd`,
  `dinghy.gd`): find a dinghy from a radio message, hold the transmitting key down over it so that
  ground stations can fix it, then come home on Morse courses with letters lost to static. For a
  pilot, a navigator and a radio operator, or one player doing all three
- Weather that moves (`weather.gd`, drawn by `storm.gd`): wind, gusts, cloud, rain, lightning,
  thunder and static from a front that crosses the strait. Flights without a `front` keep steady
  air. The two front windscreen panes have wipers, which start by themselves
- [Cumulus you can fly through](../sky.md) (`cumulus.gd`, `clouds.gdshader`): one tile that
  `tools/clouds.py` bakes into `models/cumulus.png`, carried by the wind aloft and drawn between
  solid scenery and the glazing. Every machine works out the sight lines through it from the same
  bytes, never on the graphics card (`transmission()` in `weather.gd`, `in_sight()` in `main.gd`):
  the HUD's markers and range, fighter fire, the call that fighters are coming, and the dinghy's
  flares. The banks shade the sea, the islands, each wing and the cabin. The sun moves with the
  flight's clock (`sunward()`). A flight can have a solid layer instead, with one gap (`layer()`)
- Graphics settings Low, Medium, High and Ultra on the title screen (`_setup_quality()` in
  `title.gd`), saved in `user://graphics.cfg`. They change cloud sampling, MSAA and SSAO, never what
  anyone can see
- [A sea that shows the wind](../sea.md) (`ocean.gdshader`): waves across the flight's surface
  wind, whitecaps and the sun's glitter fitted to published measurements, surf where the wind blows
  onto a shore, wet sand, weed off the rocks and darker shallows. The dinghy's dye lies down wind of
  it. The waterline is drawn where the chart and the wheels have it, and the sea is the same on
  every graphics setting
- [Sable at landing speed](../sable.md) (`field.gd`, `cladding.gdshader`): laid out to the Class A
  standard, with nothing but lights and edge boards within 600 ft of the runway's centreline, and
  nothing through the 1 in 50 approach funnel. Two T2 hangars of the published size, in black
  corrugated iron, with their doors at the ends towards the apron: six braced leaves under a head,
  with outriggers. An M2 tractor with three M5 bomb trailers, another tractor and drums stand by
  them. The grass is worn along the paving, tracks cross it, and the runway drains into catch pits
  along both edges. The buildings, vehicles and trees take cloud shadows, the storm's darkness and
  the rain's veil as the ground does
- [The aircraft's finish](../finish.md) (`markings.gd`, `airframe.gdshader`): the markings of
  42-97385 as the 398th's own records place them, in paints from the Munsell notations of ANA
  Bulletin 157. They are drawn from distance fields (`models/textures/markings.png`) laid flat on the
  skin, over the original sheet with its own markings painted out (`exterior.png`), so the edges stay
  sharp up close. The 1st Combat Wing's red covers the fin, rudder, tailplanes, elevators and wing
  tips. Soot trails back from each turbo under the wing, and oil from each engine over it
- Airfield lights for bad weather (`field.gd`, `lamps.gd`), laid out from a wartime RAF note
- A label for every control (`seats.gd`). Prompts show keys, or the buttons of the gamepad in use.
  There is a labelled picture of the gamepad, and a list of the actions at each seat
- Joysticks and gamepads (`sticks.gd`), reassigned from the title screen. Wheels and pedals do
  nothing until they are assigned. The checks use simulated input. No flight stick has been tried
- Engine and airframe damage, enemy fighters, guns, bombs
- Cockpit controls worked with the mouse (`cockpit.gd`): gear, flaps, trim, altitude hold and
  throttles. The switches have keys as well. The gauges are live
- The Norden sight (`norden.gd`): the bombardier marks a point, and the sight steers through the
  autopilot or, if the pilot is flying by hand, moves the direction indicator on the panel. Once
  armed, it releases one bomb by itself
- Ten stations: pilot, navigator, bombardier with chin turret, top turret, radio desk, radio
  hatch gun, ball turret, left waist, right waist and tail. Players walk between them. The host
  refuses a station that's out of reach. The navigator and bombardier can work in the nose at
  the same time, and so can two people in the radio room
- [Navigator's table](../navigator.md), stages 1 to 4: plot a course, keep a flight log, estimate
  position by dead reckoning and check it against the coast through the port window. The
  navigator calls a timed turn with `C`. The pilot acknowledges with `K` and flies the turn
- [Finding the wind](../navigator.md#find-the-wind) (`drift_meter.gd`, `flight_computer.gd`): line a
  grid up on the foam through a drift meter in the floor, on two headings, and cross the readings on
  the flight computer. Legs inked after that allow for the wind. The compass reads true only once the
  navigator has set the variation printed on the chart. **Navigation practice · wind and drift** is
  the exercise, and every other flight starts with the variation set
- [Finding yourself by radio](../navigator.md#find-yourself-by-radio) (`beacons.gd`, `radio_compass.gd`,
  `compass_box.gd`): three beacons to tune in, identify by their Morse and take bearings on, with a pointer
  that turns itself or a loop turned by ear. Bearings become lines on the chart, which can be brought up to
  one time and crossed. The errors come from working out the signal in a loop that tilts with the aircraft.
  Static spoils COMP in the storm and lightning kicks the pointer. **Navigation practice · radio bearings**
  is the exercise, over solid cloud that is open only above Sable. In the storm, one bearing and one of the
  radio operator's courses make a fix. The set in the nose shows the same pointer
- [Finding yourself by the stars](../navigator.md#find-yourself-by-the-stars) (`almanac.gd`, `star_card.gd`,
  `sextant.gd`): a star card at the table, a sextant and an astrocompass in the astrodome, and lines on a second
  sheet of the chart. The bubble hangs by the aircraft's own motion (`hang()` in `bomber.gd`) and the autopilot
  hunts on this flight, so one look in twenty is 36' out or more, and a minute or two averages most of it away. The compass is 6° out
  until the navigator checks it by a star. **Navigation practice · star sights** is the exercise, over open ocean
  with no radio. Sable is blacked out but for a red lamp on the tower that flashes two letters
- Night (`night.gd`, `stars.gdshader`, `moon.gdshader`): 2,887 stars, two planets and the moon as they stood on
  13 April 1944, drawn from the sums the navigator measures them by. Everything that daylight lights is lit by the
  moon in the same way and turned down (`sky_light`). In the cabin, the lamp over the chart and a glimmer on the
  flight deck. Only the star flight is at night
- Navigator tutorial (`nav_tutorial.gd`), solo, from the title screen. It uses the real controls,
  holds the flight while the player reads, and ends with the pilot acknowledging the second leg
- [Radio room](../radio.md), stage 1: tune the receiver, copy timed Morse, log it with `L` and
  pass it on with `C`. The pilot and navigator answer with `J`. On the mission, stations answer
  the transmitting key. The hatch gun is a separate station a step aft. In **Radio practice** a
  fighter attacks while the operator is busy
- Walking the full length of the fuselage: nose, crawlway under the pilots, flight deck, bomb
  bay catwalk, radio room, waist and tail. You duck through the doorways
- [The crew](../crew.md) (`crewmates.gd`, `figure.gd`, `models/crew/`): crewmates in the flying clothes of
  1944, built by script from a CC0 body. There are two men, one in a leather A-2 and one in a cloth jacket,
  and a player's number says which he is. Each holds the guns or controls of his station as they're drawn
  that frame, and walks, stoops and crawls between them on feet that stay where he puts them. Masks go on
  at 10,000 feet. By night the navigator stands with his head in the astrodome, facing his star. The three men in the
  dinghy are the same two
- Co-op multiplayer over ENet, with prediction, interpolation and lag compensation
- The B-17G model, with spinning propellers. Its own guns were about two thirds of real size,
  so full-size .50-calibre AN/M2s replace them (`models/guns/`), fed by ammunition chutes that
  follow them as they aim. The skin is opened, slotted or closed up where each gun comes through
- [A detailed cabin](../interior.md) (`models/interior/`): frames and stringers, doorways through
  the bulkheads, equipment chosen by this aircraft's serial number from the wartime parts book, and a
  bomb bay whose 8 bombs disappear as the load is dropped
- A top turret with a clear dome. Below it the whole turret turns with the guns, and the way aft goes
  over its platform
- 37 loose things in the cabin (first aid kits, oxygen bottles, extinguishers, hand cranks), each a
  node of its own, listed by `items.gd`. Nobody can pick them up yet
- Parts the original model left out: the navigator's astrodome, the bombardier's flat aiming
  pane, and the tail wheel's arm and well. The well's housing stands in the rear waist, and the
  walkway climbs over it
- Moving landing gear, flaps and control surfaces. Full travel takes the gear 9 s and the flaps
  12 s. The ailerons, elevators and rudder follow the pilot's inputs, and so do the pilots'
  columns, wheels and throttles (`b17_model.gd`, `pose()`)

## Not done, or weak

- **No landing by hand has been reported yet,** in the storm or out of it. A scripted pilot lands,
  but it knows where the runway and its lights are. Whether a player can find them is untested
- **One mission, one map and one airfield.** The dinghy is always in the same place, and no
  fighters attack
- **The brakes, tail wheel lock, starters and wipers have no cockpit switches.** One throttle
  moves all four engines
- **The log doesn't allow for turns,** which are nearly 2½ miles across at 30° of bank. The drift meter has been lined up by hand, but nobody has
  reported flying the whole exercise by a wind they found. The tutorial covers still air only
- **Nobody has used the radio compass by hand yet.** The scripted navigator finds Sable with it. Whether a
  player can hear the null, and has time for three bearings, is untested. The pilots have no indicator
- **The sextant's visual check passed three consecutive runs** with the test window isolated from physical input.
  **Nobody has used the sextant by hand yet,** so nobody knows how steadily a person can hold a star in the bubble,
  or whether there's time for three alone. Nobody has landed at night, either. Sights leave out refraction and the
  turning of the earth, and the sun and the moon can't be shot
- **The radio can send one long dash, not words.** Outside the mission the traffic is a fixed
  schedule of made-up stations, and nobody answers
- **Nothing to bomb** but sea and islands
- **The cabin's loose things do nothing yet.** `items.gd` can say which one a player is looking at.
  There is no prompt, hand or message for them
- **The bomb bay is 1.5 m long and the radio room 3.1 m.** Hangar Thirteen's station chart makes them
  about 2.9 and 1.9. Moving station 5 means planning both rooms again
- **Drawing cost on weak graphics.** At 1280x720 the integrated graphics of a Ryzen 7 9800X3D need
  13 to 17 ms for the fixed test views on Low and 20 to 25 on High, against 12 to 21 for `213da25`.
  The sea added up to 0.45 ms on Low and 1.8 on High, the most inside the storm, where Low takes
  about 16.7 ms. Sable added up to 0.3 ms on Low and 0.4 on High to the views that look at it. Two
  views that show only a corner of the taxiway took 0.2 to 0.3 ms less, about half of it because the
  lawn is now worked out only where there is lawn. The finish changed no view by more than 0.1 ms
  on Low, and added up to 0.2 ms on High. Walking past five men at work adds 0.5 ms to half the frames
  on Low and 1.0 on High, and beside two of them 1.5 and 2.5. In a turn under the banks, half the frames took no longer
  than 20.4 ms on Low and 28.6 on High. Medium took 18 to 22 before the sea. Flying
  through a bank, 95% of frames took up to 21 ms on Low, 31 on High and 37 on Ultra before the sea,
  so no setting holds 60 frames a second in cloud and Ultra doesn't hold 30. The solid layer costs
  about what the banks do, except just above its top: 22 ms on Low and 36 on High. A night costs what the same
  clouds do by day. A Radeon RX 9070 XT
  needed 1.6 to 2.1 ms at 2560x1440 in the fixed views before the sea, and up to 4 in cloud. The
  README has the tables
- **Cumulus is smooth and dry.** No bumps, rain or icing in a bank, no thunderstorms outside the
  front, nothing drawn beyond 23 km, and the sea doesn't reflect the banks
- **The sea has no swell,** and its waves don't rise and fall or move anything: the aircraft, the
  dinghy and a ditching feel none. Gusts don't show on it, there is no spray or wake, and the dye
  doesn't spread or fade
- **Sable's hangars are closed and empty, and nothing on the field moves.** No dispersal pans, bomb
  store or technical site, and the grass doesn't get wet or muddy in the rain
- No packaged build or GitHub release
- No CI. Twenty-nine scripted checks and the cloud, sea, Sable, finish and crew routes report a pass or
  failure, and `tools/check.py` runs them and says which passed. Someone has to look at the tour
  pictures
- **Apart from the markings, the outside is still the original sheet,** at about 40 pixels a metre.
  No wear and no de-icer boots: no photograph found shows either on 42-97385
- **The gauges are drawn unlit** (`instruments.gdshader` is `unshaded`), so they read the same in
  sun, shade and storm, and glow by night. Lighting them needs panel lamps first
- **A seat nobody has taken is empty,** and the crew have two faces between them. Nobody speaks
  or gets hurt, and the navigator kneels because his chair isn't modelled
- No chemical toilet: the rear fuselage is too narrow for one beside the centre aisle
- Internet play needs UDP port 24829 forwarded
- Fighter AI and the damage model are basic
- Two real computers have never been tested together
