# The crew

Your crewmates are airmen of the 398th Bomb Group as they dressed in 1944. Some wear leather A-2 jackets and
some cloth ones with fur collars, under a life vest and a parachute harness, with a leather helmet and an
oxygen mask. They sit, stand or kneel at every station with their hands on what is there to hold, and walk,
stoop and crawl between them. You see yourself only from outside the aircraft.

![The left waist gunner at his window, seen from outside](crew-waist.png)

## What he wears

- **One of two jackets.** The leather A-2 is seal brown, with a shirt collar, flapped pockets, brown knitted
  cuffs and waistband, and sleeves creased with wear. He has paler wool trousers with it. The cloth jacket
  is olive drab with a dark mouton collar, and its trousers match. A player keeps the same jacket wherever
  he goes, and everyone sees him in it. The host's is an A-2.
- **A yellow life vest,** flat until its cord is pulled.
- **A parachute harness** of pale webbing over it, crossed on a tan back pad, with a snap hook on each
  side of the chest. The parachute is a separate pack that clips to the hooks when it's needed. Each
  man's lies [near his station](interior.md#things-you-could-pick-up), apart from the two pilots', which
  aren't modelled.
- **A brown leather helmet** with black rubber earphone cups, and goggles pushed up on it.
- **An oxygen mask.** It hangs from one side of the helmet below 10,000 feet, and is over his face above.
- **Brown gloves and fleece-lined boots.**

![The two waist gunners from behind, one in a cloth jacket and one in an A-2](crew-jackets.png)

## What he does

| Station | How he works |
|---|---|
| Pilot | Hands on the wheel. They go round with it and he leans with the column |
| Bombardier | On his seat, right hand on the chin turret's control, head turning the way the guns point |
| Navigator | Kneeling on one knee at his table with a pencil, because his chair isn't modelled. By night, up on his toes with his head in the astrodome and the sextant to his eye |
| Radio operator | On his chair, one hand on the key and one on his log |
| Top turret | Standing in the turret and turning with it, hands on its grips |
| Ball turret | Curled up with his knees by his ears. You can make him out through the round window |
| Waist guns and hatch gun | Standing, or crouching as the gun points up, with both hands on the spade grips |
| Tail guns | On the saddle, knees on their pads, bent over the guns |

His hands follow the guns as they're drawn, so they stay on the grips while a gun swings. The two waist
gunners stand back to back in a narrow space, and each keeps to his own side of it.

On foot, he walks, stoops under what is low, and goes down on hands and knees in the crawlway and the
tail. His feet stay where he puts them until the next step. When you squeeze past a man he disappears
while your eye is inside him, because there's nothing in a jacket to look at.

![The navigator on one knee at his table](crew-navigator.png)

![The navigator in the astrodome, holding the sextant up to a star](crew-dome.png)

## Checks

```
# A man at every station, over the whole range of its gun or wheel: hands on the grips, something solid in
# each hand, the seat under him, his eye behind the sight, and no part of him through the skin or the
# floor. Then the walk from nose to tail. No display
godot --headless --path . -s res://tools/crew_check.gd

# Pictures of each station and of men on foot, in both jackets, saved to _shots/crew/. Needs a display
godot --path . --resolution 1280x720 --disable-vsync -s res://tools/crew_check.gd -- --shots

# Get up from the pilot's seat in flight and walk from the nose to the tail past five men at work, then
# have one of them come forward past you. Times the GPU with and without them. Needs a display
godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/crew_route.gd
```

On the current build:

| Measured | Result |
|---|---|
| Hands on the grips, over 45 aims of each gun | Within a tenth of a millimetre |
| Hands on the wheel, over the whole travel of the wheel and column | Within 1.3 mm |
| The two waist gunners, over 25 pairs of aims | Their heads and backs never nearer than 0.33 m |
| Twenty steps between the nose and the tail | A foot on the floor doesn't move |
| Another player's figure as the host draws it, 100 ms away each way | His hands within a tenth of a millimetre of what he holds. On foot, no faster than 3.0 m/s, so he never jumps |

