# Cloud and daylight

Broken cumulus drifts over Mercer Strait in the free flights and on the storm mission. You can fly
into a bank, lose a fighter in one, and watch the banks' shadows cross the sea, the islands and your
own wings. The sun moves with the flight's clock.

![The B-17 heading into a bank of cumulus north of Sable, with the banks' shadows on the sea](sky-bank.png)

## Fly through a bank

1. Pick **Cloud flight · through the banks**, then **Fly solo**. You start at 4,760 ft, heading
   north at 235 mph. No fighters come.
2. The bank ahead has its base at about 3,250 ft and its tops at about 7,450 ft, so you fly into
   the middle of it.
3. About 35 seconds after the start you go in. The horizon goes, then the wing tips. Inside you can
   see about 300 ft.
4. Hold the heading and height on the panel: the artificial horizon, the direction indicator and the
   altimeter. You come out on the north side about ten seconds later.

![Inside the bank, flying on the gauges](sky-inside.png)

The free flights, from the runway and in cruise, have the same clouds. The cruise start, at
7,900 ft, is in a higher, thinner layer. The training flights have a clear sky.

**Navigation practice · radio bearings** has a solid layer instead, from about 2,100 ft up to 4,900. It hides
the sea everywhere but over Sable, where there's a gap about 3 miles across.
[The navigator's guide](navigator.md#find-yourself-by-radio) says how to find it.

## What the cloud hides

Every player sees the same clouds, whatever their graphics setting. They come from one tile,
`models/cumulus.png`, which the wind carries along: in the free flights at 11 mph east and 4½ mph
north. On the storm mission they drift with the wind ahead of the front.

The host decides what the cloud hides from that tile and the flight's clock alone, without a
graphics card (`transmission()` in `scripts/weather.gd`):

- A fighter in or behind a bank has no marker on your screen, and the HUD gives no range to it.
- Fighters don't fire at a bomber they can't see. The call “Fighters inbound” waits until one is in
  sight.
- The men in the dinghy fire a flare only when they can see the bomber.

Something counts as hidden once the cloud has taken away 85% of its contrast.

## Light and shadow

- The banks shade the sea and the islands along the line to the sun. When the sun is low, a
  shadow can lie a mile or more from its cloud.
- The aircraft darkens as it flies into a shadow, one wing before the other, and so does the
  daylight inside the cabin.
- The sun starts where each flight puts it and turns 15° an hour about the pole, as it would at
  about 50° N. It doesn't set: on a long flight it stays about 5° above the horizon.
- The sea fades into the colour of the sky at the horizon, so there is no line where the sea ends.

## By night

[One flight](navigator.md#find-yourself-by-the-stars) is at night, in the small hours of 13 April 1944. Its sky has
every star down to magnitude 5.5, and the moon, four-fifths full and low in the south-east. Moonlight is sunlight, so
the clouds, the sea and the aircraft are lit as they are by day and then turned down, more in the red than the blue,
as it looks to an eye that's used to the dark. Really even a full moon is some 400,000 times dimmer than the sun.

## In the storm

Behind the front's leading edge, the banks are part of its cloud. From under the front you can't
see the banks in the clear air ahead of it, because the rain and the low cloud are in the way.
Just inside the edge, where the cloud is still high, you can see out under it.

## Graphics setting

**Graphics** on the title screen switches between Low, Medium, High and Ultra. It starts on High
and is saved on your computer. For a single run, add `-- --quality=low` (or `medium`, `high` or
`ultra`) to the command line.

| Setting | Cloud drawn in steps of | Light into the cloud | Anti-aliasing | Shade in corners (SSAO) |
|---|---|---|---|---|
| Low | 48 m | three samples | none | off |
| Medium | 39 m | three samples | 2x MSAA | on |
| High | 26 m | three samples, with fine detail | 4x MSAA | on |
| Ultra | 16 m | four samples, with fine detail | 4x MSAA | on |

The setting changes how finely the clouds are drawn, not where they are or how dense. The same
check hides a target behind a bank on all four.

On the integrated graphics of a Ryzen 7 9800X3D at 1280x720, a fixed view took 13 to 16 ms on
Low, 18 to 22 on Medium, 19 to 24 on High and 19 to 25 on Ultra. Flying through the bank is
harder: 95% of frames took no longer than 21, 26, 31 and 37 ms. So every setting but Ultra holds
30 frames a second in cloud there. Just above the top of the solid layer, half the frames took longer than
22 ms on Low and 36 on High, which is under 30 a second. A Radeon RX 9070 XT at 2560x1440 needed no more than 4 ms on
High or Ultra. The README has [the full table](../README.md#what-the-clouds-cost).

## Checks

```
# Where the banks are, drift, wrap, sight lines through them, the sun and shadows, and the cloud
# flight with the real flight model. No display
godot --headless --path . -s res://tools/cloud_check.gd

# Targets near and behind a bank on every setting, smoke in cloud, the floating origin and the
# storm. Needs a display
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cloud_view_check.gd

# Fly the cloud flight and save 19 pictures to _shots/clouds/. Needs a display
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cloud_route.gd
```

`tools/clouds.py` builds `models/cumulus.png` with NumPy and Pillow. Run it from the project's
folder, and import again afterwards. Only do that to change the clouds.

## What's real and what isn't

Made up, or tuned for the game:

- The banks are generated, not taken from a weather chart. The tile is 16 miles square and repeats,
  with a gap kept clear round the departure point. About a quarter of the sky is covered.
- Most bases are between 3,000 and 4,000 ft. A higher, thinner layer has its bases between 6,400
  and 7,500 ft. No cloud goes above 10,000 ft.
- Inside cloud you see 300 ft.
- The sun's path is for a day at about 50° N, with no particular date. Each flight sets where it
  starts.
- The wind that carries the clouds doesn't change during a flight, or with height.

## Not there yet

- Flying through a bank is smooth. Real cumulus is bumpy, and wet.
- No rain from the banks, and no thunderstorms outside the front.
- Clouds aren't drawn beyond 14 miles. They fade out from 9 miles. The solid layer goes on to 37.
- The sea reflects the sky, but not the banks.
