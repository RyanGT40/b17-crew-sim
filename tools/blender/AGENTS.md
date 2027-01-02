# Building the model

Notes for the Blender scripts in this folder. The modelling skill in
`tools/skills/scripted-3d-models/` is how their script, render and raycast loop is meant to be
driven: load it before changing anything here. [The sources](../../docs/dev/sources.md) say what the
details are based on, and [the notes for `tools/`](../AGENTS.md) cover the Godot checks.

## Rebuilding the model

Everything the game loads for the aircraft is built with Blender 5.3 (the scripts need no
add-ons). `models/b17/b17_parts.gltf` comes from the untouched original `scene.gltf`; the guns,
cabin and textures are made from scratch. In this order, skipping what you haven't changed:

```
blender -b -P tools/blender/textures.py -- models/textures      # add names to redo only some
DECIMATE=0.25 blender -b -P tools/blender/build_parts.py -- models/b17/scene.gltf models/b17/b17_parts.gltf
blender -b -P tools/blender/build_guns.py -- models/guns/guns.gltf
blender -b -P tools/blender/build_interior.py -- models/b17/b17_parts.gltf models/interior/interior.gltf
blender -b -P tools/blender/build_crew.py -- models/crew/crew.gltf        # QUICK=1 for a rough sheet
blender -b -P tools/blender/build_crew.py -- models/crew/crew_a2.gltf a2
godot --headless --path . --import
```

| Script | Part |
|---|---|
| `kit.py` | Shared shapes, materials, texture mapping, labels and export |
| `draw.py`, `textures.py` | Drawing tools and stroke font; every added texture |
| `cabin.py` | The model's cabin shell: doorways, finishes, radio room floor height |
| `airframe.py` | The outside where guns come through, and faults in the original mesh |
| `instruments.py` | The pilots' gauges, placards and switch box. `textures.py` paints its sheet and `build_parts.py` fits it to the panel |
| `build_guns.py` | Guns, chute links, ball turret |
| `hull.py` | The cabin as the builder sees it: rays against the walls, the walking route |
| `props.py` | Equipment, compartment by compartment |
| `turret.py` | The top turret below its dome |
| `items.py` | Loose things: each kind is modelled once and hung where `props.py` says |
| `stores.py` | Painted faces for those and for small equipment. The sheet packs itself, so a new face is one new entry |
| `shade.py` | Shade in corners and wear on edges, stored in the interior's vertex colours |
| `scans/` | CC0 photographs of real surfaces, which `textures.py` works from |
| `build_crew.py` | The two crewmen, in a cloth B-10 or a leather A-2: fits everything to their bones, leaves out what nobody can see, bakes their textures |
| `crew_body.py`, `crew/` | His body, from MakeHuman's CC0 files |
| `crew_clothes.py` | His clothes, cut from a plain suit and settled by a cloth simulation |
| `crew_kit.py`, `crew_gear.py` | Each thing he wears and where it goes, with what differs between the two men in `WEARS`; the straps, cords and turned shapes they're made of |
| `crew_paint.py` | What each of those is painted like |

`build_interior.py` checks its own output and stops with a list of problems when a check fails
(`ANYWAY=1` writes the file regardless, for a look). It requires that nothing reaches more than
12 mm through the cabin wall, that every part is attached to something, that the way through
(`LANE`) stays clear of solid props, that every station can be reached and left without landing
inside something, and that the player's eye passes through nothing on the way, in either
direction. The top turret has to turn all the way round without touching anything, and every loose
item has to be seen and reached from the way through. Add new equipment to `props.py`, with
`S.solid(...)` if the player could walk into it.
`hull_profile.py` prints the hull's cross-section along the fuselage.

The parts file shares `models/b17/textures/` with the original rather than copying it. The guns
and cabin share `models/textures/`.
Other scripts in `tools/blender/`: `inspect_model.py` lists objects and materials,
`dump_pieces.py` lists every connected piece with its bounds (how the parts were found),
`render_views.py` renders previews from fixed cameras (`COLOR=RANDOM` colours each object),
and `pose_preview.py` poses the gear and surfaces before a render. Rendering works
without a GPU.

## Checked against published dimensions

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

## Things that will trip you up

- **Moving parts are found by position.** `b17_model.gd` still sorts the propellers and the
  chin and top turret housings by where they sit. The gear, flaps and control surfaces are found
  by their bounds in `tools/blender/build_parts.py`, and the script stops if any is missing.
  Another aircraft model needs new regions, gun mounts and hit volumes, plus new `STATIONS` and
  `SEGS` in `layout.gd`.
