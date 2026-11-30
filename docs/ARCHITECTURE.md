# Architecture

How Aava is put together, and why. Read `DESIGN.md` first for what the game is
trying to be; this document is about the code.

## Systems added after the first release

**`src/game/vitals.gd`** — energy and water as a plain `RefCounted` with signals
and no node of its own. It is a model: it knows nothing about the player, the
river, or the interface, which is why it can be exhaustively checked without
constructing a world. The game feeds it what the player did each frame and reads
back whether running is still allowed.

**`src/world/animals.gd`** — streaming, wandering, shyness, and the care
transaction. Animals are `Dictionary` records rather than a class, which is
adequate at six species and will not be at ten (see ROADMAP.md, Known debt).

**`src/shop/`** — `wallet.gd` holds coins and what has been bought;
`shop_stock.gd` is a dependency-free leaf listing prices. The split follows the
same rule as `terrain_spec.gd`: anything two systems both need to know sits in a
leaf that references nothing.

**Handlers are named, not positional.** `Wiring.connect_hud` takes a dictionary
of callables keyed by name and reports any that are missing. It reached
seventeen positional parameters first, which made adding a control an exercise
in counting commas at three call sites.

**Icons are drawn, not rendered.** `part_icon.gd` and `shop_icon.gd` use the 2D
primitives rather than a viewport per thumbnail. A viewport per button would
cost eight extra render passes to show eight pictures, and a wall seen head-on
is a rectangle either way. Both draw against `custom_minimum_size`, never
`size` — see LESSONS.md for why.

## Systems added since 0.7.0

**The fairground is seven rides, and five of them are synchronised.**
`src/world/park.gd` builds the fenced ground and stands the rides on it:
`carousel.gd`, `ferris_wheel.gd`, `roller_coaster.gd`, `drop_tower.gd`,
`pirate_ship.gd`, `walkway.gd` and a trampoline. Each ride that holds a child
is an `AnimatableBody3D` (Godot carries a character standing on one) and owns
its restraint rules: `strap()`, `strap_place()` and `restrained()`. A ride does
not start until its bars are down, and `Main._fasten_to_the_ride` seats a paid
child outright until they are up. `fair_decor.gd` dresses the ground (avenue,
ring, lamps, bunting, stalls, benches and bins) and `ride_sounds.gd` gives the
wheel, coaster, tower and ship a quiet positional loop each. Both are scenery
and carry no rules.

**`src/net/ride_sync.gd` makes the host's rides the rides.** The host sends
each ride's phase, clock, booking and strap state when something that matters
changes and once a second otherwise; the guest's phone runs the same ride on a
clock the host steers (a little fast or slow, a hard set only when nobody is
strapped in). Straps stay each phone's own, so a guest who drops mid-ride stays
strapped until the bars are up. Seats are relayed so the other child is drawn
in the real seat. A guest asks to book, board or step off; it does not decide.

**The hello.** Godot numbers rpcs by the sorted names of a build's methods, so
two builds with different methods call each other's wrong ones. `Session`
therefore sends a plain packet — not an rpc — carrying `Session.PROTOCOL`
before anything else, sends nothing else to a phone that has not said hello, and
refuses one that answers with another number. Change `PROTOCOL` whenever a
message is added, removed or changes its arguments.

**The map is a small family of pure pieces around `minimap.gd`.**
`map_view.gd` is the arithmetic of where it looks (range 40–1400 m, one `grab`
move for drag, pinch and wheel); `map_gesture.gd` reads fingers and the mouse
into `moved` and `tapped`; `map_painter.gd` paints the baked picture on a worker
thread; `place_glyph.gd` is each sticker; `map_guide.gd` remembers the chosen
place and `guide_badge.gd` points at it on the play screen; `map_route.gd`,
`map_legend.gd`, `map_tool.gd` and `map_compass.gd` are the dotted route, the
key, the round buttons and the peak that says where north is. Only `minimap.gd`
is a node that knows a game exists.