At the ends of their travel the waist and hatch guns bring their own grips up against the skin or the
floor: 16 of the 45 aims at each waist gun, and 18 at the hatch. His hands go with them, so for those aims
the check doesn't ask whether he's inside the skin.

## What it costs

On the integrated graphics of a Ryzen 7 9800X3D at 1280x720, five men at work add 0.5 ms to half the
frames on Low, 0.9 on Medium and 1.0 on High, as you walk past them. The most is at the waist, with two
men 1.4 m away: 1.5 ms on Low, 2.6 on Medium and 2.5 on High. A Radeon RX 9070 XT hardly notices them.
[The README](../README.md#what-the-crew-costs) has the table.

## How he's made

`tools/blender/build_crew.py` builds each of the two men in under a minute, and takes about two more the first
time, while the cloth settles. The body, its bones, the two faces and the photographs of their skin come from
[MakeHuman](http://www.makehumancommunity.org), which gives them away under CC0. The jacket and trousers are
cut from a plain suit round that body and settled by a cloth simulation, so their folds fall where cloth
folds. Leather also keeps the creases it has been worn into, and a simulation starts from new, so the A-2's
are pressed into its sleeves afterwards. Everything else is modelled in code over them:
[`crew_kit.py`](../tools/blender/crew_kit.py) has the items and where each one goes.

The build stops if a strip that should be sewn down stands clear of the cloth, or if a pocket comes up through
a strap that should lie over it.

`scripts/figure.gd` bends him. A pose gives the places of his hips, eyes, hands and feet, and the back,
arms and legs follow. `scripts/crewmates.gd` decides the pose from what the network says he's doing. It takes
his jacket from his player number, so nothing about that is sent. The two men have the same bones, and one
pose does for both.

## What's real and what isn't

| In the game | Where it comes from |
|---|---|
| The A-2: its collar, pockets, cuffs and waistband, the strip beside the zip, where it creases, and how a vest and harness go over it | Crews of the 601st Squadron, *Shady Lady*'s own, in the summer of 1944. [Darner's](https://www.398th.org/Images/Images_Crews/Text/Flight/Darner_601_19440804.html) picture, from 4 August, shows the jackets best. In [R. E. Brown's](https://www.398th.org/Images/Images_Crews/Text/Flight/Brown_R.E._601_19440804.html), from the same day, one man has his helmet, vest and harness on over his |
| Seal brown horsehide, brown knitted wool, a brass zip, and pockets with hidden snaps | The Smithsonian's [A-2](https://airandspace.si.edu/collection-objects/jacket-flying-type-2-united-states-army-air-forces/nasm_A20181345000), worn by a radio operator and gunner of the 376th Bomb Group |
| Both kinds of jacket in one crew | The A-2 was for replacements only from 27 April 1943, and new units got cloth ones, says the [457th Bomb Group's association](https://457thbombgroupassoc.org/a-2-jackets/). One of its men found on arriving in May 1944 that "most wore A2 jackets as the outer cover" |
| The cloth jacket, harness, helmet, goggles and trousers, and how they hang | The 398th Bomb Group Memorial Association's [crew photographs](https://www.398th.org/Images/Images_Crews/index.html), chiefly four later crews of the 601st: [Marchbanks](https://www.398th.org/Images/Images_Crews/Text/Flight/Marchbanks_601_19441226.html) on 26 December 1944, [Costanzo](https://www.398th.org/Images/Images_Crews/Text/Flight/Costanzo_601_19450205.html) on 5 February 1945, [Koenig](https://www.398th.org/Images/Images_Crews/Text/Flight/Koenig_601_19450221.html) on 21 February and [Lewis](https://www.398th.org/Images/Images_Crews/Text/Flight/Lewis_601_19450321.html) on 21 March |
| Their colours, and close up: gloves, boots, goggles and the mask, worn and laid out | The 303rd Bomb Group's [pages on flying gear](https://303rdbg.com/uniforms-gear2.html) |
| The helmet: seal brown leather, black rubber earphone cups, three snaps a side for the mask, standard from August 1943 | The Smithsonian's [A-11 helmet](https://airandspace.si.edu/collection-objects/helmet-flying-type-11-united-states-army-air-forces/nasm_A20010456000) |
| Lined cloth jackets and trousers over electrically heated underwear by late in the war | The National Museum of the US Air Force, [Combat Box](https://www.nationalmuseum.af.mil/Visit/Museum-Exhibits/Fact-Sheets/Display/Article/1513340/) |
| Snap hooks on the harness, not on the pack | [Quick attachable chest harnesses](https://theriggerdepot.com/qac-color-coding.html) at The Rigger Depot, against the hooks in Costanzo's photograph |
| The mask on above 10,000 feet: "from the time you're at 10,000 feet and up, till the time you hit 10,000 feet again" | Hal Weekley, a pilot of the group, [interviewed](https://www.398th.org/History/Veterans/Voices/Transcriptions/Interview_Weekley_Hal.html). He also says the pilots wore the harness and kept the pack under the seat |
| In the ball turret, the harness on and the pack left outside by the hatch | Wallace Goldfarb, who flew 34 missions in one, in the [Sun Journal](https://www.sunjournal.com/2025/11/11/farmington-veteran-recalls-role-as-ball-turret-gunner-in-world-war-ii/). Bill Clack, a ball turret gunner of the 398th, [says](https://www.398th.org/History/Veterans/Voices/Transcriptions/Interview_Clack_Bill.html) his parachute stayed outside too |

**The A-2 is the summer's, and much of the rest is the winter's.** *Shady Lady* has her finish of the summer of
1944 and came down on 8 September. Most of the jackets in the squadron's pictures from that summer are A-2s.
So are seven of the nine in the [Blackwell crew's](https://www.398th.org/Images/Images_Crews/Text/Flight/Blackwell_601_19440806.html), taken on 6 August and
probably in front of *Shady Lady* herself. Men of the 601st wear cloth jackets with fur collars on
[8 July](https://www.398th.org/Images/Images_Crews/Text/Flight/Weekley_601_19440708.html), [4 August](https://www.398th.org/Images/Images_Crews/Text/Flight/Cucco_601_19440804.html) and
[8 August](https://www.398th.org/Images/Images_Crews/Text/Flight/Fairbanks_601_19440808.html). But the clearest photographs of that jacket, and of the harness,
helmet and boots, start in December, and those are what the models follow.

Estimates, or made up for the game:

- There are two men, each 1.74 m tall with the same build, and everyone looks like one of them. The photographs
  show more variety: shoes and boots, caps and helmets side by side.
- Who wears which jacket. About half the players get each.
- How each man sits, holds his guns and moves. The poses are worked out from the seats, grips and headroom of
  this aircraft, not from film of a crew.
- The marks, stains and wear on his clothes.

## Not there yet

- **The seats nobody has taken are empty.** An aircraft with two players in it flies with a crew of two.
- **Two faces between everyone.** Nobody speaks, blinks or changes expression.
- **Nothing on the jackets.** None of the squadron's pictures from that August that were checked shows a patch on
  an A-2, but six men of the [Rogers crew](https://www.398th.org/Images/Images_Crews/Text/Flight/Rogers_601_19440910.html) have one on 10 September. Name tags,
  which a few wear, would be under the life vest.
- **No chair for the navigator.** On the B-17G it hung from his table on a swivel, and many crews took it out,
  Hangar Thirteen [says](https://hangarthirteen.org/posture-chairs/). Until it's modelled, he works as if his crew
  had.
- **No flak vests or steel helmets.** Frankhouser, a navigator of the group, says the
  [steel helmets and flak jackets were in the aircraft](https://www.398th.org/History/Veterans/History/Frankhouser/Frankhouser_XV_TheRoutine.html)
  and were handed round before take-off.
- **Nobody is hurt.** That needs wounds, which the game doesn't have yet.
- **His sleeves and trousers don't crease as he moves.** The folds are those of a man standing still.
