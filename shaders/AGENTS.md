# Shaders

Notes for the shaders in this folder. Several of them repeat a table or a sum from a script, and
those pairs are listed here. `tools/pairs_check.gd` compares each one that says so, and fails when
one side changes alone. The scripts' notes are in [scripts/AGENTS.md](../scripts/AGENTS.md).

## Everywhere

- **Materials are swapped by name.** `finish.gd` replaces the imported materials with the shaders
  in `shaders/`. The tables in `cabin.gdshaderinc` (hull cross-sections, windows, compartments)
  are measured from this hull, so another one needs new ones.
- **Global shader uniforms are declared in `project.godot`** (`cloud_origin`, `cloud_deck`,
  `cloud_gap`, `solar`, `wing_beam`, `cabin_light`, `sea_wind` and the storm's). A new one has to go
  there too. `pairs_check.gd` fails on one that isn't declared there, or is declared with another type.
- **Graphics settings may change sampling only.** Whatever decides what someone can see goes through
  `in_sight()` in `main.gd`, which reads the weather on the CPU. `cloud_view_check.gd` hides a target
  behind a bank on all four settings, and `coop_check.gd` checks that a late guest has the host's
  clouds. The sea is drawn the same on every setting, because spotting the dye or the coast must not
  depend on it.
- **Read a shader's constant tables with a number written in the code.** `cabin.gdshaderinc` writes
  out each window (`OPENING(12); OPENING(13);`). The same table read in a loop cost integrated
  graphics 2 to 3 ms a frame, for the same picture.
- **White blobs in the picture** come from single invalid pixels that the glow spreads. They
  start where a very thin triangle leaves a shader nothing valid to interpolate, so new
  shaders need the same guard as the cabin and airframe ones.
- **`PROJECTION_MATRIX[1][1]` can be negative.** Take `abs()` of it for sizes on screen, as the lamp
  and rain shaders do.
- **Render priority decides what cloud can hide.** The cloud pass is transparent, at -80. Transparent
  things below that, such as the lamps at -90, draw first, so cloud in front of them covers them.
  Anything at the default 0, such as smoke, tracers and rain, draws over the cloud and has to fade
  itself, as `puff.gdshader` does.

## Sky and cloud

- **The cumulus is read from the same bytes twice:** `density()` in `cumulus.gd` for the weather, and
  `clearance()` and `bank_density()` in `banks.gdshaderinc` for drawing. Both count bytes from 124 to
  145 as cloud, and both fade the banks out between 1,500 m ahead of the front's edge and 200 m
  behind it. Change one and the other has to follow, or the crew sees cloud where the game says the
  air is clear. `cloud_origin` is the eye's place in the moving air, already wrapped to the tile.
  `pairs_check.gd` compares the bytes, the fade, the tile's size and how `tools/clouds.py` packs it.
- **A flight has the banks or a solid layer, not both.** The layer (`deck` in `flights.gd`) is a sum rather
  than a texture: `layer()` in `weather.gd` for what it hides, and `deck_clearance()` in `banks.gdshaderinc`
  to draw it. `pairs_check.gd` compares the two, and checks that the heights where each stops looking are
  beyond the lumps. The finer lumps change with height. Without that, the wall of the gap hangs like a curtain.
- **The front is described in `weather.gd` and `storm.gdshaderinc`.** Its cloud base is repeated in
  `storm_sky.gdshader` (`CEILING` and `SCUD`) and in `ceiling_density()` in `banks.gdshaderinc`.
  `pairs_check.gd` compares the cloud base in all three.
- **Setting any uniform of `storm_sky.gdshader` has Godot redo the sky's reflections,** and so does
  reading `LIGHT0` in it. Three times a second cost 3 ms on integrated graphics, so `storm.gd` sets
  `daylight` every 1.5 s and the rest at the start of a flight.
- **The cloud pass and the smoke (`puff.gdshader`) have `fog_disabled`,** so they fade themselves by
  the storm's murk and low cloud (`storm_murk()`, `storm_clear()`). The march starts where banks can
  be, in front of the front's edge. Marching the rest cost integrated graphics about 5.5 ms in the
  storm on Low.

## Sea, coast and Sable

- **The sea shader works out from the camera where each pixel meets the ground.** Positions
  interpolated over so large a sheet are up to half a metre out, and the runway shook. Marks on the
  ground are averaged over the pixel (`band()` and `marks()`), or they shimmer.
- **The sea shows the flight's surface wind.** `_sea()` in `views.gd` sets the global `sea_wind` from
  `weather.calm`, or the front's `ahead` and `astern`, so every machine draws the same sea. It also
  sets `wave_offset`, where the floating origin lies in each wind's frame, wrapped to `WAVE_WRAP`
  (2 km). Every wave and foam pattern in `ocean.gdshader` has to divide 2 km, or the sea jumps when
  the offset wraps.
- **The whitecaps' texture is equalised** (`_foam()` in `views.gd`): its values are spread evenly, so
  foam drawn above 1 − W covers W of the sea, and `whitecap_cover()` uses Monahan and
  O'Muircheartaigh's figure as it stands. Blurring it loses the small caps first: reading them less
  sharply cut the cover in a 16 mph wind by a quarter. Sharp reads stride across the texture and
  miss the cache, so the foam is the largest part of what the sea costs in the storm.
  `sea_check.gd` measures the cover at four winds.
- **The foam lies still on the water.** Each patch of sea is at its own point in a cap's life
  (`CAP_LIFE` in `ocean.gdshader`): the cap spreads, fades, and comes back somewhere else while it has
  no size. The navigator lines the drift meter up on it, so nothing may slide it down wind. When
  something did, the meter read 4° where the drift was 6. `wind_check.gd -- sea` measures that from
  two pictures.
- **Waves and roughness share the slope.** What a pixel can show (`resolved`) is drawn as waves and
  the rest is GGX roughness, so together they spread the glitter as Cox and Munk measured.
  `WAVE_SLOPE` is the measured mean square slope of the two wave layers. Measure it again if the
  waves texture changes.
- **Surf, wet sand and weed follow the chart's height** (`island_height()` against `ISLAND_LEVEL`),
  never the picture, so they stay on the coast the chart draws. The dye is drawn round `dye_at`,
  which `dinghy.gd` sets.
- **The airfield is described twice:** `field.gd` and `airfield.gdshaderinc` (its mown area and the
  boards along the runway are in `ocean.gdshader`). Change them together. That includes the hangars'
  places and aprons, the drains and the tracks: `HANGARS`, `HANGAR_APRON`, `DRAIN`, `PIT_EVERY` and
  `TRACKS` in `field.gd` are `HANGAR_0`, `HANGAR_1`, `HANGAR_APRON`, `DRAIN`, `PIT_EVERY` and
  `field_tracks()` in the shader, and the 337 that places the hangars' aprons across is `DOORS` less
  `HANGAR_APRON.y`. `field_tracks()` draws nothing outside one box round the tracks, so a new track
  may need a bigger box. `airfield_check.gd` checks that it's all on dry land, and
  `ground_view_check.gd` that the boards line up and the paint is where `field.gd` says.
  `pairs_check.gd` compares the constants, the tracks and their box, the mown area and the boards.
- **Sable's buildings, vehicles and trees use `field.gdshader` and `cladding.gdshader`,** not standard
  materials, so that cloud shadows, the storm's darkness and the rain's veil fall on them as on the
  ground. `field_shade.gdshaderinc` repeats the sea shader's sums for those, so change both together.
  `pairs_check.gd` compares them.
  They take the cloud tile from the sea's material in `field.setup()`, after `storm.setup()` has put
  it there.
- **The hangars' iron draws its ribs only as far as a pixel can show them** (`cladding.gdshader`).
  Past that the slopes go into the roughness, as the sea's waves do, or the walls shimmer.

## The aircraft and cabin

- **The cabin shader needs `cabin_from_world`** set every frame; `views.gd` does it in `camera()`.
  Without it, light inside the hull is wrong as soon as the aircraft moves.
- **The crew wear the cabin shader,** so that they stand in its light. `proud` draws a man's harness 4 mm
  nearer your eye than it is, or his jacket shows through it as he bends. The dinghy's men wear it
  too, kilometres from the cabin, so the guard against invalid pixels has to let that distance by.
- **The engine applies `NORMAL_MAP` after `fragment()`,** so `cabin.gdshaderinc` works out the bumped
  normal itself before calling `daylight()`. Without that, rivets don't catch the light.
- **The paint and crinkle sheets keep masks in their orm maps:** red says how readily an edge wears,
  blue where bare metal shows. The interior's vertex colours hold shade in red and mark bevelled edges
  in green. `finish.gd` sets `painted` for the materials that use them.
- **Control surfaces and other loose parts find their place on the airframe through
  `cabin_from_world`** (`loose` in `airframe.gdshader`), so that the red, the markings and the stains
  follow them. A script that moves the bomber and draws at once has to set `cabin_from_world` from
  the bomber's own transform, as `shot()` in `finish_check.gd` does: the interpolated one lags a
  teleport until the next tick, and parts placed through it are painted as if they were somewhere
  else. The ailerons came out red.
- **`show_paint` in `airframe.gdshader` draws what paints each pixel, unlit.** `finish_check.gd`
  reads the markings from that rather than from lit colours, because in daylight black paint mirrors
  the sky and looks as blue as Insignia Blue.
- **The dial sheet and `instruments.gdshader` share cell numbers.** Move a gauge in one and the
  other has to follow. No check compares them.
