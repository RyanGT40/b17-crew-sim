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
   Blender preview hides shader, lighting and import faults. Take the same views before the first
   edit, so that every later picture has one to be compared with.
3. Ask an image review for concrete faults with pixel positions.
4. **Check each claim before fixing it** (next section).
5. Fix the cause in the generator, and turn it into a build check if it could come back.
6. Before committing, rebuild from the final scripts and compare hashes with the exported files. The
   same bytes prove that the export matches its source and that a late tidy-up changed nothing.
   If the repository carries a copy of this skill, bring it up to date for the same commit.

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
- **"The lettering is cut off" on a contact sheet:** open that picture by itself. Shapes cut where two
  pictures meet look like faults, so leave a gap between them.

## Reference before realism

- Find which variant or production block is being modelled, then check that a feature belongs to it.
  An illustrated parts book settles most of it: each part has a usage code for the serial numbers it
  was fitted to. Handbooks show how a thing worked, and period photographs its finish and wear.
- Scanned manuals often have no usable text layer. Render the contents and index pages as pictures,
  find the figure, then read that page at a higher resolution.
- Cross-check a drawing's own scale (length against span) before measuring from it. Take shape from
  photographs and size from published figures.
- Convert published colours from their standard; textures found with a model are often off.
- Don't state a detail from memory. If the evidence is mixed, leave the original alone and say so.
- Record sources, and list estimates separately. Give visitors a guide that says what each thing is
  based on, what was guessed, and what differs from the real one and why.
- To size something from one photograph, solve for the camera first: fit its position, direction and
  focal length to corners whose real place you know, then project the unknown outline onto the
  model's surface. A mirrored pair that comes out alike shows how good the answer is.

## Pitfalls

For textures, paint, markings, stains, wear, baked shade or a cabin's own lighting, follow
`references/surfaces.md`. For people, their clothes and how they hold things, follow
`references/figures.md`.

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
- Pick the faces a cut may touch by whether their bounding boxes overlap the region, never by face
  centres. A long thin triangle's centre lies outside, so it stays whole and becomes a spike across
  the hole. After each cut, clip what is left to the outline, add up its area, and stop the build
  unless it is zero. Then check in the engine with a grid of rays through the opening.
- Close small turned shapes such as rivets and studs, even where the open end can't be seen. On an
  open shell the builder has to guess which way the surface faces, and some come out black.
- **Wind every part consistently before deciding which way it faces.** An end cap put on back to front is
  shaded from inside the part, and comes out nearly black. Turning a whole part over by its signed
  volume can't fix that. Spread the winding from face to face across shared edges first, then turn
  over each connected part. Have a check weld the finished mesh by position and count the edges whose
  two faces run the same way along them: there should be none.
- A station or exit the builder approves can still be out of the game's reach. Run the walking check
  after moving one.
- `cut` operations with large faces leave slivers. A sliver seen edge-on hands the shader invalid
  values, and glow spreads that one pixel into a blob: guard shader inputs.
- Moving parts pass through frames only at the ends of their travel, so test the limits too. For a
  part that turns on two axes, sweep the whole grid in one-degree steps with `BVHTree.overlap`
  against the airframe, the interior and its own mount, and ray-test the operator's line of sight.
  Apply the mount's full transform, tilt included, or the sweep tests a pose the game never uses.
  If contacts remain, move the mount or cut the travel, then sweep again with the final limits.
- When the generator and the game both place the same mount, change both together, and check the
  result in the engine: each looks right alone when they disagree.
- Judge speed by running old and new versions alternately. One machine can differ by 1.6 times
  between runs. With no graphics card, times only compare versions; never quote them as frame rates.
- In scripted demo runs, print the state in force with each picture (aim, height, mode). A value
  set right after a request can be wiped when the request is granted a tick later.
- Join each lever, switch or hinged surface into its own object, with the origin on its pivot. The
  game can then turn it and pick it by that node in any attitude. Mirrored pairs have mirrored axes,
  so check on each side that the part's centre moved the right way.
- Make anything a player might one day pick up a node of its own, named by kind and place, with its
  middle at the origin and its bracket left behind. Model each kind once and share the mesh between
  copies. Have the build check that each one can be seen and reached from the walking route.
- After rebuilding one model file, run the builders that read it with a throwaway output, so their own
  checks see the new geometry. Keep that folder on the project's drive: relative texture paths can't
  cross Windows drives.
- When replacing instruments, check for separate lenses merged with the windscreen. Ray-test the dial
  centres and outer scales from the pilot's eye, then sweep rays around the rim from straight ahead:
  a shared opening between two cases can show through even if both faces look correct.
- After changing how something looks or moves, re-check scripted demos, and take every README and
  guide picture that shows it again, from the stop the handoff names. Compare old and new side by
  side before replacing one: a view that doesn't show the change stays as it is.
- A web API may answer "too busy" with status 200. Print the error field instead of treating it as
  no results.