**Who may stand where.** `src/world/clear_ground.gd` is a registry of ground
that is built over (shop, café, pool, court, mats, trampoline ring, sandpit),
which grass tufts never grow through. `src/build/keep_out.gd` names the ground that
belongs to something else, for the planting rule and for the tidy of a loaded
valley. `src/world/respawn_spot.gd` decides where a child
is saved and where they may reappear — at the last dry ground, never inside a
wall, and out of a closed terrace pocket (`way_out_of_a_pocket`, applied by
`Main._lift_out_of_a_pocket`); a position that is not finite returns to the last
ground.

**Sound has three buses and a grown-up's switch.** `src/audio/mix.gd` builds
Master (a 60 Hz high-pass, then a limiter), World (ambience and animals,
dulled under water) and Effects (the game's own sounds). The settings have a
slim 0-100 slider per bus (drawn by `volume_look.gd`), which the mixer follows
while it moves and which is saved when let go; the mute is held, not tapped.

**The settings and the screen's own feedback.** The settings column stands on
a ground of its own (`Hud.MenuGround`), so the small map that opens in the same
corner never shows through it. The sliders follow a finger by hand, because
`emulate_mouse_from_touch` is off; pausing or losing focus lets go of every
held finger (the kick, the bow, a slider) without firing it. For a child who
cannot read, `hud_fly.gd` flies a coin to the purse (or a chip to the bag) and
bumps it, and `note_icon.gd` puts a small picture beside an announcement: a
cross for a refusal, a coin with a cross for too few coins. `Main._refuse` is
the one door for a refusal: it always sounds, and writes its words at most
once while they are on screen. The care button draws what the animal wants,
or why it cannot be helped, with `action_icon.gd`. A paid ride that cannot go
yet says why (`Main._tell_why_waiting`), and the clock is read every twenty
seconds so a game left open across midnight turns the day.

**Pickups come back.** A taken pickup is laid again after `RESTOCK_AFTER`
seconds of play, never in sight: not within the ring any child can see, and not
on ground that is built over. The phone that holds the valley decides, and
tells the other with one message (`restocked`, which is one reason `PROTOCOL` was raised).

**Looks and seats.** `character.gd` draws five characters over one rig,
`rig_motion.gd` moves it and `seat_pose.gd` sits it in every seat; `look_picker.gd`
is the picture-only chooser. Animals are smooth lofted skins (`animal_loft.gd`,
`animal_natural.gd`, `animal_small.gd`, `horse_natural.gd`). The café's menu is
`game/dishes.gd`; `build/plans.gd` and `build/venues.gd` are the ready-made
buildings and what a built café or shop does.

**Back.** `config/quit_on_go_back` is off in `project.godot`; `Main` handles
the back request, asks `Hud.close_top_panel()` first and quits (after a save)
only when nothing is open.

**Saves** read through `SaveGame.as_int`/`as_float`/`as_bool`, so a wrong-typed
field loses only itself; the file being replaced is kept as `.previous` and read
back if the new one is damaged; starting again keeps a numbered copy of the
valley.

**`src/dev/toddler_fuzz.gd`** boots the real game and taps at random for a few
thousand frames, the way a three-year-old does, then asserts that nothing was
lost to a tap that was not a completed hold or an answered question.

## Networking

**`src/game/profiles.gd`** draws the line the whole feature depends on: a
*map* is a template (a name and a seed — the same valley for everybody, the
way a Call of Duty map is), a *world* is one played copy of a map, and a
*player* is a child's own name and progress, who can own worlds and be
invited into someone else's. Save data splits along exactly this line —
`save_path_for(player, world_id)` for the bag, coins and journal;
`world_path_for(world_id)` for structures, felled trees, campfires and dams —
so two children in one world see the same house but keep separate coins, and
the same child's two worlds share nothing but the seed they were both made
from.

**`src/net/session.gd`** is Godot's high-level multiplayer
(`ENetMultiplayerPeer`) on a fixed port, deliberately host-light: a guest
places its own piece immediately and *reports* it, rather than waiting for
the host to approve it. This is a family game, not a competitive shooter — a
child whose wall is refused because of network latency has been told the
game is broken. Terrain, vegetation and everything else generated from the
seed is never sent; only positions (rate-limited, unreliable), the
handful of events that change the world (built, removed, felled, a stick
given to a dam) which travel reliably once each, and the state of the
fairground's rides (see *Systems added since 0.7.0*). The host decides who
gets a contested pickup and runs a football match for two.

**The short join code.** `192.168.1.161` is fifteen characters of dots and
digits — unreadable to a six-year-old and a typing task for a ten-year-old.
Two devices on one family network differ only in the last number, so
`Session.code_for()`/`address_for_code()` reduce the address to that one
number, assuming both devices share the same /24 prefix. The host shows one
large number; the guest taps it on an on-screen keypad. There is no text
entry anywhere in the together screen.

**`src/net/voice.gd`** is push-to-talk, on purpose and structurally: the
microphone is *stopped*, not merely muted, between presses; the Android
permission is requested the first time a child actually presses talk, not at
launch; nothing is ever written to disk; and voice only reaches children
already inside the same session — there is no lobby or discovery to overhear
from. A dedicated check reads the source itself (with comments stripped, so
it cannot be fooled by a comment that merely mentions the forbidden word) to
hold all of that structurally rather than by convention.

**What the other phone is trusted with.** Nothing arrives that has not passed
`Session._admit`: the sender must have said the raw-bytes hello as the same
`PROTOCOL` (a stranger on the Wi-Fi that skips it is not heard, and is let go
after `HELLO_PATIENCE`), and must be within the per-kind token bucket in
`Session.LIMITS` (a burst big enough for a phone that froze for ten seconds
and caught up, a refill rate several times what the game plays at, and no more
credit for a long silence than the burst). Every handler then checks types,
ranges, finiteness, lengths and ids itself, and the host-only messages (balls,
animals, score, valley, rides' clocks, refusals) are taken from the host
alone. A guest never touches the host's coins, bag or child: what a guest can
do is what the brothers' co-op already shares (build, take down, fell, pick up
through the host's arbitration, ride, kick). A connection is kept for up to a
minute of silence (`PATIENCE_*`) so a phone put down to answer a call is still
in the valley when it comes back. Checks: `ci_check.gd` fuzzes every handler
in process, and `src/dev/net_rogue.gd` (modes `attack` and `meter`, run on a
random free port by the suite) does the same over real sockets and measures
the bytes each feature costs. `src/dev/net_day.gd` (`net_pair.gd --mode=day`)
plays a scripted day of two real games and compares both sides' snapshots at
every checkpoint.

## The one rule

**The height field is the single source of truth for where the ground is.**

`src/world/height_field.gd` is a pure function of `(x, z)` plus a seed. The
terrain mesh, the collision heightmap, the tree scattering, the pickups, the
boulders, the football pitch, the minimap and the build placement all ask it.
There is deliberately no second opinion about the ground anywhere in the
codebase, which is what stops trees floating, players falling through hills, and
a map that disagrees with the world it describes.

Anything that changes the shape of the world therefore belongs *inside* the
height field, not on top of it. The football pitch is the worked example: it
levels the ground under itself by being consulted from `height_at()`, so the
mesh, the collision and the planting all know about it without any of them
having heard of football.

## Layers

```
main.gd                  the only place that knows about both world and game
  └── World              terrain, water, sky, plants, pickups, rocks, football
  │     └── Lakes, Paths, Places   dependency-free leaves the height field asks
  │     └── Hearths                campfires: fuel, warmth, the flame itself
  │     └── Animals, Mounts        wandering creatures and what can be ridden
  │     └── Ambience, AnimalVoices synthesised sound, positional and event-based
  └── Player             the body, its controller, its camera rig
  └── Structures         what has been built, and what it has become since
  └── BuildMode          the ghost, the snapping, the overlap rule
  └── Hud                every on-screen control, including TogetherPanel
  └── Session, Visitors, Voice     LAN multiplayer, the other children, talk
```

The world does not know it is being played. It streams terrain and scatters
sticks and asks nothing of anyone; `main.gd` wires the game to it. That
separation is why the screenshot tool can build a real world without a game.

## Everything is generated

There is no hand-placed scene content. The whole world is one integer, which is
partly a consequence of how this project is written — from a terminal, without
the Godot editor — and partly the only way one person gets a world large enough
that a ten-year-old does not exhaust it in an afternoon. It also means any bug
can be reproduced by sharing a seed.

The one thing placed by hand is placed by the child, and that is the game.

## Streaming

Terrain, vegetation, pickups and boulders all follow the same pattern: a manager
that keeps a dictionary of live tiles keyed by coordinate, a queue of tiles to
build, and a small budget of tiles built per frame. Placement inside a tile is
derived from `hash(seed, tile)` so a tile that streams out and back comes back
identical — otherwise the forest rearranges itself behind the player's back.

Anything a player has consumed is remembered by id (`taken`, `cleared`) rather
than by removing it from the generator, for the same reason.

**Rebuilding is not one queue.** A chunk needs rebuilding either because it
must become *better* — finer detail, or collision it lacks — or only because
it could now afford to become *coarser*. Treating both the same way rebuilt
roughly a fifth of all in-range chunks every 64 m walked, oscillating
graphics memory between two values a hundred and fifty megabytes apart and
reading, on the tablet, as a stutter every so often for no visible reason.
Now only the "better" case is urgent; coarsening happens lazily, one chunk a
frame, furthest first, whenever nothing urgent is queued.

## Wiring

`src/game/wiring.gd` connects the interface to the game, and is called by both
`main.gd` and the screenshot tool. This exists because the tool once wired
itself and was one signal short, so it photographed a game where build mode
could not activate. Two places connecting the same objects will always drift;
one will not. Adding a control means adding its name to `Wiring.HANDLERS`;
`connect_hud` reports any name a caller has not supplied (see *Handlers are
named, not positional*, above).

## Text

`src/i18n/text.gd` holds every user-visible string in English, French and
Russian, with Kabardian being added (a string it lacks is shown in Russian;
`docs/KABARDIAN.md` is the sheet for filling it in). Keys are identifiers, not English text, so rewording the English does
not silently orphan the other languages. A missing key returns `?key` and the
checks fail on it.

Godot's own translation system was not used: it expects `.po` files and a build
step, which is the right answer for a thousand strings and a translation agency
and the wrong one for a few hundred strings and a father who may want to fix a
clumsy phrase.

## Working without the editor

Two tools make this possible and must keep working.

`dev/capture.tscn` builds the real world — the same `World` class the game uses
— parks a camera, and writes a PNG. It also prints what is actually in the
scene: chunk and triangle counts, plant and pickup counts, where the camera
ended up, how far it stands from the player. A screenshot cannot distinguish
"the camera is pointing the wrong way" from "the geometry was never built", and
guessing between those two costs far more than printing the answer.

`src/dev/ci_check.gd` is the numeric suite. Every assertion in it corresponds to
a bug that actually happened; see `LESSONS.md`.

## Conventions

- Resources are created in `_init`, never in `_ready`. A node used before the
  scene tree starts processing never receives `_ready` — and, separately, a
  script that adds a node to its own headless `SceneTree` (as every check
  does) does not get `_ready` for free the way a node added to an
  already-running game does either. `_ready` is reserved for the few things
  that genuinely need the tree, such as `get_viewport()`; everything else
  goes in `_init`. This has now been the actual bug behind more than half a
  dozen separate fixes — `Hud` and `Atmosphere` are the most recent — which
  is the point of writing it down here rather than trusting memory.
- Two `class_name` scripts must never reference each other. A cyclic dependency
  hangs Godot's loader outright; shared constants go in a leaf script.
- Never iterate a bare, untyped array literal in a `for` loop. GDScript
  cannot infer a type for the loop variable from one, which silently makes it
  `Variant` and can turn a later typed assignment into a parse error — a bug
  that has cost this project real time more than once. CI rejects the bare
  form; annotate the loop variable's type explicitly instead
  (`for code: StringName in [...]`), which is a smaller change than
  rewriting the literal itself into a typed array and fixes the same defect.
- Positions are absolute. Nodes that hold world-placed children stay at the
  origin, so `position` and `global_position` agree.
- A check that reads source to enforce a rule must strip comments first
  (`_code_only()` in `ci_check.gd`). Twice now, a check has flagged the
  comment explaining the very rule it enforces rather than any real
  violation.
