# Credits

## B-17 model

This work is based on "Boeing B-17 Flying Fortress"
(https://sketchfab.com/3d-models/boeing-b-17-flying-fortress-927f07f6ddcf470ab0387ce5829024d5)
by helijah (https://sketchfab.com/helijah), licensed under CC-BY-4.0
(http://creativecommons.org/licenses/by/4.0/).

Changes: `models/b17/b17_parts.gltf` is a modified copy, made by
`tools/blender/build_parts.py` with `cabin.py` and `airframe.py`. It:

- separates the landing gear, ailerons, elevators and rudder into moving parts (the elevators
  are cut from the tailplane along the model's own hinge line)
- reduces the radial engines to a quarter of their triangles
- corrects three dimensions to published B-17G figures: tail wheel size, horizontal tail span,
  and main wheel track
- removes the guns, the ball turret, and the glass of the waist windows and radio hatch
- reworks the cabin: doorways through the bulkheads, a lower radio room floor, new finishes
- opens or closes the skin where guns come through: closed cheek windows, slots in the top
  turret and an opening below its dome, a well for the ball turret, a finished radio hatch, a
  canvas-covered tail opening
- moves the bulkheads at each end of the bomb bay 0.30 m aft, and repaints the pilots' seats and
  the control stand
- trims parts of the tailplane and wing roots that reached into the cabin, and moves the aerial
- adds an astrodome, and a well and a supporting arm for the tail wheel
- recuts the two windows over the pilots, and adds their frames, seals and curtains
- replaces the clear nose cone with a rounder one that has a flat aiming pane
- keeps the pilots' panel and mounting screws but replaces the original gauges and lenses
  with new cases, dials, placards, switches and a working gear-down lamp

At load time the game also splits the propellers and the chin and top turret housings into
moving parts, and draws the skin with its own shader, which adds metal, panel seams and rivets
to the original colours, corrects the olive paint, redraws the edge of the anti-glare panel on the
nose, and draws the markings, soot and oil. For that it reads `models/textures/exterior.png`, a
modified copy of the original sheet (`textures/DefaultWhite_texture.png_baseColor.png`) made by
`tools/blender/textures.py`: the national insignia, the codes, the fin's markings and the wing's
triangle are painted out of it, each filled from the paint or metal round it. The markings are
redrawn from `models/textures/markings.png`, which the same script draws from the sizes in
`scripts/markings.gd`. The original files are in `models/b17/` (`scene.gltf`, `scene.bin`,
`textures/`), unchanged, with the author's `license.txt`.

## Guns, cabin and added textures

`models/guns/`, `models/interior/` and `models/textures/` are made for this project by the
scripts in `tools/blender/`, apart from `exterior.png` above. The models contain no third-party
parts. The lettering is drawn stroke by stroke in code, without fonts. Published drawings, manuals
and photographs were used as reference for sizes, layout and wording; [the sources](docs/dev/sources.md),
[the interior guide](docs/interior.md) and [the guide to the finish](docs/finish.md) list them.

Most of the textures are generated from noise and simple shapes. The grain of some surfaces comes
from photographs of real materials, all released under
[CC0](https://creativecommons.org/publicdomain/zero/1.0/):

- Plywood: [Plywood](https://polyhaven.com/a/plywood) from Poly Haven
- Seat covers, duck and rubber: [Leather 026](https://ambientcg.com/view?id=Leather026),
  [Fabric 066](https://ambientcg.com/view?id=Fabric066) and
  [Rubber 004](https://ambientcg.com/view?id=Rubber004) from ambientCG
- Marks on bare metal: [Metal 055 A](https://ambientcg.com/view?id=Metal055A),
  [Fingerprints 002](https://ambientcg.com/view?id=Fingerprints002), and Scratches
  [003](https://ambientcg.com/view?id=Scratches003) and
  [005](https://ambientcg.com/view?id=Scratches005) from ambientCG

[`tools/blender/scans/`](tools/blender/scans/README.md) has the copies used.

## The crew

`models/crew/` is made for this project by `tools/blender/build_crew.py`. The body, its bones and how the
skin follows them, and the photographs of its skin, come from [MakeHuman](http://www.makehumancommunity.org),
which releases them under [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
[`tools/blender/crew/`](tools/blender/crew/README.md) has the files used and where each is from.

The clothes and equipment are cut, settled and modelled in code, and painted in code. Photographs of the
398th and 303rd Bomb Groups' crews and of museum pieces were used as reference, and no part of them is in
the model. [The guide to the crew](docs/crew.md) lists them.

## The stars

`models/stars.json` is made by `tools/stars.py` from the Yale
[Bright Star Catalogue](http://tdc-www.harvard.edu/catalogs/bsc5.html), 5th revised edition (Dorrit Hoffleit and
Wayne Warren, 1991). It has the places, brightness and colours of the catalogue's 2,887 stars down to magnitude 5.5,
turned back to April 1944. The places of the moon, the sun and two planets that night, in `scripts/almanac.gd`, are
worked out from the [US Naval Observatory's](https://aa.usno.navy.mil/data/celnav).

## The cockpit

For the cockpit, the [B-17G panel diagram and key](http://ships.bouwman.com/B17/MainPanel.html)
guided the layout. The [Pilot Training Manual for the B-17 Flying Fortress](https://archive.org/details/50-13)
describes the instruments, gear light and power settings. The dials and lettering are drawn
in `tools/blender/instruments.py`, not taken from the pictures. Their graduations, colours,
placard wording and case depths are estimates, not a record of this particular aircraft.
