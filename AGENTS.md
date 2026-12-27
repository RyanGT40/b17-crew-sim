# Project handoff

Read this first if you are an AI agent, or a person, picking up this project. The
[README](README.md) explains the game to visitors. This file covers where the work stands,
what to watch out for, and what comes next.

**Last updated:** 2026-12-27. Update the status and next steps whenever you finish a piece
of work.

## What this is

A co-op B-17 crew game in Godot 4.8 (GDScript). Players fly the bomber, walk around inside
it in flight, and man its guns, solo or with up to six people. It is also a portfolio piece
for Ryan (RyanGT40), so the README and the code should read well to someone new to it.

## Where it stands

Playable prototype. The host/client game has only been tested on one PC, with simulated lag.

Working:

- Flight, autopilot, engine and airframe damage, enemy fighters, guns, bombs
- Seven stations: pilot, bombardier with chin turret, top turret, ball turret, left waist,
  right waist, tail
- Walking the full length of the fuselage
- Co-op multiplayer over ENet, with prediction, interpolation and lag compensation
- The B-17G model, with spinning propellers and guns that aim
- A furnished cabin (`models/interior/`): ring frames, a waist deck, the navigator's table
  and bombsight, radio desk and sets, oxygen bottles, ammo boxes, and a bomb bay with
  catwalk, racks and 8 bombs that disappear as the load is dropped
- Moving landing gear and control surfaces. The gear is down at spawn and folds up over
  9 s; the ailerons, elevators and rudder follow the pilot's inputs (`b17_model.gd`, `pose()`)

Not done, or weak:

- No packaged build or GitHub release
- No automated tests or CI. The checks are the scripted runs described below.
- Textures are low resolution, and the interior props are plain coloured shapes with no
  textures or markings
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

## Next steps

Suggested order. Ryan has not committed to it, so ask before starting something large.

1. **Windows build on the Releases page**, so people can play without installing Godot.
   Needs Godot's export templates.
2. **Test multiplayer on two real computers**, first on a home network.
3. **Detail the interior:** textures and stencils on the props, ammo feed chutes to the
   guns, crew figures at unmanned stations.
4. **Internet play without port forwarding**, through a relay or Steam networking.
5. **Sound, fighter AI and a deeper damage model** (fires, control surfaces, repairs).

