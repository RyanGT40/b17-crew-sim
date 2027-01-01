# Checks, tours and flight tests

Notes for the Godot scripts in this folder. Import first and make sure the scripts load, as
[the handoff](../AGENTS.md#running-and-checking-it) says. Its rules on verdicts, and on what to run
after touching the network, hold here too. The Blender scripts have their own notes in
[blender/AGENTS.md](blender/AGENTS.md), and [the test history](../docs/dev/testing.md) keeps past
results to compare against.

## Running them

```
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

Tours skip screenshots headless. With a display, `main.gd` hands PNG compression to a worker so it
doesn't hold up the remote pilot's inputs.

## Pictures in the README and the guides

Four of the README's pictures are its stops `11_side`, `02_cockpit`, `07_top` and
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

## Things that will trip you up

- **Checks don't read or save joystick or graphics settings.** `sticks.gd` skips `user://sticks.cfg`
  when Godot runs with `-s`, and `main.gd` skips `user://graphics.cfg` with `-s` or a tour.
  `-- --quality=low` sets the graphics for one run.
- **`render_check.gd` waits three ticks after moving the bomber.** Otherwise it times the view from
  the place before.
- **`_world()` draws the weather from wherever the camera is.** A script that moves the camera has to
  call it before taking a picture. After a long move, wait about 20 frames as well: the sky's
  reflections are rebuilt over several, and the sea shows the old ones meanwhile.
