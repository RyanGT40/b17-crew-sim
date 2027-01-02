# People: a clothed figure built by script and posed in code

For crew, drivers or bystanders who sit, hold things and walk. The rules for surfaces are in
`surfaces.md`.

## The body and its clothes

- **Start from a body whose licence is clear.** MakeHuman's base mesh, skeleton, weights and skin
  photographs are CC0. Keep the files you used beside the builder with a note of where each came from,
  put a `.gdignore` in that folder, and delete the ones nothing reads.
- **Dress him from dated photographs of the right unit,** and use museum pieces for colour and
  close-ups. Photographs under copyright are for looking at: keep them out of the repository.
- **Take from a veteran's account only what he was asked.** "Could you wear your parachute in there?" "I
  don't think so" is about the pack, not the harness it clips to. Look for a second account before
  modelling the gap.
- **Cloth simulation makes the folds.** Cache each result by a hash of its inputs, so that a rebuild
  takes seconds and gives the same bytes.
  - Hold a point fully or not at all. Partly pinned points explode.
  - Smooth cloth with slack in it squeezes up instead of folding. Start it with small ripples.
  - In Blender 5.3 a new shape key starts switched on. Set its value to 0 before adding the next.
- **Zero-area triangles and repeated points hang `uv.pack_islands`.** Give them a tiny area first. So do
  slivers that meet at a point: fill a cap from its outline with `tessellate_polygon`.
- **Turn sleeve and trouser ends in on themselves.** An open end shows daylight through the man.
- **Press worn creases into leather after the simulation.** Hide keeps the folds it was worn into, and cloth
  simulated from new has none. Other stiffness, slack and ripples didn't bring any. Use two sets of rings
  round the sleeve that lean opposite ways, so that they run into each other and fork. One even set looks
  like a hose.
- **Give each outfit a face of its own.** Another skin photograph on the same head is the same man. Use shape
  targets that leave the joints, the eyes and anything painted by height where they are, so that one
  skeleton does for everyone, and have a check compare the bones.

## Layers

Straps over a jacket over a body go wrong when he bends, and look right at rest. Judge them bent.

- **When deleting faces nobody can see, don't count straps, cords and zips as cover.** They shift as he
  bends and as the mesh is simplified with distance, and what was left out shows as a hole.
- **Press cloth flat under a pad and give it the pad's weights.** Otherwise its folds stand through.
- **Lay each strap over the ones before it.** Two laid on the same cloth cut through each other.
- **Have the build cast rays down on to the top of every strap,** and measure how far each sewn-on strip is
  from its cloth. A strap laid on a smoothed surface cuts through the corners of pockets, and a zip smoothed
  too much bridges the waist. Neither shows from the front.
- **When he gets a second outfit, look again at everything the first one hid.** A fur collar had covered the
  blunt ends of a life vest's yoke.
- **Draw a thin outer layer a few millimetres nearer the eye** in the vertex shader. It settles what is
  left without lifting the strap where it can be seen from the side.
- **Run straps on past the buckle they meet at,** or a gap opens between their ends.

## Posing

- **Give a pose as places: hips, eye, where he looks, hands, feet.** Work out the back, arms and legs
  from those. The same solver then does sitting, standing, kneeling, crawling and walking.
- **Take the hands from the gun or wheel as it's drawn that frame,** never from the aim that was asked
  for. The mount lags the aim, and the hands come off the grips.
- **Lean the whole back before bending the neck.** A neck that does it all looks broken.
- **Solve in your own code rather than in engine nodes** if a check without a display has to read the
  result in the same frame.
- **Planted feet stay where they are in the world** until the next step. Work out a swinging foot from
  its own last and next place, not from the planted one's.
- **Create the player's own figure only for views from outside,** and keep hold of it. Hide any other
  figure while the camera is inside it.
- **Choose each player's outfit from his id.** Every machine then agrees with nothing sent, and he keeps it
  when he changes places.

## Checks worth having

- At every station, over the full travel of its gun or wheel: hands on the grips, eye behind the sight,
  a seat under the hips, and no joint through the skin, the floor or a neighbour.
- **Feel for real geometry at each hand.** Distance to a grip point passes when the point itself is in
  mid-air. Cast rays all round the palm and count the sides with a surface a finger's breadth away.
- Probe around a joint in many directions. One ray can leave through a window.
- Look at him kneeling and crawling, and from behind. The soles of his boots show only then.
- Check what the guide says he's doing against a close picture. A hand "on the key" was 5 cm past it, and
  one "with a pencil" was empty.
- In a networked game, have the other machine watch the figure it draws: hands, speed between frames,
  and how low it gets in a crawlway.
- Break it on purpose: lean him out, slide his feet, move a hand 3 cm, leave off the mask.

## What it costs

- Time a walk past the men, hiding them for alternate stretches of the same run. Separate runs differ
  by more than the men cost.
- With an expensive surface shader, the cost is the number of small triangles on screen: each pixel is
  shaded several times over. Asking for the coarser mesh sooner (`lod_bias` in Godot) gave back a quarter
  to a third at close range for the same picture. Leaving out back faces and shadows gave back next to
  nothing. Measure the setting before building on a guess about it.
