# Test history and trying it by hand

How to run each check is in [the notes for `tools/`](../../tools/AGENTS.md). This page keeps the
results worth comparing against, and what to try by hand.

## Lag test

Lag test results on the B-17 so far:

- Original code: 26 kills, 130 hits from 313 remote shots, and `corr=0.000`. Three more runs,
  on the machine used for the next two results, gave 26 to 28 kills
- After the gear change, three runs: 23 to 27 kills, and 117 to 135 hits from 295 to 348 shots
- After the second detail pass, three runs: 23 to 25 kills, and 115 to 133 hits from 305 to 333
  shots. The last of them was on `a72f3f1`
- After the first stage of the full simulation, eight runs: 20 to 30 kills, and 100 to 154 hits
  from 258 to 363 shots. `9715189`, run three times in between on the same machine, gave 25 to
  31 kills, and 125 to 155 hits from 308 to 379 shots. One run with `--norewind` gave 4 kills,
  and 22 hits from 377 shots
- With the radio room, two runs: 24 and 25 kills, 122 hits from 305 shots and 128 from 311
- With take-off and landing, one run: 27 kills, and 135 hits from 298 shots (45%)
- With the storm mission, two runs: 27 kills with 135 hits from 294 shots (46%), and 23 kills
  with 119 from 287 (41%). `bfc0811`, run between them, gave 28 kills with 140 from 353 (40%).
  Once the review's fixes were in, one more: 30 kills with 150 from 346 (43%)
- With the interior pass, two runs: 26 kills with 130 hits from 332 shots, and 24 with 123 from 318
  (both 39%)
- With the sky, one run: 24 kills with 120 hits from 298 shots (40%)
- With the sea, one run: 29 kills with 145 hits from 361 shots (40%)
- With Sable, two runs: 28 kills with 140 hits from 327 shots (43%), and 22 with 111 from 281 (40%)
- With the finish, one run: 25 kills with 126 hits from 315 shots (40%)
- Through `tools/check.py` on `0163a11`, which changed no game code, one run: 27 kills with 137 hits
  from 328 shots (42%)
- With the drift meter and the compass variation, one run: 24 kills with 127 hits from 320 shots (40%)
- With the crew figures, two runs: 24 kills with 122 hits from 289 shots (42%), and 22 with 110 from 268 (41%).
  With the A-2s, one run: 24 with 120 from 280 (43%)

Single runs vary a lot, so compare several, and compare hit rates (37 to 46% in all of these with
lag compensation on, 6% without) before kills.

The view jumps when a client takes the pilot seat (known, and listed in
[the notes for `scripts/`](../../scripts/AGENTS.md)). The client's log shows it as
`corr=35.002`, and `corr` should stay at 0.000 from then on. Before `PILOT_BUFFER` in `net.gd`, a
second jump of about 1.75 m often followed. That is one tick's travel: an input came late, so the
host repeated the last one and flew a step the pilot never had. `late_inputs()` in
`flight_check.gd` covers it.

## The co-op checks on a busy PC

They pace two players in real time. When a pilot's input is late the host repeats his last one, and his
own machine is then corrected by the distance flown in a tick or more. `landing_crew_foul` allows 0.5 m:

| While it ran | Largest correction |
|---|---:|
| Nothing else, two runs | 0.001 m |
| Blender building the crew, two runs | 1.9 and 1.5 m, so it failed |

Leave the PC alone during that group, and run a failure again before looking for a fault.

## Warnings at exit

The two ObjectDB instances seen in the shutdown warning were an `AudioStreamGenerator`
and its `AudioStreamGeneratorPlayback`. No effect on play observed so far.
`radio_check.gd` has reported 5 and 14 at exit. The extra ones haven't been traced.

## The navigation exercise by hand

To try the [Mercer Strait exercise](../navigator.md#fly-the-first-two-legs), pick
**Navigation practice** before flying solo or hosting. Leave the pilot's seat with `X`,
walk forward through the crawlway and press `E` at the table on the left. The clock starts
at 08:00:00, before you get there. At 235 mph the example route goes north to Gate Island
at 08:01:20, then 019° true to Fish Hook at 08:02:09. The log assumes straight legs. The
scripted flight on `2b62ba4` missed those points by 4.8 m and 204.0 m at the planned times.

[Finding the wind](../navigator.md#find-the-wind) has been tried by hand, on `b7c60d3`. The grid could
be lined up on the foam by eye, both at 1x and magnified, and the player thought there may be time to
do it alone. No wind found by hand has been recorded yet.

In `wind_check.gd` the scripted navigator turns the grid to match how points of the sea cross the
picture, and reads 6° and 2° where the drift is 6.2° and 2.1°. He finds 249°/29 where the wind is
250°/30:

| Leg | By the wind he found | By the sums for still air |
|---|---:|---:|
| D.P. to Anvil, before he knows of any wind | | 0.80 miles out |
| The rest of the leg to Fish Hook | 0.08 miles out | 0.60 |
| Home to Sable | 0.10 | 1.01 |

Worth finding out: what wind do you find, and how far from Sable does the last leg end? Is there time
for all of it alone, walking back to the cockpit for each turn?

## The radio compass by hand

Nobody has flown [radio bearings](../navigator.md#find-yourself-by-radio) by hand yet. In `bearing_check.gd` a
scripted navigator works the set with its keys, listens to the sound the game makes, and clicks on the chart:

| | Miles out |
|---|---:|
| The crew's estimate, by 08:00:51 | 4.1 |
| His first fix, on COMP | 0.09 |
| His second, by ear on the loop | 0.50 |
| Nearest he passes to Sable | 0.57 |
| The same flight on dead reckoning alone | 5.2 |

The check seeds its static, so each run gives the same figures. Eight seeds changed none of those. Half his
bearings by ear in the storm were within 2.9° to 4.1°, and the worst was 17° to 18° out. He picks the tone out by
matching its pitch, which beats any ear.

Worth finding out: can you hear the null, over cloud and in the storm, or do you go by the meter? How long do
three bearings take? Can you find the gap over Sable alone, with a walk to the cockpit for each turn?

## Star sights by hand

Nobody has flown [star sights](../navigator.md#find-yourself-by-the-stars) by hand yet. In `star_check.gd` a
scripted navigator keeps each star in the bubble with the mouse for 70 seconds, going by where it was drawn a quarter
of a second before and missing the middle by 0.06° or so:

| | Miles out |
|---|---:|
| The crew's estimate, by 02:03:56 | 29.8 |
| His fix from Dubhe, Spica and Vega | 1.6 |
| Sable when its light is first seen for eight seconds together | 9.1 |
| The nearest the bomber passes to Sable without him | 29 |

Each run gives the same figures. The fix is better than he can expect. Over an hour of the autopilot's hunting,
4,000 such fixes were typically 4.2 miles out and nine in ten were within 6.1. A hand four times as unsteady, a
minute on each star, made that 5.1 and 8.8.

Worth finding out: can you keep the star in the bubble for a minute? Can you match the sketch to the sky? How long
do three stars take, and the compass? Can you find Sable's light alone, from above the cloud or below it, and land?

## The crew by hand

The [figures](../crew.md) have been seen only in pictures and on scripted walks. To watch one live, start
the game twice on one PC, host in the first and [join](../../README.md#multiplayer) `127.0.0.1` from the second.

Worth finding out: does a crewmate look natural as he walks, stoops and crawls past you? Is he in your way
at the waist or in the nose? Can you tell from his head and hands where he's aiming?