Open decision for Ryan: whether to buy a better aircraft model. Two were shortlisted on
CGTrader: [a detailed exterior](https://www.cgtrader.com/3d-models/aircraft/historic-aircraft/boeing-b-17-flying-fortress-ww2)
($60 when checked) and [a model with a full interior](https://www.cgtrader.com/3d-models/aircraft/historic-aircraft/inside-the-b17-all-compartments)
($10.50 when checked). Neither has been bought. Read the licence before using either one:
raw files from a paid model generally can't be put in a public repository.

## Running and checking it

`godot` stands for the Godot 4.8 executable. The game needs a GPU and a display. On a
machine without them you can still import the project and check that the scripts load.

```
# After a fresh clone, import the assets first
godot --headless --path . --import

# Do the scripts load? Works without a display. Look for ERROR or SCRIPT ERROR.
godot --headless --path . --quit-after 90

# Solo tour: about 25 seconds, saves screenshots to _shots/
godot --path . -- --tour

# Multiplayer with 100 ms of lag each way: two terminals, the host first
godot --path . -- --tour=laghost --lag=100
godot --path . -- --tour=lagclient --join=127.0.0.1 --lag=100

# Where did the guns and propellers end up?
godot --headless --path . -s res://tools/probe.gd

# Gear and control surfaces: prints which way each moves, saves close-ups to _shots/
godot --path . -s res://tools/parts_check.gd
```

### Rebuilding the model

The game loads `models/b17/b17_parts.gltf`, which is built from the untouched original
`scene.gltf` with Blender 5.3 (the scripts need no add-ons):

```
DECIMATE=0.25 blender -b -P tools/blender/build_parts.py -- models/b17/scene.gltf models/b17/b17_parts.gltf
blender -b -P tools/blender/build_interior.py -- models/b17/b17_parts.gltf models/interior/interior.gltf
godot --headless --path . --import
```

`build_interior.py` checks its own output and stops with a list of problems when a check
fails. It requires that no prop vertex sits outside the hull, that every corridor keeps a
0.6 m gap, that the centre aisle (`LANE`) stays clear of solid props so walking straight
down the cabin works, and that no station or exit spot is inside a prop. Add any new prop
there, through `box`/`cyl`, and wrap it in `solid(...)` if it reaches into a corridor.
`hull_profile.py` prints the hull's cross-section along the fuselage.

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

The output shares `models/b17/textures/` with the original rather than copying it.
Other scripts in `tools/blender/`: `inspect_model.py` lists objects and materials,
`dump_pieces.py` lists every connected piece with its bounds (how the parts were found),
`render_views.py` renders previews from fixed cameras (`COLOR=RANDOM` colours each object),
and `pose_preview.py` poses the gear and surfaces before a render. Rendering works
without a GPU.

After any change, run the solo tour and look at the screenshots, because most mistakes here
are visual. After touching `net.gd`, `combat.gd` or the stations, run the lag test too. On
the B-17 it last gave 26 kills, 130 hits from 313 remote shots, and `corr=0.000`.
After the gear change, three runs gave 23 to 27 kills and 117 to 135 hits from 295 to 348
shots. The original code over three runs on the same machine gave 26 to 28 kills.

In both versions the client jumps about 30 m when it takes the pilot seat (known, below).
With the new model, a second correction of about 2 m follows a second later. The cause is
in `net.gd`, `host_pilot_inputs()`: right after the seat change one pilot input arrives
late, and the host repeats the previous one. The original code does the same, but there
the late input falls while the input is still constant. The new model loads at a different
speed, which shifts it onto the tick where the scripted roll begins. A small input buffer
on the host would fix both versions.

A warning about leaked ObjectDB instances at exit is known and harmless so far.

## Things that will trip you up

- **Axes.** In aircraft space, -Z is forward, +X is right and +Y is up. The model's source
  file maps as `(x, y, z) = (by - 15.76, bz - 3.125, bx - 11.3)`.
- **Moving parts are found by position.** `b17_model.gd` still sorts the propeller and
  turret pieces by where they sit. The gear and control surfaces are found by their bounds
  in `tools/blender/build_parts.py`, and the script stops if any is missing. Another
  aircraft model needs new regions, gun mounts and hit volumes, plus new `STATIONS` and
  `SEGS` in `main.gd`.
- **Gear and control surface nodes** (`Gear_*`, `Ctl_*`) have their origins on their
  pivots. For control surfaces, the local X axis is the hinge. The main gear folds as a
  two-link chain (drag brace and link, meeting at `Gear_?_knee`). The same maths is in
  `pose_preview.py` and `b17_model.gd`, so change both together.
- **The bomber's state array** (`pack_state`) now ends with `gear`, at index 10.
- **`SEGS` in `main.gd` is read by `build_interior.py`**, and so is `STATIONS`. After you
  change either, rebuild the interior so the floor and checks follow. The waist and rear
  waist floors sit about 0.15 m above the bottom skin, on the plank deck. `Solid_*` nodes
  in the interior become collision boxes in the walking proxy (`_build_proxy`).
- **Bombs shown** = bombs left × 8 / `combat.BOMBS`, lowest first (`Model.show_bombs`).
- **The model parks its turrets facing aft.** That is how the file is made, not a bug. The
  game turns them when it runs.
- **The tail gunner's sight sits behind an interior wall** on purpose. The model has no rear
  window, and the wall can't be seen from behind.
- **Station counts are repeated.** Adding a station means extending `STATIONS`,
  `TURRET_ORDER`, `owners`, `st_aim`, `st_fire`, `_fire_t` and `ammo` in `main.gd` (several
  are set again in `start_game` and on restart), `st_lag` in `net.gd`, and the number keys.
- **Simulation goes in `_physics_process`, drawing in `_process`.** Anything placed every
  frame needs physics interpolation off. Anything teleported needs
  `reset_physics_interpolation()`.
- **Network messages are queued** and handled at the start of a tick. Don't change game
  state directly inside an RPC.
- **Positions go over the network as absolute coordinates**, because each player's floating
  origin moves separately.
- **Snapshots must stay under about 1,400 bytes**, or packets get split.
- **Taking the pilot seat as a client** makes the view jump about 30 m. Known, not fixed.
- `scripts/bomber_model.gd` is the old B-29 and is unused.

## Ground rules

- The aircraft model is CC BY 4.0. Keep `CREDITS.md`, the README credit and
  `models/b17/license.txt`.
- Never use models ripped from other games, and check the licence of every new asset.
- This repository is public. Keep passwords, keys and personal details out of it.
- Ask Ryan before buying anything, deleting files, or publishing a release.
- Report test results as measured. The 29 versus 6 kills comparison in the README comes from
  single runs made before the B-17 switch, and has not been repeated on the B-17.
