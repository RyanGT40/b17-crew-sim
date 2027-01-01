# Take-off and landing

Sable is a mile-long runway on the island 3 miles east of the navigator's departure point.
Flights take off and land on **310°**, which points out over Mercer Strait.

![Lined up at Sable, tail wheel down](lined-up.png)

## Pick a flight

| Flight | What happens |
|---|---|
| Free flight, runway | Take off and go anywhere. Fighters come a minute after you pass 1,000 ft |
| Free flight, cruise | Start at 7,900 ft |
| Cloud flight | Start at 4,760 ft, heading into a bank of cumulus, and fly on the gauges until you come out. See [Cloud and daylight](sky.md) |
| Circuits and landings | Take off, fly round, land. Advice on screen |
| Landing practice | Start 3.7 miles out on the approach |
| Crosswind landing | The same, with 17 mph across the runway from the left |
| Engine failure on take-off | One engine stops between 65 and 118 mph. Stop, or carry on |
| Cold start and taxi | From the apron with the engines off |
| Landing in the storm | The approach again, in low cloud, rain and gusts |
| Mission: Storm over Mercer Strait | A rescue, and home through the weather. It has [its own guide](storm.md) |

Navigation and radio practice start in cruise. After a landing, the host presses **Enter** to fly
it again. **F10** twice returns to the menu.

## Take off

1. **]** once for a quarter flap. **H** lets the parking brake off.
2. Hold **R** to open the throttles. Keep straight with **Q** and **E**.
3. The tail comes up by itself. At **105 to 110 mph** ease back with **S**.
4. **G** raises the gear once you're climbing. **[** raises the flaps above 140 mph.

## Land

1. Slow below **180 mph** for the gear (**G**) and **147 mph** for the flaps (**]** four times).
2. Fly the approach at **120 mph**. Use power for height and the nose for speed.
3. Over the runway, close the throttles and keep easing back so that it settles nose up.
4. Hold the stick back and steer. Brake with **Space** once the weight is on the wheels.

You get a report of the touchdown: speed, rate of descent, where, drift and damage. Landing hard
bounces the aircraft or breaks the gear. Landing sideways, or with the brakes on, bursts tyres.
Too much brake with the tail up puts it on its nose. Belly landings and ditchings are survivable
if they're slow and level. **T** calls the tower for the runway and wind.

In a crosswind, point the nose into the wind to track straight. In the last few feet, straighten
up with rudder and lower the wing on the windward side.

## Start up and taxi

Press **1** to wind up the first engine's starter. After ten seconds press **1** again to mesh it.
Then **2**, **3** and **4**. **L** unlocks the tail wheel for taxiing. At walking pace the rudder
keys steer, and **Space** with **Q** or **E** brakes one wheel. Lock the tail wheel again on the
runway, or the aircraft will try to swap ends.

## Joysticks and gamepads

They work without setup, and the keyboard and mouse still work alongside.

![The controller picture, with every button labelled for the pilot's seat](gamepad.png)

The first time you use a gamepad, this picture opens by itself and labels every button for the seat
you're in. If you're already flying it stays out of the way: press **Menu** and pick the first line.
After that:

- Prompts on screen name the buttons of the pad in your hands, as Xbox, PlayStation or Nintendo
  print them. Use the keyboard or mouse and they turn back into keys.
- **Menu** opens a list of actions to pick from, including those with no button. What you hold or
  steer with, such as the throttles, is only in the picture. The first line of the list brings that
  back. On a keyboard, **F1** lists every control.
- At the chart and the radio, the left stick moves a pointer and **A** clicks.

| | Pilot | Navigator's table | Radio desk | Guns |
|---|---|---|---|---|
| Left stick | Pitch and bank | Pointer | Pointer | Aim slowly |
| Right stick | Look | Move the chart | | Aim |
| LT / RT | Rudder | Zoom out / in | Pass to crew / log | Look closer / fire |
| LB / RB | Trim | Call the leg / mark the time | Tune 1 kc | RB drops a bomb |
| D-pad | Throttles, flaps | Pencil, dividers, fix, estimate | Tune 25 kc, choose a log line | |
| A | Answer the crew. On the ground, brakes | Click | Click, turn a knob | |
| B | Leave (hold) | Leave | Leave | Leave |
| X | Landing gear (hold) | Cancel the line | Turn a knob back | |
| Y | Cockpit or outside | Window | Look round | Norden sight |
| Left stick press | Altitude hold. On the ground, tail wheel lock | Ink the line | Power | |
| Right stick press | Lean in to the panel | Centre the chart | Transmit, while held | |
| View | Tower. On the ground, parking brake | Answer the radio room | Next band | |

On foot, the sticks walk and look and **A** takes the station beside you. At the navigator's drift
meter the right stick turns the grid, the left stick turns it slowly, **LT** magnifies, **A** logs the
reading and **Y** goes back to the chart.

**Joystick / gamepad** on the title screen lists what is plugged in and reassigns the main controls
by moving them. A throttle lever does nothing until you move it. Neither does a wheel or a set of
pedals, until you assign it.

## How close it is

The target is the *Take-off, Climb & Landing Chart* from the wartime B-17G handbook, reprinted in
the EAA's [B-17 flight training manual](https://web.archive.org/web/20210820163532/https://www.eaa.org/~/media/files/eaa/flight%20experiences/safety/b-17-flight-training-manual.pdf).
The bomber's old thrust would have lifted it off in an estimated 1,300 ft.

| Sea level, hard runway | Chart | Game |
|---|---:|---:|
| Take-off run, 55,000 lb | 2,050 ft | 2,180 ft |
| The same, to clear 50 ft | 2,800 ft | 3,206 ft |
| Take-off run, 45,000 lb | 1,225 ft | 1,380 ft |
| Take-off run, 65,000 lb | 3,250 ft | 3,215 ft |
| Take-off run into 20 mph | 1,400 ft | 1,527 ft |
| Climb at 135 mph | 630 ft/min | 619 ft/min |
| Landing roll, 50,000 lb | 1,350 ft | 1,313 ft |

The scan is small, so a digit could be misread. The speeds in the steps above come from the
[wartime training manual](https://archive.org/details/50-13). Steering, bounces, damage limits,
crosswind handling and the ten-second starter are tuned by feel. Sable itself is fictional, but
[laid out to the wartime standard](sable.md). The
tyres, struts and brakes have no temperature or pressure, and one throttle moves all four engines.

## Adding flights and missions

Each flight is one entry in `scripts/flights.gd`: where it starts, wind, weight, fighters and
failures. A mission adds weather that moves, its own radio stations and written orders.
[Storm over Mercer Strait](storm.md) is the first. Planned: other maps and targets.
