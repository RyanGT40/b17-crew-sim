# B-17 Crew Sim

A co-op bomber crew game built in Godot 4.8. Fly a B-17 Flying Fortress, plot a course
from the navigator's table, keep radio watch or walk aft in flight to man a gun.
Play solo, or share one bomber with up to six players. The first mission is a sea rescue
with a storm on the way home.

![The B-17 in flight, seen from the chase camera](docs/chase.png)

| Cockpit | Top turret | Waist gun |
|---|---|---|
| ![View from the pilot's seat](docs/cockpit.png) | ![Aiming from the top turret](docs/top-turret.png) | ![Firing from the left waist gun](docs/waist-gun.png) |

![Coming in to land at Sable through the storm](docs/storm-approach.png)

![Over the Atlantic by moonlight, with a fix to find from the stars](docs/star-night.png)

![The left waist gunner at his window, in a leather A-2 under his life vest and harness](docs/crew-waist.png)

**Status:** playable prototype. There is no packaged download yet, so you run it from the
Godot editor.

## The problem

In a crew game, everyone shares one moving vehicle. That makes two ordinary things hard:

- **Walking inside a banking aircraft.** Character physics breaks down when the floor is
  moving at 400 km/h and rolling.
- **Hitting anything over the internet.** A gunner on a slow connection sees fighters where
  they were a moment ago, so well-aimed shots miss.

## The hardest part: fair gunnery under lag

The host decides every hit. With 100 ms of delay each way, a fighter has moved on by the
time a remote gunner's shot reaches the host. Three pieces fix that:

1. **Interpolation.** Clients draw the world 100 ms behind the host's newest snapshot, so
   movement stays smooth when packets arrive unevenly.
2. **Prediction.** A remote pilot's inputs apply on their own screen at once. When the host
   confirms an input, the client replays everything since and corrects any difference.
3. **Rewind.** Each gunner's aim says which moment they were looking at. The host checks
   their bullets against where the fighters were at that moment.

An automated gunner, on a simulated 200 ms round trip:

| | Fighters shot down | Hit rate |
|---|---|---|
| With rewind | **29** | **26%** (145 of 558) |
| Without rewind | 6 | 7% (30 of 424) |

These are single test runs, made while the game still used an earlier placeholder aircraft.
A repeat with rewind on the B-17 shot down 26 fighters. You can run the comparison yourself;
see [Testing](#testing).

## Other design choices

- **Walking inside a moving plane.** Crew members walk in a stationary copy of the cabin's
  collision, parked far below the world. The camera maps their position onto the real
  aircraft, so speed and banking never touch the walking physics.
- **Moving parts from a static model.** The B-17 model came as geometry split only by
  material, with no separate propellers or turrets. At load time the game splits it into
  connected pieces, sorts them by position, and mounts them on spinning hubs and aiming
  pivots.
- **Guns at their real size.** The model's guns were about two thirds of full size. They are
  replaced by .50-calibre guns built from the proportions in a wartime training manual, and
  each ammunition chute bends to follow its gun.
- **A cabin to walk through, built by scripts.** Blender scripts generate the frames, equipment,
  textures and stencils, and fit them to the hull by casting rays at it. The build stops if
  anything pokes through the cabin wall, hangs in the air, blocks the way, or would pass
  through the player's eye. The bomb bay's load empties as you bomb.
- **Equipment by serial number.** The wartime parts book says which aircraft each part was fitted
  to, so [the cabin](docs/interior.md) has what this one carried, down to its ten portable oxygen
  bottles. All 37 loose things aboard, from first aid kits to a flare pistol, are separate objects
  within reach, ready for a crew that can pick them up.
- **Daylight inside a closed hull.** Left alone, the engine lights an enclosed cabin with the
  whole sky, which turned the bare aluminium blue. The cabin's shader works out what reaches
  each point through the windows of its own compartment. Reading its table of windows in a loop
  cost integrated graphics 2 to 3 ms a frame, so each window is written out.
- **Retracting gear.** A Blender script rebuilds the model with the landing gear and
  control surfaces as separate parts on their real pivots. The elevators are cut from the
  tailplane along the model's own hinge line. The main gear swings forward into the
  nacelles while its drag brace folds at the knee, solved as a two-link chain, leaving part
  of the wheel exposed as on the real aircraft.
- **Working flight instruments.** Hold the right mouse button in the cockpit to look down
  at the panel. The horizon, heading, altimeter, airspeed, turn and climb indicators follow
  the aircraft. The dials and the HUD both use mph and feet. The paired engine
  needles estimate RPM and pressures from throttle and which engines are running.
- **Switches you click.** Gear, flaps, trim, altitude hold and the throttles are worked by
  clicking or dragging the controls themselves. Picking measures how far the mouse's line of
  sight passes from each moving handle, so it keeps working at any zoom or bank. The switch
  box is a compact game layout, not a copy of the real pedestal.
- **A flight path that lags the nose.** The aircraft turns by banking, loses height if you
  don't hold it up in a steep turn, slows with the gear or flaps out, stalls, and swings
  towards a dead engine.
- **Take-off and landing from the wartime chart.** The take-off run, climb and landing roll are
  [within 15% of the B-17G handbook](docs/flying.md#how-close-it-is), and a check keeps them
  there. A remote pilot can land with 100 ms of lag each way. Wheel contact is part of the
  predicted flight model.
- **A bombsight that flies the aircraft.** The bombardier marks a point on the ground and the
  sight holds it while the target closes. With altitude hold on, or nobody in the pilot's seat,
  it steers the bomber onto the target. If the pilot is flying by hand, it moves the direction
  indicator on the panel instead. An armed sight releases one bomb when the sighting and
  dropping angles meet, and holds it back if the aircraft is banked or off course. It works
  out where a bomb would land with the same steps that move a falling one.
- **Navigation by watch and chart.** The same code draws the coasts on the chart and in
  the sea below. There is no aircraft marker. Plot a course, call the pilot with a turn
  time, then look out of the port window to check where you are. Whoever takes over gets
  your chart and log, mistakes included.
- **A wind to find.** [On one exercise](docs/navigator.md#find-the-wind) a wind nobody mentions carries
  the bomber off course. The navigator lines up a grid on the sea's foam through the drift meter, on
  two headings, and crosses the readings on a flight computer. Legs plotted after that allow for it.
  Nothing aboard knows the real wind, so a careless reading gives a wrong one.
- **Finding yourself by radio.** [On another](docs/navigator.md#find-yourself-by-radio) solid cloud hides the
  sea, and the crew's estimate is miles out. The navigator tunes a radio compass, identifies each beacon by
  its Morse and crosses three bearings on the chart. The game works out the signal a tilting loop aerial
  would pick up. The null, the two ends the set can't tell apart and the error in a banked turn all come
  from that sum. In the storm, static drowns the easy way of doing it and not the hard one.
- **Finding yourself by the stars.** [On a third](docs/navigator.md#find-yourself-by-the-stars) there's nothing
  but ocean. From the astrodome the navigator holds three stars in the bubble of a sextant, one after another, and
  crosses the lines they give. The sky is the one over the Atlantic on 13 April 1944, and star heights match the US
  Naval Observatory's to a tenth of a minute of arc. The bubble hangs by the aircraft's own motion, so it swings as
  the autopilot hunts, and a longer look makes a better fix. Nine times in ten, a minute on each star puts him within
  about eight miles. The wartime manual says to expect about ten.
- **A storm nobody has to send.** A front crosses the map on the
  [first mission](docs/storm.md). Its wind, gusts, cloud, lightning and radio static are
  worked out from two things: a place, and the flight's clock. Every machine gets the same gust
  at the same moment without a message, and gets it again when a remote pilot's inputs are
  replayed. A guest with 100 ms of lag each way can land in it.
- **Cloud that hides the same things from everyone.** [Broken cumulus](docs/sky.md) is one tile of
  3D texture that the wind carries over the strait. The graphics card steps through it to draw and
  light the banks. Every machine reads the same bytes to decide whether a gunner can see a fighter,
  a fighter can see the bomber, or the men in a dinghy can see you. So the graphics setting changes
  how finely the clouds are drawn, never what anyone can see. The banks shade the sea, the islands
  and the aircraft, and the sun moves with the flight's clock.
- **A sea that shows the wind.** [The waves](docs/sea.md) lie across the flight's surface wind, the
  one the aircraft drifts in. Whitecaps cover as much of the sea as published measurements give for
  that wind and fade where the waves broke, and the sun's glitter spreads as measured too. Surf
  breaks where the wind blows onto a shore. The coast is drawn exactly where the chart and the
  wheels have it, and a ditched crew's dye lies down wind of their dinghy. `sea_check.gd` measures
  all of it from the pictures.
- **A mission that needs three people.** The radio operator copies where a dinghy was seen, the
  navigator plots it, and the pilot flies there. Over it, the operator holds the transmitting key
  down so that ground stations can take bearings. On the way home, courses arrive in Morse with
  letters missing. The game never marks where anyone is.
- **An airfield lit from a wartime note.** An RAF document gives the spacing of the lights that
  brought bombers home in bad weather. Laid out to those measurements, they work: leave the outer
  ring where two lights stand together, hold 20° of bank, and you come out facing the runway.
- **An airfield built to the wartime standard.** [Sable](docs/sable.md) follows the Air Ministry's
  Class A rules: nothing but lights and edge boards within 600 ft of the runway's centreline, and
  nothing through the funnel that climbs 1 in 50 from each end. Its two T2 hangars are the published
  size, in black corrugated iron, with six-leaf doors on outriggers as photographs show them. The
  grass is worn where people and vehicles step off the paving, and the runway drains into catch pits
  along its edges.
- **Markings from the group's own records.** [The bomber](docs/finish.md) is 42-97385, *Shady Lady*
  of the 398th Bomb Group, as she flew in August 1944: star and bars, 3O-X on the fuselage, the
  Triangle W and her serial on a red tail. The markings are drawn from distance fields laid flat on
  the skin, so their edges stay sharp up close, in paints converted from the Munsell notations of the
  1943 paint standard. Soot trails back from each turbo under the wing, and oil from each engine
  over it.
- **Crewmates with their hands on something.** [The crew](docs/crew.md) wear what the 398th's crews wear in
  photographs from 1944: leather A-2 jackets on some, cloth ones with fur collars on others. A pose says
  where a man's hips, eyes, hands and feet are, and
  the rest of him follows. The hands come from the gun or wheel as it's drawn that frame, so they stay on
  the grips as a gun swings, and nothing about them crosses the network. A check poses a man at every
  station over the full travel of his gun, and feels for something solid in each hand.
- **Labels that can't disagree with the buttons.** One table says what every control does at every
  seat. The gamepad, the prompts, the labelled picture of the controller and the list of actions all
  read it. Prompts change between keys and the names printed on your own gamepad.
- **Radio operator and gunner.** Tune the receiver, log what you hear and pass it to the
  pilot and navigator. A step aft, the single .50 in the roof hatch covers the tail.
  You can still hear the set there, but unless someone takes your place at the desk,
  nobody's copying the next message.
- **Floating origin.** The world shifts every 2 km to keep the bomber near the origin, so
  positions stay precise on long flights. Positions cross the network as absolute
  coordinates, because each player's origin moves on its own schedule.
- **Fixed 60 Hz simulation.** Game logic runs on a fixed tick, and drawing is interpolated
  between ticks at any frame rate.
- **Little bullet traffic.** The network carries each gunner's aim and trigger state, not
  individual bullets. Every player draws the tracers; only the host's bullets count.

## Run it

You need [Godot 4.8](https://godotengine.org/download). It has been tested on Windows 11.

1. Clone the repository:
   ```
   git clone https://github.com/RyanGT40/b17-crew-sim.git
   ```
2. In Godot's project manager, choose **Import** and pick the folder's `project.godot`.
   The first import takes a little while because of the aircraft model.
3. Press **F5**.

### Multiplayer

On the title card, choose **Host a crew**, or enter the host's IP address and choose **Join
a crew**. Hosting uses UDP port 24829. On a home network, use the host's local IP; over the
internet, the host has to forward that port.

Each station holds one player. If nobody is in the pilot's seat, the autopilot holds
altitude.

Pick a flight from the list on the title screen. You can start on the runway or in cruise, fly
through a bank of cloud, or practise landings, a crosswind, an engine failure and a cold start.
[How to take off and land](docs/flying.md) covers the rest. Joysticks and gamepads work too,
and every button is [labelled on screen](docs/flying.md#joysticks-and-gamepads).

**Graphics** on the title screen switches between Low, Medium, High and Ultra. Low is for
integrated graphics: see [what each one costs](#what-the-clouds-cost).

**Mission · Storm over Mercer Strait** opens with written orders. It suits three players, or one who
doesn't mind running between seats. [The guide](docs/storm.md) goes through it step by step.

For a first trip to the navigator's table, pick **Navigation practice** before **Fly solo**
or **Host a crew**. That keeps the fighters away. Leave the pilot's seat with **X**, go
forward through the crawlway under the pilots and press **E** at the table on the left,
just short of the bombardier. [Fly the two-leg exercise to Fish Hook](docs/navigator.md).

New to the table? **Navigator tutorial** on the title screen teaches it one step at a
time, using the real controls. **F10** returns to the menu. Once two legs in still air are easy,
try **Navigation practice · wind and drift**, where
[you have to find the wind](docs/navigator.md#find-the-wind), and then **radio bearings**, where
[you have to find yourself](docs/navigator.md#find-yourself-by-radio). **Star sights** is the hardest: a night
over the ocean, with [nothing to go by but the sky](docs/navigator.md#find-yourself-by-the-stars).

For [radio practice](docs/radio.md), pick **Radio practice** instead. Walk aft across the
bomb bay catwalk and press **E** at **Radio operator**. Tune Red Crown on band 3, **5350 kc**.
The call starts at 08:00:20 and repeats every minute. One fighter comes in high astern at
08:00:55, whether you've passed the message or not.

## Controls

| Where | Keys |
|---|---|
| Pilot | W/S pitch · A/D bank · Q/E rudder · R/F throttle · G gear · [ ] flaps · , . trim · P altitude hold · V cockpit/chase · drag to look · X leave seat |
| In the cockpit | Hold right-click to lean in to the panel · click a switch · drag the throttles · K acknowledge the navigator's call |
| On foot | WASD walk · mouse look (click to capture, Esc releases) · E take the station beside you |
| Navigator | P pencil · D dividers · F fix · R dead reckoning · B bearing line · E eraser · C call selected leg · V window/chart · G drift meter · W flight computer · L radio compass · [ ] compass variation · Space mark time · X leave. By night: S star card · A astrodome |
| Drift meter | Mouse turns the grid · ←/→ turn it slowly · right-click magnifies · Space logs the reading · G chart · X leave |
| Radio compass | F function switch · ↑/↓ tune by 10 kc · , . by 1 · ←/→ turn the loop, Shift for fast · - = volume · B band · Space logs the bearing · L chart · X leave |
| Astrodome | Mouse looks · right-click looks closer · F or click takes up the sextant · C astrocompass · S star card · A table · X leave |
| Sextant | Mouse or arrows set the height and turn · Space or click starts the pencil, and logs the sight · right-click telescope · F puts it down |
| Astrocompass | Mouse or arrows turn it · [ ] compass variation · C puts it away |
| Radio operator | P power · B band · drag tuning or use ←/→ · wheel or , . fine-tune · L log · ↑/↓ choose entry · C pass to crew · hold Space to transmit, on a mission · V cabin/desk · X leave |
| On the ground | Space brakes · H parking brake · L tail wheel lock · 1 to 4 starters · T call the tower (also in the air) · Enter fly again after landing |
| Any time | F1 lists every action at your seat · Tab reads a mission's orders · F10 twice for the menu |
| Pilot or navigator | J acknowledge the radio operator's message |
| Gunner | Mouse aim · click or Space fire · right-click zoom · arrows fine-aim · X leave · B drop bomb (bombardier) |
| Norden sight | N opens it from the nose · mouse moves the telescope · click or Space marks the target · A arms the release · C picks a new target · right-click magnifies |
| Anywhere | M sound |

There is no key for changing stations: leave your seat and walk. The map in the corner shows
which ones are free.

The ten stations are the pilot, the navigator, the bombardier (chin turret and bombs), the
top turret, the radio desk, the radio hatch gun, the ball turret, the left and right waist
guns, and the tail guns. One player can cover both radio room jobs or two can split them.

## Testing

The game can play itself through scripted runs. In these commands, `godot` stands for your
Godot 4.8 executable. Open the project in the editor once first, so the model is imported.

```
# Walk the length of the aircraft and use every station (needs no display)
godot --headless --path . -s res://tools/walk_check.gd

# Is the top turret's dome clear, and can every loose item be seen and reached? No display.
godot --headless --path . -s res://tools/items_check.gd

# Check the gauges. Omit --headless to save two panel views to _shots/ as well.
godot --headless --path . -s res://tools/instrument_check.gd

# Cruise, gear and flap drag, turns, stall, engine failure, prediction replay, late inputs
godot --headless --path . -s res://tools/flight_check.gd

# Click the cockpit switches, then fly two bomb runs with the Norden sight.
# Omit --headless to save pictures.
godot --headless --path . --fixed-fps 60 -s res://tools/sim_check.gd

# Take-off, climb and landing against the B-17G chart, and what goes wrong. No display.
godot --headless --path . -s res://tools/ground_check.gd

# Take off from Sable, land, lose an engine, cold start and taxi. Omit --headless for pictures.
godot --headless --path . --fixed-fps 60 -s res://tools/airfield_check.gd

# Sable against the Class A standard and the T2's published size: the hangars, the equipment, the
# landing strip and funnel, the drains and the tracks. No display.
godot --headless --path . -s res://tools/field_check.gd

# Press every gamepad button in every seat, and check that each has a label. Omit --headless
# for pictures.
godot --headless --path . --fixed-fps 60 -s res://tools/pad_check.gd

# The storm: wind, gusts, cloud and static, and whether two machines agree. No display.
godot --headless --path . -s res://tools/storm_check.gd

# The cumulus: where it is, drift, sight lines through it, the sun, shadows and the cloud flight.
# No display.
godot --headless --path . -s res://tools/cloud_check.gd

# A target behind a bank must be hidden on every graphics setting, and near ones not. Needs a display.
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cloud_view_check.gd

# Fly the cloud flight and save pictures to _shots/clouds/. Needs a display.
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cloud_route.gd

# The sea and the coast measured from pictures: the chart's coast, waves, whitecaps, glitter, surf,
# wet sand, the shallows and the dye. Needs a display.
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/sea_check.gd

# Fly past Gate Island and Fish Hook, then run in on the dinghy in the storm, timing the GPU. Needs a
# display.
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/sea_route.gd

# Start cold on Sable's apron, taxi past the hangars, then land in clear air and in the storm's rain,
# timing the GPU. Needs a display.
godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/sable_route.gd

# Every marking where the 398th's records put it, its edge at 3 m, the soot and oil, and the gauges
# in a turn in sun and in shade. Needs a display.
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/finish_check.gd

# Fly a turn out of a bank's shadow into the sun, timing the GPU. Needs a display.
godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/finish_route.gd

# A man at every station and aim: hands on the grips, seated, inside the hull. Then his walk. No display.
godot --headless --path . -s res://tools/crew_check.gd

# Get up in flight and walk nose to tail past five men at work, timing the GPU with and without them.
# Needs a display.
godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/crew_route.gd

# The night sky against the Naval Observatory's figures, then three star sights, a fix in mid-ocean and the
# way home by it. Omit --headless for pictures, and to have the stars looked for on the screen.
godot --headless --path . --fixed-fps 60 -s res://tools/star_check.gd

# Fly the whole storm mission, from the orders to the report. Omit --headless for pictures.
godot --headless --path . --fixed-fps 60 -s res://tools/mission_check.gd

# Does the ground shimmer? Compares frames as the camera creeps along the runway, taxis past the
# hangars and flies low over the tracks. Needs a display.
godot --path . --resolution 1280x720 -s res://tools/ground_view_check.gd

# Plot and fly two legs, record sightings and pass the chart on. Omit --headless for pictures.
godot --headless --path . --fixed-fps 60 -s res://tools/navigator_check.gd

# Set the compass, read the drift on two headings, find the wind and fly home by it. Omit --headless
# for pictures.
godot --headless --path . --fixed-fps 60 -s res://tools/wind_check.gd

# Does the foam, as drawn, pass the drift meter the way the ground does? Needs a display.
godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/wind_check.gd -- sea

# Tune the radio compass, cross three bearings over cloud and fly home by them, then try it in the
# storm's static. Omit --headless for pictures.
godot --headless --path . --fixed-fps 60 -s res://tools/bearing_check.gd

# Take the whole navigator tutorial with real mouse and key input.
godot --headless --path . --fixed-fps 60 -s res://tools/nav_tutorial_check.gd

# Receive a diversion, pass it to the crew and defend the tail. Omit --headless for pictures.
godot --headless --path . --fixed-fps 60 -s res://tools/radio_check.gd

# Run multiplayer checks one at a time, without --fixed-fps or another host.
# Navigator, pilot and bombardier with 100 ms delay each way.
godot --headless --path . -s res://tools/nav_crew_check.gd

# A guest with 100 ms delay each way lands in a crosswind. Takes about two and a half minutes.
godot --headless --path . -s res://tools/landing_crew_check.gd

# The same guest lands in the storm. Takes about three minutes.
godot --headless --path . -s res://tools/landing_crew_check.gd -- foul

# The storm mission with a guest at the radio and a guest pilot who joins late.
godot --headless --path . -s res://tools/mission_crew_check.gd

# Radio watch, late navigator, relief operator, remote hatch gun and restart.
godot --headless --path . -s res://tools/radio_crew_check.gd

# Pictures of the cabin and top turret from fixed places, to compare two builds. Needs a display.
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cabin_views.gd

# Solo: visit the stations and save screenshots to _shots/
godot --path . -- --tour

# GPU time and draw calls for five fixed views, then three more in fine weather and in the storm.
# Needs a display.
godot --path . --disable-vsync --resolution 1280x720 --audio-driver Dummy -s res://tools/render_check.gd

# Lag test: run these in two terminals, the host first
godot --path . -- --tour=laghost --lag=100
godot --path . -- --tour=lagclient --join=127.0.0.1 --lag=100

# Co-op: starts its own second player, who bombs, walks aft and then flies from the other end of
# a 100 ms delay, while the host watches his figure. Takes about a minute, needs no display.
godot --headless --path . -s res://tools/coop_check.gd
```

`--lag=100` delays messages by 100 ms each way. Add `--norewind` to the host to compare
without lag compensation. The host logs `remote_hits=hits/shots`, and the client logs
`corr=`, the size of its prediction corrections in metres.

### What the extra detail costs

The chase view got cheaper to draw, but inside the bomber the difference depends on the
graphics card. Here is the median GPU time in milliseconds for the earlier model (`b87ecd2`)
and the detailed one (`9715189`), at 1280x720. Lower is better.

| View | Radeon RX 9070 XT, earlier → detailed | Ryzen 7 9800X3D integrated Radeon, earlier → detailed |
|---|---:|---:|
| Chase | 0.593 → 0.525 | 12.024 → 11.179 |
| Cockpit | 0.584 → 0.692 | 13.934 → 22.551 |
| Radio room, looking aft | 0.572 → 0.726 | 12.269 → 21.036 |
| Waist, looking aft | 0.574 → 0.762 | 12.678 → 23.264 |
| Left waist window | 0.578 → 0.695 | 12.412 → 19.928 |

`render_check.gd` holds the aircraft still with the HUD off. It warms up each view for
150 frames, then times 501. These are GPU times, not gameplay frame rates. Both builds used
fresh headless imports and ran on Windows 11 with Godot 4.8 Forward+ (Vulkan). The RX figures
are the middle of three runs per build, alternating builds. The integrated GPU ran each once.

Since then the cabin has gained [a lot more equipment](docs/interior.md), with twice the triangles
and nearly three times the texture pixels. Writing out the lighting's table of windows paid for that
on the integrated GPU. This is the same script on the version before (`881f792`) and after:

| View | Radeon RX 9070 XT, before → after | Ryzen 7 9800X3D integrated Radeon, before → after |
|---|---:|---:|
| Chase | 0.54 → 0.54 | 11.9 → 12.1 |
| Cockpit | 0.67 → 0.67 | 21.1 → 18.6 |
| Radio room, looking aft | 0.71 → 0.77 | 19.4 → 19.4 |
| Waist, looking aft | 0.73 → 0.77 | 21.6 → 20.4 |
| Left waist window | 0.67 → 0.70 | 18.8 → 18.0 |

Each version ran twice, alternating. These are the averages.

The storm costs little more than fine weather. These are cockpit views from the same three places
in both, from the same runs of the new version. The dedicated card saves on shadows once the cloud
hides the sun.

| View | Radeon RX 9070 XT, fine → storm | Ryzen 7 9800X3D integrated Radeon, fine → storm |
|---|---:|---:|
| The front ahead | 0.69 → 0.73 | 19.2 → 19.8 |
| Inside it | 0.70 → 0.53 | 19.1 → 21.0 |
| On the approach | 0.69 → 0.52 | 19.0 → 20.8 |

### What the clouds cost

[The cumulus](docs/sky.md) changed the sky in every view, so the integrated GPU ran the same script on
the version before it (`213da25`) and on each graphics setting after it, twice each, alternating.
The table gives each view's median GPU time in milliseconds at 1280x720, averaged over the two runs.
16.7 ms is 60 frames a second and 33.3 ms is 30. Medium keeps the earlier build's anti-aliasing
(2x MSAA) and shade in corners, so it is the fair comparison.

| View | Before the clouds | Low | Medium | High | Ultra |
|---|---:|---:|---:|---:|---:|
| Chase | 12.0 | 14.5 | 17.9 | 21.1 | 23.2 |
| Cockpit | 18.5 | 16.1 | 21.5 | 24.2 | 25.4 |
| Radio room, looking aft | 19.4 | 13.5 | 19.1 | 20.6 | 20.6 |
| Waist, looking aft | 20.5 | 14.2 | 20.5 | 22.3 | 22.6 |
| Left waist window | 18.0 | 14.0 | 19.7 | 21.7 | 22.3 |
| Cockpit, fine weather, three places | 19.0 to 19.1 | 13.1 to 13.3 | 18.2 to 18.3 | 19.2 to 19.3 | 19.2 to 19.3 |
| Cockpit, the front ahead | 19.7 | 14.8 | 20.4 | 21.6 | 21.6 |
| Cockpit, inside the storm | 20.9 | 16.3 | 21.4 | 22.5 | 22.4 |
| Cockpit, storm approach | 20.7 | 15.9 | 21.1 | 22.4 | 22.5 |

The two runs of each differed by 0.3 ms at most. Flying the cloud flight through its bank, between
the cockpit and the chase view, is harder than any fixed view: 95% of frames took no longer than
21.2 ms on Low, 26.3 on Medium, 30.7 on High and 37.4 on Ultra. On this GPU, then, every setting but
Ultra holds 30 frames a second in cloud. On Low every fixed view's median was under 16.7 ms, though
not every frame, and not in motion. [The sea](#what-the-sea-costs) has since put one over.

On the whole 2560x1440 screen, the Radeon RX 9070 XT needed 1.6 to 2.1 ms for every fixed view on
High and on Ultra. Through the bank, 95% of frames took no longer than 3.6 ms on High and 4.0 on
Ultra. Those were single runs, before the sea.

The [radio bearings flight](docs/navigator.md#find-yourself-by-radio) has a solid layer of cloud instead, worked
out as a sum rather than read from the tile. The integrated GPU timed five places on it, twice each, and the
cloud flight and a clear sky at the same places:

| Median GPU time, ms | Low | High |
|---|---:|---:|
| Solid layer | 15.0 to 22.1 | 23.1 to 35.6 |
| Banks | 16.0 to 19.2 | 22.4 to 28.6 |
| Clear sky | 8.7 to 9.2 | 13.0 to 13.6 |

Its worst place is just above its top, and there High doesn't hold 30 frames a second.

A [night](docs/navigator.md#find-yourself-by-the-stars) costs what the same clouds do by day. These are two runs of
each on the integrated GPU, flying at 11,000 ft over the banks:

| Median GPU time, ms | Low by day | Low by night | High by day | High by night |
|---|---:|---:|---:|---:|
| Chase | 20.1 | 19.0 | 27.5 | 26.2 |
| Cockpit | 20.6 | 20.9 | 29.3 | 29.4 |
| The astrodome | | 13.2 | | 15.6 |
| The sextant | | 12.9 | | 15.1 |

### What the sea costs

[The sea](docs/sea.md) was timed the same way on Low and High, against the build before it
(`dd33bc6`), two runs of each alternating. The two runs of each differed by 0.4 ms at most.

| View | Low before | Low after | High before | High after |
|---|---:|---:|---:|---:|
| Chase | 14.6 | 14.9 | 21.3 | 22.2 |
| Cockpit | 16.4 | 16.5 | 24.6 | 25.0 |
| Inside the aircraft, three places | 13.7 to 14.5 | 13.6 to 14.4 | 21.0 to 22.7 | 21.1 to 23.0 |
| Cockpit, fine weather, three places | 13.3 to 13.5 | 13.4 to 13.6 | 19.5 to 19.7 | 19.8 to 20.1 |
| Cockpit, the front ahead | 15.1 | 15.3 | 21.9 | 22.4 |
| Cockpit, inside the storm | 16.3 | 16.8 | 22.7 | 24.5 |
| Cockpit, storm approach | 16.1 | 16.4 | 22.7 | 23.8 |

A calm sea costs little. In a wind the waves and whitecaps near the aircraft cost the most, so on
Low the view inside the storm now takes 16.8 ms. Flying `sea_route.gd` to the dinghy in the storm,
95% of frames took no longer than 19.8 ms on Low, against 19.6 before, and 28.1 ms on High, against
26.0.

### What Sable costs

[Sable](docs/sable.md) was timed the same way on Low and High, against the build before it
(`7a234c1`), two runs of each alternating. On Low the two runs of each view differed by 0.05 ms at
most, and on High by 0.35 ms. Compare figures within one table: this time the build before Sable
took up to 0.2 ms less on Low, and 0.5 on High, than when the sea was timed.

| View | Low before | Low after | High before | High after |
|---|---:|---:|---:|---:|
| Chase | 14.8 | 14.8 | 21.9 | 22.0 |
| Cockpit | 16.3 | 16.3 | 24.6 | 24.6 |
| Inside the aircraft, three places | 13.4 to 14.2 | 13.4 to 14.2 | 20.6 to 22.6 | 20.8 to 22.7 |
| Cockpit, fine weather, three places | 13.3 to 13.5 | 13.2 to 13.6 | 19.6 to 19.8 | 19.5 to 20.1 |
| Cockpit, the front ahead | 15.1 | 15.0 | 22.0 | 21.7 |
| Cockpit, inside the storm | 16.7 | 16.7 | 24.2 | 24.3 |
| Cockpit, storm approach | 16.3 | 16.5 | 23.6 | 23.8 |

Sable's buildings and vehicles are in sight from four of the views: the approach, and the place
inside the storm's path, in fine weather and in the storm. On the approach Sable adds 0.3 ms on Low
and 0.4 on High in fine weather, and 0.2 in the storm. From the place ahead of the front only a
corner of the taxiway shows, and those two views took 0.2 to 0.3 ms less. About half of that came
with working out the lawn only where there is lawn, judging by an earlier run without that change.
The rest hasn't been traced. The buildings and vehicles are merged into one mesh for each material,
and the views that see them draw 37 fewer objects.

Taxiing past the hangars in `sable_route.gd`, half the frames took no longer than 13.5 ms on Low and
95% no longer than 17.2, against 13.2 and 17.0 before. On High they took 19.8 and 23.5, against 19.5
and 23.2. Landing, in clear air and in rain, the medians rose by about 0.2 ms, and the 95th
percentiles were 0.1 to 0.2 ms lower. Those were single runs.

### What the finish costs

[The finish](docs/finish.md) was timed the same way on Low and High, against the build before it
(`45f2b99`), two runs of each alternating. On Low the two runs of each view differed by up to
0.2 ms, and on High by up to 0.3.

| View | Low before | Low after | High before | High after |
|---|---:|---:|---:|---:|
| Chase | 14.9 | 14.9 | 22.1 | 22.2 |
| Cockpit | 16.4 | 16.4 | 24.6 | 24.7 |
| Inside the aircraft, three places | 13.5 to 14.3 | 13.5 to 14.3 | 20.9 to 22.7 | 20.9 to 22.8 |
| Cockpit, fine weather, three places | 13.3 to 13.6 | 13.3 to 13.6 | 19.6 to 20.2 | 19.6 to 20.2 |
| Cockpit, the front ahead | 15.0 | 15.0 | 21.9 | 21.8 |
| Cockpit, inside the storm | 16.7 | 16.7 | 24.3 | 24.4 |
| Cockpit, storm approach | 16.5 | 16.6 | 23.8 | 24.0 |

On Low no view changed by more than 0.1 ms. On High most took up to 0.1 ms more, and the cockpit on
the storm approach 0.2 ms more: both of its runs were slower than both runs of the build before.
Flying the turn under the banks in `finish_route.gd`, half the frames took no longer than 20.4 ms on
Low and 95% no longer than 21.8, against 20.3 and 21.8 before. On High they took 28.6 and 30.4, as
before. Those were single runs.

### What the crew costs

[The crew](docs/crew.md) were timed on a walk from the nose to the tail past five men at work
(`crew_route.gd`). They're hidden for every other third of a second, so the times with them and without
come from the same walk. Each is the mean of two runs. Three of the five wear leather A-2s. An earlier
walk with all five in cloth jackets came within 0.5 ms of every figure here.

| Milliseconds | Low without | Low with | Medium without | Medium with | High without | High with |
|---|---:|---:|---:|---:|---:|---:|
| Half the frames took no longer than | 16.9 | 17.4 | 22.8 | 23.7 | 24.1 | 25.1 |
| 95% took no longer than | 19.9 | 21.2 | 27.9 | 29.9 | 29.7 | 31.7 |
| By the navigator, half the frames | 15.8 | 16.6 | 21.6 | 23.0 | 23.0 | 24.8 |
| At the waist, two men 1.4 m away | 18.6 | 20.1 | 25.5 | 28.1 | 27.4 | 30.0 |

The cost is in the small triangles, where the cabin's shader is worked out several times for each pixel.
So the men go over to coarser meshes four times sooner than Godot would take them, and their sheets are
compressed like the cabin's. Before both, the two at the waist took 1.9 ms on Low and 3.7 on Medium,
against 1.5 and 2.6 now. On a Radeon RX 9070 XT at High, all five add less than 0.1 ms to half the
frames.

## Code

| File | What it does |
|---|---|
| `scripts/main.gd` | Game flow, crew stations and their guns, the HUD's text |
| `scripts/crewmates.gd`, `scripts/figure.gd` | The other players as you see them: how each sits, aims, walks and crawls; the man himself, bent to fit |
| `scripts/layout.gd` | The cabin as the crew walk it: stations, floors, ceilings, doorways |
| `scripts/views.gd`, `scripts/title.gd` | The sky, sun, sea and camera; the title screen and its cards |
| `scripts/inputs.gd`, `scripts/sound.gd`, `scripts/tours.gd` | Keys, mouse and joysticks at each seat; generated sound; scripted tours |
| `scripts/net.gd` | Hosting, joining, prediction, lag compensation and every network message |
| `scripts/bomber.gd` | Flight model, ground handling, autopilot, turret aiming, damage |
| `scripts/flights.gd` | Every flight on the title screen: start, wind, weight, fighters and failures |
| `scripts/field.gd`, `scripts/landing.gd` | Sable airfield: its layout, hangars, equipment, trees and lights; landing report, tower and advice |
| `scripts/weather.gd`, `scripts/storm.gd`, `scripts/cumulus.gd` | The front and the cumulus, worked out from a place and a time; the sun, cloud and rain as drawn |
| `scripts/mission.gd`, `scripts/orders.gd`, `scripts/dinghy.gd` | The rescue: ground stations, flares and report; the orders sheet; the dinghy |
| `scripts/seats.gd` | What every control does at every seat |
| `scripts/sticks.gd`, `scripts/glyphs.gd`, `scripts/guide.gd` | Joysticks and gamepads; key and button labels; controller picture and list of actions |
| `scripts/b17_model.gd` | Loads the B-17, separates its moving parts, guns and chutes, hit volumes |
| `scripts/items.gd` | The loose things in the cabin: what each is for, and which one a player is looking at |
| `scripts/finish.gd`, `scripts/markings.gd` | Gives the aircraft its shaders; where each marking goes, its size and its paints |
| `scripts/crew.gd` | Walking inside the aircraft |
| `scripts/cockpit.gd` | Clicking and dragging the pilot's controls |
| `scripts/norden.gd` | The bombsight: marking, steering and release |
| `scripts/navigation.gd` | The crew's watch, flight log, course calls and acknowledgements |
| `scripts/nav_desk.gd`, `scripts/nav_chart.gd` | Plotting tools, instruments and the sheets on the table |
| `scripts/drift_meter.gd`, `scripts/flight_computer.gd` | The navigator's drift meter, and the disc that turns its readings into a wind |
| `scripts/beacons.gd`, `scripts/radio_compass.gd`, `scripts/compass_box.gd` | The radio beacons, what the navigator's loop aerial makes of them, and the set's controls and dial |
| `scripts/almanac.gd`, `scripts/night.gd` | Where the stars stand from any place at any time, and the night sky drawn from it |
| `scripts/star_card.gd`, `scripts/sextant.gd` | The navigator's chart of the sky, and his astrodome, sextant and astrocompass |
| `scripts/nav_tutorial.gd` | The navigator tutorial's steps and prompts |
| `scripts/radio.gd` | Timed Morse traffic, receiver audio, watch log and interphone calls |
| `scripts/radio_desk.gd`, `scripts/radio_face.gd` | Receiver controls, listening schedule and log, including the set and paper in the cabin |
| `scripts/combat.gd` | Fighters, bullets, tracers, bombs |
| `scripts/hud.gd`, `scripts/fx.gd` | HUD and crew map; smoke, fire and splashes |
| `shaders/` | Bare-metal skin with its markings, soot and oil, cabin daylight, glass, propellers, sea and coast, islands, the airfield's ground and corrugated iron, cumulus, storm, rain, smoke, stars, the moon, lamps and tracers |
| `tools/` | Walk, crew figure, cabin item, flight, airfield, storm, cloud, sea, finish, mission, gamepad, navigation, star sight, radio, cockpit, co-op, instrument and rendering checks, flight tests past the islands, at Sable, through a bank's shadow and past the crew at work, model viewer, gun and propeller probe, gear and control-surface check. `clouds.py` builds the cloud tile and `stars.py` the star catalogue |
| `tools/blender/` | Builds the aircraft from the original model, its guns, cabin and textures, and the crew |

`scripts/bomber_model.gd` is the earlier placeholder B-29 and is no longer used.

[AGENTS.md](AGENTS.md) is the handoff: next steps, the rules that hold everywhere, and where the
notes for each folder and [the project's status](docs/dev/status.md) are.

## Known limits and next steps

- On the integrated GPU tested here, only the Low setting keeps the median time of
  [the fixed views](#what-the-finish-costs) under the 16.7 ms that 60 frames a second allows, all but
  the one inside the storm, which is right at it, and none does in motion through cloud, or in a
  turn under it.
- The [cumulus](docs/sky.md#not-there-yet) is smooth and dry: no bumps, rain or icing in a bank.
- [The sea](docs/sea.md#not-there-yet) has no swell, and its waves don't rise and fall or move
  anything.
- The markings are sharp, but the rest of the outside is still the original model's sheet, at about
  40 pixels a metre, and it shows [no wear](docs/finish.md#not-there-yet).
- The crew have [two faces](docs/crew.md#not-there-yet) between them, one with each jacket, and seats nobody
  has taken are empty.
- The cabin's loose equipment can't be picked up yet, and the bomb bay is
  [shorter than a real one](docs/interior.md#what-isnt-right).
- Internet play needs port forwarding. A relay or Steam networking would remove that.
- Fighter AI and the damage model are basic.
- One airfield, one map and one mission, with the dinghy in the same place every time.
- [Sable](docs/sable.md#not-there-yet) has no dispersal pans or bomb store, its hangars don't open,
  and nothing on the field moves.
- One throttle moves all four engines, and the new ground controls have keys but no switches to click.
- The [navigator's](docs/navigator.md#whats-real-and-what-isnt) log doesn't allow for turns, and he has no sun sights by
  day.
- The [radio](docs/radio.md) operator can send one long dash for direction finders on a mission,
  but can't send words yet.
- A packaged build, so people can play without installing Godot.

## Credits

The aircraft is based on ["Boeing B-17 Flying Fortress"](https://sketchfab.com/3d-models/boeing-b-17-flying-fortress-927f07f6ddcf470ab0387ce5829024d5)
by [helijah](https://sketchfab.com/helijah), licensed under
[CC BY 4.0](http://creativecommons.org/licenses/by/4.0/). The body under the crew's clothes is
[MakeHuman's](http://www.makehumancommunity.org), released under CC0. See [CREDITS.md](CREDITS.md).
