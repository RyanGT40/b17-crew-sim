# Textures, wear and shading

For giving a generated model surfaces that hold up close to. Judge each change in the engine, from the
same fixed views as before it.

## Grain

1. **Start from CC0 scans** (Poly Haven, ambientCG) for wood, cloth, leather, rubber and handled metal.
   Keep generating lettering, rivets and seams, which need exact places. Check the licence on each
   source page. Keep reduced copies beside the generator with a README of links and a `.gdignore`, so
   that the engine doesn't import them, and credit them even where the licence doesn't ask for it.
2. **Even the scan out.** Divide it by a wide blur of itself before tinting, and use less contrast than
   seems right, or plywood reads as laminate.
3. **Check what one repeat covers** against the real material. Grain drawn too large makes a room look
   like a model of one.
4. Keep broad changes of tone on flat metal and paint very faint. Blotches read as concrete, not age.

## Shade and wear

- Work out corner shade and edge wear once, when the model is built, and store them in vertex colours:
  about 30 rays per corner, after cutting big floors into 6 cm squares so that they have somewhere to
  keep it.
- Shade things that move or can be taken away by themselves. Otherwise a bracket's shadow goes with them.
- Count a face as a worn bevel only beside one at least three times as wide, or thin tubes come out bare
  all over. Keep wear sparse: it looks chewed long before it looks used.
- Paint the shadow of a frame or rib only into sheets for walls that have one. Plain walls need their own
  version, or dark ovals appear with nothing there to cast them.

## Shaders and lamps

- In Godot, `NORMAL_MAP` takes effect after `fragment()`. A shader that works out its own light there
  must bend the normal by hand from the same sample, or rivets and grain never catch it.
- **Give bare metal something to mirror.** Indoors that is a dark floor, a pale roof and the frames.
  Without it the metal looks like grey paint, and with the sky's reflection it looks blue. Leave the
  frames out on flat walls, where they show as ripples.
- Lower `light_specular` on small shaded lamps. The engine treats them as bare points, which glare on
  paint.
- Don't interpolate texture coordinates across a seam (often the centreline). It drags a strip of
  the whole sheet over the part. Paint by position in the shader instead.
- Edges in a low-resolution sheet look ragged up close. Redraw important ones in the shader as a
  distance function, antialiased with `fwidth`. For markings and lettering, use a distance-field
  atlas (next section).
- Measure before saving on texture size or part count: the time may be going into
  one shader term.

## Markings and stains

- **Measure where the model's own sheet puts each marking before redrawing it.** In Blender, map every
  texel of the sheet to a point and normal on the model through its UV triangles (barycentric), save
  the arrays, and read each mark's extent, centre and letter heights off them in metres. Use only the
  materials that map that sheet: one whose UVs spread over the whole sheet puts marks where none are.
- **Check each marking's adoption date against the aircraft's service dates,** and each photograph's
  date against both. A photograph from before a change of scheme shows the old one.
- **Draw markings from distance fields laid flat on the skin,** not as pixels in the colour sheet.
  Keep an atlas with one paint to a channel, 0.5 at the paint's edge and a few texels kept either side.
  Place each design by a point, its right and up directions, units to a metre and a depth window,
  and test that the surface faces out. The edge is then as sharp as the pixel at any distance.
- **Take `dFdx`/`dFdy` of the position before any branch,** project them into the design's plane and
  sample with `textureGrad`: derivatives inside a branch that differs between neighbouring pixels are
  undefined. Turn the field into cover with `clamp(0.5 + (f - 0.5) * 2 * spread / texels_per_pixel)`.
- **Keep the table of designs in one file,** as plain literals in the game script. The Blender
  generator reads it with `ast.literal_eval` after stripping `#` comments, and the check reads it
  too, so the atlas, the shader and the test can't disagree.
- **Paint the old markings out of a copy of the sheet,** never the original. Mask each by its colours
  inside a box drawn round it, grow the mask two pixels for its soft edge, and fill ring by ring from
  the mean of the known neighbours. Then relax only the filled pixels towards the mean of their four
  neighbours for a few hundred steps, or the fill streaks along the diagonals. A patch on a painted
  fin then fills with the fin's colour and one on bare wing with metal.
- Keep a distance-field atlas lossless, with mipmaps, even where its neighbours are compressed:
  compression moves the edges it encodes. Give a repainted copy of a sheet the original's import
  settings.
- **Parts split off the hull keep their own axes.** Anything painted by airframe position (a marking,
  a coloured tail, a stain) must map their vertices back into the airframe's frame through a global
  inverse transform, or the moving surfaces come out bare or painted in the wrong place.
- **Put stains where the mechanism puts them:** exhaust from the real outlet, oil along the path the
  airflow gives it, nothing from vents that carry clean air. Streak them along the flow, fade the
  streaks to their mean once a pixel spans them, and give the shader a uniform that leaves them off,
  for comparison.
- **Period paints:** convert the standard's Munsell notations (ANA Bulletin 157 for US aircraft from
  September 1943) with the `colour-science` package: `munsell_colour_to_xyY`, then XYZ under
  illuminant C, adapted to D65, then linear sRGB. Keep the notation beside each constant.
