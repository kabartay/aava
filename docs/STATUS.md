# Status

What exists in the game today, and how finished each part is. Written so that
someone returning after a month knows what they can play and what they cannot.

Last updated: 2026-11-30 (code as of v0.8.0).

## Legend

- **Done** — implemented, covered by checks, seen working in a screenshot or
  on the tablet.
- **Partial** — usable, but a stated part of it is missing.
- **Stub** — the object exists; the behaviour behind it does not.

## The world

| Part | State | Notes |
|---|---|---|
| Terrain | Done | Procedural from one integer seed, streamed in 64 m chunks with LOD rings out to a 576 m radius. |
| Height field | Done | A pure `height_at(x, z)`. Every other system asks it rather than keeping its own idea of the ground. |
| Mountains | Done | Rise on a curve, not a wall: ~2° near the valley, steepening to a real 33–35° flank well beyond it. Start far enough out that the walkable kilometre stays a valley rather than a foothill. |
| Inner valley shape | Done | Hills inside the valley itself, so the playable ground has relief of its own rather than being flat with peaks on the horizon. |
| River | Done | A meander from two sine waves, longer than the first version; carves its own bed through the height field. Fordable on a horse, swimmable on foot. |
| Lakes | Done | Two of them, each holding its own water at its own height — the eastern one stands thirteen metres up a hillside, which is a lake rather than a hole dug to sea level. Twenty-five metres of level beach half a metre above the water right round, so a child who swims to any side walks out; two metres deep, and swimming starts three strides from the shore. |
| Water surface | Done | Custom shader. Does not use `DEPTH_TEXTURE`, which 4.7 removed. |
| Sky and light | Done | Procedural sky, AGX tonemapping, depth fog, a full day/night cycle rather than a fixed time of day. |
| Snow line | Done | By height and steepness together, from one rule the streamed ground and the far mountains both ask. Snow holds on anything up to about forty degrees and slides off past fifty: 69% of the ground above the snowline is white, 29% of it carries glacier ice, and no cliff is white — which is the contrast a mountain is made of. |
| Paths | Done | Worn routes between camp, playground, pool, café and the archery butts, and a winding one from the lake up to the shop — a hundred and eighty-five metres to cover sixty-nine, because the straight line is a cliff. A check walks every route and fails if any of it is too steep to use. Read purely by colour and no grass growth — an earlier sunk version cost more than it was worth to see. |
| Vegetation | Done | Plants per view via `MultiMeshInstance3D`, tiled so culling works; density falls off with altitude and stops at the treeline. |
| Boulders | Done | The jumpable ones award points. |
| Birds | Done | Ambient, drawn from the same vertex-colour material as everything else. |

## Play

