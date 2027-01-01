# The navigator’s table

“Pilot from navigator. At 08:01:20, steer zero one nine true. Fish Hook at 08:02:09.”

That’s the call for the second leg on the **Mercer Strait** exercise. The chart shows the coast,
not your aircraft. A line on it says where you meant to go. Look out of the window and use
the watch to work out where you actually went.

## Fly the first two legs

1. Pick **Navigation practice** before **Fly solo** or **Host a crew** to leave the fighters
   out. The table also works in combat. The bomber crosses the departure point (**D.P.**)
   at **08:00:00**, heading north at about **235 mph**. The clock is already running while
   you walk.
2. From the pilot’s seat, press **X**. You’ll be facing aft. Turn towards the nose and walk
   through the crawlway under the pilots. You duck automatically. Press **E** at the table
   on the left, before the bombardier. Both of you can work in the nose at once.
3. With **P** (pencil), click D.P., then the middle of **Gate I.** You can also drag between
   the points. Leave **Join points** and **235 mph** set. The plotter gives the true course
   and length. The log works out when you should arrive, starting at departure rather than
   the time you got to the desk. Press **C** to call the leg to the pilot.
4. Start the next leg on the end of the first. Aim for the bend in **Fish Hook**. Its start
   time is the first leg’s estimated time of arrival (ETA). Press **C** once the pilot has
   acknowledged the first call with **K**. A new call replaces the last one. The pilot sees
   when to turn, but still has to fly the turn.

![Measuring the second leg with the plotter centred on Gate Island](navigator.png)

| Leg at 235 mph | True course | Statute miles | Start | ETA |
|---|---:|---:|---:|---:|
| D.P. to Gate Island | 000° | 5.22 | 08:00:00 | 08:01:20 |
| Gate Island to Fish Hook | 019° | 3.22 | 08:01:20 | 08:02:09 |

These are the marks in the picture. Your figures will vary with where you put the pencil.
The points don’t snap to islands. A banked turn takes time and the log assumes straight
legs at constant speed, so watch for a difference even if the pilot follows every call.

**Solo:** the empty pilot’s seat holds altitude. Send the second call, leave the table
with **X** and walk back to the cockpit before the turn. Take the seat with **E**. Your
call will be waiting for you. Acknowledging it doesn’t engage the autopilot.

## Check the coast

Each grid square is a mile. The short ticks across a leg are half a minute apart at the
speed you chose. At 08:01:00 on a steady northerly course, you’d expect to be at the second
tick on the first leg. Press **R** and put a triangle there. That’s **dead reckoning**:
the position you estimate from the last known point, heading, speed and elapsed time.

Press **V** to look out of the port window. Move the mouse to look around and hold the
right button to lean in. Look for the curve of Curlew to the left of the track. Compare
its outline and the nearby small islands with the chart.

![The island chain seen past the cheek gun one minute after departure](landfall.png)

Press **Space** at the instant of a sighting. It saves the watch time, heading and airspeed,
not a position. Press **V** to return to the chart, then **F** and click where you think
**the aircraft** was at the sighting. The circle is your visual fix. If it falls away from
the triangle, decide which you trust. To correct the course, start a new leg at your fix
and call it. A wrong identification stays wrong until you correct it.

## Find the wind

“Pilot from navigator. Steer one eight eight. That’s seven degrees into the wind.”

**Navigation practice · wind and drift** has three legs: D.P. to **Anvil**, on to **Fish Hook**
and home to **Sable**. You’re already on the first, and a wind nobody has told you about is
pushing the bomber off it.

