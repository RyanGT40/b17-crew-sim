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
  distance function, antialiased with `fwidth`.
- Measure before saving on texture size or part count: the time may be going into
  one shader term.