| Part | State | Notes |
|---|---|---|
| Walking, running, jumping | Done | `CharacterBody3D`, coyote time, jump buffer, floor snapping. Falling is now faster than rising, so a jump reads as a jump rather than a slow float back down. |
| Camera | Done | `SpringArm3D` with a top-level camera and exponential smoothing; excludes the player's own capsule; snaps back quickly when a wall pushes it in but still eases pulling back out. |
| Zoom | Done | Distance only — the aim point does not move, so zooming never disorients. |
| Boats | Done | Five boats, each its own colour, wait round the shore of the big pond in wading depth. A boat is a mount that rides only on water: it carries a child across at twice swimming speed and puts them down where the bed comes up, leaving the boat floating at the far shore. |
| Horses | Done | Twenty, turned out across the valley on the golden angle — one near the spawn, the rest on dry, gentle, unreserved ground — five coats between them, grazing with their heads down until somebody rides one. A horse swims deep water with its rider in the saddle, trots and gallops with the stick, and is solid where it stands. |
| Shop | Done | A place you walk to, south-east and 455 m out: a green-boarded gabled barn with a porch, display windows, a shingled roof and a weather vane. Five bicycles and two motorcycles standing on the floor, the small goods on stands and on four shelves behind the counter, somebody in an apron behind it, and five lamps on the ceiling. Its shelf is pictures and prices with no words: tap for what a thing is, press buy to buy it. What you buy is left standing outside the door. |
| Shop stock | Done | Ten things, in price order: chocolate 1, bottle 19, axe 29, shears 39, lantern 49, whistle 59, saddle 79, bicycle 99, quad 199, motorcycle 299. Chocolate is the one thing that is used up rather than owned. The shelf fits a notched phone and scrolls; a machine already owned is greyed, and a full purse refuses a sale before the child is got off the machine. The shop also buys wool, at two coins a fleece. |
| Sheep and cows | Done | A hundred sheep and fifty cows in the meadows. A sheep offers itself only to somebody carrying shears and gives a fleece worth two coins at the shop; a cow gives milk, drunk where you stand, worth 30% of a full energy bar. Both take a minute or two to be ready again, and neither pays coins. |
| Ducks | Done | Five on each pond, paddling about and turning back at the bank. They give nothing and want nothing, which is the point of them. |
| Motorcycle | Done | The fastest thing in the valley and the best climber — steeper than a saddled horse. Everything within thirty metres leaves while the engine is running. A racing engine synthesised from nothing: fifty-four firings a second, three gears, rising in pitch and loudness as it pulls away. |
| Saddle | Done | Bought at the shop; a horse under one takes ground it would otherwise slide off. The one purchase that makes the map bigger rather than the journey shorter. |
| Population | Done | Written down rather than fallen into: squirrels 300, sheep 100, cows 50, cats 50, dogs 50, beavers 30, horses 20, ducks 10. A check counts the whole map and fails if it drifts. |
| Minimap | Done | Three sizes, cycled by tapping bare map: small, large, and the whole valley. A painted picture baked on a worker thread: hill-shading, shoreline, forest crowns, cased paths, footprints of the places. Pinch, wheel or +/− zoom from 40 m to 1,400 m across, a drag pans, a target button brings it back to the child. Every destination is a picture sticker; a tap chooses one and a badge on the play screen points the way, with a dotted route on the map, until the child arrives. A small "?" opens a key to every picture. The small map shows home, the chosen place and the nearest three. |
| Football pitch | Done | Levelled inside the height field itself, so the ground is flat by construction rather than by flattening afterwards. |
| Balls and kicking | Done | `RigidBody3D` with continuous collision detection. Kick sets velocity directly. |
| Kick power and aim | Done | Held button charges strength; sliding the thumb on it turns the shot up to 60 degrees and lifts it to a chip. A tap is flat and straight the way the child faces. The same slide aims a basketball throw. The bow takes the same slide: hold to draw, slide to turn and lift. |
| Goals | Done | Judged by the pitch geometry, with a sound. Posts ring, the net holds the ball for the cheer, and lines and corner flags are drawn as meshes rather than painted into the ground. |
| Dribbling | Done | A touch takes the ball along at any pace up to a full run, holds it 0.75 m ahead, follows turns and traps it when the child stops; a kick or a lofted ball is left alone for 0.3 s. The kick carries the child's run along the aim, and a guest's body carries its real pace so the host's ball is pushed the same way. |
| Collecting | Done | Sticks, stones, reeds, seeds and cones, streamed and gathered by walking over them. A taken one is laid again out of sight after fifteen minutes of play; the host decides and tells the guest. |
| Rock jumping | Done | Points for clearing a boulder. |

## Building

| Part | State | Notes |
|---|---|---|
| House parts | Done | Twenty-three kinds: bed; walls (plain, door, window, wide shop window, half-height, arch); floor, stairs, post; roofs (slope, peak, whole-room, flat), chimney; and table, chair, counter, shelf, lamp, sign, pot and rug. A plan puts up a whole room, house, café or shop in one tap. |
| Solid walls | Done | Walls, doors, windows, posts and roofs have real collision, with a door's opening left genuinely walkable rather than one solid slab across the panel — a wall you could walk straight through, found by a fresh look after everything else here. |
| Placement preview | Done | Ghost, ground tile, and outlines on occupied neighbours. |
| Levelling | Done | The first piece sets the datum; the rest follow it, so a house does not lean downhill. |
| Storeys | Done | Pieces stack a storey at a time. Floors and stairs are solid, the stairs a ramp to the floor above, so a child can stand on an upper storey. |
| Removal | Done | Refunds exactly what the piece cost. |
| Palette icons | Done | Drawn as 2D primitives, not letters. Every house part is checked to have one, after the bed shipped without one for a while. |
| Groves | Done | Planting enough saplings close together is detected and rewarded. |
| Two tree species | Done | A round-crowned sapling and a taller fir, grown from a seed or a cone; the fir is worth more and grows more slowly. |
| Trees are capital | Done | Felling a tree costs exactly what growing one of its kind would have paid — an afternoon with an axe used to be pure profit, since felling refunded nothing. |
| Campfires | Done | Burn real logs (up to six), warm the ground nearby, and rest a child beside one nearly two and a half times faster. Persist across saves at the position built. |
| Sleep | Done | A bed is only useful after dark: sleeping sets the time to dawn and restores full energy. Trying at noon is refused, kindly. |

