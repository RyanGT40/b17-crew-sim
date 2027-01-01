# Project handoff

Read this first if you are an AI agent, or a person, picking up this project. The
[README](README.md) explains the game to visitors. This file covers where the work stands,
what to watch out for, and what comes next.

**Last updated:** 2027-01-01. Update the status and next steps whenever you finish a piece
of work.

## What this is

A co-op B-17 crew game in Godot 4.8 (GDScript). Players fly the bomber, walk around inside
it in flight, and man its guns, solo or with up to six people. It is also a portfolio piece
for Ryan (RyanGT40), so the README and the code should read well to someone new to it.

Ryan wants a full simulation and puts realism first. Make the equipment easy to read and
handle, but leave the decisions to the crew. For example, the navigator's plotter measures
a course and the log works out arrival times. The player still has to identify the island.

## Where it stands

Playable prototype. The host/client game has only been tested on one PC, with simulated lag.

Working:

- Flight (`bomber.gd`): the flight path lags the nose, banking turns the aircraft, and there is
  stall, trim, drag from gear and flaps, and yaw towards a dead engine. Take-off, climb, stall and
  landing roll are fitted to the wartime B-17G chart, all within 15%
- [Take-off and landing](docs/flying.md): wheels, brakes, tail wheel lock, bounces, burst tyres,
  collapsed gear, belly landings, ditching, starters and taxiing. Sable airfield (`field.gd`) has
  a tower, and `landing.gd` writes a landing report. Ground handling is tuned by feel
- Flights are data (`flights.gd`): free flight from the runway or in cruise, a cloud flight,
  circuits, landing, crosswind, engine failure, cold start, navigation practice, radio practice,
  the storm mission and its landing by itself
- [Storm over Mercer Strait](docs/storm.md), the first mission (`mission.gd`, `orders.gd`,
  `dinghy.gd`): find a dinghy from a radio message, hold the transmitting key down over it so that
  ground stations can fix it, then come home on Morse courses with letters lost to static. For a
  pilot, a navigator and a radio operator, or one player doing all three
- Weather that moves (`weather.gd`, drawn by `storm.gd`): wind, gusts, cloud, rain, lightning,
  thunder and static from a front that crosses the strait. Flights without a `front` keep steady
  air. The two front windscreen panes have wipers, which start by themselves
- [Cumulus you can fly through](docs/sky.md) (`cumulus.gd`, `clouds.gdshader`): one tile that
  `tools/clouds.py` bakes into `models/cumulus.png`, carried by the wind aloft and drawn between
  solid scenery and the glazing. Every machine works out the sight lines through it from the same
  bytes, never on the graphics card (`transmission()` in `weather.gd`, `in_sight()` in `main.gd`):
  the HUD's markers and range, fighter fire, the call that fighters are coming, and the dinghy's
  flares. The banks shade the sea, the islands, each wing and the cabin. The sun moves with the
  flight's clock (`sunward()`)
- Graphics settings Low, Medium, High and Ultra on the title screen (`_setup_quality()` in
  `main.gd`), saved in `user://graphics.cfg`. They change cloud sampling, MSAA and SSAO, never what
  anyone can see
- [A sea that shows the wind](docs/sea.md) (`ocean.gdshader`): waves across the flight's surface
  wind, whitecaps and the sun's glitter fitted to published measurements, surf where the wind blows
  onto a shore, wet sand, weed off the rocks and darker shallows. The dinghy's dye lies down wind of
  it. The waterline is drawn where the chart and the wheels have it, and the sea is the same on
  every graphics setting
- [Sable at landing speed](docs/sable.md) (`field.gd`, `cladding.gdshader`): laid out to the Class A
  standard, with nothing but lights and edge boards within 600 ft of the runway's centreline, and
  nothing through the 1 in 50 approach funnel. Two T2 hangars of the published size, in black
  corrugated iron, with their doors at the ends towards the apron: six braced leaves under a head,
  with outriggers. An M2 tractor with three M5 bomb trailers, another tractor and drums stand by
  them. The grass is worn along the paving, tracks cross it, and the runway drains into catch pits
  along both edges. The buildings, vehicles and trees take cloud shadows, the storm's darkness and
  the rain's veil as the ground does
