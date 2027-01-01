# The aircraft's finish

The bomber wears the markings of B-17G 42-97385, *Shady Lady*, 3O-X of the 601st Bomb Squadron,
398th Bomb Group, as she would have looked at Nuthampstead in August 1944: the national insignia,
the group's Triangle W, the squadron's code and her letter, and the red tail and wing tips that the
1st Combat Wing painted on from July. On 8 September 1944 she came down in France with mechanical
trouble and was destroyed there.

The markings are drawn apart from the metal, so their edges stay sharp however close you come.
Soot trails back under the wing from each turbosupercharger, and oil from each engine runs back
over its nacelle.

![The tail from the left: the codes, the star, and the Triangle W, serial and letter on the red fin](finish-tail.png)

## What's on it

- **The national insignia,** a white star and bars on a blue disc with a blue border, in the
  proportions adopted in June 1943: each bar continues the top edges of the star's two side
  points for one radius, and is half a radius deep. It is on both sides of the rear fuselage, on
  top of the left wing and under the right.
- **The squadron's code and the aircraft's letter,** 3O-X, in black on both sides of the rear
  fuselage, aft of the star. The letters are 33 in tall, a letter O and not a zero.
- **The fin:** the Triangle W, a black triangle with a white W, at the top on both sides. Below
  it the serial, 297385, and the letter X, both in yellow.
- **The Triangle W on the wings,** on top of the right wing and under the left, outboard.
- **The 1st Combat Wing's red** on the fin, the rudder, the tailplanes, the elevators and the
  outer 1.6 m of each wing tip.

Sizes and places are the model's own sheet's, which already carried these markings at about 40
pixels a metre. The sheet left the rudder and the elevators bare, and had no triangle under the
left wing.

![From below: soot behind each turbo, the star under the right wing and the triangle under the left](finish-under.png)

## Soot and oil

Each engine's exhaust leaves through its turbosupercharger under the nacelle, so the soot starts
there and runs back along the underside of the wing, spreading and thinning as it goes. On top,
the four intercooler vents behind each engine blow clean air and leave no stain of their own. The
oil from the engine runs straight back over the nacelle and through the gap between the middle two
vents. How dark, how wide and how far are estimates. The 398th reached England in April 1944 and
42-97385 was lost in September, so she had months of wear, not years.

## Sun and shade

The same 30° turn is flown in sunlight and in the shadow of a bank of cumulus, and the gauges have
to stay readable in both. The cabin darkens in the shadow. When the aircraft banks, what faces the
low side of the cabin is lit with the colour of the sea or the grass below rather than the sky's,
and bare metal that faces down mirrors it. That came with [the sky](sky.md).

The gauges themselves are drawn unlit, so they read the same in sun and in shade, and the check
would catch a change that made them harder to read. Lighting them as the rest of the cabin is lit
would need panel lamps for the storm and for dusk, which the game doesn't have yet.

## Checks

```
# Every marking seen square on, drawn by what paints it: each part of the insignia, the codes, the
# fin's triangle, serial and letter, and the red. Then how sharp an edge is at 3 m, the soot and
# oil against the same skin without them, and the gauges in a turn in sun and in shade. Needs a
# display. -- --shots saves pictures to _shots/finish/
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/finish_check.gd

# Fly a 30 degree turn out of a bank's shadow into the sun with a simulated joystick, measure the
# gauges in both and take pictures round the aircraft. Times the GPU in motion and saves 8 pictures
# to _shots/finish_route/. Needs a display
godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/finish_route.gd
```

On the current build:

| Measured | Result |
|---|---|
| The step from the left fuselage star's blue border to its white bar, seen from 3 m | Under a pixel, at 330 pixels a metre. The original sheet's took 22 pixels, nearly 7 cm |
| Under each turbo, 1 m aft of it, against the same skin drawn without soot | 0.80 to 0.82 of its brightness. 1.3 m to the side, no change |
| On top of the wing behind each engine, against the same skin without oil | 0.85 to 0.92 of its brightness. 1.4 m to the side, no change |
| The gauges in the turn, as the contrast ratio of WCAG 2.1, which asks 3 to 1 of graphics | 8.7 to 1 placed in the turn and 8.6 flown in sun, 9.1 placed and 8.7 flown in shade |
| The seat cushions, the floor and the control pedestal in the cockpit view, in shade | 0.72 of their brightness in sun, as drawn on screen |

