# Sable airfield

Sable is laid out as the Air Ministry's Class A bomber airfields were, and its two hangars are T2s
of the published size. The ground shows where people and vehicles have worn it, and the runway is
drained along its edges as runways were from 1941 to early 1944. The approach and the landing strip
are clear, as the standard required. Sable itself is fictional.

![Taxiing past Sable's two T2 hangars. A tractor and a train of bomb trailers stand between them](sable-taxi.png)

## What's there

- **One runway, 2,000 by 50 yards,** the least a Class A main runway could be. Along both edges runs
  a strip of porous tarmac over a French drain, with a catch pit in it every 100 ft. The strip is
  soft ground to the wheels, like the grass.
- **Two T2 hangars,** 113 ft 6 in across their ends and 239 ft 7 in long, with 25 ft of clearance
  under the doors and 29 ft to the eaves. They are clad in corrugated iron painted black. Their
  ends face the apron. Six braced leaves close each end. The leaves hang under a head that stands
  out from the end, on three tracks, and outriggers carry the tracks past the side walls, so that
  the leaves can slide clear of the opening.
- **Equipment by the hangars.** An M2 high-speed tractor with three M5 bomb trailers hitched
  behind it, each loaded with eight 500 lb bombs, stands between the hangars. Another tractor and
  a row of 55-gallon drums stand beside them. All of it is off the paving the aircraft use, and
  solid to the wheels.
- **Worn ground.** The grass is worn away along the edges of the taxiway, the apron and the
  hangars' aprons, where people and vehicles step off the paving. Tracks are worn across the grass
  from the huts and the tower to the apron, from the hangars to the huts, and out to the fire tender
  that waits beside the end of the runway. Wartime photographs from the air show both.
- **Nothing in the way.** Along the runway's length nothing stands within 600 ft of its centreline
  but the lights and the boards that mark its edges. Nothing rises through the approach funnel at
  either end. The funnel starts as wide as the 600 ft landing strip, spreads 15° out each side and
  climbs 1 ft in every 50. The wind sock stands on the left, 260 m in from the threshold, just
  outside the cleared ground. Trees grow only where they stay under the funnel.

![A T2's door end from its apron: six leaves under the head, and the outriggers' frames](sable-doors.png)

By night the field is blacked out until an aircraft is within five miles, when the runway's lights come on. Until
then it shows one red lamp on the tower, flashing **SB** in Morse. The RAF called such a beacon a pundit, and gave
each airfield two letters of its own.

The buildings, the vehicles and the trees are lit as the ground round them is. Under a bank of
cumulus they lose the sun where its shadow falls on the grass. In the storm they darken and fade
into the rain with the ground beside them.

## Landing at Sable

The runway is flat and the approach is clear, so come down the glide path the approach lights give
you: [how to land](flying.md) has the steps. From a mile and a half out in clear air the runway is a
pale stripe across the island. Over the threshold, the drain shows as a dark strip between the
concrete and the grass.

![Half a mile out on final in clear air](sable-approach.png)

## Checks

```
# The hangars, the equipment, the landing strip and funnel, the drains and the tracks, against the
# figures below. No display
godot --headless --path . -s res://tools/field_check.gd

# Taxiing past the hangars and flying low over the tracks, nothing may shimmer; up close the iron is
# ribbed; the drains, catch pits, tracks and worn ground are painted where field.gd has them. Needs a
# display. With -- --shots at the end it saves pictures of the hangars and the apron to _shots/
godot --path . --resolution 1280x720 --audio-driver Dummy -s res://tools/ground_view_check.gd

# A cold start on the apron, a slow taxi past the hangars, then landings in clear air and in the
# storm's rain. Times the GPU in motion and saves 15 pictures to _shots/sable_route/. Needs a display
godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/sable_route.gd
```

`ground_view_check.gd` compares each picture with one averaged from 16 taken a fraction of a pixel
apart. On the current build:

| View | Difference from the averaged picture | Pixels visibly rough |
|---|---:|---:|
| Taxiing past the hangars | 0.58 levels | 1.3% |
| 25 m over the tracks | 0.32 levels | 0.0% |
| Rolling down the runway, for comparison | 0.59 levels | 0.7% |

The scripted pilot in `sable_route.gd` flies with the same joystick axes and keys as a player. In
clear air it touched down at 86 mph, 1,575 ft past the threshold, and in the storm at 91 mph,
935 ft past it. Nobody has yet landed at Sable by hand.

## What it costs

On the integrated graphics of a Ryzen 7 9800X3D at 1280x720, Sable adds up to 0.3 ms on Low and
0.4 ms on High to the fixed test views that look at it, the most on the approach in fine weather.
Two views that show only a corner of the taxiway took 0.2 to 0.3 ms less, about half of it because
the lawn is no longer worked out where there is none. Taxiing past the hangars, half the frames took
no longer than 13.5 ms on Low, against 13.2 before, and 95% no longer than 17.2 ms, against 17.0.
[The README](../README.md#what-sable-costs) has the table.

## What's real and what isn't

| In the game | Where it comes from |
|---|---|
| The landing strip, the cleared ground each side, the approach funnel, the size of the runway, and the size and number of the hangars | [Class A airfield](https://en.wikipedia.org/wiki/Class_A_airfield) on Wikipedia: a 600 ft strip, cleared and levelled for another 300 ft each side; a funnel from each end, 15° outward, rising 1 in 50; two T2 hangars, 240 by 115 by 29 ft. For the strip and the runway it cites Graham Smith, *Hertfordshire & Bedfordshire Airfields in the Second World War* (1999) |
| The T2's span, length and clearance | [Challoner's T2 page](https://www.challoner.com/aviation/hangars/type-t2.html): 113 ft 6 in span, 25 ft clear height, 239 ft 7 in clear length |
| 23 bays, painted black | Devon's Historic Environment Record on the T2s at Dunkeswell, [MDV56521](https://historicengland.org.uk/listing/heritage-gateway/results/record/c39bc47e-3b72-4a06-9863-681629e456a2/MDV56521) |
| Six leaves to each end, on rails top and bottom | The [Dunsfold Airfield History Society](https://dunsfoldairfield.org/type-t2-hangars/) and [Aviation Trails](https://aviationtrails.co.uk/2018/05/20/the-development-of-britains-airfields-part-7/) |
| About 9 m to the eaves inside | The sale particulars of [hangar 4 at the former RAF Peplow](https://www.tsrsurveyors.co.uk/property/hangar-4-former-raf-peplow-airfield-eaton-upon-tern-shropshire-tf9-2bx/) |
| How the leaves hang under the head, the outriggers, the bracing and the roof's pitch | Photographs on geograph.org.uk, CC BY-SA, used for reference only: Fersfield [6551922](https://www.geograph.org.uk/photo/6551922), [4564221](https://www.geograph.org.uk/photo/4564221), Barkston Heath [6237041](https://www.geograph.org.uk/photo/6237041) and a door's bracing [4126857](https://www.geograph.org.uk/photo/4126857) |
| Corrugations 3 in apart | [Corrugated galvanised iron](https://en.wikipedia.org/wiki/Corrugated_galvanised_iron) on Wikipedia, which gives that as the usual pitch |
| Porous tarmac over a French drain along each edge of the runway, with catch pits and cast-iron gratings "at frequent intervals", from 1941 to early 1944 | *The Civil Engineer in War*, as quoted on the [Airfield Research Group's forum](https://www.airfieldresearchgroup.org.uk/forum/airfield-discussion/15939-did-all-class-a-bomber-airfields-have-runway-storm-drains) |
| Worn ground along the paving and tracks across the grass | USAAF photographs from the air of [RAF Barkston Heath](https://commons.wikimedia.org/wiki/File:RAF_Barkston_Heath_-_16_April_1944_-_Annotated.jpg) in April 1944 and [RAF Honington](https://commons.wikimedia.org/wiki/File:RAF_Honington_-_25_January_1944_Airphoto.jpg) on 25 January 1944, on Wikimedia Commons |
| The M5 bomb trailer, 17 ft 6 in by 7 ft 4 in and 3 ft 11.5 in high, towed in trains | The War Department's [TM 9-760](https://commons.wikimedia.org/wiki/File:TM_9-760_Bomb_Trailer_M5,_1942_(IA_TM9-760).pdf) (1942) |
| The M2 high-speed tractor, 166 by 70 in and 68 in high | [M2 high-speed tractor](https://en.wikipedia.org/wiki/M2_high-speed_tractor) on Wikipedia |
| Drums 23 in across and 34.5 in high | [Drum (container)](https://en.wikipedia.org/wiki/Drum_(container)) on Wikipedia: the usual outside size of a 55-gallon drum |

Estimates, or made up for the game:

- The drain's width (6 ft) and the spacing of its catch pits (100 ft). No source gave either.
- The corrugations' depth, ¾ in, is that of a modern sheet of the same pitch.
- The roof's pitch (13°), the depth of the head over the doors (1.25 m) and how far the leaves
  stand behind it (0.35 to 0.95 m) are read off photographs. The outriggers reach one leaf's width
  past the walls.
- Where the tracks run, how wide the worn ground is, and the colours of soil and turf.
- The taxiway is 75 ft wide, wider than a Class A perimeter track's 50 ft.
- The watch office, the huts and the trucks are plain shapes, not any particular pattern.

## Not there yet

- The hangars are closed, and nothing is in them. Their doors don't open.
- Nothing on the field moves. The tracks are painted where vehicles would go, not made by them.
- No dispersal pans, bomb store or technical site, and only the one runway.
- The grass doesn't get wet or muddy in the rain, and the drains carry no water.