## Animals

| Part | State | Notes |
|---|---|---|
| Six species | Done | Cat, dog, squirrel, beaver, sheep and cow, each with its own silhouette and habitat. |
| Streaming and wandering | Done | Spawned per tile around the player, and removed behind them. Footing is clamped to a shallow wade near water, so a beaver at the river's edge no longer stands on the bed of the river with the surface over its head. |
| Shyness | Done | Squirrels flee, dogs approach; a shy animal must be walked up to slowly. |
| Care for reward | Done | Stroke a cat, give a stick to a dog or a beaver, a cone to a squirrel. Beavers pay the most, since they are the hardest to reach. |
| Cooldowns | Done | Guarded in both `nearest_caring` and `care_for`, so one animal is not an infinite mine. |
| Watering | Done | An animal far from the river can be thirsty; a drink pays as much as food. |
| Friends | Done | The first of each species cared for is remembered across saves. |
| Beaver dams | Done | Sticks at a site and the beavers wall the river; the pond behind is still there tomorrow. |
| Whistle response | Done | A called animal comes at nearly twice its usual speed. |
| Voices | Done | Each kind speaks on its own terms — a bark, a chatter, a grunt — as a single event from where the animal actually is, at long, jittered intervals. A cat purrs only when it is actually stroked, never on its own. |

## Economy and vitals

| Part | State | Notes |
|---|---|---|
| Coins | Done | Earned from animals and from what trees pay when they mature or are felled. |
| Water bottle | Done | Fills in the shallows automatically; several drinks; waters animals. |
| Axe | Done | Fells a tree for its wood, leaving a stump; wood feeds a campfire. The felling is saved. |
| Whistle | Done | Calls every animal within earshot for a few seconds, shy ones included. |
| Energy | Done | Running drains, walking and resting restore; resting near a lit campfire restores much faster. At zero, walking is unaffected. |

## Night and the bow

| Part | State | Notes |
|---|---|---|
| Real night | Done | A full day/night cycle, lit by a moon so the valley keeps its shape after dark. |
| Lantern | Done | A warm circle of light at night, lit automatically — there is no interesting decision in "would you like to see?". What is outside it is worth walking towards. |
| Archery range | Done | Three butts at three distances, worth different amounts. |
| Bow | Done | Held to draw, released to loose — the same gesture as the kick. |
| No hunting | Done, enforced | The bow tests arrows against target faces and the ground and nothing else. A check reads the source to keep it that way. |

## Places worth walking to