1. **Set the compass.** It finds magnetic north, which lies ten degrees west of true north here.
   The chart’s compass rose says so: **VAR 10W**. Click **W** beside the compass, or press **[**,
   until it says the same. The pilot’s compass repeats yours. Until you set it, both read ten
   degrees high, and every course you call will be flown ten degrees out.
2. **Plot the leg** from D.P. to the middle of Anvil: 301°, 6.45 miles, there at 08:01:39.
3. **Read the drift.** Press **G** to turn round to the drift meter, a periscope through the floor.
   Turn the grid with the mouse until the foam runs straight along the lines. **Space** logs the
   angle with the time, heading and airspeed, and **G** takes you back to the chart. On this
   heading you should read about 6° right.

   ![The sea through the drift meter, with the grid turned 6 degrees to the right](drift-meter.png)

4. **Look out for Anvil** at 08:01:39. It’s about 0.8 miles away, off the port bow. Fix your
   position, plot the leg to Fish Hook from there and call it.
5. **Read the drift again** once the pilot has rolled out: about 2° right.
6. **Cross the lines.** Press **W** for the flight computer. Each reading draws a line, and the
   wind is somewhere along it. Click where the two cross. You should get close to 250° at 30 mph,
   which is the way it blows **from**.

   ![The flight computer, with two drift lines crossing at a wind from 249 degrees at 29 mph](flight-computer.png)

7. **Plot the rest by it.** Legs you ink from now on allow for that wind. **TRACK** is the way over
   the ground and **STEER** is what you call to the pilot. **MPH**, the ticks and the arrival time
   are over the ground too. Legs already in the log don’t change, so fix your position and draw the
   one you’re on again.
8. **Turn for home.** At 30° of bank a turn is nearly 2½ miles across. Fix your position after
   rolling out and plot the long leg from there.

The scripted navigator who checks this exercise reads 6° and 2°, and makes the wind 249° at 29 mph.
His last leg ends 0.10 miles from Sable. Flown from the same place by the still-air sums, it ends
1.01 miles away.

**Solo:** the autopilot holds height and heading while you’re at the table, so go back to the
cockpit for each turn. Nothing is chasing you. If you run past an island, fix your position and
plot from there.

### A good reading

- **Follow the foam, not the waves.** The waves run on from under it.
- **Wait until the wings are level.** In a turn the reading means nothing.
- **Use headings well apart.** Lines that are nearly parallel cross in a vague place. The wartime
  method flies 45° either side of the course.
- **You need something to follow.** Below about 7 mph of wind there’s no foam, and cloud hides the
  sea. An island’s shore will do.
- **Winds change.** On the [storm mission](storm.md) this one does, as the front goes through. The
  computer draws every reading in the log, so strike the old ones out with the eraser.

Nothing here knows the real wind. Line the grid up badly, or forget the compass, and the
computer gives you a wrong wind just as neatly.

## At the table

| Tool | How to use it |
|---|---|
| Dividers **D** | Measure between two points without writing in the log. Press **Enter** to ink the leg. |
| **− / +** | Change planned speed in 5 mph steps. The actual airspeed dial is independent. |
| **T** | Cycle the leg start between Join points, Departure, Watch mark and Now. For a fix or estimate choose Watch mark or Now. **Space** selects the mark for the next entry. |
| Drift meter **G** | Mouse turns the grid, arrows turn it slowly, right-click magnifies. **Space** logs the reading as **DFT**. |
| Flight computer **W** | Click the disc to note the wind, right-click to rub it out. Beside it is the wind triangle for the selected leg. |
| Compass **[ ]** | Set the variation a degree west or east, or click **W** and **E** on the instrument. |
| Log | Click a leg to select it for **C**. **Page Up** shows older entries, **Page Down** newer ones. The log holds 48 entries. |
| Eraser **E** | Click a mark or its log row. Erasing the leg being called also withdraws the call. |
| Chart | Wheel to zoom, right-drag to pan, right-click to cancel a stroke. **Home** restores the original view without erasing anything. |

The chart, log, wind, compass setting, last watch mark and pilot’s reply stay with the aircraft,
including for someone joining in flight. Only the navigator can write on the chart. Starting the
flight over clears it.

## What’s real and what isn’t

| In the game | Where it comes from |
|---|---|
| Pilotage, dead reckoning, keeping a log and keeping the pilot informed | The wartime [B-17 pilot training manual](https://archive.org/details/50-13) describes them as the navigator’s duties |
| The variation is set at the navigator’s compass, and the pilot’s repeats it | The same manual on the flux gate compass: “Set in the local variation on the master indicator if you wish the pointer to read true heading” ([text](https://airpages.ru/eng/mn/b17_20.shtml)) |
| Variation 10° west | What [Abinger observatory](https://geomag.bgs.ac.uk/data_service/data/yearbooks/YBpdf/YB_ABN_1944.pdf) in Surrey measured in 1944: 10° 12′ in January, falling to 10° 4′ by December. The strait itself is fictional |
| A drift meter that looks straight down, with a grid to turn and a gyro to keep it upright | The Type B-3, such as [the one from the B-17D *Swoose*](https://www.si.edu/object/drift-meter-b-3-boeing-b-17d-swoose:nasm_A19500075025), and [how they were used](https://en.wikipedia.org/wiki/Drift_meter) |
| The wind from drift on two headings, crossed on the computer’s disc | [Instructions for the Dalton E-6B computer](https://www.sliderulemuseum.com/Manuals/M248_Dalton_Dead_Reckoning_Computer_Weems_E6-B_Instructions.pdf), which call it double drift |
| Foam that stays put while the waves run on | [The FAA’s ditching notes](https://www.faraim.org/faa/aim/chapter-6/section-6-3-3.html): the waves overrun it, so it seems to slide backwards. A [1936 Naval Institute paper](https://www.usni.org/magazines/proceedings/1936/january/drift-determination-aerial-navigation) warns against taking drift from moving waves |

Made up, or simplified:

- The instruments are a game interpretation, not an inventory of aircraft 42-97385. The drift
  meter’s field of view, its magnification and its ±40° scale are the game’s.
- The plotter reads angles and distances, and the log does the arithmetic. Neither knows where you
  are or what the wind is.
- On every other flight the compass starts with the variation already set. It has no deviation, and
  it never lags or topples. The watch starts synchronised.
- The log doesn’t allow for turns.
- Real drift meters could give the ground speed too, by timing something on the surface between two
  lines across the grid. This one can’t yet.
- The wind in the exercise is the same every time, and the same at every height.
- The islands are fictional. The sea pattern repeats every 24 km; only the first sheet has names.

## Later stages

| Stage | What the teammate gets | Playable check |
|---|---|---|
| 3. Radio fixes | Tune and identify fictional low-frequency beacons, rotate a loop, resolve ambiguous bearings against the log and plot lines of position. | One beacon gives a line, not a position. A second crosses it. Terrain visibility and beacon reception can fail independently. |
| 4. Celestial fixes | A view through the astrodome, bubble sextant, astrocompass, almanac and simplified sight-reduction tables tied to mission time and latitude. | On a clear night a navigator can obtain a fix away from land. Clouds block observations; the last estimate remains usable. |

Other exercises could add bearings on visible landmarks, a call to the bombardier before
the final checkpoint and a comparison of the pencil track with the actual flight after landing.