In `finish_route.gd` the flight model holds the turn to within 0.2° of 30° of bank and 4 m of its
height for the two and a half minutes it takes, with stick and rudder.

## What it costs

On the integrated graphics of a Ryzen 7 9800X3D at 1280x720, the finish changed no fixed test view
by more than 0.1 ms on Low, less than two runs of the same build differed by. On High most views
took up to 0.1 ms more, and the cockpit on the storm approach 0.2 ms more: both of its runs were
slower than both runs of the build before. The cockpit with the front ahead took 0.1 ms less.
Flying the turn under the banks in `finish_route.gd`, half the frames took no longer than 20.4 ms
on Low and 95% no longer than 21.8, against 20.3 and 21.8 before. On High they took 28.6 and 30.4,
as before. [The README](../README.md#what-the-finish-costs) has the table.

## What's real and what isn't

| In the game | Where it comes from |
|---|---|
| The aircraft, her code 3O-X and letter X, the 601st Squadron, Nuthampstead, and her loss on 8 September 1944 | The 398th Bomb Group Memorial Association's [page on 42-97385](https://www.398th.org/Images/Images_Aircraft_B-17/Aircraft/42-97385-3O-X_1944_SHADY_LADY.html), with a photograph from the Captain Joseph Wierney collection |
| Where each marking goes: the Triangle W at the top of the fin, black with a white W; the serial in yellow under it and the letter in yellow under that; the code and letter in black on both sides of the rear fuselage; the star on top of the left wing and under the right; the Triangle W on top of the right wing and under the left; the red tail and wing tips from July 1944 | The Association's [398th B-17 Identification](https://www.398th.org/Research/398th_B-17_Identification.html). It also says that the order, size and letter shape of the fuselage markings weren't standard |
| The 1st Combat Bomb Wing's red: "the empennage", from July 1944 | [USAAF unit identification aircraft markings](https://en.wikipedia.org/wiki/USAAF_unit_identification_aircraft_markings) on Wikipedia, citing Roger Freeman, *The Mighty Eighth*, pp. 285–286. The same article gives black codes and a white letter on a black symbol for natural-metal bombers |
| The insignia's proportions, adopted on 28 June 1943, and the blue border that replaced the red one from September 1943 | Robert C. Mikesh, [Bars for the Star](https://www.aahs-online.org/pubs/journals/files/193205.pdf), *AAHS Journal* |
| The paints: Insignia White, Black, Insignia Blue, Orange Yellow and Insignia Red | The Munsell notations of ANA Bulletin 157 (28 September 1943), as tabled on [theworldwars.net](http://www.theworldwars.net/resources/file.php?r=camo_usaaf): ANA 601, 8.3Y 9.17/0.6; ANA 604, 3.2PB 2.28/0.1; ANA 605, 5.7PB 2.47/1.55; ANA 614, 0.5Y 7.16/11.0; ANA 619, 5.2R 4.16/10.65. Converted to colours with the colour-science library under illuminant C |
| Oil from the engines, and none from the intercooler vents | Mike Yee, [B-17 exhaust staining on wing tops](https://imodeler.com/2023/01/b-17-exhaust-staining-on-wing-tops/), iModeler, from wartime photographs |
| Soot from the turbos under the nacelles | Where the model's turbos are, and modellers' notes on the [Finescale forum](https://forum.finescale.com/t/b-17f-exhaust-stains-top-bottom/375598) |
| De-icer boots left off | The model's leading edges are bare. No photograph found shows 42-97385's. The 447th Bomb Group's [modellers' guide](https://447bg.com/model-guide) shows aircraft of July 1944 with them and without, and says they "were frequently removed and not replaced when damaged" |

Estimates, or made up for the game:

- The lettering's shapes. The 398th's were painted by hand, and the Association says they weren't
  standard. These are block capitals of even stroke.
- How dark, wide and long the soot and oil are, and their streaks.
- The red covers the leading edges of the fin and tailplanes, as it would if the boots were off.
- The turbos keep the sheet's brown, drawn as steel browned by heat rather than as olive paint.
- The paints are new and flat. Nothing has faded, chipped or been touched up.

## Not there yet

- **No wear,** on the walkways, round the hatches or where the crew climbed in. Nothing in the
  photographs found shows it clearly enough to place, so none is drawn.
- **No de-icer boots,** and no marks where boots came off.
- The rest of the sheet is still the original at 40 pixels a metre: the panel lines, the nose art and
  the stains it already had.
- The gauges are drawn unlit, and there are no panel lamps.