| Part | State | Notes |
|---|---|---|
| Swimming | Done | Forgiving by design: no drowning, buoyancy pushes a child back up, capped so nobody launches out of deep water. A small hysteresis band now keeps a stationary swimmer from flickering between walking and swimming physics at the exact threshold depth. |
| Swimming pool | Done | Off the football pitch's long side, thirty metres clear of the touchline and parallel to it: 28 m by 18 m, seven tenths of the pitch, dug into the height field so the hole and the water are the same shape by construction, filled to a brim the fence and the water sheet are both built from, with steps at the shallow end and a block to jump from at the deep. Fenced, with a turnstile that costs five coins and lets a child inside straight out, a ticket booth whose sign shows the price as a coin and five pips, loungers, a lifebuoy and two lamps. Paths arrive at its gate, and a horse cannot be ridden into it. The fence and turnstile are three metres tall, so a sprint-jump cannot clear them; the shelf is at most 40 degrees and walkable on all four sides, so a swimmer can climb out anywhere; one ticket is one entry, and a ticket pressed from inside or away from the bar charges nothing. |
| Playground | Done | Two swing frames with two seats each, pumped rather than wound up — each push adds to the arc up to a limit, and a swing pumped to the top runs for a minute — a three-metre slide with a leaning ladder that gathers speed on the way down, a trampoline that bounces, a basketball hoop with three balls that are thrown at it, two benches with bins, a running fountain that fills the bottle, four flower beds, three lamps that come on one by one at dusk, and a lumpy clipped hedge round the lot. Everything is solid, to the child and to the animals, which steer round it. Laid out in bands on a 14 m pad so it reads as a place rather than a heap. Rubber mats lie under the swings, slide and trampoline, the swing frames are yellow, a sandpit has a bucket, the slide platform has rails, and the hoop stands on a blue court with lines and a key. Grass never grows through any of it (`ClearGround`). |
| Café | Done | A building a child walks into: a bar along the back with a till and a coffee machine, a picture menu of six dishes (juice, ice cream, pancake, soup, pizza, cake — 1 to 6 coins, each with its own worth in energy), shelves, stools, tables with chairs, a sofa, pendant lights; outside, an awning and sign, two tables under umbrellas, pots, two lamps that light at dusk, a bin. Solid throughout. A meal sits the child down at the nearest seat, serves the chosen dish on the table in front of whichever seat they took, and is eaten in bites. |
| Fairground | Done | Forty by two hundred and twenty-six metres of fenced sand on the east bank, levelled by the height field the way the pitch is, with nothing growing on it. Seven rides: a carousel (painted prancing horses, a pig, a rooster, swan chariots), two moving walkways running opposite ways, a trampoline twice the playground's, a fifty-metre big wheel, a wooden coaster running the length of the ground (speed integrated from the track's own slope under real gravity), a drop tower and a pirate ship. The drop tower, ship, wheel and coaster do not move until every bar or harness is down and hold a paid child in the seat until they are up. A kiosk at the gate sells rides at ten coins; the trampoline and the walkways are free. The ground is dressed: paved avenue and ring, fifteen lamps that glow at dusk, bunting, picture signs, five stalls, benches and bins, and the wheel, coaster, tower and ship hum and clatter quietly when near. Everything a child can stand on that moves carries them, and every frame is solid. |
| Bridge | Done | The only crossing for anything on wheels, at the camp's own latitude where the river is twenty-five metres from the door. One swept deck rather than a row of planks, so there is no step anywhere along it, meeting the bank flush at both ends and arching three metres over the water; solid handrails, trestles, and its name on an enamel plate at the near end. |
| Street signs | Done | Where the four roads meet: a post with a plate for each — Boulevard Berzeg, Avenue Kabard, Impasse de Kassag, Rue des Parents — each turned by asking Paths where its road actually goes, under an enamel plaque naming the square itself. |
| Levelled ground | Done | Playground, pool and café are flat by construction, like the football pitch. |
| Spread out | Done | The playground and the café sit several hundred metres from the camp, so getting to one means crossing the valley rather than a courtyard; the pitch and the pool are a short walk from the spawn, as the first afternoon's things. |
| Ride hints | Done | A paid ride that cannot go yet says why every few seconds: sit on a seat, the carousel is busy, a friend has not said yes; a finished carousel asks again. |
| Tickets | Done | Rides are paid for at the kiosk and nothing is ever taken without being asked: the question comes up with a red cross and a green tick under it, which need no reading. Tickets are remembered between days. |

## Riding

| Part | State | Notes |
|---|---|---|
| Horse | Done | Twenty are turned out across the valley (see *Horses*). Fords the river, climbs what a bicycle cannot, and now turns at its own slower rate rather than exactly as fast as a child on foot. |
| Bicycle | Done | Faster on the flat; refuses steep ground and deep water; its own turn rate too. |
| Mounted state | Done | The mount follows the player rather than carrying them — a body parented to a moving node inherits its rotation. |
| Camera lift | Done | Eased, not snapped: mounting feels like rising rather than teleporting. |
| Put down, not stranded | Done | Riding onto ground the mount cannot take dismounts the child rather than trapping them. |
| Quad | Done | Between the bicycle and the motorcycle in price and in speed. |
| Ride feel | Done | A gentler pull-away and bounded brakes; per-machine lean; bicycle cranks tied to the wheel, bars and front wheel; quad suspension bob; the bicycle ticks and hisses instead of roaring. A wall, fence, trunk, steep ground or the bank is a soft stop that slides along it; hills slow a climb and coasting feels the slope; a parked machine stays put. The other phone sees wheels, cranks, bars and lean, derived from motion. |
| Restraints | Done | Fairground rides wait for their bars and hold a paid child in the seat to the end. |

