# Superfortress (Godot 4.8)

B-17 crew game: fly the bomber, get up and walk the fuselage, man the guns.
Started as a port of the B-29 web mockup in `../b29-superfortress`; the aircraft is now
helijah's B-17G (CC BY 4.0, see [CREDITS.md](CREDITS.md)).

## Run

- Play: open the folder in Godot 4.8 and press F5, or run
  `D:\Tools\Godot\Godot_v4.8-stable_win64.exe --path D:\CLAUDE\superfortress-godot`
- Scripted check: `Godot_v4.8-stable_win64_console.exe --path . -- --tour`
  flies a 25-second tour of every station and saves screenshots to `_shots/`.
- Multiplayer check on one machine: start `-- --tour=host`, then within a few seconds
  `-- --tour=client --join=127.0.0.1` in a second window. Both save screenshots.
- Lag test: the same with `--tour=laghost` and `--tour=lagclient`, adding `--lag=100` to
  both (100 ms each way). The client's gunner aims itself at fighters for 35 seconds,
  then flies. Add `--norewind` to the host to compare without lag compensation. The
  host logs `remote_hits=hits/shots`; the client logs `corr=` (prediction corrections, m).

## Multiplayer

Up to seven players share one bomber. From the title card: **Fly solo**, **Host a crew**
(you start in the pilot seat), or type the host's IP and **Join a crew** (you start on
foot behind the pilots). Hosting uses UDP port 24829: on a home network join with the
host's local IP; over the internet the host has to forward that port.

- Each station holds one player. Taken stations show grey on the crew map, other
  players show as blue dots, and you see them in the aircraft with their names.
- Seven stations: pilot, bombardier with the chin turret and bombs, top turret, ball
  turret, left and right waist guns, tail guns. Each gunner fires their own guns.
- When nobody is in the pilot seat, the autopilot holds altitude.
- Anyone can take the pilot seat; their controls are sent to the host.

## Controls

| Where | Keys |
|---|---|
| Pilot | W/S pitch · A/D bank · Q/E rudder · R/F throttle · V cockpit/chase · drag to look · X leave seat |
| On foot | WASD walk · mouse look (click to capture, Esc releases) · E take station |
| Gunner | Mouse aim · click or Space fire · right-click zoom · arrows fine-aim · X leave · B bombs (nose) |
| Anywhere | 1–7 jump to a station · M sound |

## Layout

| File | What it does |
|---|---|
| `scripts/main.gd` | World, camera, input, stations, crew avatars, game flow, floating origin, tours |
| `scripts/net.gd` | Host/join (ENet) and every network message |
| `scripts/bomber.gd` | Flight model, autopilot, turret aiming, damage |
| `scripts/b17_model.gd` | Loads the B-17 and cuts out its moving parts (props, guns, turrets); hit volumes |
| `scripts/bomber_model.gd` | The old code-built B-29, no longer used |
| `models/b17/` | helijah's B-17G as downloaded (glTF), with its licence |
| `tools/model_view.tscn` | Renders a model from several angles to `_shots/` |
| `tools/probe.gd` | Prints where each gun mount and propeller ended up: `-s res://tools/probe.gd` |
| `scripts/crew.gd` | Crew member walking inside the aircraft |
| `scripts/combat.gd` | Fighters, bullets, tracers, bombs |
| `scripts/fx.gd` | Smoke, fire, sparks, splashes |
| `scripts/hud.gd` | HUD and crew map |
| `shaders/ocean.gdshader` | Ocean and islands |

## Key design choices

- **Walking inside a moving plane.** Crew members walk in an *interior proxy*: a
  stationary copy of the cabin's collision parked far below the world (`PROXY_ORIGIN`).
  Normal character physics runs there; the camera maps the crew member's local
  position onto the real aircraft. Speed, banking and turbulence never touch the
  walking physics. In multiplayer, all crew of one bomber share one proxy and only
  their local positions are sent over the network.
- **Floating origin.** The world shifts every 2 km so the bomber stays near the
  origin and 32-bit positions stay precise on long flights.
- **Fixed 60 Hz tick.** All simulation runs in `_physics_process`. Godot's physics
  interpolation draws moving nodes smoothly between ticks at any frame rate; the
  camera, ocean, clouds and tracers are placed every frame from the interpolated bomber.
  Network messages are queued and handled at the start of a tick.
- **Lag compensation**, three parts:
  - *Interpolation:* clients draw the world 100 ms behind the host's newest snapshot,
    between two snapshots, so aircraft move smoothly whatever the packet timing.
  - *Pilot prediction:* a pilot who isn't the host flies the bomber locally at once; when
    a snapshot says which input the host has reached, the client resets to that state
    and replays the inputs since. Corrections measure 0 m in normal flight.
  - *Rewind for gunners:* aim messages carry the tick the gunner was looking at; the host
    keeps one second of fighter positions and checks that gunner's bullets against where
    the fighters were. With a 200 ms round trip, the test gunner downed 29 fighters
    with rewind vs 6 without (hit rate 26% vs 7%).
- **Who decides what.** The host flies the bomber (from the pilot's input), runs the
  fighters and decides every hit and all damage. Each player moves their own crew
  member and aims their own guns, so walking and aiming feel instant under lag.
  Gunfire is not sent bullet by bullet: everyone gets each station's aim and trigger
  state and draws the same tracers; only the host's bullets count.
- **Positions go over the network as absolute coordinates**, because each player's
  floating origin moves on its own schedule.
- **Bullets are simulated, not physics bodies**, so hit checks are cheap on the host.
- **Moving parts from a static model.** The downloaded B-17 is one object split only
  by material. At load time `b17_model.gd` splits the surfaces that can hold moving
  parts into connected pieces and sorts them by position: blades go onto spinning
  hubs, turret housings and guns onto yaw and pitch pivots. Each gun's pointing
  direction and muzzles are measured from its pieces, so aim and tracers line up with
  the barrels. The walkable cabin (`SEGS` in `main.gd`) was measured by ray-casting the
  model's interior.

## Next steps

1. Joining over the internet without port forwarding (a relay or Steam networking).
2. B-17 polish: the model's interior is a plain shell aft of the cockpit (a paid model
   with a full interior would fix this), its textures are low resolution, and the
   mission text still says Pacific. Then sound design.
3. Better fighter AI and models, damage model (fires, control surfaces, crew injuries, repairs).
