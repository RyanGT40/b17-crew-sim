# Inside the bomber

You can walk the whole aircraft, from the bombardier's window to the tail gunner's saddle. This page
says what's in there, what it's based on, and what had to be guessed or bent to fit.

![The waist, looking forward past the guns to the ball turret](interior-waist.png)

The aircraft is 42-97385, a B-17G-45-BO. The wartime parts book gives a range of serial numbers
beside almost every part, so where it could, the cabin follows what was fitted to this one and leaves
out what wasn't.

## The top turret

![The top turret from outside, with its guns and belts under the glass](interior-turret.png)

The dome is open to the flight deck. The gunner stands on a platform, and nearly everything round him
turns with the guns: the housing overhead, two columns, six ammunition boxes, foot rests, sight,
oxygen and switches. Only the ring in the roof and the base plate on the floor stay still.

The way aft to the bomb bay goes over that platform and between the columns, as it did for the real
crew.

## Things you could pick up

Nobody can pick anything up yet. But 37 loose things are separate objects, hung in brackets that stay
behind, and each can be seen and reached from the way through the aircraft.

![A walk-around oxygen bottle and the hose that refills it, beside the navigator's table](interior-oxygen.png)

| What | Where | What it did |
|---|---|---|
| 5 first aid kits | Nose, right wall · back of the co-pilot's seat · radio room, over the transmitter · waist, ahead of the ball turret · tail, right wall | Tourniquet, dressings, burn ointment, sulfa powder and tablets, and two doses of morphine |
| 10 walk-around oxygen bottles | Nose, two · flight deck, right · bomb bay, on the radio room's bulkhead · radio room, two · waist, three · tail, left | A few minutes' oxygen away from your station. A hose nearby refills each one |
| 3 carbon dioxide extinguishers | On the bulkheads behind the nose and the flight deck, and at the front of the radio room | Raise the horn and aim at the base of the fire |
| 2 carbon tetrachloride extinguishers | By the co-pilot's seat · behind the entry door | Pumped by hand. The fumes are poisonous |
| Flare pistol and its signals | Behind the pilot · on the roof above | Signals to other aircraft and to the tower |
| 2 hand cranks and 2 extensions | Radio room, by the door to the waist and along the right wall | Wind down the wheels or flaps, or work the bomb doors, when the motors fail |
| Emergency radio | Waist, right side, just behind the radio room | Yellow, waterproof and worked by a handle. It called for help from a dinghy |
| 8 parachute packs | One for each man except the two pilots | Clipped to a harness before jumping |
| Octant | Nose, on the floor by the bulkhead | Measured the height of a star. The navigator [uses one](navigator.md#find-yourself-by-the-stars) by night, but not this one |
| Box of spare rounds | Waist, left side | .50 calibre, already in links |

## What it's based on

| In the game | Where it comes from |
|---|---|
| Which turret, doors, seats, oxygen bottles, radio sets, armour and cranks this aircraft had, and where | *Illustrated Parts Breakdown for the B-17G*, AN 01-20EG-4: figures 68, 69, 79, 83, 110, 111, 130, 134 and 163, by serial number |
| The top turret below its dome | *Operation and Service Instructions* for the Sperry A-1, A-1A and A-1B turrets, AN 11-45C-5, January 1945 |
| Where the extinguishers, first aid kits, flare pistol, cranks and emergency radio were kept, and what they were for | [*Pilot Training Manual for the B-17*](https://archive.org/details/50-13), AAF Manual 50-13 |
| Wooden doors and their charts, the radio room's shelves, the fuse box, the curved guard and the hanger at the ball turret, and bare metal everywhere but the flight deck | Wartime photographs in the Hangar Thirteen Foundation's [survey of the B-17G](https://hangarthirteen.org/monograms-1-48-b-17g-plastic-vs-reality/), with its pages on [doors](https://hangarthirteen.org/interior-doors/) and [oxygen bottles](https://hangarthirteen.org/oxygen-bottles/) |
| The navigator's radio compass: one control box and a 5 inch indicator | [AN 08-30ARN7-2](https://aafradio.org/docs/ARN-7_operating.pdf) for the box's layout, which it draws for a later set with one more band, and a wartime B-17G manual ([text](https://airpages.ru/eng/mn/b17_19.shtml)) for what this set had. Where on the bulkhead they hung is a guess |
| The first aid kit's pouch and contents | [Med-Dept](https://www.med-dept.com/articles/individual-first-aid-kits/), and the training manual above |

The two technical manuals are in Hangar Thirteen's [library](https://hangarthirteen.org/library/).

## What isn't right

- **The bomb bay is too short and the radio room too long.** Hangar Thirteen's station chart puts them
  at about 2.9 m and 1.9 m. The model has 1.5 m and 3.1 m. Moving the bulkhead between them means
  planning both rooms again.
- **The dome is lower than a real one,** so the gunsight is smaller too.
- **There's no seat at the navigator's table.** The parts book doesn't list one for this aircraft, but
  Hangar Thirteen [says](https://hangarthirteen.org/posture-chairs/) the B-17G hung one from the table on a
  swivel, and that many crews took it out.
- **The guard behind the ball turret stops short on the right.** The one in the photograph goes all
  the way across, and you'd have to climb over it.
- **The tail gunner's armour** has the right three plates and hinges, but its height and position were
  chosen to clear the guns. A support strap in the same drawing is left out, because the drawing
  doesn't show clearly where it hung.
- **Small print is made up.** The headings on placards and boxes follow photographs or the manuals
  where those can be read. Lines too small to read there are ruled strokes here.
- **Colours and wear** are matched by eye.
- **The pilots' parachutes** aren't modelled.

## How it's made

Blender scripts in `tools/blender/` build everything and fit it to the hull. `items.py` has the loose
things, `turret.py` the top turret, `props.py` the rest, and `stores.py` paints their faces.

- **Surfaces** start from [photographs of real materials](../tools/blender/scans/README.md): plywood,
  duck, leather, rubber and handled metal. `textures.py` recolours them and adds rivets, mill stamps,
  scratches and dirt.
- **Shade and wear** are worked out once, in `shade.py`, and stored in the model. Corners and undersides
  are dark, and paint has rubbed off some sharp edges.
- **Daylight** comes from the windows of whichever compartment you're in, and catches rivets and dents
  in the bare metal.

The build stops if a part hangs in the air or pokes through the skin, if the turret would hit something
as it turns, or if a loose thing can't be seen and reached. `tools/items_check.gd` checks the finished
aircraft in the game, including that nothing of the hull is left inside the dome.

## Making the loose things work

`scripts/items.gd` is the place to start.

- `KINDS` has a name for the prompt, a use, and how many hands each thing takes.
- `parts.items` on the bomber lists every item, with its node and where it belongs. The order is the
  same on every machine, so a number can stand for an item in a network message.
- `looked_at()` finds the one a player is looking at, within reach.

What's missing is the rest of the action: a prompt and a key, a hand to hold it in, and somewhere to
put it down. The host should decide who has what, as it does for stations.

To add another kind, model it in `items.py`, describe it in `KINDS`, and place it from `props.py`.
