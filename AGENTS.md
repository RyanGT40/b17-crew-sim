# Project handoff

Read this first if you are an AI agent, or a person, picking up this project. The
[README](README.md) explains the game to visitors. This file covers what the project is, the rules
that hold everywhere, and what comes next. Each part of the code has its own notes, in an
`AGENTS.md` in its folder: see [where things are](#where-things-are).

**Last updated:** 2027-01-01. Update [the status](docs/dev/status.md) and the next steps whenever
you finish a piece of work, and put a new pitfall in the notes for its folder.

## What this is

A co-op B-17 crew game in Godot 4.8 (GDScript). Players fly the bomber, walk around inside
it in flight, and man its guns, solo or with up to six people. It is also a portfolio piece
for Ryan (RyanGT40), so the README and the code should read well to someone new to it.

Ryan wants a full simulation and puts realism first. Make the equipment easy to read and
handle, but leave the decisions to the crew. For example, the navigator's plotter measures
a course and the log works out arrival times. The player still has to identify the island.

## Where it stands

A playable prototype with one mission. [The status](docs/dev/status.md) lists what works and what
doesn't. Read it before planning work or reporting where things stand.

## Where things are

| Folder | What it holds | Notes |
|---|---|---|
| `scripts/` | The game: flight, network, stations, weather, the field, controls | [scripts/AGENTS.md](scripts/AGENTS.md) |
| `shaders/` | The skin, cabin, glass, sea, ground, clouds, storm and lamps | [shaders/AGENTS.md](shaders/AGENTS.md) |
| `tools/` | The checks, tours and flight tests, their runner `check.py`, and `clouds.py` | [tools/AGENTS.md](tools/AGENTS.md) |
| `tools/blender/` | Builds the aircraft, its guns, cabin and textures, and the crew | [tools/blender/AGENTS.md](tools/blender/AGENTS.md) |
| `models/` | What those scripts build, and the original model | |
| `docs/` | The player guides, one for each part of the game | |
| `docs/dev/` | [Status](docs/dev/status.md), [history](docs/dev/history.md), [sources](docs/dev/sources.md) and [test history](docs/dev/testing.md) | |

Hermes adds a folder's notes the first time a session reads or edits a file in it. Any other agent,
or a person, should read the notes for each folder they work in. Read [the notes for
`tools/`](tools/AGENTS.md) before running or writing checks.

## Next steps

Suggested order. Ask Ryan before starting something large.

1. **Fly the storm mission and the cloud flight by hand, and land at Sable,** alone and then with a
   crew, and adjust them. So far a scripted pilot's results have set the weather, the search and the
   static. Can a player find the runway, and the dinghy's dye, by eye? Can a navigator tell Gate
   Island and Fish Hook apart through the port window? Is the radio operator busy for long enough?
   Does a bank read as cloud at speed, and is the aircraft easy to fly on the gauges inside it? The
   drift meter can be lined up by eye. Is there time to find the wind alone and fly home by it, with
   a walk to the cockpit for every turn? With a second player aboard, do the crewmates look right at
   work and on the move?
2. **What the graphics plan left.** Its five parts are done: the sky, the sea, Sable, the aircraft's
   finish and the crew. Wear on the skin and de-icer boots wait for photographs of this aircraft that
   show them. The navigator's swivel chair isn't modelled, so he kneels. Give anything new a flight test
   the crew can fly, as the `*_route.gd` scripts in `tools/` do, and time it in motion on integrated
   graphics
3. **Navigation stage 3:** radio fixes. Beacons to tune in, a loop to turn and bearings to plot, each
   only as good as the compass it's read against. [Later stages](docs/navigator.md#later-stages) go
   on to star sights. The tutorial stops at still air, and could cover finding the wind too.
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
10. **Crew figures at unmanned stations.** `crewmates.gd` has a pose for each. What's missing is a man who
    isn't a player, and something for him to do.
11. **Internet play without port forwarding**, through a relay or Steam networking.
12. **Sound, fighter AI and a deeper damage model** (fires, control surfaces, repairs).
13. **Radio stage 2:** transmitting, position reports and radio silence. See the
    [later stages](docs/radio.md#later-stages).

The split of this handoff by folder is finished: notes by folder, the check runner, the checks on
paired files, and `main.gd` split into parts.

Open decision for Ryan: whether to buy a better aircraft model. Two were shortlisted on
CGTrader: [a detailed exterior](https://www.cgtrader.com/3d-models/aircraft/historic-aircraft/boeing-b-17-flying-fortress-ww2)
($60 when checked) and [a model with a full interior](https://www.cgtrader.com/3d-models/aircraft/historic-aircraft/inside-the-b17-all-compartments)
($10.50 when checked). Neither has been bought. Read the licence before using either one:
raw files from a paid model generally can't be put in a public repository.

## Setting up another machine

A clone carries everything you need to build and run the aircraft, including helijah's untouched
`scene.gltf`, so nothing has to be downloaded. What the clone cannot carry:

- **Godot 4.8** and **Blender 5.3** on the path, as `godot` and `blender`. Earlier Blender
  versions will not run the model scripts. The Godot checks need a GPU and a display, except where
  [the notes for `tools/`](tools/AGENTS.md) say otherwise. If Godot isn't on the path, the check
  runner takes it from the `GODOT` variable
- **Python 3**, to run the checks. NumPy and Pillow as well, only to rebuild the cloud tile with
  `tools/clouds.py`
- **UDP port 24829** forwarded, for play across the internet
- **The modelling skill** in `tools/skills/scripted-3d-models/`, which is how the Blender
  script, render and raycast loop in this repository is meant to be driven. It is kept here
  so it travels with the clone. In Hermes, copy it to `~/.hermes/skills/creative/`

Work in progress is the thing most easily lost between machines: commit and push before
moving, and read the status and next steps on arrival.

## Running and checking it

`godot` stands for the Godot 4.8 executable. The game needs a GPU and a display. On a
machine without them you can still import the project and run the checks marked "no display".

```
# After a fresh clone, import the assets first
godot --headless --path . --import

# The quick checks: no display, about five minutes
python tools/check.py

# What the files changed since the last commit call for
python tools/check.py --changed
```

`python tools/check.py --list` shows every check, and [the notes for `tools/`](tools/AGENTS.md) say
how to run the rest.

**Look for each check's verdict**, such as `NAV failures=0` or `RADIO CREW failures=0`.
Require exit 0 and no `ERROR` or `SCRIPT ERROR`. Set a timeout outside Godot. A script error
can leave the game running or, with `--quit-after`, return 0 without a verdict. The runner does
all of this, so these matter when running a check by hand.

After any change, run the solo tour and look at the screenshots, because most mistakes here
are visual.

After touching `net.gd`, `combat.gd`, `bomber.gd`, `weather.gd` or the stations, run all five
co-op checks, the landing in the storm and the lag test too: `python tools/check.py coop`, which
`--changed` picks as well.

## Rules for the whole project

- **Axes.** In aircraft space, -Z is forward, +X is right and +Y is up. The model's source
  file maps as `(x, y, z) = (by - 15.76, bz - 3.125, bx - 11.3)`.
- **Simulation goes in `_physics_process`, drawing in `_process`.** Anything placed every
  frame needs physics interpolation off. Anything teleported needs
  `reset_physics_interpolation()`.
- **Network messages are queued** and handled at the start of a tick. Don't change game
  state directly inside an RPC.
- **Positions go over the network as absolute coordinates**, because each player's floating
  origin moves separately.
- **Snapshots must stay under about 1,400 bytes**, or packets get split. With five fighters one
  is about 650.
- **Where two files keep a copy of the same numbers,** `tools/pairs_check.gd` compares them. Add
  each new pair to it rather than a rule to remember.

## Ground rules

- The aircraft model is CC BY 4.0. Keep `CREDITS.md`, the README credit and
  `models/b17/license.txt`.
- Never use models ripped from other games, and check the licence of every new asset.
- This repository is public. Keep passwords, keys and personal details out of it.
- Ask Ryan before buying anything, deleting files, or publishing a release.
- Report test results as measured. The 29 versus 6 kills comparison in the README comes from
  single runs made before the B-17 switch. The B-17 results in [the test history](docs/dev/testing.md)
  show a similar gap.
