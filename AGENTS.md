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

Not done, or weak:

- No packaged build or GitHub release
- No automated tests or CI. The checks are the scripted runs described below.
- The interior behind the cockpit is a bare shell, and textures are low resolution
- The landing gear stays down in flight, because the model comes that way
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

## Next steps

Suggested order. Ryan has not committed to it, so ask before starting something large.

1. **Windows build on the Releases page**, so people can play without installing Godot.
   Needs Godot's export templates.
2. **Test multiplayer on two real computers**, first on a home network.
3. **Fill the empty interior** with props: radio desk, ammo boxes, oxygen bottles, seats.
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
```

After any change, run the solo tour and look at the screenshots, because most mistakes here
are visual. After touching `net.gd`, `combat.gd` or the stations, run the lag test too. On
the B-17 it last gave 26 kills, 130 hits from 313 remote shots, and `corr=0.000`.

A warning about leaked ObjectDB instances at exit is known and harmless so far.

## Things that will trip you up

- **Axes.** In aircraft space, -Z is forward, +X is right and +Y is up. The model's source
  file maps as `(x, y, z) = (by - 15.76, bz - 3.125, bx - 11.3)`.
- **Moving parts are found by position.** `b17_model.gd` sorts pieces by where they sit.
  Another aircraft model needs new regions, gun mounts and hit volumes there, plus new
  `STATIONS` and `SEGS` in `main.gd`.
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
