# B-17 Crew Sim

A co-op bomber crew game built in Godot 4.8. Fly a B-17 Flying Fortress, get out of the
seat and walk through the aircraft while it's in the air, and man any of its guns. Play
solo, or share one bomber with up to six players.

![The B-17 in flight, seen from the chase camera](docs/chase.png)

| Cockpit | Top turret | Waist gun |
|---|---|---|
| ![View from the pilot's seat](docs/cockpit.png) | ![Aiming from the top turret](docs/top-turret.png) | ![Firing from the left waist gun](docs/waist-gun.png) |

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
- **Daylight inside a closed hull.** Left alone, the engine lights an enclosed cabin with the
  whole sky, which turned the bare aluminium blue. The cabin's shader works out what reaches
  each point through the windows of its own compartment.
- **Retracting gear.** A Blender script rebuilds the model with the landing gear and
  control surfaces as separate parts on their real pivots. The elevators are cut from the
  tailplane along the model's own hinge line. The main gear swings forward into the
  nacelles while its drag brace folds at the knee, solved as a two-link chain, leaving part
  of the wheel exposed as on the real aircraft.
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

## Controls

| Where | Keys |
|---|---|
| Pilot | W/S pitch · A/D bank · Q/E rudder · R/F throttle · V cockpit/chase · drag to look · X leave seat |
| On foot | WASD walk · mouse look (click to capture, Esc releases) · E take station |
| Gunner | Mouse aim · click or Space fire · right-click zoom · arrows fine-aim · X leave · B drop bomb (bombardier) |
| Anywhere | 1–7 jump to a station · M sound |

The seven stations are the pilot, the bombardier (chin turret and bombs), the top turret,
the ball turret, the left and right waist guns, and the tail guns.

## Testing

The game can play itself through scripted runs. In these commands, `godot` stands for your
Godot 4.8 executable. Open the project in the editor once first, so the model is imported.

```
# Walk the length of the aircraft and use every station (needs no display)
godot --headless --path . -s res://tools/walk_check.gd

# Solo: visit the stations and save screenshots to _shots/
godot --path . -- --tour

# Lag test: run these in two terminals, the host first
godot --path . -- --tour=laghost --lag=100
godot --path . -- --tour=lagclient --join=127.0.0.1 --lag=100
```

`--lag=100` delays messages by 100 ms each way. Add `--norewind` to the host to compare
without lag compensation. The host logs `remote_hits=hits/shots`, and the client logs
`corr=`, the size of its prediction corrections in metres.

## Code

| File | What it does |
|---|---|
| `scripts/main.gd` | World, camera, input, stations, crew avatars, game flow, scripted tests |
| `scripts/net.gd` | Hosting, joining, prediction, lag compensation and every network message |
| `scripts/bomber.gd` | Flight model, autopilot, turret aiming, damage |
| `scripts/b17_model.gd` | Loads the B-17, separates its moving parts, guns and chutes, hit volumes |
| `scripts/finish.gd` | Gives the aircraft its shaders |
| `scripts/crew.gd` | Walking inside the aircraft |
| `scripts/combat.gd` | Fighters, bullets, tracers, bombs |
| `scripts/hud.gd`, `scripts/fx.gd` | HUD and crew map; smoke, fire and splashes |
| `shaders/` | Bare-metal skin, cabin daylight, glass, propellers, ocean, islands and tracers |
| `tools/` | Walk check, model viewer, gun and propeller probe, gear and control-surface check |
| `tools/blender/` | Builds the aircraft from the original model, and its guns, cabin and textures |

`scripts/bomber_model.gd` is the earlier placeholder B-29 and is no longer used.

[AGENTS.md](AGENTS.md) records the project's current status, pitfalls and next steps.

## Known limits and next steps

- The detailed aircraft is heavier to draw than before, and has not yet been measured on a
  graphics card. Bringing that down is the current work.
- The markings on the outside are low resolution.
- Internet play needs port forwarding. A relay or Steam networking would remove that.
- Fighter AI and the damage model are basic.
- A packaged build, so people can play without installing Godot.

## Credits

The aircraft is based on ["Boeing B-17 Flying Fortress"](https://sketchfab.com/3d-models/boeing-b-17-flying-fortress-927f07f6ddcf470ab0387ce5829024d5)
by [helijah](https://sketchfab.com/helijah), licensed under
[CC BY 4.0](http://creativecommons.org/licenses/by/4.0/). See [CREDITS.md](CREDITS.md).
