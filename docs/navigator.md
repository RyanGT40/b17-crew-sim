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

## At the table

| Tool | How to use it |
|---|---|
| Dividers **D** | Measure between two points without writing in the log. Press **Enter** to ink the leg. |
| **− / +** | Change planned speed in 5 mph steps. The actual airspeed dial is independent. |
| **T** | Cycle the leg start between Join points, Departure, Watch mark and Now. For a fix or estimate choose Watch mark or Now. **Space** selects the mark for the next entry. |
| Log | Click a leg to select it for **C**. **Page Up** shows older entries, **Page Down** newer ones. The log holds 48 entries. |
| Eraser **E** | Click a mark or its log row. Erasing the leg being called also withdraws the call. |
| Chart | Wheel to zoom, right-drag to pan, right-click to cancel a stroke. **Home** restores the original view without erasing anything. |

The chart, log, last watch mark and pilot’s reply stay with the aircraft, including for
someone joining in flight. Only the navigator can write on the chart. Starting the flight
over clears it.

## What’s simulated

Stage 1 is pilotage and dead reckoning in still air. The [wartime B-17 pilot training
manual](https://archive.org/details/50-13) describes those duties, keeping a log and
keeping the pilot informed. The instruments are a game interpretation, not an inventory
of aircraft 42-97385. The watch starts synchronised. The plotter reads angles and distances
and the log does the speed and time arithmetic. Neither knows where you are. The islands
are fictional. The sea pattern repeats every 24 km; only the first sheet has names.

The [storm mission](storm.md) does have wind. The table can't measure it yet, so expect your
estimates to drift. The courses home come by radio.

## Later stages

| Stage | What the teammate gets | Playable check |
|---|---|---|
| 2. Wind and drift | A shared wind field affecting ground track, a drift meter with rotating grid, wind triangle on the flight computer, magnetic variation printed on the chart. | A crosswind carries an uncorrected leg off course. Observations on two headings let the navigator improve the second leg. |
| 3. Radio fixes | Tune and identify fictional low-frequency beacons, rotate a loop, resolve ambiguous bearings against the log and plot lines of position. | One beacon gives a line, not a position. A second crosses it. Terrain visibility and beacon reception can fail independently. |
| 4. Celestial fixes | A view through the astrodome, bubble sextant, astrocompass, almanac and simplified sight-reduction tables tied to mission time and latitude. | On a clear night a navigator can obtain a fix away from land. Clouds block observations; the last estimate remains usable. |

Other exercises could add bearings on visible landmarks, a call to the bombardier before
the final checkpoint and a comparison of the pencil track with the actual flight after landing.