## Sound

| Part | State | Notes |
|---|---|---|
| Everything synthesised | Done | No audio files anywhere. Sound effects and the whole ambient bed are generated `AudioStreamWAV` data at load. |
| Ambient wind, water, birds | Done | Wind is two damped noise bands gusting on non-commensurate periods rather than one hiss; water is a steady sheet with burbles welling through it; birds carry a second harmonic and vibrato rather than a pure sine, and are quieter at night. |
| Leaf rustle | Done | Its own voice, scaled by local forest density, so it no longer follows a child into a treeless meadow. |
| Weather drift | Done | Wind and leaf strength wander slowly over minutes rather than holding one constant level. |
| Animal voices | Done | Event-based, not ambient — see Animals above. |

## Coming back

| Part | State | Notes |
|---|---|---|
| Journal | Done | Counts what was done, not what is owned: built, cared for, goals, rocks, planted, coins. |
| Arrival greeting | Done | One line naming the most notable thing from last visit, weighted so one house outranks forty rocks. |
| Offline growth | Done | Saplings age by the time the game was closed, capped so a fortnight away does not skip the change. |
| One thing a day | Done | A single task, a pure function of the calendar day, so everyone on a map gets the same one. No backlog, no penalty for missing it. |
| The day turns while open | Done | A game left open across midnight reads the clock every twenty seconds and offers the new day's task; a day already paid is never paid twice, and a clock wound back or a date far in the future does not reopen or lock it. |
| Sleep resets the day | Done | Sleeping through the night, not just the clock, is now the natural way a session ends. |

## Interface

