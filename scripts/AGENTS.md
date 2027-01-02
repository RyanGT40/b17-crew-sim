# Game scripts

Notes for the game's scripts. Most pieces of work open a script here, so these load in most
sessions: keep them to what a change here is likely to break. [The handoff](../AGENTS.md) has the
rules that hold everywhere, such as where simulation and drawing go and what goes over the network.

## The game node and its parts

`main.gd` is the game node: the flight, the stations and their guns, and the HUD's text. Its parts
each have a script: `layout.gd` (the cabin's tables), `views.gd` (the world and camera), `title.gd`
(the menus), `inputs.gd` (keys, mouse and gamepad), `crewmates.gd` (the other players as you see
them), `sound.gd` and `tours.gd`.

- **A part reaches the game through `g`,** the game node, which is untyped. `var x := g.something()`
  fails to parse, because Godot can't infer the type. Give the type: `var x: Vector2 = ...`.
- **Other scripts and the checks call the game node, not the parts,** for what they always have
  (`floor_at()`, `seat()`, `_key()`, `_camera()`, `STATIONS` and the rest). `main.gd` passes those
  calls on to the part at its end. Keep a name there when you move what it calls.

## Simulation and the network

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
- **Wheel contact is our own code,** not Godot's physics, so that prediction can replay it.
- **Thrust and drag are fitted together** (`THRUST` to `INDUCED` in `bomber.gd`). Run
  `ground_check.gd` after touching them. Cruise has to stay at 235 mph for the navigator's log.
- **Switches are thrown once, by the host.** `net.request_control()` leads to `operate()` in
  `bomber.gd`. Never do it in `step()`, which a remote pilot's prediction replays.
- **Taking the pilot seat as a client** makes the view jump about 35 m. Known, not fixed.

## Stations and walking

- **Taking a station needs the player beside it.** `in_reach()` in `layout.gd` is checked by the
  player's machine and again by the host. Scripted runs use `_tour_station()`, which puts the
  walker there first.
- **Station numbers travel over the network.** Append to `STATIONS` in `layout.gd` rather than
  renumbering seats. The navigator is `NAV` (7). `_per_station()` sizes the arrays, including
  `st_lag` in `net.gd`. Only gun stations go in `TURRET_ORDER`. Update the number of station
  and exit points checked in `hull.py` too: `pairs_check.gd` fails until you do.
- **The top turret's exit has to be within 0.41 m of its station and the pilot's outside that,** or
  there is no prompt at one, or an unwanted one at the other. `walk_check.gd` tests the first.

## The crew's figures

- **A pose gives the places of a man's hips, eye, hands and feet,** and `figure.gd` bends the rest of him to
  fit. Change where he sits or reaches in `crewmates.gd`. Don't turn a bone by hand.
- **His hands come from the gun or control as it's drawn that frame** (`_drawn()`), never from the aim that
  was asked for. The mount lags it, and his hands would come off the grips.
- **Your own figure exists only while you look from outside** (`own`). A script that takes a picture at a
  station has to be in `walk` mode, or your own figure is in the way.
- **`SPADES`, `RIM`, `AXLE` and `CHART` repeat numbers from the Blender scripts.** No pair compares them.
  `crew_check.gd` feels instead for something solid in each hand, and for the chart under the pencil.
- **A player's number decides his jacket** (`jacket()` in `crewmates.gd`), so every machine dresses him alike
  with nothing sent. Anything else that should differ from man to man can come from it too. `figure.gd`
  measures one man's bones and poses both by them.
- `joints` leaves out the fingers, which aren't worked out each frame. Ask `fingertip()` for one.
- **Coarser meshes come in four times sooner than Godot's default** (`COARSER`). In small triangles the
  cabin's shader is worked out several times a pixel, and two men close up cost a third more.

## Controls

- **Write prompts with `{names}` from `seats.gd`,** not key letters. `pad_check.gd` fails if a name
  doesn't exist or a control has never been tried.
- **A gamepad press belongs to what was in front when it was made.** `_joypad()` in `inputs.gd` gives it
  to the list, the picture or the orders if one is open. `spent` in `sticks.gd` then keeps that button
  from working anything else until it's let go, and a trigger counts from the moment it moves. Releases
  always get through, to `_let_go()`. Before this, holding X to put the orders away also raised the
  gear on the runway.
- **The list of flights is a window of its own.** While it's open it gets the gamepad, not `_input()`.
  `_in_list()` handles that.
- **Adding a cockpit switch** means the same name in four files: `SWITCHES` in `instruments.py`,
  `KEYS` and `LABELS` in `cockpit.gd`, `operate()` in `bomber.gd` and `switches()` in
  `b17_model.gd`. Then rebuild the `instruments` texture and the parts file. The sheet has room
  for 32 placards and uses 21. `pairs_check.gd` fails until all four have the name.

## Navigator and radio

- **The chart never reads the bomber's position.** `navigation.gd` records marks in metres
  east and south of departure (world X/Z), independent of origin shifts. The chart reads in
  statute miles and mph. `V` switches between the table and the window, `G` between the table
  and the drift meter, and `L` between the table and the radio compass. `Space` saves time, heading
  and airspeed at the sighting. A fix plotted later must keep those readings, even if the navigator
  puts the aircraft on the wrong side of an island.
- **Show the crew `compass()`, never `heading()`.** `heading()` is true, and nobody aboard can see
  it. The compass is out until the navigator sets the variation (`nav.variation`), which only the
  wind exercise leaves undone. The log takes down what the compass says, right or wrong.
- **Nothing on the table reads the real wind.** `nav.wind` is where the navigator put his pencil: the
  bearing it blows from, and mph. `bomber.wind` is where the air is going, in metres a second. A leg
  keeps the wind it was inked with (`extra`). Its `course` and `mph` are the track and the airspeed,
  and its `steer` and `gs` allow for the wind, so the pilot is told `steer`. A drift reading is a row
  with no place on the chart: use `placed()` for anything drawn or clicked there.
- **The radio compass works out a signal, and the errors come with it.** `pick()` in `radio_compass.gd` is
  what a loop that tilts with the aircraft takes in from a beacon. The null, its two ends and the error in a
  bank all come from that, so don't add or correct them anywhere else. Only `deviation()` is put in by hand.
- **The set belongs to the aircraft.** On COMP every machine turns the loop for itself. On LOOP the
  navigator's machine turns his at once and sends `set` when his hand has been still for half a second, so
  the others lag behind him.
- **A bearing is a row in the log.** `a` is the beacon, or `INF` until he lays it, and `b` is always `INF`.
  `to` and `shift` are the time his line has been brought up to and how far that moved it. `carry()` works
  that out from the heading and airspeed in the log and the noted wind, never from the real ones.
- **`beacons.gd` feeds two receivers,** the navigator's and, through `nets()`, the radio operator's. A
  flight's `beacons` says which are on the air. `"card": false` keeps a station off the operator's card.
- **The log stays with the aircraft.** `nav.epoch` is the host tick at 08:00:00. `net.gd`
  checks the seat, epoch and request number before accepting an edit. It sends reliable,
  numbered edits and a full notebook on boarding. Keep the log out of the 20 Hz snapshots.
  Zoom, pan and unfinished strokes belong to the reader.
- **The chart and sea share `coast.gdshaderinc` and the same noise textures.** If the coast
  changes, check the labels in `nav_chart.gd` and the practice route. `nav_desk.gd` redraws
  the `Nav_papers` mesh's sheet with `SubViewport.UPDATE_ONCE` when the log changes and
  when the textures finish loading. Without the latter the first print can be blank.
- **Several hands can hold the transmitting key.** `send()` in `radio_desk.gd` is told which: Space, the
  mouse, the right stick or the list. The key comes up when the last one lets go.
- **A station hears a call within 2 kc** (`hearer()` in `radio.gd`), but the operator hears a station
  within 10 (`channel()`). Tuning with the key down moves `key_at`, so the dash begins again.
- **Log requests name the copy the operator saw.** `copy_id` in `radio.gd` and the last eight
  slips keep a delayed `L` from saving letters that arrived later. Like the flight log, the radio
  log is sent as numbered edits and stays out of the snapshots.

## Bombs, guns and the model

- **The sight and the bombs share `fall_velocity()`** in `combat.gd`. `forecast()` runs a whole
  fall each tick while a target is marked, about 0.2 ms at cruise height. Change how bombs fall
  anywhere else and the sight will miss.
- **The sight's mark is an absolute position,** so it survives a shift of the origin.
- **Bombs shown** = bombs left × 8 / `combat.BOMBS`, lowest first (`Model.show_bombs`).
- **Call `Model.follow(parts)` after moving a gun**, or its chute and the tail's canvas stay behind.
- **The markings are described once, in `markings.gd`.** `markings()` in `textures.py` reads
  `DESIGNS` and `SHAPES` out of it as plain literals to paint `markings.png`, and `Markings.apply()`
  hands `PLACES` and `PAINTS` to every airframe material. After changing a shape or a design's place
  in the atlas, repaint `markings.png`. `finish_check.gd` reads the same tables.
- `scripts/bomber_model.gd` is the old B-29 and is unused.

## The field

- **Approaches are aimed at `Field.AIM`.** The advice, the approach lights and the scripted pilots
  use it. The lights change colour at `LOW` and `HIGH` in `lamp.gdshader`.
- **Anything solid on the field goes in `BUILDINGS` or through `_obstacle()`** in `field.gd`, so that
  `surface()` stops the wheels on it and `field_check.gd` can tell whether it breaks the landing strip
  or the approach funnel (`funnel_limit()`). Keep it off the paving the aircraft use and out of
  `cold()`'s taxi route in `airfield_check.gd`.

## Shared with other folders

- `SEGS`, `LINTELS`, `LANE`, `DUCK` and `STATIONS` in `layout.gd` are read by `hull.py`, and moving a
  bulkhead touches `cabin.py` and `cabin.gdshaderinc` as well. See
  [the Blender notes](../tools/blender/AGENTS.md).
- `b17_model.gd` repeats the gear's sums from `pose_preview.py`, which no check compares, and the
  hatch gun's mount from `props.py`, which `pairs_check.gd` does. The same notes cover both.
- `field.gd`, `weather.gd`, `cumulus.gd`, `_sea()`, `camera()` and `world()` in `views.gd`, and
  `in_sight()` in `main.gd` each have a partner in the shaders. See [the shaders' notes](../shaders/AGENTS.md).
