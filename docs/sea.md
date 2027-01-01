# Sea and coast

The sea shows the wind at the surface. The coast is drawn where the chart and the wheels have it,
with surf where the wind drives onto it, wet sand at the waterline, and weed off the rocks. A
ditched crew's dye lies down wind of their dinghy.

![Gate Island's west coast from 800 ft, with an onshore wind of 25 mph: surf, wet sand, weed in the shallows and whitecaps](sea-shore.png)

## What the sea tells you

- **Wave crests lie across the wind**, about twice as long as they are apart. In a flat calm they
  have no direction.
- **Whitecaps come with the wind.** In a light breeze there are almost none. At 16 mph about three
  parts in a thousand of the sea is white, at 25 mph about one and a half in a hundred, and at
  34 mph about four. Each leaves a fainter patch of foam down wind of it. Above about 27 mph the
  foam is blown out in streaks along the wind.
- **The foam stays where the wave broke.** It spreads, fades and is gone in ten seconds, while the
  waves run on from under it. So the navigator's [drift meter](navigator.md#find-the-wind) can be
  lined up on it.
- **The sun's glitter spreads** as the wind roughens the water: a tight spot on a calm sea, a long
  broad path in a strong breeze.
- **Surf breaks where the wind blows onto a shore,** in lines rolling in and a wash of foam at the
  edge. A lee shore is quiet. So is a pond inside an island, which has no room for the wind to raise
  waves.

The wind the sea shows is the flight's own surface wind, the same on every machine and the same
one the aircraft drifts in. The free flights and most training flights have none, so their sea is
calm. The crosswind landing has 17 mph, and the wind and drift practice 30. On the storm mission the
wind ahead of the front is 6 mph from the west-south-west, and behind it 25 mph from a little north
of west, so the sea changes as you cross the front.

## The coast

- The waterline is drawn exactly where the chart and the wheels have it, a pixel wide from any
  height.
- Sand just above the water is wet, darker and shinier, and so are runnels and pools low on the
  beach. Marram grass grows in tufts higher up. Not every shore is a beach: in places rock comes
  down to the water.
- Shallow water over sand is green, and much darker than the beach beside it. Weed grows in dark
  beds off the rocky stretches, and hardly at all off the beaches.

## The dinghy's dye

The men in the dinghy have put green dye in the water. It spreads into a slick a couple of hundred
yards long, drawn out down wind of the dinghy, so come up wind along it. In the storm, from 500 ft
and half the visibility away, the slick shows as a faint streak: at its strongest, about 5% greener
than the sea beside it. The grey sky reflected off the water covers most of what is under it at so
low an angle. From half as far again as the visibility it can't be seen at all.

![The dye in the storm, from 500 ft straight above the dinghy](sea-dye.png)

## Checks

```
# The coast against the chart, the waves against the wind, whitecaps and glitter against published
# measurements, surf, wet sand, the shallows and the dye. Needs a display
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/sea_check.gd

# Fly the navigation exercise past Gate Island and Fish Hook, then run in on the dinghy in the storm.
# Times the GPU in motion and saves 10 pictures to _shots/sea_route/. Needs a display
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/sea_route.gd
```

`wind_check.gd -- sea` photographs the foam through the drift meter at 7,900 ft. It passes at 5.9° and
96.7 m/s, where the aircraft makes 6.2° and 97.1 m/s over the ground. Before the foam stayed put it
passed at 4.2°, and a navigator who did everything right would have found too light a wind.

`sea_check.gd` measured this on the current build:

| What | In the game | Measured at sea |
|---|---|---|
| Whitecaps at 16, 25 and 34 mph | 0.25%, 1.42% and 4.37% of the sea | 0.29%, 1.37% and 3.93% |
| Glitter 14° from the centre of the path, at 7, 16 and 25 mph | 0.15, 0.34 and 0.48 of its peak | 0.08, 0.30 and 0.46 |
| Surf up to 50 yards out from a shore, the wind 25 mph | 32 to 38% white onto it, 5 to 11% off it, as the breakers roll | |
| Light from the wet sand at the waterline | 0.63 of the dry sand's | |
| Light from the shallows | 0.53 of the dry sand's | |

## What it costs

On the integrated graphics of a Ryzen 7 9800X3D at 1280x720, the sea adds up to 0.45 ms to the fixed
test views on Low and up to 1.8 ms on High, the most inside the storm, where the waves and
whitecaps near the aircraft are drawn. A calm sea adds 0.1 to 0.4 ms. Running in on the dinghy in
the storm, 95% of frames took no longer than 19.8 ms on Low and 28.1 ms on High, against 19.6 and
26.0 before. [The README](../README.md#what-the-sea-costs) has the table.

Having the foam stay where the wave broke came later and made no measurable difference. In the eleven
fixed views on Low, two runs of each build alternating, it took between 0.25 ms less and 0.08 ms more.

## What's real and what isn't

| In the game | Where it comes from |
|---|---|
| How far the sun's glitter spreads in a wind | Cox and Munk, *Measurement of the roughness of the sea surface from photographs of the sun's glitter*, Journal of the Optical Society of America 44 (1954): the mean square slope of the water is 0.003 + 0.00512 U, for a wind of U metres a second |
| How much of the sea whitecaps cover | Monahan and O'Muircheartaigh, *Optimal power-law description of oceanic whitecap coverage dependence on wind speed*, Journal of Physical Oceanography 10 (1980): 3.84 × 10⁻⁶ U^3.41 |
| Dry sand reflects about 40% of daylight, grass about 25% | The albedo table on Wikipedia: desert sand 0.40 after Tetzlaff, *Albedo of the Sahara* (1983), and green grass 0.25 after Markvart and Castañer, *Practical Handbook of Photovoltaics* (2003) |

Made up, or tuned for the game:

- The waves are two layers of noise, not a real wave spectrum, and they don't rise and fall. The
  sea gives the aircraft, the dinghy and a ditching no waves.
- There is no swell, so a calm sea is glassy.
- Wet sand reflects a little under half as much light as dry. It is darker than dry sand, but the
  figure is the game's.
- The shallows, the weed and the rock are painted from the chart's height, not from a survey of
  the seabed. Their colours are those of a temperate sea.
- The surf's lines are drawn at a fixed spacing up the shore, not from waves coming in.

## Not there yet

- The wind doesn't vary over the sea, except across the storm's front. Gusts don't show on it.
- No wind lanes, no spray blown off the crests, no wake.
- Nothing floats but the dinghy, and the dye doesn't spread or fade with time.