| Part | State | Notes |
|---|---|---|
| Talking can be switched off | Done | A switch in the menu, remembered between sessions. With it off the microphone cannot be started at all and the button is not shown — a promise about the capture stream rather than about the interface, and the answer to the parental-controls question every children's store asks. |
| Virtual stick | Done | Native `VirtualJoystick`; deflection sets speed. |
| Camera pad | Done | Drag to orbit. |
| Backpack | Done | Right-hand side, showing counts per item. |
| Vitals gauge | Done | Energy bar and bottle, no numbers. |
| Languages | Done | English, French and Russian, every string checked present in all three. Kabardian (Circassian) is being written: each string it lacks shows in Russian (see `KABARDIAN.md`). |
| Opening tasks | Done | Steps that hand the valley over, each completed by doing it. |
| World reset | Done | Behind a five-second hold, separate from the language control. |
| Context buttons | Done | Visit, dam, fire and sleep no longer share one screen position — a bed and a campfire are both ordinary house pieces and can be in reach at once, which the old shared-position code could not show. |
| Android Back | Done | Closes the top panel (settings, shop, the grown-ups' room, play together, a refused-microphone notice) and leaves the game only with none open. |
| Volume | Done | In the settings: a held mute and two slim 0-100 sliders, one for the valley's sound and one for the game's own, on a ground of their own; the mixer follows a finger while it moves and the level is saved when it lets go. Master ends in a 60 Hz high-pass and a limiter. |
| Coins and chips fly | Done | Earning or spending coins flies one to three coins between the place and the purse, and a pickup's chip flies to the bag; at most nine pieces in the air, nothing while a panel is open. |
| Announcements carry a picture | Done | A cross for a refusal, a coin with a cross for too few coins, the hold ring for a hold, a coin with a plus for a reward. Every refusal is heard once. |
| Care button | Done | Shows what the animal wants, or why it cannot be helped. |
| Released on pause | Done | A phone call or a lost focus drops a held kick, bow or slider without firing it. |
| Toddler-sized first run | Done | The face, colour and tick buttons are 9 mm; the first-run chooser closes by itself after 45 s idle; a sweep proves no tap spends, sells, deletes, resets or leaves. |
| Who you are | Done | Four cartoon children and the round friend, chosen by pictures; they walk, run, jump, kick, swim, cheer and sit in every seat. |
| Language flags | Done | Drawn flags a quarter of the area of the first ones, on a thumb-sized top bar. |

## Players, maps and worlds

| Part | State | Notes |
|---|---|---|
| Player profiles | Done | Each child a name and their own progress. Latin and Cyrillic names. |
| Map templates | Done | A map is a seed — the same valley for everybody, like a Call of Duty map. |
| World instances | Done | A world is one copy of a map. Two children can each have their own copy of the same valley. |
| Invitations | Done | Being invited puts you in *that* copy — you walk into your friend's house, not a picture of it. |
| Shared vs private state | Done | Buildings, felled trees, campfires and dams belong to the world; bag, coins and journal belong to the child. |
| Migration | Done | A valley built before profiles existed becomes the first world rather than being abandoned. |
| Networking | Done (LAN) | One device hosts, others join on the family network. Verified across three physical phones over real Wi-Fi. A version hello (`Session.PROTOCOL`) comes before any rpc, so mismatched builds are refused instead of calling each other's wrong methods. |
| Ride sync | Done | The host's rides lead and the guest's phone follows on a steered clock (about 115 bytes a second for all five); each phone keeps its own restraint rules; seats are relayed so the other child is drawn in the real seat. Checked with a scripted pair, not yet on two phones over an evening. |
| Play-together screen | Done | The host shows one big number; the guest taps it on a keypad. No text entry anywhere. |
| Visitors | Done | Other children drawn where they stand, with their name above them, eased between updates. The body is drawn to the same proportions as the player's own, which drifted apart once and left a visitor red and headless. |
| Voice chat | Done | Push-to-talk only; the microphone is stopped, not merely muted, between presses. Only to children already in the valley. Never recorded. |

## Android

| Part | State | Notes |
|---|---|---|
| APK builds | Done | arm64. See ANDROID.md for the toolchain. |
| Mobile renderer | Done | Verified on the tablet; terrain, water, animals and UI all correct. |
| Draw-call budget | Done | Checked against a ceiling in CI. |
| Tested on a real tablet | Done | Found and fixed on-device: the player launching into the sky while swimming, the game locked to portrait, a horse vanishing when mounted, mountains barely visible, night too dark, the minimap compass rotating the wrong way, a progressive stutter from chunk streaming. |
| Frame times, thermals, battery on device | Partial | The device runs the game; nothing here has been logged and profiled over a long session yet. |

## Saves and safety

| Part | State | Notes |
|---|---|---|
| Hardened saves | Done | A wrong-typed field loses only itself (`SaveGame.as_int`/`as_float`/`as_bool`); the replaced save is kept as `.previous` and read back when the new one is damaged; starting again keeps a numbered copy of the valley; the family list survives a crash. |
| Safe respawn | Done | A child is saved at the last dry ground, never mid-ride or inside a wall, and is lifted out of a closed pocket if walled in. |
| Toddler tap fuzz | Done | `src/dev/toddler_fuzz.gd` boots the real game and taps at random like a three-year-old; a short run is part of the checks and `toddler_fuzz_run.gd` takes thousands of frames. |
| Start-up | Done | Ambience loops bake on a worker; idle rides stop rewriting their doors and harnesses each tick; far animals step every second or fourth frame. |

## Continuous integration

| Part | State | Notes |
|---|---|---|
| CI pipeline | Done | Two-pass import, a lint against untyped array literals in a `for` loop, a check that the export preset declares `INTERNET`, and the full check suite, on every push and pull request. The debug Android export step only prints a message (there is no keystore in CI), so the APK is built locally. |
| Green | Done | Was silently red for two days on a lint rule too blunt for its own good; fixed by bringing the flagged code into compliance rather than weakening the rule. |

## Not started

Named here so they are not mistaken for oversights: a road leading off the map,
and a longer session of frame-time, thermal and battery measurement on the
actual device.

See ROADMAP.md for the order these are worth doing in and what each depends on.