- **Gear, flap and control surface nodes** (`Gear_*`, `Ctl_*`) have their origins on their
  pivots. For flaps and control surfaces, the local X axis is the hinge. The main gear folds as a
  two-link chain (drag brace and link, meeting at `Gear_?_knee`). The same maths is in
  `pose_preview.py` and `b17_model.gd`, so change both together. No check compares them:
  `parts_check.gd` prints which way each part moves.
- **The hatch gun's mount is described twice.** `hatch_gun` in `props.py` and `hatch_mount()` in
  `b17_model.gd` both put the gun 0.24 m aft on a track that slopes 16.3° down towards the tail.
  Change them together: `pairs_check.gd` compares the lean, the ring's middle and the offset.
  Its 20° to 32° of elevation is what clears the roof, the mount and the
  view past the ammunition chute. `hatch_masked()` in `main.gd` holds fire near the fin and
  aerials.
- **The navigator's drift meter looks down the tube that `props.py` stands on the nose floor.** `AT` in
  `drift_meter.gd` repeats where that is, and `pairs_check.gd` compares them.
- **The radio compass's pointer is a node of its own,** `Nav_compass_needle`, with its origin on the spindle.
  `b17_model.gd` turns it. `stores.py` paints the control box as `compass_box.gd` draws it over the chart, and
  `pairs_check.gd` compares where the knobs are.
- **`hull.py` reads `SEGS`, `LINTELS`, `LANE`, `DUCK` and `STATIONS` out of `layout.gd`.** After
  you change any of them, rebuild the interior so the floors and checks follow. It also repeats
  the sums in `ceiling_at()` (`layout.gd`) and the eye height in `crew.gd`, so change those
  together. `pairs_check.gd` compares the eye's numbers, and the station and lintel counts that
  `hull.py` expects. `Solid_*` nodes in the interior become collision boxes in the walking proxy
  (`_build_proxy`).
- **The crewman's cloth is settled once and kept** in `b17_crew_cache` in the system's temporary folder, under
  a hash of what went into it. Without it a build takes a few minutes more, and comes out the same.
- **Triangles with no area hang Blender's island packer,** with no message. If `build_crew.py` stops at
  "islands to pack", look for a cap drawn in to a point or a repeated vertex in the last piece you added.
- **Look at a crewman's clothes bent, not only standing.** Straps and folds that lie right on a standing man
  cut through each other when he leans over a gun.
- **After a change to the crew, build both men and look at both.** They share all but the jacket, the trousers
  and the face, and a fault hidden under one man's collar shows on the other.
- **`snug()` in `crew_kit.py` stops the build** if the zip stands clear of the cloth or something comes up
  through a strap. Give `ribbon()` whatever the strap has to go over as `over`.
- **`SECOND_FACE` in `crew_body.py` may not move a joint or an eye,** because the game poses both men by one
  set of bones, nor the height of the brows and lips, which are painted on. `crew_check.gd` compares the bones.
- **Moving a bulkhead** means `AFT` in `cabin.py`, `ENDS` in `cabin.gdshaderinc`, and `SEGS`,
  `LINTELS`, `STATIONS` and the zone limits in `layout.gd`. `pairs_check.gd` fails while `ENDS`,
  `LINTELS` or a zone limit lies outside a bulkhead as `cabin.py` builds it.
- **Items are named `Item_<kind>_<place>`,** and `items.gd` sorts them by name. Their brackets are
  separate and stay behind. `REACH` is read by the interior's builder too.
- **`cut()` in `airframe.py` stops the build if any skin is left across an opening.** Long thin
  triangles used to slip through and leave spikes in the turret wells.
- **`Turret_top_frame` and `Turret_top_sight` are built facing forward** in the interior model.
  `b17_model.gd` hangs them on the turret's mounts.
- **`exterior.png` is the original sheet with its markings painted out,** region by region, in
  `exterior()` in `textures.py`. `finish.gd` uses it wherever the model asks for
  `DefaultWhite_texture.png_baseColor.png`, which stays untouched. Its import compresses it as the
  original's does, and `markings.png` is kept lossless, since its values are distances.
- **The model parks its turrets facing aft.** That is how the file is made, not a bug. The
  game turns them when it runs.
- **The tail gunner's sight sits behind an interior wall** on purpose. The model has no rear
  window, and the wall can't be seen from behind.
