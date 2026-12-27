# Credits

## B-17 model

This work is based on "Boeing B-17 Flying Fortress"
(https://sketchfab.com/3d-models/boeing-b-17-flying-fortress-927f07f6ddcf470ab0387ce5829024d5)
by helijah (https://sketchfab.com/helijah), licensed under CC-BY-4.0
(http://creativecommons.org/licenses/by/4.0/).

Changes: `models/b17/b17_parts.gltf` is a modified copy, made by
`tools/blender/build_parts.py`. It separates the landing gear, ailerons, elevators and
rudder into moving parts (the elevators are cut from the tailplane along the model's own
hinge line), reduces the radial engines to a quarter of their triangles, and corrects three
dimensions to published B-17G figures: tail wheel size, horizontal tail span, and main wheel
track. At load time
the game also splits the propellers, gun mounts and turret housings into moving parts,
and makes the bare-metal skin more metallic. The original files are in `models/b17/`
(`scene.gltf`, `scene.bin`, `textures/`), unchanged, with the author's `license.txt`.

## Interior props

`models/interior/` is made for this project from simple shapes by
`tools/blender/build_interior.py`. It contains no third-party assets.
