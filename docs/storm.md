# Storm over Mercer Strait

“Pilot from radio. Castle has our fix, the launch is sailing. Sable says steer two zero eight.”

A crew has ditched in the strait. Find their dinghy, get a launch sent to it, and bring the bomber
home through a front that reaches the airfield four minutes after you leave. The mission is made
for a pilot, a navigator and a radio operator. One player can also do all three jobs. Allow half
an hour.

![On the approach to Sable in the storm, with the airfield's lights showing through the rain](storm-approach.png)

## Fly it

1. Pick **Mission · Storm over Mercer Strait**, then **Fly solo** or **Host a crew**. The orders
   open on screen. **Tab** brings them back at any seat.
2. **Radio operator:** switch on with **P**, pick band 3 with **B** and tune to Red Crown,
   **5350 kc**. At 20 seconds past each minute it sends where the dinghy was seen. **L** logs it
   and **C** passes it on.
3. **Navigator:** plot a line from Sable to that spot and call it to the pilot with **C**.
4. **Pilot:** take off. The weather doesn't start moving until the parking brake comes off, so the
   crew can get this far without hurrying.
5. **Everyone:** search below 1,000 ft. The men in the dinghy have put green dye in the water. It
   drifts down wind of them, so come up wind along it ([the sea's guide](sea.md#the-dinghys-dye)).
   They fire a red flare when you come within about three miles, if they can see that far and no
   cloud is in the way.
6. **Radio operator:** tune to Castle, **4825 kc**. Have the pilot fly straight over the dinghy. Just
   before you reach it, hold **Space** down for ten seconds, then let go and listen.
   `CASTLE R FIX LAUNCH SAILING` means its stations have taken bearings on you. The launch goes to
   the middle of the stretch you flew with the key down. Don't send from a circle, or that will be
   out on its rim.
7. **Going home:** tune to Sable D/F, **3750 kc**, and hold the key the same way. It answers with
   a course, such as `SABLE QUJ 208 208`. Pass it to the pilot. `QFG` means you're over the field.
8. **Navigator:** that course is also a line on the chart. Cross it with a bearing on Mercer, the one beacon
   still working, and you have a fix. Use the radio compass on LOOP, as the storm drowns COMP.
   [The navigator's guide](navigator.md#in-the-storm-with-the-radio-operator) has the steps.

**Alone**, do the radio and chart work before you let the brakes off. In the air, the autopilot
holds height and heading while you're out of the pilot's seat.

## Through the static

![The radio desk in the storm, with letters lost to static and the transmitting key](storm-radio.png)

Lightning crashes in the headphones and drowns whatever letter is being sent. **?** marks the ones
you couldn't read. Sable sends each course twice for that reason: `QUJ 20? ?08` is still 208. If
both copies of a figure are gone, ask again. In a test of 40 answers in the middle of the storm,
one came through whole and 27 more could be pieced together.

The course is true, and takes no account of the wind. In the storm that blows at 25 mph from a
little north of west, and harder higher up, so holding the course exactly takes you east of the
field. Ask again every minute or two and correct. Or the navigator can
[find the wind](navigator.md#find-the-wind) and give the pilot a heading that allows for it.

Thunder takes about five seconds to reach you for each mile.

## Find the runway

The cloud comes down to about 600 ft, and you'll see between one and two miles. Both change as the
squalls go through, so it can pay to go round again. **T** asks the tower for the wind, cloud and
visibility.

1. Stay under the cloud, at about 500 ft. Inside it you can see 300 ft.
2. Look for the ring of white lights that goes right round the field, 1¾ miles out. Follow it with
   the field on your left. Slow to 130 mph and put the gear and half the flaps down.
3. South-south-east of the field, two of the lights stand together. Turn left there at about 20° of
   bank and start down.
4. The turn brings you round between two funnels of lights that narrow towards the runway. Full
   flap, heading 310°.
5. Beside the near end of the runway, two approach lights show your height. Green is about right,
   red is too low and amber too high.

The runway is wet, so the brakes hold less than usual. **Landing in the storm** on the title screen
starts you 3.7 miles out, already lined up.

After you stop, a report says how the landing went and what became of the men in the dinghy.

## What's real and what isn't

| In the game | Where it comes from |
|---|---|
| Searching at up to 1,000 ft, green dye, red parachute flares, and long dashes on the radio for others to take bearings on | The American [*Air Sea Rescue Bulletin*](https://archive.org/details/AirSeaRescueBulletinV1), 1944 and 1945. Its check list has the aircraft send for ten minutes in every half hour, not ten seconds. Its M11 flare burned for 30 seconds, falling six feet a second |
| `QUJ`, a true course to steer | [WWII radio direction finders](https://radioblvd.com/WWII_Radio_Direction_Finders.htm), radioblvd.com |
| `QFG`, “Am I above the aerodrome?” | [A wartime RAF list of Q codes](https://ibccdigitalarchive.omeka.net/collections/document/35279), IBCC Digital Archive |
| The ring of 45 lights, the double light, the lead-in, the funnels, the runway lights every 100 yards and the bar of five that marks the last place to touch down | [*Airfield Lighting Mark II*](https://ibccdigitalarchive.lincoln.ac.uk/collections/document/34978), an RAF note in the same archive |
| Windscreen wipers | The wartime [B-17 pilot training manual](https://archive.org/details/50-13) lists their controls at the pilot's left |

Those measurements are why the approach above works. A steady turn at 20° of bank from the double
light comes out on the runway's line, a little under a mile short of it. A scripted pilot flies it
that way in `mission_check.gd`.

Made up, or adjusted for the game:

- The stations, the dinghy and the messages are fictional, and the direction finders answer within
  seconds.
- The front's speed, wind, gusts, cloud and visibility are tuned to be bad, but possible to land in.
- The approach lights are set for the game's approach: about 3°, to a point 270 yards along the
  runway. The real ones were at 4½°, 75 yards along it.
- Most of the ring of lights stands in the sea, on floats.
- The wipers start by themselves. They have no switch yet.

## How the storm works

`scripts/weather.gd` works out the wind, gusts, cloud, visibility, lightning and static from two
things: a place, and the seconds since the brakes came off. Nothing is random or stored. Every
machine gets the same gust at the same moment, and gets it again when a remote pilot's prediction
is replayed. In the co-op checks, a guest with 100 ms of delay each way flew 40 seconds of storm by
hand and landed in it. Once they had the controls, the largest correction the host made to their
position was 2 mm.

`scripts/mission.gd` holds the rest: the flares, the stations' answers and the report. A station
knows only how long the key was down and where the aircraft was. If the crew sends from the wrong
place, the launch goes to the wrong place.

A mission is one entry in `scripts/flights.gd`: its weather, radio stations and orders.

## Not there yet

- The dinghy is in the same place every time.
- Nobody attacks. There are no fighters on this mission.
- No icing, lightning strikes or turbulence that breaks things.
- Nobody has to set the compass: the variation is set before you start, so it reads true.
