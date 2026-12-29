# Project handoff

Read this first if you are an AI agent, or a person, picking up this project. The
[README](README.md) explains the game to visitors. This file covers where the work stands,
what to watch out for, and what comes next.

**Last updated:** 2026-12-28. Update the status and next steps whenever you finish a piece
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
- Walking the full length of the fuselage: nose, crawlway under the pilots, flight deck, bomb
  bay catwalk, radio room, waist and tail. You duck through the doorways
- Co-op multiplayer over ENet, with prediction, interpolation and lag compensation
- The B-17G model, with spinning propellers. Its own guns were about two thirds of real size,
  so full-size .50-calibre AN/M2s replace them (`models/guns/`), fed by ammunition chutes that
  follow them as they aim. The skin is opened, slotted or closed up where each gun comes through
- A detailed cabin (`models/interior/`): frames and stringers, doorways through the bulkheads,
  textured and stencilled equipment in every compartment, and a bomb bay whose 8 bombs
  disappear as the load is dropped
- Parts the original model left out: the navigator's astrodome, the bombardier's flat aiming
  pane, and the tail wheel's arm and well. The well's housing stands in the rear waist, and the
  walkway climbs over it
- Moving landing gear and control surfaces. The gear is down at spawn and folds up over
  9 s; the ailerons, elevators and rudder follow the pilot's inputs, and so do the pilots'
  columns, wheels and throttles (`b17_model.gd`, `pose()`)

Not done, or weak:

- **Drawing cost.** The detailed aircraft is heavier to draw than `b87ecd2`. On a machine with
  no graphics card, a frame takes about 1.3 times as long from outside. Inside it takes about
  2.3 times as long in the radio room, 3.4 in the cockpit and 4 to 6 in the waist (640x360 and
  1280x720, run in turn with the old version). Nobody has measured it on a graphics card
- No packaged build or GitHub release
- No CI. The checks are the scripted runs described below, and only `walk_check.gd` decides for
  itself whether it passed
- The outer markings are low resolution: they are the original model's own sheet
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

## Next steps

Suggested order. Ryan has not committed to it, so ask before starting something large.

1. **Bring the drawing cost down**, and measure it on a real graphics card.
2. **Windows build on the Releases page**, so people can play without installing Godot.
   Needs Godot's export templates.
3. **Test multiplayer on two real computers**, first on a home network.
4. **Crew figures at unmanned stations.**
5. **Internet play without port forwarding**, through a relay or Steam networking.
6. **Sound, fighter AI and a deeper damage model** (fires, control surfaces, repairs).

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
- **UDP port 24829** forwarded, for play across the internet
- **The modelling skill** in `tools/skills/scripted-3d-models/`, which is how the Blender
  script, render and raycast loop in this repository is meant to be driven. It is kept here
  so it travels with the clone. An agent reading this file should load it before changing
  anything under `tools/blender/`. In Hermes, copy it to `~/.hermes/skills/creative/`

Work in progress is the thing most easily lost between machines: commit and push before
moving, and read this file's status and next steps on arrival.

## Running and checking it

`godot` stands for the Godot 4.8 executable. The game needs a GPU and a display. On a
machine without them you can still import the project and check that the scripts load.

