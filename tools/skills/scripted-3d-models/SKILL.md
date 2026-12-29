---
name: scripted-3d-models
description: "Use when scripting 3D game models. Check faults by ray cast."
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
  hermes:
    tags: [blender, godot, gltf, 3d, modelling, game, shader, reference]
    related_skills: [systematic-debugging]
---

# Building game models by script

## When to Use

For work where headless Blender scripts generate or modify a model, a game engine draws it, and
you judge the result from renders.

## Loop

1. Put every change in the generator script, never in the exported file. Keep the source model
   untouched, so its licence and provenance stay clear.
2. Rebuild, let the engine import, then render fixed camera views from the engine itself. A
   Blender preview hides shader, lighting and import faults.
3. Ask an image review for concrete faults with pixel positions.
4. **Check each claim before fixing it** (next section).
5. Fix the cause in the generator, and turn it into a build check if it could come back.

## Image reviews are leads, not findings

They miss real faults and report many that aren't there: painted details read as holes, sunlight
as a gap. Fixing those wastes hours. Settle each one with a measurement:

- **"There's a hole / sliver / stray part at (x, y)":** `scripts/pixel_probe.py` casts rays from
  the same camera and names what is there. "open air" as the first hit is a real hole.
- **"It's too dark / blotchy / the wrong colour":** read the pixels, and compare mean and spread
  before and after. To find the cause, render with one shader term removed at a time.
- **"The view is blank":** render the same moment again with one suspect hidden at a time (clouds,
  fog, glass, effects). Comparing with the previous version only shows whether the fault is new,
  not what causes it. Flat sheets that turn to the camera, such as clouds and smoke, white out the
  whole view from close by: fade them with distance.
- **"A part is floating":** weld vertices, split into connected pieces, and list every piece with
  no other piece within a few millimetres. Run it on the whole model: one bad mount usually has
  many siblings.
- **"A part is missing":** check that your own view options didn't hide it.

## Reference before realism

- Find which variant or production block is being modelled, then check that a feature belongs to it.
- Cross-check a drawing's own scale (length against span) before measuring from it. Take shape from
  photographs and size from published figures.
- Convert published colours from their standard; textures found with a model are often off.
- Don't state a detail from memory. If the evidence is mixed, leave the original alone and say so.
- Record sources, and list estimates separately.
- To size something from one photograph, solve for the camera first: fit its position, direction and
  focal length to corners whose real place you know, then project the unknown outline onto the
  model's surface. A mirrored pair that comes out alike shows how good the answer is.

## Pitfalls

- When a build check stops the script, the old export stays in place and every new render shows it.
  Read the build log, or the file's time, before judging the pictures.
- To lay a part on a faceted surface, sample its heights and blur them a little. A polynomial misses
  the folds by centimetres.
- Between two skins on a slope (outer panel and lining), offset straight across the gap, not along
  the normal: the normal slides the far edge sideways and opens a slit.
- After fitting a frame or strip over an opening, walk rays outwards from its outline and list where
  each layer starts and ends. Then look straight at the frame on a fine grid: old surfaces poke
  through by a millimetre where a review sees only "a dark crease".
- Bounding a cut by planes sampled round a rounded outline can skip a straight side. Give each
  straight side its own plane, and be suspicious when the cut area changes with the sampling.
- Small parts are drawn again in every shadow pass. Turn off shadows for screws, seals and trim. If
  a frame is still slow, swap one suspect at a time in a scratch copy; it may be a shader.
- `cut` operations with large faces leave slivers. A sliver seen edge-on hands the shader invalid
  values, and glow spreads that one pixel into a blob: guard shader inputs.
- Don't interpolate texture coordinates across a seam (often the centreline). It drags a strip of
  the whole sheet over the part. Paint by position in the shader instead.
- Edges in a low-resolution sheet look ragged up close. Redraw important ones in the shader as a
  distance function, antialiased with `fwidth`.
- Moving parts pass through frames only at the ends of their travel, so test the limits too.
- Judge speed by running old and new versions alternately. One machine can differ by 1.6 times
  between runs. With no graphics card, times only compare versions; never quote them as frame rates.
- In scripted demo runs, print the state in force with each picture (aim, height, mode). A value
  set right after a request can be wiped when the request is granted a tick later.
- After changing how something looks or moves, re-check scripted demos and README screenshots.
- A web API may answer "too busy" with status 200. Print the error field instead of treating it as
  no results.
