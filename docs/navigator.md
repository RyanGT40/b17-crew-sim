# Navigator’s table — proposed co-op station

**Design only.** The desk, chart and astrodome are already in the nose. The next playable
role should be a navigator who can answer three questions: Where are we? What course should
we fly? When should the crew expect the next landmark?

The B-17 pilot training manual describes pilotage, dead reckoning, radio navigation and
celestial navigation. It also describes the navigator’s log, drift observations, compass
checks and the need to keep the pilot informed. [1] The instruments and exercises below
are a proposed game interpretation, not a claim about the exact equipment on 42-97385.

## One leg of a flight

1. Walk through the forward crawlway. At the table choose **E** to sit, without displacing
   the bombardier. The chart shows a known departure fix, coastlines, a scale and a compass
   rose, but no moving aircraft symbol. Set the watch and draw a leg to a recognisable island.
2. Measure the track with a plotter and the distance with dividers. Set airspeed and the
   forecast wind on a period-style circular flight computer. Read off heading and time, then
   send the pilot a heading and an ETA. The pilot can acknowledge, not automatically steer.
3. Keep a pencil log of time, heading, speed, wind and estimated position. Advance the pencil
   mark from the last fix. If the pilot turns to evade fighters, the navigator must enter a
   new leg. Let the navigator switch between table and window without leaving the station.
4. Compare the coast with the chart. Take bearings on two known landmarks, draw the lines
   and mark their intersection. Keep the old estimate visible to show accumulated error.
   Report a correction and cue the bombardier before the final checkpoint.
5. **X** leaves the desk. A relief navigator inherits the chart, notes and clock, not a fresh
   solution. A post-flight overlay can compare the plotted route with the recorded track.

## Build order and checks

| Stage | What the teammate gets | Playable check |
|---|---|---|
| 1. Chart and log | A paper chart generated from the same island coordinates as the sea, watch, dividers, protractor, pencil, eraser, heading and airspeed repeaters. Start in still air. | Two players fly a short route from a known fix, turn on a timed call and identify the destination without a GPS marker. |
| 2. Wind and drift | A shared wind field affecting ground track, a drift meter with rotating grid, wind triangle on the flight computer, magnetic variation printed on the chart. | A crosswind carries an uncorrected leg off course. Observations on two headings let the navigator improve the second leg. |
| 3. Radio fixes | Tune and identify fictional low-frequency beacons, rotate a loop, resolve ambiguous bearings against the log and plot lines of position. | One beacon gives a line, not a position. A second crosses it. Terrain visibility and beacon reception can fail independently. |
| 4. Celestial fixes | A view through the astrodome, bubble sextant, astrocompass, almanac and simplified sight-reduction tables tied to mission time and latitude. | On a clear night a navigator can obtain a fix away from land. Clouds block observations; the last estimate remains usable. |

## Integration notes

- Start with the chart. The ocean is drawn relative to a floating origin. Give landmarks
  stable chart coordinates and test alignment through at least two origin shifts before
  adding wind. Use a shared mission clock based on the host tick, not local wall time.
- Add an eighth **non-gun** station. Measure its approach, exit and eye position against the
  interior, including the route past the seated navigator. Extend the station and ownership
  tables and separate gun-only logic from seat logic. Rebuild the interior and run the walk
  check with a second player in the nose. Don't add a number key or change the crew limit.
- Only the desk owner can edit. Queue numbered chart strokes, log rows and course messages
  on the host; send reliable edits separately from the 20 Hz flight snapshots. Provide a
  compact chart to late joiners, retain it across a handoff, and clear it on mission restart.
- Test the navigator and bombardier working simultaneously with a remote pilot and 100 ms
  one-way delay. Check that the pilot sees the latest acknowledged course and ETA, that a
  former navigator cannot edit, and that a reconnect cannot duplicate a chart stroke.
- Keep the pilot's course messages distinct from the bombardier's direction indicator.
  Navigation should still be possible solo: leave the pilot seat on altitude hold, walk to
  the table and bring the heading and time back to the cockpit.

## Sources

[1] https://archive.org/details/50-13 — Pilot Training Manual for the B-17 Flying Fortress