```
# After a fresh clone, import the assets first
godot --headless --path . --import

# Do the scripts load? Works without a display. Look for ERROR or SCRIPT ERROR.
godot --headless --path . --quit-after 90

# Walk the whole aircraft and get in and out of every station. Works without a display, and
# exits with 1 if something is wrong
godot --headless --path . -s res://tools/walk_check.gd

# Solo tour: about 25 seconds, saves screenshots to _shots/. The README's four pictures are
# from a run with --resolution 1280x720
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
| `build_guns.py` | Guns, chute links, ball turret |
| `hull.py` | The cabin as the builder sees it: rays against the walls, the walking route |
| `props.py` | Equipment, compartment by compartment |

`build_interior.py` checks its own output and stops with a list of problems when a check fails
(`ANYWAY=1` writes the file regardless, for a look). It requires that nothing reaches more than
12 mm through the cabin wall, that every part is attached to something, that the way through
(`LANE`) stays clear of solid props, that every station can be reached and left without landing
inside something, and that the player's eye passes through nothing on the way, in either
direction. Add new equipment to `props.py`, with `S.solid(...)` if the player could walk into
it.
`hull_profile.py` prints the hull's cross-section along the fuselage.

### Sources

- **Guns:** the 1943 General Motors training manual on the AN/M2, a US government publication.
- **Ammunition boxes, chutes, placards and the radio room's ring mount:** drawings and articles
  by the Hangar Thirteen Foundation (hangarthirteen.org).
- **Equipment and finishes:** the same foundation's survey of B-17G interiors, and the Haynes
  B-17 manual.
- **Check lists on the seat armour:** the approved B-17F and G list, revised 1 March 1944.
- **The aircraft:** the model carries the markings of 42-97385, a B-17G-45-BO of the 398th Bomb
  Group. That block had open waist windows, so ours have no glass.
- **Tail wheel:** photographs of *Sentimental Journey* (HGR) and of a wreck's tail gear
  (geograph 6134228), both on Wikimedia Commons. One curved arm, on the right side.
- **Nose glass:** Hangar Thirteen on the shallower nose and triangular pane fitted from block
  G-15-BO, and the photograph `B-17G Nose in Detail` on Commons.
- **Astrodome:** Hangar Thirteen for which blocks had one. Its place and size come from the
  three-view drawing mentioned below, which is only good to a few percent, and its shape from
  photographs.
- **Olive paint:** ANA 613 as Munsell 7.0Y 3.62/1.5. The original sheet's was mustard.

Estimates rather than sourced: the chute links' 25 mm pitch and 40 mm height, one pair of
nose boxes feeding both cheek guns, and the size of the tail wheel's well. The bombs are 13 cm
shorter than real ones because the model's bomb bay is too short for them.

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
are visual. The README's pictures are its stops `11_side`, `02_cockpit`, `07_top` and
`08_left_waist_gun`. After touching `net.gd`, `combat.gd` or the stations, run the lag test too.
When it runs headless, the client logs four errors at its two screenshot steps, because there
is no picture to save. They don't matter. Results on the B-17 so far:

- Original code: 26 kills, 130 hits from 313 remote shots, and `corr=0.000`. Three more runs,
  on the machine used for the results below, gave 26 to 28 kills
- After the gear change, three runs: 23 to 27 kills, and 117 to 135 hits from 295 to 348 shots
- After the second detail pass, three runs: 23 to 25 kills, and 115 to 133 hits from 305 to 333
  shots. The last of them was on `a72f3f1`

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
- **Moving parts are found by position.** `b17_model.gd` still sorts the propellers and the
  chin and top turret housings by where they sit. The gear and control surfaces are found by their bounds
  in `tools/blender/build_parts.py`, and the script stops if any is missing. Another
  aircraft model needs new regions, gun mounts and hit volumes, plus new `STATIONS` and
  `SEGS` in `main.gd`.
- **Gear and control surface nodes** (`Gear_*`, `Ctl_*`) have their origins on their
  pivots. For control surfaces, the local X axis is the hinge. The main gear folds as a
  two-link chain (drag brace and link, meeting at `Gear_?_knee`). The same maths is in
  `pose_preview.py` and `b17_model.gd`, so change both together.
- **The bomber's state array** (`pack_state`) now ends with `gear`, at index 10.
- **`hull.py` reads `SEGS`, `LINTELS`, `LANE`, `DUCK` and `STATIONS` out of `main.gd`.** After
  you change any of them, rebuild the interior so the floors and checks follow. It also repeats
  the sums in `ceiling_at()` (`main.gd`) and the eye height in `crew.gd`, so change those
  together. `Solid_*` nodes in the interior become collision boxes in the walking proxy
  (`_build_proxy`).
- **Materials are swapped by name.** `finish.gd` replaces the imported materials with the shaders
  in `shaders/`. The tables in `cabin.gdshaderinc` (hull cross-sections, windows, compartments)
  are measured from this hull, so another one needs new ones.
- **The cabin shader needs `cabin_from_world`** set every frame; `main.gd` does it in `_camera()`.
  Without it, light inside the hull is wrong as soon as the aircraft moves.
- **Call `Model.follow(parts)` after moving a gun**, or its chute and the tail's canvas stay behind.
- **White blobs in the picture** come from single invalid pixels that the glow spreads. They
  start where a very thin triangle leaves a shader nothing valid to interpolate, so new
  shaders need the same guard as the cabin and airframe ones.
- **Clouds are flat sheets turned to the camera.** `_world()` in `main.gd` fades each one out as
  it comes near. Without that, one close by covers the whole view in white.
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