- [The aircraft's finish](docs/finish.md) (`markings.gd`, `airframe.gdshader`): the markings of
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
- [Navigator's table](docs/navigator.md), stage 1: plot a course, keep a flight log, estimate
  position by dead reckoning and check it against the coast through the port window. The
  navigator calls a timed turn with `C`. The pilot acknowledges with `K` and flies the turn
- Navigator tutorial (`nav_tutorial.gd`), solo, from the title screen. It uses the real controls,
  holds the flight while the player reads, and ends with the pilot acknowledging the second leg
- [Radio room](docs/radio.md), stage 1: tune the receiver, copy timed Morse, log it with `L` and
  pass it on with `C`. The pilot and navigator answer with `J`. On the mission, stations answer
  the transmitting key. The hatch gun is a separate station a step aft. In **Radio practice** a
  fighter attacks while the operator is busy
- Walking the full length of the fuselage: nose, crawlway under the pilots, flight deck, bomb
  bay catwalk, radio room, waist and tail. You duck through the doorways
- Co-op multiplayer over ENet, with prediction, interpolation and lag compensation
- The B-17G model, with spinning propellers. Its own guns were about two thirds of real size,
  so full-size .50-calibre AN/M2s replace them (`models/guns/`), fed by ammunition chutes that
  follow them as they aim. The skin is opened, slotted or closed up where each gun comes through
- [A detailed cabin](docs/interior.md) (`models/interior/`): frames and stringers, doorways through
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

Not done, or weak:

- **No landing by hand has been reported yet,** in the storm or out of it. A scripted pilot lands,
  but it knows where the runway and its lights are. Whether a player can find them is untested
- **One mission, one map and one airfield.** The dinghy is always in the same place, and no
  fighters attack
- **The brakes, tail wheel lock, starters and wipers have no cockpit switches.** One throttle
  moves all four engines
- **The navigator can't measure the wind,** though the storm has some. True headings only, and no
  radio or celestial fixes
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
  on Low, and added up to 0.2 ms on High. In a turn under the banks, half the frames took no longer
  than 20.4 ms on Low and 28.6 on High. Medium took 18 to 22 before the sea. Flying
  through a bank, 95% of frames took up to 21 ms on Low, 31 on High and 37 on Ultra before the sea,
  so no setting holds 60 frames a second in cloud and Ultra doesn't hold 30. A Radeon RX 9070 XT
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
- No CI. Twenty-four scripted checks and the cloud, sea, Sable and finish routes report a pass or
  failure. Someone has to look at the tour pictures
- **Apart from the markings, the outside is still the original sheet,** at about 40 pixels a metre.
  No wear and no de-icer boots: no photograph found shows either on 42-97385
- **The gauges are drawn unlit** (`instruments.gdshader` is `unshaded`), so they read the same in
  sun, shade and storm. Lighting them needs panel lamps first
- No crew figures at unmanned stations
- No chemical toilet: the rear fuselage is too narrow for one beside the centre aisle
- Internet play needs UDP port 24829 forwarded
- Fighter AI and the damage model are basic
- Two real computers have never been tested together

## How it got here

1. A Three.js mockup of a B-29 crew game (not in this repository)
2. Ported to Godot 4.8. Unreal was considered, but Godot's text-based project files are
   easier to edit and review outside the editor.
3. Added co-op multiplayer
4. Added the fixed 60 Hz tick and lag compensation
5. Switched from the code-built B-29 to helijah's free B-17G model
6. Published to GitHub, with the README written as a case study
7. Blender pipeline (`tools/blender/`): the model is rebuilt into `b17_parts.gltf` with
   the gear and control surfaces as separate parts on their pivots, and lighter engines
8. Interior props generated from primitives by `tools/blender/build_interior.py`, fitted
   to the hull by raycasts. The waist deck was raised to sit on them
9. Checked against published B-17G dimensions (`tools/blender/measure.py`). Corrected the
   tail wheel (0.55 to 0.66 m), the horizontal tail span (12.83 to 13.11 m) and the main
   wheel track (6.30 to 6.44 m). Everything else measured is within 0.5% or 0.3°, except
   as noted under "Checked against" below
10. Realism pass: true-size guns with feed chutes, a rebuilt cabin with its own textures and
    stencils, proper openings where the guns leave the hull, and shaders for bare metal, glass
    and daylight inside the hull. "Sources" below lists what the details are based on. The tail
    guns now swing 29 degrees any way, not 32 sideways and 34 up and down, so that they
    don't cut through the skin
11. Second detail pass: the tail wheel, nose glass, astrodome and anti-glare paint, tail frames
    built as true ovals, a proper entry door, and a check that no part is left hanging in the
    air (it found 92). Links and guns seen from outside are drawn as simpler stand-ins
12. Measured the drawing cost on two graphics chips, and replaced the pilots' painted gauges
    with working ones
13. First stage of the full simulation: a new flight model, flaps, cockpit controls you click,
    walking as the only way to change station, the Norden sight, and the navigator's plan
14. Navigator stage 1 (`2b62ba4`): a working chart, watch and log at the port table. The
    crew can practise the two legs across Mercer Strait without fighters
15. Navigator tutorial, and radio operator stage 1: the receiver, the log and the hatch gun
16. Take-off and landing: ground handling, Sable airfield, practice flights, joystick and gamepad
    support, and thrust and drag refitted to the wartime chart
17. The runway no longer shakes or shimmers, every control has a label, and the first mission:
    moving weather, airfield lights, stations that answer, and a dinghy to find
18. Interior pass: the skin that ran across the inside of the top turret's dome is gone, the turret
    turns as one piece, equipment follows the parts book, loose things are separate objects, and
    surfaces start from CC0 photographs. Both bomb bay bulkheads moved 0.30 m aft to make room for
    the turret
19. The sky, the first part of the graphics plan: cumulus that drifts with the wind and hides the
    same things on every machine, a sun that follows the flight's clock, the banks' shadows on the
    sea, the islands and the aircraft, and four graphics settings
20. The sea and coast, the second part of the graphics plan: waves and whitecaps from the flight's
    surface wind, fitted to published measurements, surf, wet sand, weed and darker shallows, the
    dinghy's dye drawn out down wind, and a flight test past the islands and out to the dinghy
21. Sable at landing speed, the third part of the graphics plan: the layout held to the Class A
    standard, which moved the wind sock and the fire tender out of the way, T2 hangars with their
    doors at the ends, apron equipment, worn ground, tracks and drains, and a flight test that taxis
    past the hangars and lands in clear air and in rain
22. The aircraft's finish, the fourth part of the graphics plan: 42-97385's markings redrawn from
    the 398th's records apart from the metal, the 1st Combat Wing's red on the whole tail, soot and
    oil from wartime photographs, and a flight test that turns out of a bank's shadow into the sun
    with the gauges measured

## Next steps

Suggested order. Ask Ryan before starting something large.

1. **Fly the storm mission and the cloud flight by hand, and land at Sable,** alone and then with a
   crew, and adjust them. So far a scripted pilot's results have set the weather, the search and the
   static. Can a player find the runway, and the dinghy's dye, by eye? Can a navigator tell Gate
   Island and Fish Hook apart through the port window? Is the radio operator busy for long enough?
   Does a bank read as cloud at speed, and is the aircraft easy to fly on the gauges inside it?
2. **The rest of the graphics plan.** After the sky, the sea, Sable and the aircraft's finish it
   goes on to the crew in period flying gear. Give it a flight test the crew can fly, as
   `cloud_route.gd`, `sea_route.gd`, `sable_route.gd` and `finish_route.gd` do, and time it in
   motion on integrated graphics. Wear on the skin and de-icer boots wait for photographs of this
   aircraft that show them
3. **Navigation stage 2:** a drift meter, a wind triangle and magnetic variation. The wind is there
   (`weather.gd`). Test that a crosswind carries the bomber off course and the navigator can use
   observations to improve the next leg. [Later stages](docs/navigator.md#later-stages) cover
   radio and celestial fixes.
4. **More missions.** Ryan wants several on different maps, some starting on the runway and some in
   cruise. Something to bomb, with results the crew can see.
5. **Let the crew pick things up.** Ryan's example is a first aid kit used to heal another player.
   That needs wounds first. [The guide](docs/interior.md#making-the-loose-things-work) lists what's
   there to build on.
6. **Try a real flight stick,** and add cockpit switches for the ground controls and wipers.
7. **Bring the drawing cost down** on integrated graphics. In cloud, no setting holds 60 frames a
   second, and Ultra doesn't hold 30. Inside the storm, Low takes about 16.7 ms, and the waves and
   whitecaps near the aircraft are about half a millisecond of that. Inside the aircraft, Low takes
   5 to 6 ms less than Medium. It leaves out MSAA and SSAO and steps the clouds more coarsely. How
   that splits hasn't been measured.
8. **Windows build on the Releases page**, so people can play without installing Godot.
   Needs Godot's export templates.
9. **Test multiplayer on two real computers**, first on a home network.
10. **Crew figures at unmanned stations.**
11. **Internet play without port forwarding**, through a relay or Steam networking.
12. **Sound, fighter AI and a deeper damage model** (fires, control surfaces, repairs).
13. **Radio stage 2:** transmitting, position reports and radio silence. See the
    [later stages](docs/radio.md#later-stages).

Open decision for Ryan: whether to buy a better aircraft model. Two were shortlisted on
CGTrader: [a detailed exterior](https://www.cgtrader.com/3d-models/aircraft/historic-aircraft/boeing-b-17-flying-fortress-ww2)
($60 when checked) and [a model with a full interior](https://www.cgtrader.com/3d-models/aircraft/historic-aircraft/inside-the-b17-all-compartments)
($10.50 when checked). Neither has been bought. Read the licence before using either one:
raw files from a paid model generally can't be put in a public repository.

## Setting up another machine

A clone carries everything you need to build and run the aircraft, including helijah's untouched
`scene.gltf`, so nothing has to be downloaded. What the clone cannot carry:

- **Godot 4.8** and **Blender 5.3** on the path, as `godot` and `blender`. Earlier Blender
  versions will not run the model scripts. The Godot checks below need a GPU and a display,
  except where they say otherwise
- **Python 3 with NumPy and Pillow**, only to rebuild the cloud tile with `tools/clouds.py`
- **UDP port 24829** forwarded, for play across the internet
- **The modelling skill** in `tools/skills/scripted-3d-models/`, which is how the Blender
  script, render and raycast loop in this repository is meant to be driven. It is kept here
  so it travels with the clone. An agent reading this file should load it before changing
  anything under `tools/blender/`. In Hermes, copy it to `~/.hermes/skills/creative/`

Work in progress is the thing most easily lost between machines: commit and push before
moving, and read this file's status and next steps on arrival.

## Running and checking it

`godot` stands for the Godot 4.8 executable. The game needs a GPU and a display. On a
machine without them you can still import the project and run the checks marked "no display".

```
# After a fresh clone, import the assets first
godot --headless --path . --import

# Do the scripts load? No display. Look for ERROR or SCRIPT ERROR.
godot --headless --path . --quit-after 90

# Walk the whole aircraft, get in and out of every station, and try to take ones that are out
# of reach. No display
godot --headless --path . -s res://tools/walk_check.gd

# Is anything of the hull left inside the top turret's dome, and can every loose item in the cabin be
# looked at and reached? No display
godot --headless --path . -s res://tools/items_check.gd

# Flight: cruise, drag, turns, stall, a lost engine, prediction replay, and a remote pilot's
# late inputs. No display
godot --headless --path . -s res://tools/flight_check.gd

# Gauges. No display, but leave out --headless and it saves pictures too
godot --headless --path . -s res://tools/instrument_check.gd

# Take-off, climb and landing against the B-17G chart, and what goes wrong. No display
godot --headless --path . -s res://tools/ground_check.gd

# Take off, land, lose an engine, cold start and taxi, with a simulated joystick. Omit --headless
# for pictures
godot --headless --path . --fixed-fps 60 -s res://tools/airfield_check.gd

# Every gamepad button at every seat, a label for each, and buttons held down while a menu opens or
# the gamepad is unplugged. Omit --headless for pictures
godot --headless --path . --fixed-fps 60 -s res://tools/pad_check.gd

# The storm: wind, gusts, cloud, static, thunder, and whether two machines agree. No display
godot --headless --path . -s res://tools/storm_check.gd

# Cumulus: where the banks are, drift, sight lines through them, the sun, shadows and the cloud
# flight with the real flight model. No display
godot --headless --path . -s res://tools/cloud_check.gd

# A target behind a bank is hidden on every graphics setting and near ones are not, then smoke, the
# origin shift and the storm. Needs a display
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cloud_view_check.gd

# Fly the cloud flight, time the GPU in motion and save 19 pictures to _shots/clouds/, or to a
# folder given after --. Needs a display
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cloud_route.gd

# The sea and the coast from pictures: the coast against the chart, the waves against the wind,
# whitecaps and glitter against published measurements, surf, wet sand, the shallows and the dye.
# Saves pictures to _shots/sea/, or to a folder given after --. Needs a display
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/sea_check.gd

# Fly past Gate Island and Fish Hook, then run in on the dinghy in the storm, time the GPU in motion
# and save 10 pictures to _shots/sea_route/, or to a folder given after --. Needs a display
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/sea_route.gd

# Sable against the Class A standard and the T2's published size: the hangars and their doors, the
# equipment, nothing but lights and boards beside the runway or through the approach funnel, the
# drains and the tracks. No display
godot --headless --path . -s res://tools/field_check.gd

# A cold start on Sable's apron, a slow taxi past the hangars, then landings in clear air and in the
# storm's rain. Times the GPU in motion and saves 15 pictures to _shots/sable_route/, or to a folder
# given after --. Needs a display
godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/sable_route.gd

# Every marking where the 398th's records put it, drawn by what paints it: the insignia, the codes,
# the fin's triangle, serial and letter, and the red. Then an edge at 3 m, the soot and oil against
# the same skin without them, and the gauges in a turn in sun and in shade. Needs a display.
# -- --shots saves pictures to _shots/finish/, or to a folder given after it
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/finish_check.gd

# A 30 degree turn out of a bank's shadow into the sun with a simulated joystick: the gauges and the
# cabin's light in both, pictures round the aircraft, and the GPU timed in motion. Saves 8 pictures
# to _shots/finish_route/, or to a folder given after --. Needs a display
godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/finish_route.gd

# The whole storm mission alone, from the orders to the report. Omit --headless for pictures
godot --headless --path . --fixed-fps 60 -s res://tools/mission_check.gd

# Does the runway shimmer as the camera creeps along it, or Sable as it taxis past the hangars and
# flies low over the tracks? Are the boards, drains, catch pits, tracks and worn ground painted where
# field.gd has them, and is the iron ribbed up close? Needs a display. -- --shots saves pictures
godot --path . --resolution 1280x720 -s res://tools/ground_view_check.gd

# Click the switches, drag the throttles, fly two bomb runs. Same about the display
godot --headless --path . --fixed-fps 60 -s res://tools/sim_check.gd

# Plot and fly the Gate Island and Fish Hook legs. Omit --headless for pictures.
godot --headless --path . --fixed-fps 60 -s res://tools/navigator_check.gd

# Navigator, bombardier and late-joining pilot, then a handoff and a restart. No display.
# Run the five co-op checks one at a time, with no other host and without --fixed-fps.
godot --headless --path . -s res://tools/nav_crew_check.gd

# The whole navigator tutorial, with real mouse and key input. No display
godot --headless --path . --fixed-fps 60 -s res://tools/nav_tutorial_check.gd

# Copy, log and pass a message, then shoot down the fighter. Omit --headless for pictures
godot --headless --path . --fixed-fps 60 -s res://tools/radio_check.gd

# Radio operator, late navigator, relief operator, remote hatch gun and a restart. No display
godot --headless --path . -s res://tools/radio_crew_check.gd

# A guest with 100 ms of lag each way lands in a crosswind. No display. About two and a half minutes
godot --headless --path . -s res://tools/landing_crew_check.gd

# The same landing in the storm. About three minutes
godot --headless --path . -s res://tools/landing_crew_check.gd -- foul

# The mission with a guest at the radio and a guest pilot who joins late, both with 100 ms of lag
# each way. No display. About two minutes
godot --headless --path . -s res://tools/mission_crew_check.gd

# Co-op: starts its own second player, who joins late and must have the host's clouds, then bombs
# and flies with 100 ms of lag each way. No display. Takes about a minute, and nothing else may be
# hosting
godot --headless --path . -s res://tools/coop_check.gd

# Solo tour: about 25 seconds, saves screenshots to _shots/. Four of the README's pictures are
# from a run with --resolution 1280x720
godot --path . -- --tour

# Multiplayer with 100 ms of lag each way: two terminals, the host first. --norewind on the
# host turns lag compensation off
godot --path . -- --tour=laghost --lag=100
godot --path . -- --tour=lagclient --join=127.0.0.1 --lag=100

# GPU time for five fixed views, then three more in fine weather and in the storm. Add
# -- --quality=low (or medium, high, ultra) to time another graphics setting
godot --path . --disable-vsync --resolution 1280x720 --audio-driver Dummy -s res://tools/render_check.gd

# Pictures of the cabin and top turret from fixed places, for comparing two builds. Needs a display.
# Saves to _shots/cabin/, or to a folder given first. Name some views to take only those
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cabin_views.gd

# Where did the guns and propellers end up?
godot --headless --path . -s res://tools/probe.gd

# Gear, flaps and control surfaces: prints which way each moves, saves close-ups to _shots/
godot --path . -s res://tools/parts_check.gd
```

**Look for each check's verdict**, such as `NAV failures=0` or `RADIO CREW failures=0`.
Require exit 0 and no `ERROR` or `SCRIPT ERROR`. Set a timeout outside Godot. A script error
can leave the game running or, with `--quit-after`, return 0 without a verdict.

To try the [Mercer Strait exercise](docs/navigator.md#fly-the-first-two-legs), pick
**Navigation practice** before flying solo or hosting. Leave the pilot's seat with `X`,
walk forward through the crawlway and press `E` at the table on the left. The clock starts
at 08:00:00, before you get there. At 235 mph the example route goes north to Gate Island
at 08:01:20, then 019° true to Fish Hook at 08:02:09. The log assumes straight legs. The
scripted flight on `2b62ba4` missed those points by 4.8 m and 204.0 m at the planned times.

### Rebuilding the model

Everything the game loads for the aircraft is built with Blender 5.3 (the scripts need no
add-ons). `models/b17/b17_parts.gltf` comes from the untouched original `scene.gltf`; the guns,
cabin and textures are made from scratch. In this order, skipping what you haven't changed:

```
blender -b -P tools/blender/textures.py -- models/textures      # add names to redo only some
DECIMATE=0.25 blender -b -P tools/blender/build_parts.py -- models/b17/scene.gltf models/b17/b17_parts.gltf
blender -b -P tools/blender/build_guns.py -- models/guns/guns.gltf
blender -b -P tools/blender/build_interior.py -- models/b17/b17_parts.gltf models/interior/interior.gltf
godot --headless --path . --import
```

| Script | Part |
|---|---|
| `kit.py` | Shared shapes, materials, texture mapping, labels and export |
| `draw.py`, `textures.py` | Drawing tools and stroke font; every added texture |
| `cabin.py` | The model's cabin shell: doorways, finishes, radio room floor height |
| `airframe.py` | The outside where guns come through, and faults in the original mesh |
| `instruments.py` | The pilots' gauges, placards and switch box. `textures.py` paints its sheet and `build_parts.py` fits it to the panel |
| `build_guns.py` | Guns, chute links, ball turret |
| `hull.py` | The cabin as the builder sees it: rays against the walls, the walking route |
| `props.py` | Equipment, compartment by compartment |
| `turret.py` | The top turret below its dome |
| `items.py` | Loose things: each kind is modelled once and hung where `props.py` says |
| `stores.py` | Painted faces for those and for small equipment. The sheet packs itself, so a new face is one new entry |
| `shade.py` | Shade in corners and wear on edges, stored in the interior's vertex colours |
| `scans/` | CC0 photographs of real surfaces, which `textures.py` works from |

`build_interior.py` checks its own output and stops with a list of problems when a check fails
(`ANYWAY=1` writes the file regardless, for a look). It requires that nothing reaches more than
12 mm through the cabin wall, that every part is attached to something, that the way through
(`LANE`) stays clear of solid props, that every station can be reached and left without landing
inside something, and that the player's eye passes through nothing on the way, in either
direction. The top turret has to turn all the way round without touching anything, and every loose
item has to be seen and reached from the way through. Add new equipment to `props.py`, with
`S.solid(...)` if the player could walk into it.
`hull_profile.py` prints the hull's cross-section along the fuselage.

### Sources

- **Guns:** the 1943 General Motors training manual on the AN/M2, a US government publication.
- **Ammunition boxes, chutes, placards and the radio room's ring mount:** drawings and articles
  by the Hangar Thirteen Foundation (hangarthirteen.org).
- **Equipment and finishes:** the same foundation's survey of B-17G interiors, and the Haynes
  B-17 manual. [The interior guide](docs/interior.md#what-its-based-on) says what came from the
  parts book (AN 01-20EG-4), the Sperry turret handbook (AN 11-45C-5) and wartime photographs. The
  parts book prints a code beside each part for the serial numbers it was fitted to. Look up
  42-97385 before adding anything.
- **Check lists on the seat armour:** the approved B-17F and G list, revised 1 March 1944.
- **Pilots' panel:** a B-17G panel diagram and key (ships.bouwman.com/B17/MainPanel.html) and the
  wartime *Pilot Training Manual for the B-17 Flying Fortress* (archive.org/details/50-13). The
  same manual describes the navigator's duties. The islands are fictional and the tools
  are a game interpretation, not an inventory of this particular aircraft.
- **The aircraft:** the model carries the markings of 42-97385, a B-17G-45-BO of the 398th Bomb
  Group. That block had open waist windows, so ours have no glass.
- **Tail wheel:** photographs of *Sentimental Journey* (HGR) and of a wreck's tail gear
  (geograph 6134228), both on Wikimedia Commons. One curved arm, on the right side.
- **Nose glass:** Hangar Thirteen on the shallower nose and triangular pane fitted from block
  G-15-BO, and the photograph `B-17G Nose in Detail` on Commons.
- **The mission:** [its guide](docs/storm.md#whats-real-and-what-isnt) says what came from where.
- **The sea:** Cox and Munk (1954) for how far the sun's glitter spreads in a wind, and Monahan and
  O'Muircheartaigh (1980) for how much of the sea whitecaps cover.
  [Its guide](docs/sea.md#whats-real-and-what-isnt) says what else came from where, and what is
  made up.
- **Sable:** the Class A standard as Wikipedia gives it (the landing strip, the cleared ground and the
  1 in 50 funnel), the T2's published size, TM 9-760 for the M5 bomb trailer, and USAAF photographs
  from the air of RAF Barkston Heath and RAF Honington in 1944 for the worn ground.
  [Its guide](docs/sable.md#whats-real-and-what-isnt) lists each source and the estimates: no source
  gave the drain's width or how far apart its catch pits were.
- **The finish:** the 398th Bomb Group Memorial Association's page on 42-97385 and its account of
  the group's markings, Mikesh's *Bars for the Star* for the insignia, ANA Bulletin 157's Munsell
  notations for the paints, and modellers' notes from wartime photographs for the soot and oil.
  [Its guide](docs/finish.md#whats-real-and-what-isnt) lists each source and the estimates: the
  lettering's shapes, and how dark and long the stains are.
- **Astrodome:** Hangar Thirteen for which blocks had one. Its place and size come from the
  three-view drawing mentioned below, which is only good to a few percent, and its shape from
  photographs.
- **Olive paint:** ANA 613 as Munsell 7.0Y 3.62/1.5. The original sheet's was mustard.

Estimates rather than sourced: the chute links' 25 mm pitch and 40 mm height, one pair of
nose boxes feeding both cheek guns, the size of the tail wheel's well, and the gauges'
graduations, colours and placard wording. The bombs are 13 cm shorter than real ones because
the model's bomb bay is too short for them. The switch box under the panel is a compact layout
for the game, not a copy of the real pedestal. The sight works from the game's own falling
bombs, not from real bombing tables.

### Checked against published dimensions

`blender -b -P tools/blender/measure.py -- models/b17/b17_parts.gltf` prints the model
next to the USAF Standard Aircraft Characteristics and the Boeing specification figures.
The dimensional corrections live in `build_parts.py`. Known differences left in place:

- **Height, tail down:** 6.19 m against 5.82 m. The model's gear hangs fully extended,
  as in flight. The published figure is measured on the ground with the shock struts
  compressed.
- **Engines** are about 7% under the R-1820's 55.1 in diameter. They are hidden inside
  the cowlings.
- **Wing root chord:** about +3% when extrapolated from the outer panel. The published
  root chord, tip chord and area figures don't agree with each other closely enough to
  correct against.

The Wikimedia three-view drawing (Kaboldy, CC BY-SA) is not a good reference. Its length is
75% of its span, where the real aircraft's is 72%.

The parts file shares `models/b17/textures/` with the original rather than copying it. The guns
and cabin share `models/textures/`.
Other scripts in `tools/blender/`: `inspect_model.py` lists objects and materials,
`dump_pieces.py` lists every connected piece with its bounds (how the parts were found),
`render_views.py` renders previews from fixed cameras (`COLOR=RANDOM` colours each object),
and `pose_preview.py` poses the gear and surfaces before a render. Rendering works
without a GPU.

After any change, run the solo tour and look at the screenshots, because most mistakes here
are visual. Four of the README's pictures are its stops `11_side`, `02_cockpit`, `07_top` and
`08_left_waist_gun`. The fifth is the storm guide's `storm-approach.png`, which is
`mission_final_3` from `mission_check.gd` at 1280x720. That guide's `storm-radio.png` is
`mission_static` from the same run. The navigator guide uses `nav_plotter` and `nav_landfall` from
`navigator_check.gd`, and the radio guide uses `radio_desk` and `radio_hatch` from
`radio_check.gd`. The flying guide's `lined-up.png` is `field_chase_ground` from
`airfield_check.gd`, and its `gamepad.png` is `pad_air` from `pad_check.gd`. The interior guide uses
`waist_fwd`, `dome_out` and `oxygen` from `cabin_views.gd`. The sky guide's `sky-bank.png` and
`sky-inside.png` are `03_towards` and `05_inside` from `cloud_route.gd`. The sea guide's
`sea-shore.png` and `sea-dye.png` are `shore_windward` and `dye_above` from `sea_check.gd`. The Sable
guide's `sable-taxi.png` and `sable-approach.png` are `04_taxi_chase` and `06_clear_half` from
`sable_route.gd`, and its `sable-doors.png` is `ground_doors` from `ground_view_check.gd -- --shots`.
The finish guide's `finish-tail.png` and `finish-under.png` are `red_tail_left` and `under_wing` from
`finish_check.gd -- --shots`.

After touching `net.gd`, `combat.gd`, `bomber.gd`, `weather.gd` or the stations, run all five
co-op checks, the landing in the storm and the lag test too. Tours skip screenshots headless.
With a display, `main.gd` hands PNG compression to a worker so it doesn't hold up the remote
pilot's inputs.

Lag test results on the B-17 so far:

- Original code: 26 kills, 130 hits from 313 remote shots, and `corr=0.000`. Three more runs,
  on the machine used for the next two results, gave 26 to 28 kills
- After the gear change, three runs: 23 to 27 kills, and 117 to 135 hits from 295 to 348 shots
- After the second detail pass, three runs: 23 to 25 kills, and 115 to 133 hits from 305 to 333
  shots. The last of them was on `a72f3f1`
- After the first stage of the full simulation, eight runs: 20 to 30 kills, and 100 to 154 hits
  from 258 to 363 shots. `9715189`, run three times in between on the same machine, gave 25 to
  31 kills, and 125 to 155 hits from 308 to 379 shots. One run with `--norewind` gave 4 kills,
  and 22 hits from 377 shots
- With the radio room, two runs: 24 and 25 kills, 122 hits from 305 shots and 128 from 311
- With take-off and landing, one run: 27 kills, and 135 hits from 298 shots (45%)
- With the storm mission, two runs: 27 kills with 135 hits from 294 shots (46%), and 23 kills
  with 119 from 287 (41%). `bfc0811`, run between them, gave 28 kills with 140 from 353 (40%).
  Once the review's fixes were in, one more: 30 kills with 150 from 346 (43%)
- With the interior pass, two runs: 26 kills with 130 hits from 332 shots, and 24 with 123 from 318
  (both 39%)
- With the sky, one run: 24 kills with 120 hits from 298 shots (40%)
- With the sea, one run: 29 kills with 145 hits from 361 shots (40%)
- With Sable, two runs: 28 kills with 140 hits from 327 shots (43%), and 22 with 111 from 281 (40%)
- With the finish, one run: 25 kills with 126 hits from 315 shots (40%)

Single runs vary a lot, so compare several, and compare hit rates (37 to 46% in all of these with
lag compensation on, 6% without) before kills.

The view jumps when a client takes the pilot seat (known, below). The client's log shows it as
`corr=35.002`, and `corr` should stay at 0.000 from then on. Before `PILOT_BUFFER` in `net.gd`, a
second jump of about 1.75 m often followed. That is one tick's travel: an input came late, so the
host repeated the last one and flew a step the pilot never had. `late_inputs()` in
`flight_check.gd` covers it.

The two ObjectDB instances seen in the shutdown warning were an `AudioStreamGenerator`
and its `AudioStreamGeneratorPlayback`. No effect on play observed so far.
`radio_check.gd` has reported 5 and 14 at exit. The extra ones haven't been traced.

## Things that will trip you up

- **Axes.** In aircraft space, -Z is forward, +X is right and +Y is up. The model's source
  file maps as `(x, y, z) = (by - 15.76, bz - 3.125, bx - 11.3)`.
- **Moving parts are found by position.** `b17_model.gd` still sorts the propellers and the
  chin and top turret housings by where they sit. The gear, flaps and control surfaces are found
  by their bounds in `tools/blender/build_parts.py`, and the script stops if any is missing.
  Another aircraft model needs new regions, gun mounts and hit volumes, plus new `STATIONS` and
  `SEGS` in `main.gd`.
- **Gear, flap and control surface nodes** (`Gear_*`, `Ctl_*`) have their origins on their
  pivots. For flaps and control surfaces, the local X axis is the hinge. The main gear folds as a
  two-link chain (drag brace and link, meeting at `Gear_?_knee`). The same maths is in
  `pose_preview.py` and `b17_model.gd`, so change both together.
- **The bomber's state array** (`pack_state`) has 20 entries. `gear` is 10, 11 holds flaps, flap
  setting, trim and flight path together, then come `gear_up`, `autopilot`, `ap_alt` and `steer`.
  16 to 19 are the ground state: slip, swing, drift and ground speed; skid time; starters; and a
  bit field. Anything new that `step()` depends on has to go in, or a remote pilot's prediction
  drifts away from the host.
- **Steady wind, weight and the ground come from outside `step()`.** `_conditions()` in `main.gd`
  sets them from the flight on every machine.
- **`weather.gd` works everything out from a place and the flight's clock** (`_t`, entry 9 of the
  state array, which waits for the parking brake to come off). Don't give it stored state or random
  numbers, or a remote pilot's prediction drifts away from the host. After setting a bomber's state
  from outside, call `meet_air()`.
- **The front is described in `weather.gd` and `storm.gdshaderinc`.** Its cloud base is repeated in
  `storm_sky.gdshader` (`CEILING` and `SCUD`) and in `ceiling_density()` in `banks.gdshaderinc`.
- **Setting any uniform of `storm_sky.gdshader` has Godot redo the sky's reflections,** and so does
  reading `LIGHT0` in it. Three times a second cost 3 ms on integrated graphics, so `storm.gd` sets
  `daylight` every 1.5 s and the rest at the start of a flight.
- **The sea shader works out from the camera where each pixel meets the ground.** Positions
  interpolated over so large a sheet are up to half a metre out, and the runway shook. Marks on the
  ground are averaged over the pixel (`band()` and `marks()`), or they shimmer.
- **`PROJECTION_MATRIX[1][1]` can be negative.** Take `abs()` of it for sizes on screen, as the lamp
  and rain shaders do.
- **Write prompts with `{names}` from `seats.gd`,** not key letters. `pad_check.gd` fails if a name
  doesn't exist or a control has never been tried.
- **A gamepad press belongs to what was in front when it was made.** `_joypad()` in `main.gd` gives it
  to the list, the picture or the orders if one is open. `spent` in `sticks.gd` then keeps that button
  from working anything else until it's let go, and a trigger counts from the moment it moves. Releases
  always get through, to `_let_go()`. Before this, holding X to put the orders away also raised the
  gear on the runway.
- **The list of flights is a window of its own.** While it's open it gets the gamepad, not `_input()`.
  `_in_list()` handles that.
- **Several hands can hold the transmitting key.** `send()` in `radio_desk.gd` is told which: Space, the
  mouse, the right stick or the list. The key comes up when the last one lets go.
- **A station hears a call within 2 kc** (`hearer()` in `radio.gd`), but the operator hears a station
  within 10 (`channel()`). Tuning with the key down moves `key_at`, so the dash begins again.
- **Approaches are aimed at `Field.AIM`.** The advice, the approach lights and the scripted pilots
  use it. The lights change colour at `LOW` and `HIGH` in `lamp.gdshader`.
- **`render_check.gd` waits three ticks after moving the bomber.** Otherwise it times the view from
  the place before.
- **Wheel contact is our own code,** not Godot's physics, so that prediction can replay it.
- **The airfield is described twice:** `field.gd` and `airfield.gdshaderinc` (its mown area and the
  boards along the runway are in `ocean.gdshader`). Change them together. That includes the hangars'
  places and aprons, the drains and the tracks: `HANGARS`, `HANGAR_APRON`, `DRAIN`, `PIT_EVERY` and
  `TRACKS` in `field.gd` are `HANGAR_0`, `HANGAR_1`, `HANGAR_APRON`, `DRAIN`, `PIT_EVERY` and
  `field_tracks()` in the shader, and the 337 that places the hangars' aprons across is `DOORS` less
  `HANGAR_APRON.y`. `field_tracks()` draws nothing outside one box round the tracks, so a new track
  may need a bigger box. `airfield_check.gd` checks that it's all on dry land, and
  `ground_view_check.gd` that the boards line up and the paint is where `field.gd` says.
- **Anything solid on the field goes in `BUILDINGS` or through `_obstacle()`** in `field.gd`, so that
  `surface()` stops the wheels on it and `field_check.gd` can tell whether it breaks the landing strip
  or the approach funnel (`funnel_limit()`). Keep it off the paving the aircraft use and out of
  `cold()`'s taxi route in `airfield_check.gd`.
- **Sable's buildings, vehicles and trees use `field.gdshader` and `cladding.gdshader`,** not standard
  materials, so that cloud shadows, the storm's darkness and the rain's veil fall on them as on the
  ground. `field_shade.gdshaderinc` repeats the sea shader's sums for those, so change both together.
  They take the cloud tile from the sea's material in `field.setup()`, after `storm.setup()` has put
  it there.
- **The hangars' iron draws its ribs only as far as a pixel can show them** (`cladding.gdshader`).
  Past that the slopes go into the roughness, as the sea's waves do, or the walls shimmer.
- **Thrust and drag are fitted together** (`THRUST` to `INDUCED` in `bomber.gd`). Run
  `ground_check.gd` after touching them. Cruise has to stay at 235 mph for the navigator's log.
- **Checks don't read or save joystick or graphics settings.** `sticks.gd` skips `user://sticks.cfg`
  when Godot runs with `-s`, and `main.gd` skips `user://graphics.cfg` with `-s` or a tour.
  `-- --quality=low` sets the graphics for one run.
- **Switches are thrown once, by the host.** `net.request_control()` leads to `operate()` in
  `bomber.gd`. Never do it in `step()`, which a remote pilot's prediction replays.
- **Adding a cockpit switch** means the same name in four files: `SWITCHES` in `instruments.py`,
  `KEYS` and `LABELS` in `cockpit.gd`, `operate()` in `bomber.gd` and `switches()` in
  `b17_model.gd`. Then rebuild the `instruments` texture and the parts file. The sheet has room
  for 32 placards and uses 21.
- **The dial sheet and `instruments.gdshader` share cell numbers.** Move a gauge in one and the
  other has to follow.
- **The sight and the bombs share `fall_velocity()`** in `combat.gd`. `forecast()` runs a whole
  fall each tick while a target is marked, about 0.2 ms at cruise height. Change how bombs fall
  anywhere else and the sight will miss.
- **The sight's mark is an absolute position,** so it survives a shift of the origin.
- **Taking a station needs the player beside it.** `in_reach()` in `main.gd` is checked by the
  player's machine and again by the host. Scripted runs use `_tour_station()`, which puts the
  walker there first.
- **Station numbers travel over the network.** Append to `STATIONS` in `main.gd` rather than
  renumbering seats. The navigator is `NAV` (7). `_per_station()` sizes the arrays, including
  `st_lag` in `net.gd`. Only gun stations go in `TURRET_ORDER`. Update the number of station
  and exit points checked in `hull.py` too.
- **The chart never reads the bomber's position.** `navigation.gd` records marks in metres
  east and south of departure (world X/Z), independent of origin shifts. The chart reads in
  statute miles and mph. `V` switches between table and window. `Space` saves time, heading
  and airspeed at the sighting. A fix plotted later must keep those readings, even if the
  navigator puts the aircraft on the wrong side of an island.
- **The log stays with the aircraft.** `nav.epoch` is the host tick at 08:00:00. `net.gd`
  checks the seat, epoch and request number before accepting an edit. It sends reliable,
  numbered edits and a full notebook on boarding. Keep the log out of the 20 Hz snapshots.
  Zoom, pan and unfinished strokes belong to the reader.
- **The chart and sea share `coast.gdshaderinc` and the same noise textures.** If the coast
  changes, check the labels in `nav_chart.gd` and the practice route. `nav_desk.gd` redraws
  the `Nav_papers` mesh's sheet with `SubViewport.UPDATE_ONCE` when the log changes and
  when the textures finish loading. Without the latter the first print can be blank.
- **The sea shows the flight's surface wind.** `_sea()` in `main.gd` sets the global `sea_wind` from
  `weather.calm`, or the front's `ahead` and `astern`, so every machine draws the same sea. It also
  sets `wave_offset`, where the floating origin lies in each wind's frame, wrapped to `WAVE_WRAP`
  (2 km). Every wave and foam pattern in `ocean.gdshader` has to divide 2 km, or the sea jumps when
  the offset wraps.
- **The whitecaps' texture is equalised** (`_foam()` in `main.gd`): its values are spread evenly, so
  foam drawn above 1 − W covers W of the sea, and `whitecap_cover()` uses Monahan and
  O'Muircheartaigh's figure as it stands. Blurring it loses the small caps first: reading them less
  sharply cut the cover in a 16 mph wind by a quarter. Sharp reads stride across the texture and
  miss the cache, so the foam is the largest part of what the sea costs in the storm.
  `sea_check.gd` measures the cover at four winds.
- **Waves and roughness share the slope.** What a pixel can show (`resolved`) is drawn as waves and
  the rest is GGX roughness, so together they spread the glitter as Cox and Munk measured.
  `WAVE_SLOPE` is the measured mean square slope of the two wave layers. Measure it again if the
  waves texture changes.
- **Surf, wet sand and weed follow the chart's height** (`island_height()` against `ISLAND_LEVEL`),
  never the picture, so they stay on the coast the chart draws. The dye is drawn round `dye_at`,
  which `dinghy.gd` sets.
- **The hatch gun's mount is described twice.** `hatch_gun` in `props.py` and `hatch_mount()` in
  `b17_model.gd` both put the gun 0.24 m aft on a track that slopes 16.3° down towards the tail.
  Change them together. Its 20° to 32° of elevation is what clears the roof, the mount and the
  view past the ammunition chute. `hatch_masked()` in `main.gd` holds fire near the fin and
  aerials.
- **Log requests name the copy the operator saw.** `copy_id` in `radio.gd` and the last eight
  slips keep a delayed `L` from saving letters that arrived later. Like the flight log, the radio
  log is sent as numbered edits and stays out of the snapshots.
- **`hull.py` reads `SEGS`, `LINTELS`, `LANE`, `DUCK` and `STATIONS` out of `main.gd`.** After
  you change any of them, rebuild the interior so the floors and checks follow. It also repeats
  the sums in `ceiling_at()` (`main.gd`) and the eye height in `crew.gd`, so change those
  together. `Solid_*` nodes in the interior become collision boxes in the walking proxy
  (`_build_proxy`).
- **Read a shader's constant tables with a number written in the code.** `cabin.gdshaderinc` writes
  out each window (`OPENING(12); OPENING(13);`). The same table read in a loop cost integrated
  graphics 2 to 3 ms a frame, for the same picture.
- **The engine applies `NORMAL_MAP` after `fragment()`,** so `cabin.gdshaderinc` works out the bumped
  normal itself before calling `daylight()`. Without that, rivets don't catch the light.
- **The paint and crinkle sheets keep masks in their orm maps:** red says how readily an edge wears,
  blue where bare metal shows. The interior's vertex colours hold shade in red and mark bevelled edges
  in green. `finish.gd` sets `painted` for the materials that use them.
- **`Turret_top_frame` and `Turret_top_sight` are built facing forward** in the interior model.
  `b17_model.gd` hangs them on the turret's mounts.
- **The top turret's exit has to be within 0.41 m of its station and the pilot's outside that,** or
  there is no prompt at one, or an unwanted one at the other. `walk_check.gd` tests the first.
- **Moving a bulkhead** means `AFT` in `cabin.py`, `ENDS` in `cabin.gdshaderinc`, and `SEGS`,
  `LINTELS`, `STATIONS` and the zone limits in `main.gd`.
- **Items are named `Item_<kind>_<place>`,** and `items.gd` sorts them by name. Their brackets are
  separate and stay behind. `REACH` is read by the interior's builder too.
- **`cut()` in `airframe.py` stops the build if any skin is left across an opening.** Long thin
  triangles used to slip through and leave spikes in the turret wells.
- **The markings are described once, in `markings.gd`.** `markings()` in `textures.py` reads
  `DESIGNS` and `SHAPES` out of it as plain literals to paint `markings.png`, and `Markings.apply()`
  hands `PLACES` and `PAINTS` to every airframe material. After changing a shape or a design's place
  in the atlas, repaint `markings.png`. `finish_check.gd` reads the same tables.
- **`exterior.png` is the original sheet with its markings painted out,** region by region, in
  `exterior()` in `textures.py`. `finish.gd` uses it wherever the model asks for
  `DefaultWhite_texture.png_baseColor.png`, which stays untouched. Its import compresses it as the
  original's does, and `markings.png` is kept lossless, since its values are distances.
- **Control surfaces and other loose parts find their place on the airframe through
  `cabin_from_world`** (`loose` in `airframe.gdshader`), so that the red, the markings and the stains
  follow them. A script that moves the bomber and draws at once has to set `cabin_from_world` from
  the bomber's own transform, as `shot()` in `finish_check.gd` does: the interpolated one lags a
  teleport until the next tick, and parts placed through it are painted as if they were somewhere
  else. The ailerons came out red.
- **`show_paint` in `airframe.gdshader` draws what paints each pixel, unlit.** `finish_check.gd`
  reads the markings from that rather than from lit colours, because in daylight black paint mirrors
  the sky and looks as blue as Insignia Blue.
- **Materials are swapped by name.** `finish.gd` replaces the imported materials with the shaders
  in `shaders/`. The tables in `cabin.gdshaderinc` (hull cross-sections, windows, compartments)
  are measured from this hull, so another one needs new ones.
- **The cabin shader needs `cabin_from_world`** set every frame; `main.gd` does it in `_camera()`.
  Without it, light inside the hull is wrong as soon as the aircraft moves.
- **Call `Model.follow(parts)` after moving a gun**, or its chute and the tail's canvas stay behind.
- **White blobs in the picture** come from single invalid pixels that the glow spreads. They
  start where a very thin triangle leaves a shader nothing valid to interpolate, so new
  shaders need the same guard as the cabin and airframe ones.
- **The cumulus is read from the same bytes twice:** `density()` in `cumulus.gd` for the weather, and
  `clearance()` and `bank_density()` in `banks.gdshaderinc` for drawing. Both count bytes from 124 to
  145 as cloud, and both fade the banks out between 1,500 m ahead of the front's edge and 200 m
  behind it. Change one and the other has to follow, or the crew sees cloud where the game says the
  air is clear. `cloud_origin` is the eye's place in the moving air, already wrapped to the tile.
- **Graphics settings may change sampling only.** Whatever decides what someone can see goes through
  `in_sight()` in `main.gd`, which reads the weather on the CPU. `cloud_view_check.gd` hides a target
  behind a bank on all four settings, and `coop_check.gd` checks that a late guest has the host's
  clouds. The sea is drawn the same on every setting, because spotting the dye or the coast must not
  depend on it.
- **The cloud pass and the smoke (`puff.gdshader`) have `fog_disabled`,** so they fade themselves by
  the storm's murk and low cloud (`storm_murk()`, `storm_clear()`). The march starts where banks can
  be, in front of the front's edge. Marching the rest cost integrated graphics about 5.5 ms in the
  storm on Low.
- **Render priority decides what cloud can hide.** The cloud pass is transparent, at -80. Transparent
  things below that, such as the lamps at -90, draw first, so cloud in front of them covers them.
  Anything at the default 0, such as smoke, tracers and rain, draws over the cloud and has to fade
  itself, as `puff.gdshader` does.
- **`_world()` draws the weather from wherever the camera is.** A script that moves the camera has to
  call it before taking a picture. After a long move, wait about 20 frames as well: the sky's
  reflections are rebuilt over several, and the sea shows the old ones meanwhile.
- **Global shader uniforms are declared in `project.godot`** (`cloud_origin`, `solar`, `wing_beam`,
  `cabin_light`, `sea_wind` and the storm's). A new one has to go there too.
- **Bombs shown** = bombs left × 8 / `combat.BOMBS`, lowest first (`Model.show_bombs`).
- **The model parks its turrets facing aft.** That is how the file is made, not a bug. The
  game turns them when it runs.
- **The tail gunner's sight sits behind an interior wall** on purpose. The model has no rear
  window, and the wall can't be seen from behind.
- **Simulation goes in `_physics_process`, drawing in `_process`.** Anything placed every
  frame needs physics interpolation off. Anything teleported needs
  `reset_physics_interpolation()`.
- **Network messages are queued** and handled at the start of a tick. Don't change game
  state directly inside an RPC.
- **Positions go over the network as absolute coordinates**, because each player's floating
  origin moves separately.
- **Snapshots must stay under about 1,400 bytes**, or packets get split. With five fighters one
  is about 650.
- **Taking the pilot seat as a client** makes the view jump about 35 m. Known, not fixed.
- `scripts/bomber_model.gd` is the old B-29 and is unused.

## Ground rules

- The aircraft model is CC BY 4.0. Keep `CREDITS.md`, the README credit and
  `models/b17/license.txt`.
- Never use models ripped from other games, and check the licence of every new asset.
- This repository is public. Keep passwords, keys and personal details out of it.
- Ask Ryan before buying anything, deleting files, or publishing a release.
- Report test results as measured. The 29 versus 6 kills comparison in the README comes from
  single runs made before the B-17 switch. The B-17 results above show a similar gap.
