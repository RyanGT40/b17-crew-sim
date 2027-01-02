# Checks, tours and flight tests

Notes for the Godot scripts in this folder and the runner, `check.py`, that runs them. Import
first, as [the handoff](../AGENTS.md#running-and-checking-it) says. The Blender scripts have their
own notes in [blender/AGENTS.md](blender/AGENTS.md), and [the test history](../docs/dev/testing.md)
keeps past results to compare against.

## Running them

`python tools/check.py` runs the checks and says which passed. It needs Python 3 and nothing else,
and finds Godot from `--godot`, then the `GODOT` variable, then `godot` on the path.

```
python tools/check.py                 # the quick group
python tools/check.py display coop    # groups, or single checks by name, in any mix
python tools/check.py all             # every group but the tools
python tools/check.py --changed       # what the files changed since HEAD call for
python tools/check.py --copy all      # a fresh copy of the working tree, imported and checked
python tools/check.py --list          # every check, its group and what it covers
```

| Group | Needs | What's in it | Time here |
|---|---|---|---|
| `quick` | No display | The load check, the 18 single-player checks and `pairs` | 5 min |
| `display` | A GPU and a display | The checks that look at pictures, the five flight tests, the GPU timing and the solo tour | 3 min |
| `coop` | Nothing else hosting. The lag test needs a display | The five co-op checks, the landing in the storm and the lag test | 10 min |
| `tools` | Run by name only | `probe`, `parts` and `cabin_views` | |

A check passes when Godot exits with 0, prints no `ERROR` or `SCRIPT ERROR` line and prints its own
passing verdict, such as `NAV failures=0`. One that hangs is stopped at its time limit, and one that
hits a script error 5 s later. The tour passes when every stop's picture has been written again,
and the lag test when the remote gunner hits with at least 20% of shots. Each run leaves a log for
every check and `results.json` in `_checks/`.

A check script in `tools/` that isn't in the runner's table fails every run. Add each new one to
`CHECKS` in `check.py`, with its command, verdict and group.

`--changed` runs the quick group after a change in `scripts/`, the display group after one in
`shaders/`, `models/`, `main.gd`, `views.gd` or `tours.gd`, the co-op group after one in `net.gd`,
`combat.gd`, `bomber.gd`, `weather.gd`, `main.gd`, `crew.gd`, `layout.gd` or `inputs.gd`, the two
crew checks that need a display and `coop` after one in `figure.gd`, `crewmates.gd` or `layout.gd`, `pairs`
after one in `layout.gd`, a Blender script it reads, `clouds.py` or `project.godot`, and any check
whose own script changed. Run a long batch with
`--copy`: each check loads what is on disk when it starts, so an edit halfway through a run in the
working tree is tested by some checks and not others.

Checks run one at a time, and the co-op ones without `--fixed-fps`, because they host on the game's
port and pace two players in real time. Tours skip screenshots headless. With a display, `tours.gd`
hands PNG compression to a worker so it doesn't hold up the remote pilot's inputs.

## By hand

The runner doesn't take pictures where a check takes them only on request:

- `airfield_check.gd`, `pad_check.gd`, `mission_check.gd`, `navigator_check.gd`, `wind_check.gd`,
  `bearing_check.gd`, `radio_check.gd`, `sim_check.gd` and `instrument_check.gd` save pictures when
  run without `--headless`
- `finish_check.gd`, `ground_view_check.gd` and `crew_check.gd` save them with `-- --shots`, and the routes and
  `sea_check.gd` take a folder after `--`. `cabin_views.gd` takes a folder first, then the names of
  the views to take
- `render_check.gd` times another graphics setting with `-- --quality=low` (or medium, high, ultra)

The lag test by hand, in two terminals, the host first. `--norewind` on the host turns lag
compensation off:

```
godot --path . -- --tour=laghost --lag=100
godot --path . -- --tour=lagclient --join=127.0.0.1 --lag=100
```

## Pictures in the README and the guides

The solo tour saves its stops to `_shots/`. Four of the README's pictures are from a run with
`--resolution 1280x720`: its stops `11_side`, `02_cockpit`, `07_top` and
`08_left_waist_gun`. The fifth is the storm guide's `storm-approach.png`, which is
`mission_final_3` from `mission_check.gd` at 1280x720. That guide's `storm-radio.png` is
`mission_static` from the same run. The sixth is the crew guide's `crew-waist.png`. That and
`crew-navigator.png` are `left_waist_outside_a2` and `navigator` from `crew_check.gd -- --shots`, which
takes each view in both jackets. `crew-jackets.png` is `03_waist` from `crew_route.gd`.
The navigator guide uses `nav_plotter` and `nav_landfall` from
`navigator_check.gd`, and `wind_eyepiece_301` and `wind_computer` from `wind_check.gd`. Its
`radio-compass.png`, `radio-fix.png` and `radio-gap.png` are `bearing_set`, `bearing_cross_10` and
`bearing_sable` from `bearing_check.gd` at 1280x720. The radio guide uses `radio_desk` and
`radio_hatch` from `radio_check.gd`.
The flying guide's `lined-up.png` is `field_chase_ground` from
`airfield_check.gd`, and its `gamepad.png` is `pad_air` from `pad_check.gd`. The interior guide uses
`waist_fwd`, `dome_out` and `oxygen` from `cabin_views.gd`. The sky guide's `sky-bank.png` and
`sky-inside.png` are `03_towards` and `05_inside` from `cloud_route.gd`. The sea guide's
`sea-shore.png` and `sea-dye.png` are `shore_windward` and `dye_above` from `sea_check.gd`. The Sable
guide's `sable-taxi.png` and `sable-approach.png` are `04_taxi_chase` and `06_clear_half` from
`sable_route.gd`, and its `sable-doors.png` is `ground_doors` from `ground_view_check.gd -- --shots`.
The finish guide's `finish-tail.png` and `finish-under.png` are `red_tail_left` and `under_wing` from
`finish_check.gd -- --shots`.

## Things that will trip you up

- **Cast long rays at small faces.** Godot takes a ray of a few centimetres against a triangle of a few
  millimetres for parallel, and misses. `feel()` in `crew_check.gd` casts 5 m and compares distances.
- **`crew_route.gd` hides the men for every other 20 ticks of one walk.** Two runs of the same build differ
  by more than the men cost.
- **When a number has to be kept in two files, add the pair to `pairs_check.gd`.** Read a script's
  side from its constants, and a shader's or Python's by a line that names what it compares, so a
  rewritten line fails loudly. Then change one side alone in a copy and see the check fail.
- **Checks don't read or save joystick or graphics settings.** `sticks.gd` skips `user://sticks.cfg`
  when Godot runs with `-s` or `--script`, and `title.gd` skips `user://graphics.cfg` with those or a tour.
  `-- --quality=low` sets the graphics for one run.
- **`render_check.gd` waits three ticks after moving the bomber.** Otherwise it times the view from
  the place before.
- **`_world()` draws the weather from wherever the camera is.** A script that moves the camera has to
  call it before taking a picture. After a long move, wait about 20 frames as well: the sky's
  reflections are rebuilt over several, and the sea shows the old ones meanwhile.
