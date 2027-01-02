# How it got here

1. A Three.js mockup of a B-29 crew game (not in this repository)
2. Ported to Godot 4.8. Unreal was considered, but Godot's text-based project files are
   easier to edit and review outside the editor.
3. Added co-op multiplayer
4. Added the fixed 60 Hz tick and lag compensation
5. Switched from the code-built B-29 to helijah's free B-17G model
6. Published to GitHub, with the README written as a case study
7. Blender pipeline (`tools/blender/`): the model is rebuilt into `b17_parts.gltf` with
   the gear and control surfaces as separate parts on their pivots, and lighter engines
8. Interior props generated from primitives by `tools/blender/build_interior.py`, fitted
   to the hull by raycasts. The waist deck was raised to sit on them
9. Checked against published B-17G dimensions (`tools/blender/measure.py`). Corrected the
   tail wheel (0.55 to 0.66 m), the horizontal tail span (12.83 to 13.11 m) and the main
   wheel track (6.30 to 6.44 m). Everything else measured is within 0.5% or 0.3°, except
   as noted under
   [Checked against published dimensions](../../tools/blender/AGENTS.md#checked-against-published-dimensions)
10. Realism pass: true-size guns with feed chutes, a rebuilt cabin with its own textures and
    stencils, proper openings where the guns leave the hull, and shaders for bare metal, glass
    and daylight inside the hull. [Sources](sources.md) lists what the details are based on. The tail
    guns now swing 29 degrees any way, not 32 sideways and 34 up and down, so that they
    don't cut through the skin
11. Second detail pass: the tail wheel, nose glass, astrodome and anti-glare paint, tail frames
    built as true ovals, a proper entry door, and a check that no part is left hanging in the
    air (it found 92). Links and guns seen from outside are drawn as simpler stand-ins
12. Measured the drawing cost on two graphics chips, and replaced the pilots' painted gauges
    with working ones
13. First stage of the full simulation: a new flight model, flaps, cockpit controls you click,
    walking as the only way to change station, the Norden sight, and the navigator's plan
14. Navigator stage 1 (`2b62ba4`): a working chart, watch and log at the port table. The
    crew can practise the two legs across Mercer Strait without fighters
15. Navigator tutorial, and radio operator stage 1: the receiver, the log and the hatch gun
16. Take-off and landing: ground handling, Sable airfield, practice flights, joystick and gamepad
    support, and thrust and drag refitted to the wartime chart
17. The runway no longer shakes or shimmers, every control has a label, and the first mission:
    moving weather, airfield lights, stations that answer, and a dinghy to find
18. Interior pass: the skin that ran across the inside of the top turret's dome is gone, the turret
    turns as one piece, equipment follows the parts book, loose things are separate objects, and
    surfaces start from CC0 photographs. Both bomb bay bulkheads moved 0.30 m aft to make room for
    the turret
19. The sky, the first part of the graphics plan: cumulus that drifts with the wind and hides the
    same things on every machine, a sun that follows the flight's clock, the banks' shadows on the
    sea, the islands and the aircraft, and four graphics settings
20. The sea and coast, the second part of the graphics plan: waves and whitecaps from the flight's
    surface wind, fitted to published measurements, surf, wet sand, weed and darker shallows, the
    dinghy's dye drawn out down wind, and a flight test past the islands and out to the dinghy
21. Sable at landing speed, the third part of the graphics plan: the layout held to the Class A
    standard, which moved the wind sock and the fire tender out of the way, T2 hangars with their
    doors at the ends, apron equipment, worn ground, tracks and drains, and a flight test that taxis
    past the hangars and lands in clear air and in rain
22. The aircraft's finish, the fourth part of the graphics plan: 42-97385's markings redrawn from
    the 398th's records apart from the metal, the 1st Combat Wing's red on the whole tail, soot and
    oil from wartime photographs, and a flight test that turns out of a bank's shadow into the sun
    with the gauges measured
23. The handoff split by folder: a short `AGENTS.md` at the top, notes in `scripts/`, `shaders/`,
    `tools/` and `tools/blender/`, and the status, history, sources and test history in `docs/dev/`
24. A check runner, `tools/check.py`, in place of the list of commands: groups, verdicts, time
    limits, the checks a change calls for, and a fresh copy to check
25. `tools/pairs_check.gd`, which compares the numbers and names that two files each keep a copy
    of: the airfield, the cumulus, the storm's cloud base, Sable's shading, the cockpit switches,
    the hatch gun's mount, the bulkheads, the station count, the global uniforms and the walking eye
26. `main.gd` split along its seams, from 2,264 lines to about 1,170: the cabin's tables in
    `layout.gd`, the world and camera in `views.gd`, the menus in `title.gd`, input in `inputs.gd`,
    sound in `sound.gd` and the scripted tours in `tours.gd`
27. Navigator stage 2: the drift meter, the flight computer, compass variation and an exercise in a
    wind nobody is told. The sea's foam now stays where it broke, because a grid lined up on foam that
    slid down wind read 4° where the drift was 6
28. The crew, the fifth part of the graphics plan: crewmates in the flying clothes of winter 1944 in place
    of capsules, built by script from a CC0 body, cloth that is simulated and equipment modelled from
    photographs. They hold the guns and controls as those are drawn, and walk, stoop and crawl. The men in
    the dinghy are the same figure. A flight test walks the length of the aircraft past them
29. Leather A-2 jackets on about half the crew, as most of the squadron wore that summer, on a second man
    with a face of his own. Building him showed up faults in the first: blunt ends to the life vest's yoke
    under his collar, pockets coming through the straps, and a zip that stood off his waist
30. Radio bearings, the navigator's third stage: beacons, a radio compass and lines of position, with an
    exercise above solid cloud. The set is a sum for the signal in a loop aerial, and the null, the
    wrong-way-round bearing and the error in a bank came out of it without being added. The control box in
    the nose was painted again from a drawing, with a pointer that turns
31. Star sights, the navigator's fourth and last planned stage: a night sky from the Yale catalogue, checked
    against the US Naval Observatory, a sextant whose bubble swings with the aircraft, an astrocompass, an ocean to
    be lost over and a chart of it. On the way, the lamps of the airfield stopped being cut in half by the sea
    behind them, the sun stopped showing faintly through solid cloud, and the astrodome's rim lost a ragged edge
