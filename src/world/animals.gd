class_name Animals
extends Node3D

## The creatures living in the valley, and the small business of caring for them.
##
## They are streamed like everything else, but unlike rocks and sticks they move
## and they react. Two behaviours carry all of it: an animal drifts about its
## home patch, and it watches the player — backing away if it is shy, coming
## closer if the child is carrying what it wants.
##
## That second half is what makes a squirrel worth chasing. A shy animal that
## simply flees is a frustration; one that flees until you are holding a cone
## and then walks up to you is a puzzle a six-year-old solves on his own.

const TILE_SIZE := 48
const RADIUS := 3
const TILES_PER_FRAME := 1
const CANDIDATES_PER_TILE := 3

## How close the player must be to feed or stroke.
const REACH := 2.4

## How far an animal wanders from where it lives.
const ROAM := 9.0
const SPEED := 1.5

## And each kind's own walking pace.
##
## They all moved at one speed, which for a cow is a brisk human walk and for
## a squirrel is a stroll — and because the legs swing at a rate of their own,
## a cow crossing a meadow slid along with her legs barely moving. A big
## animal is slow and takes long steps; a small one is quick and takes short
## ones, and the two together are what walking looks like.
const SPEEDS := {
	AnimalKinds.COW: 0.85,
	AnimalKinds.SHEEP: 1.05,
	AnimalKinds.BEAVER: 1.2,
	AnimalKinds.CAT: 1.6,
	AnimalKinds.DOG: 1.9,
	AnimalKinds.SQUIRREL: 2.3,
}

static func pace_of(kind: StringName) -> float:
	return float(SPEEDS.get(kind, SPEED))
const FLEE_SPEED := 4.2

## Within this distance a shy animal starts backing away, unless the player is
## carrying what it wants.
const NOTICE := 7.0

## How far a motorcycle empties the meadow, and how hard everything runs from
## it. Far further than NOTICE: the point of the noise is that you hear it long
## before you see it, and the animals go before you arrive.
const RACKET_RANGE := 30.0
const RACKET_FLIGHT := 1.4

## Set by the game: something loud is being ridden nearby.
var racket := false

## Set by the game: whether the child owns a pair of shears. A sheep with a
## full fleece offers nothing to somebody who cannot cut it, and offering it
## anyway would teach a child to press a button that does nothing.
var has_shears := false

## How quickly an animal comes round to face where it is going, how quickly
## it gets up to speed, and how far ahead it looks for things to walk round.
## Turning was instant and speed was constant, and every animal moved like a
## toy on a string; a body swings round and gathers pace.
const TURN_RATE := 5.0
## Each kind comes round at its own rate: a squirrel whips about, a cat
## flows, a beaver lumbers.
const TURN_RATES := {
	AnimalKinds.CAT: 4.0, AnimalKinds.DOG: 6.0, AnimalKinds.SQUIRREL: 8.5, AnimalKinds.BEAVER: 3.5,
	AnimalKinds.SHEEP: 2.6, AnimalKinds.COW: 2.0,
}
## How far the legs swing at a walk, per kind, and how the body bounces.
const LEG_SWINGS := {
	AnimalKinds.CAT: 0.42, AnimalKinds.DOG: 0.55, AnimalKinds.SQUIRREL: 0.5, AnimalKinds.BEAVER: 0.35,
	# The big ones take long steps. Short ones under a body that size read as
	# a table being pushed across the floor.
	AnimalKinds.SHEEP: 0.44, AnimalKinds.COW: 0.5,
}
const ACCEL := 3.5
const LOOK_AHEAD := 3.2
## Seconds of standing against something before wanting somewhere else.
const STUCK_PATIENCE := 1.5
## Tries at finding a wander target that is not inside something.
const WANDER_TRIES := 6

## How far below the water surface an animal may stand. A beaver lives at the
## river's edge, which means its wander radius reaches the riverbed itself —
## `field.height_at()` there is the carved channel floor, well under the
## surface, and setting an animal's position straight to it renders the animal
## underwater. A beaver wading ankle-deep is the river doing its job; a beaver
## standing on the bottom of it is a bug.
const MAX_WADE_DEPTH := 0.18

signal cared_for(kind: StringName, coins: int, world_position: Vector3)
signal befriended(kind: StringName)

var field: HeightField
var world_seed: int

## Animals already befriended, by kind. A befriended animal never flees again,
## which is the visible, permanent reward for having looked after it.
var friends: Dictionary = {}

## What to walk round — the places, which know where the slide and the hedge
## are. Optional: a check builds animals without places.
var obstacles: Places = null

## Things to walk round that the places know nothing about: the signpost at the
## square, the rides on the fairground, the piers of the bridge. Each is a
## circle — x, radius, z — and the world fills them in as it builds them.
##
## The places keep their own list, and everything built since has been walked
## straight through: a sheep stood in the middle of the signpost's plinth,
## which is the sort of thing that makes a valley feel like a diorama.
var keep_out: Array[Vector3] = []

## What the child has built that is solid, asked as `func(at: Vector3, radius:
## float) -> bool` (Structures.blocks): an animal is not born inside a wall,
## a table or a fence. Optional, like the places: a check builds animals
## without a village.
var built_blocks := Callable()

## The machines and horses standing about, so an animal walks round them.
var parked: Mounts = null

## Ground that is kept for people. Nothing lives on the fairground, the
## playground, the football pitch or inside the pool fence — except a cat or a
## dog, which is exactly where a cat or a dog would be.
func kept_for_people(x: float, z: float) -> bool:
	if ParkSpec.inside(x, z):
		return true
	if Pitch.is_levelled(x, z):
		return true
	var camp := field.camp_centre()
	if PlaceSpec.inside_the_pool_fence(x, z, camp):
		return true
	if PlaceSpec.influence_of(&"playground", x, z, camp) > 0.45:
		return true
	# The café, the shop and the archery range are places for people just as
	# much, and were left off this list when they were added: a sheep or a cow
	# could be put down on the café's terrace or the shooting line.
	return PlaceSpec.reserved_by(x, z, camp) != &""

## Is a match being played? Set by the game each frame, as for `following`:
## true when two children are playing on their sides. A dog may trot onto the
## pitch to a child standing on it, which is where a dog would be, but not into
## a match; alone, the child is kicking about and a dog is company.
var pitch_in_play := false

## Ground that no animal is put on or sent to, not even a cat or a dog: the
## football pitch and its apron while a match is on, the pool and the fence
## round it, and the coaster's track. A cat or a dog may share the park and
## the playground with the children, but the pool is water with a charge at
## the gate, and the coaster's circuit is where a train does thirty metres a
## second.
func never_for_animals(x: float, z: float) -> bool:
	if pitch_in_play and Pitch.is_levelled(x, z):
		return true
	if PlaceSpec.inside_the_pool_fence(x, z, field.camp_centre()):
		return true
	return (
		absf(x - Park.COASTER_AT.x) <= RollerCoaster.HALF_WIDTH + TRACK_VERGE
		and absf(z - Park.COASTER_AT.z) <= RollerCoaster.HALF_LENGTH + TRACK_VERGE
	)

## How far outside the rails the coaster's ground is kept clear, in metres.
const TRACK_VERGE := 2.0

## Does the straight walk from one spot to another cross ground that is never
## for animals? Looked along in steps, for a wander that would otherwise clip
## the corner of the pool's fence or the pitch on its way to somewhere dry.
func _crosses_forbidden(from: Vector3, to: Vector3) -> bool:
	var length := Vector2(to.x - from.x, to.z - from.z).length()
	var steps := maxi(ceili(length / 2.0), 1)
	for i in range(1, steps + 1):
		var at := from.lerp(to, float(i) / float(steps))
		if never_for_animals(at.x, at.z):
			return true
	return false

## May this kind be here at all?
static func belongs_at(kind: StringName, kept: bool) -> bool:
	if not kept:
		return true
	return kind == AnimalKinds.CAT or kind == AnimalKinds.DOG

## Is this spot blocked to an animal — by a place's own furniture, or by
## something else the world has put there?
func blocked_at(x: float, z: float, margin: float) -> bool:
	if obstacles != null and obstacles.obstructed(x, z, margin):
		return true
	# And whatever is parked in the meadow. A sheep walked through a quad
	# somebody had left standing, which is the sort of thing that makes a
	# valley feel like a screensaver rather than a place.
	if parked != null and is_instance_valid(parked) and parked.blocks(x, z, margin + 0.4):
		return true
	for circle in keep_out:
		if Vector2(x - circle.x, z - circle.z).length() < circle.y + margin:
			return true
	return false

var _material: StandardMaterial3D
var _tiles: Dictionary = {}
var _queue: Array[Vector2i] = []
var _centre := Vector2i(9999, 9999)
var _living: Array[Dictionary] = []
## Where the player was last said to be. Animals far from here are not felt
## for with physics: nobody sees them, and no collider is built out there.
var _player := Vector3.ZERO
var _has_player := false
## Where the guests are, on the host's phone. The host's animals are the animals
## for everybody, so what is near a guest has to be stepped and felt for as
## carefully as what is near the host's own child.
var companions: Array[Vector3] = []
## One shape query for every feeler, refilled each time, not one made per look.
var _feeler_shape := BoxShape3D.new()
var _feeler := _make_feeler()

func _make_feeler() -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _feeler_shape
	return query

func _init(height_field: HeightField, seed_value: int) -> void:
	# Animated in _process, so the engine's physics interpolation must not
	# touch it. See LESSONS.md: with interpolation on, a node's transform is
	# sampled once a physics tick and drawn a tick late, which throws away
	# everything moved between ticks — sixty-hertz motion on a hundred-and-
	# twenty-hertz screen, which is the flicker a child described as the world
	# coming in frames.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	field = height_field
	world_seed = seed_value

	_material = AnimalKinds.fur_material()

func follow(world_position: Vector3) -> void:
	_player = world_position
	_has_player = true
	var tile := Vector2i(
		floori(world_position.x / float(TILE_SIZE)),
		floori(world_position.z / float(TILE_SIZE))
	)
	if tile == _centre:
		return
	_centre = tile
	_rebuild_queue()

func is_idle() -> bool:
	return _queue.is_empty()

func _rebuild_queue() -> void:
	var wanted: Dictionary = {}
	for dz in range(-RADIUS, RADIUS + 1):
		for dx in range(-RADIUS, RADIUS + 1):
			if dx * dx + dz * dz > RADIUS * RADIUS:
				continue
			wanted[_centre + Vector2i(dx, dz)] = true

	for coord in _tiles.keys():
		if not wanted.has(coord):
			_drop_tile(coord)

	var pending: Array[Vector2i] = []
	for coord in wanted.keys():
		if not _tiles.has(coord):
			pending.append(coord)
	pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - _centre).length_squared() < (b - _centre).length_squared())
	_queue = pending

## When each animal that was left behind mid-cooldown is next ready, as engine
## milliseconds, by `key_of` its birthplace: see `_drop_tile`.
var _resting: Dictionary = {}

func _drop_tile(coord: Vector2i) -> void:
	var node = _tiles.get(coord)
	if node != null:
		node.queue_free()
	_tiles.erase(coord)
	for i in range(_living.size() - 1, -1, -1):
		if _living[i]["tile"] == coord:
			# Remember a cooldown that is still running. A tile is rebuilt
			# from the seed with every cooldown at zero, so a child could be
			# paid again for the same cow by walking out of range and back.
			var owed := float(_living[i]["cooldown"])
			if owed > 0.0:
				_resting[key_of(_living[i]["born"])] = (
					Time.get_ticks_msec() + int(owed * 1000.0)
				)
			_living.remove_at(i)

func _process(delta: float) -> void:
	var stamp := PerfLog.stamp()
	_tick(delta)
	PerfLog.note("animals", stamp)

## The bodies still to be made ahead of being needed, as [kind, coat].
##
## A body is lofted the first time an animal of that kind and coat appears, about
## six milliseconds each on a desktop, and a new tile can want three in one
## frame: twenty-four small freezes spread over a child's first walk. They are
## made one a frame while the valley is still arriving, when nobody can tell.
var _to_warm := _every_coat()

static func _every_coat() -> Array:
	var out := []
	for variant in AnimalKinds.VARIANTS:
		for kind in AnimalKinds.ALL:
			out.append([kind, variant])
	return out

func _tick(delta: float) -> void:
	if not _to_warm.is_empty():
		var next: Array = _to_warm.pop_front()
		AnimalKinds.build_node(next[0], next[1]).free()
	var built := 0
	while built < TILES_PER_FRAME and not _queue.is_empty():
		_build_tile(_queue.pop_front())
		built += 1
	# Near animals are stepped every frame, further ones every second or fourth,
	# with the time they missed: each one walks just as far, only in fewer
	# steps. Every animal in reach stepped every frame was 14-15 ms of a 30 ms
	# frame on the phone, which made riding past them a jerky crawl; at forty
	# metres and more a step a fifteenth of a second long cannot be told from
	# sixty a second. Staggered by a number each animal keeps for life, so the
	# far ones do not all come due on the same frame. Its place in the list was
	# no good for that: a tile dropping or building shifts every place after it,
	# and an animal whose turn had just passed found the next one up to six
	# frames off instead of four.
	_frame += 1
	for animal in _living:
		if not animal.has("slot"):
			animal["slot"] = _slots
			_slots += 1
		var owed := float(animal.get("owed", 0.0)) + delta
		var every := _step_every(animal)
		if every > 1 and (_frame + int(animal["slot"])) % every != 0:
			animal["owed"] = owed
			continue
		animal["owed"] = 0.0
		_step(animal, minf(owed, 0.25))

## How many frames apart this animal is stepped: 1 near the child, more far off.
## Everything is stepped every frame until the game has said where the child is.
const STEP_NEAR := 28.0
const STEP_MID := 60.0
var _frame := 0
## The next stagger number to hand out: see `_tick`.
var _slots := 0

func _step_every(animal: Dictionary) -> int:
	if not _has_player:
		return 1
	var node: Node3D = animal["node"]
	if not is_instance_valid(node):
		return 1
	var away := _nearest_watcher_squared(node.position)
	if away < STEP_NEAR * STEP_NEAR:
		return 1
	if away < STEP_MID * STEP_MID:
		return 2
	return 4

func _build_tile(coord: Vector2i) -> void:
	var holder := Node3D.new()
	add_child(holder)
	_tiles[coord] = holder

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(world_seed + 331, coord.x, coord.y))

	for index in CANDIDATES_PER_TILE:
		var x := float(coord.x * TILE_SIZE) + rng.randf() * TILE_SIZE
		var z := float(coord.y * TILE_SIZE) + rng.randf() * TILE_SIZE
		var kind := _kind_at(x, z, rng)
		if kind == &"":
			continue

		# Every draw is made before any is thrown away. Who is born where is
		# the same on both phones (see key_of) and the walls are not: skipping
		# a spot early would move the dice of every animal after it.
		var heading := rng.randf() * TAU
		var rest := rng.randf() * 3.0
		var bob := rng.randf() * TAU
		# Not inside something built. A valley loaded with a house standing on
		# a spot where a sheep was born put her in the middle of the kitchen,
		# boxed in by walls with nothing to walk out through.
		if built_blocks.is_valid() and built_blocks.call(Vector3(x, 0.0, z), AnimalKinds.body_size(kind).z * 0.5):
			continue
		var home := Vector3(x, _footing(x, z), z)
		var node := AnimalKinds.build_node(kind, AnimalKinds.variant_at(x, z))
		node.position = home
		node.rotation.y = heading
		holder.add_child(node)

		var ready_at: int = int(_resting.get(key_of(home), 0))
		var still_resting := 0.0
		if ready_at > 0:
			still_resting = maxf(0.0, float(ready_at - Time.get_ticks_msec()) / 1000.0)
			_resting.erase(key_of(home))
		_living.append({
			"kind": kind,
			"node": node,
			"born": home,
			"home": home,
			"target": home,
			"tile": coord,
			"rest": rest,
			"cooldown": still_resting,
			"bob": bob,
			"heading": heading,
			"velocity": 0.0,
		})

## Is this a guest's phone, in the host's valley? Then the host's animals are
## the animals: each one that the host has told us about goes where the host
## has it, and does nothing of its own. Set by the game each frame, as for
## the football.
var following := false

## How long what the host said about an animal holds before this phone's own
## animal is left to its own devices again: the host only speaks of those near
## somebody, and one that has been left behind should not stand frozen.
const TOLD_FOR := 2.5
## Further than this from where the host has it, an animal is set down there
## rather than walked across the meadow.
const TOLD_SNAP := 8.0
## How many metres a second a guest's animal walks for each metre it is behind
## where the host has it: see `_step`.
const TOLD_CATCH_UP := 2.5
## How near a child an animal must be for the host to bother telling anyone, and
## the most it will tell in one go.
const TELLING_REACH := 70.0
const MAX_TOLD := 400
## Numbers in one animal's entry: where it was born (x, z), where it stands (x, z).
const STATE_FLOATS := 4

## What names an animal on both phones: where it was born, which comes out of
## the seed and the tile and so is the same on both. Where it is *now* is no
## good for that, and neither is where it lives, which a pond can move.
static func key_of(born: Vector3) -> Vector2i:
	return Vector2i(roundi(born.x * 4.0), roundi(born.z * 4.0))

## The animals near any of these places, as the host tells them: four numbers
## each — where it was born, then where it stands.
func states_near(places: Array[Vector3], reach := TELLING_REACH) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for animal in _living:
		var node: Node3D = animal["node"]
		if not is_instance_valid(node) or out.size() >= MAX_TOLD * STATE_FLOATS:
			continue
		var at := node.position
		var near := false
		for place in places:
			if Vector2(place.x - at.x, place.z - at.z).length() <= reach:
				near = true
				break
		if not near:
			continue
		var born: Vector3 = animal["born"]
		out.append_array([born.x, born.z, at.x, at.z])
	return out

## The host has said where some animals are. Those this phone has built are put
## to follow; the others — a tile not streamed in yet — are found where they
## are told when it is, a moment later.
func tell(states: PackedFloat32Array) -> void:
	var by_key: Dictionary = {}
	for animal in _living:
		by_key[key_of(animal["born"])] = animal
	for i in states.size() / STATE_FLOATS:
		var base := i * STATE_FLOATS
		var animal: Dictionary = by_key.get(key_of(Vector3(states[base], 0.0, states[base + 1])), {})
		if animal.is_empty():
			continue
		animal["told"] = Vector3(states[base + 2], 0.0, states[base + 3])
		animal["told_for"] = TOLD_FOR

## Put one animal somewhere, for the checks. The world spawns them by tile and
## by chance, which is no way to ask "what does a cat standing in the lake do".
func put_one_at(kind: StringName, at: Vector3) -> Dictionary:
	var node := AnimalKinds.build_node(kind, AnimalKinds.variant_at(at.x, at.z))
	node.position = at
	add_child(node)
	var animal := {
		"kind": kind,
		"node": node,
		"born": at,
		"home": at,
		"target": at,
		"tile": Vector2i.ZERO,
		"rest": 0.0,
		"cooldown": 0.0,
		"bob": 0.0,
		"heading": 0.0,
		"velocity": 0.0,
	}
	_living.append(animal)
	return animal

## Where an animal's feet actually rest: the ground, unless the ground here is
## the bed of a river or a lake, in which case no lower than a wade.
func _footing(x: float, z: float) -> float:
	return maxf(field.height_at(x, z), field.water_level_at(x, z) - MAX_WADE_DEPTH)

## Who lives where. Each animal belongs to the ground it is found on, which is
## how a child learns that cones are a forest thing and beavers are a river one.
func _kind_at(x: float, z: float, rng: RandomNumberGenerator) -> StringName:
	var height := field.height_at(x, z)
	# Ground kept for people takes cats and dogs and nothing else. A sheep on
	# the football pitch is funny once; twenty of them on the fairground, in
	# the pool and under the swings is a valley nobody has charge of.
	var kept := kept_for_people(x, z)
	if kept and rng.randf() < 0.55:
		return &""
	if never_for_animals(x, z):
		return &""
	if field.is_pond(x, z) or height < field.water_level_at(x, z) + 0.2:
		return &""
	if Pitch.is_levelled(x, z):
		return &""
	# Nobody lives on somebody's floor: the shop and the café are rooms, and an
	# animal put down in one is placed before any wall can be felt for.
	if PlaceSpec.indoors(x, z, field.camp_centre()):
		return &""

	# Which kinds could live at this spot at all, and then how likely each of
	# them is to be here.
	#
	# It used to be a ladder of chances written straight into the code — 0.6
	# for a beaver, 0.7 for a squirrel, 0.35 for a dog — and what fell out of
	# it was five hundred squirrels and two hundred dogs: so many that a child
	# tripped over coins and the shop stopped being something to save for. The
	# numbers come from AnimalKinds.WANTED now, through CHANCE below, and a
	# check counts the valley against them.

	# Beavers on the bank, which is where a beaver is — not in the river.
	#
	# This asked for ground within fourteen metres of the river, and the river
	# is thirty-two metres across: everything that close to it is the bed, and
	# the bed is under water, so the test above had already thrown every such
	# point away. One beaver spawned in the whole valley, and the dam they are
	# there for needs them. The band is the bank now: outside the water, within
	# a short waddle of it, and low.
	var to_river := field.distance_to_river(x, z)
	if to_river < BEAVER_BANK and height < HeightField.WATER_LEVEL + 3.0:
		if kept:
			return &""
		return AnimalKinds.BEAVER if rng.randf() < CHANCE[AnimalKinds.BEAVER] else &""

	if field.forest_density_at(x, z) > 0.3:
		if kept:
			return &""
		return AnimalKinds.SQUIRREL if rng.randf() < CHANCE[AnimalKinds.SQUIRREL] else &""

	if field.steepness_at(x, z) > 0.35 or height > 60.0:
		return &""

	# Open meadow near the middle of the world: the tame ones, and the flocks
	# and herds that make a meadow worth walking across.
	var roll := rng.randf()
	var reached := 0.0
	for kind: StringName in MEADOW:
		reached += float(CHANCE[kind])
		if roll < reached:
			return kind if Animals.belongs_at(kind, kept) else &""
	return &""

## Who lives on open ground, in the order the roll walks through them.
const MEADOW: Array[StringName] = [
	AnimalKinds.SHEEP, AnimalKinds.COW, AnimalKinds.DOG, AnimalKinds.CAT,
]

## How likely each kind is at a candidate spot of its own habitat.
##
## Worked back from AnimalKinds.WANTED and the amount of ground of each kind
## the valley has, both measured rather than guessed: the forest offers about
## 730 candidates over the whole map, the meadows about 700, and the river
## bank about 60. Change a wanted number and these have to be recomputed —
## the check that counts the population is what says so.
const CHANCE := {
	AnimalKinds.SQUIRREL: 0.41,
	AnimalKinds.SHEEP: 0.15,
	AnimalKinds.COW: 0.083,
	AnimalKinds.DOG: 0.095,
	AnimalKinds.CAT: 0.071,
	AnimalKinds.BEAVER: 0.43,
}

func _step(animal: Dictionary, delta: float) -> void:
	var node: Node3D = animal["node"]
	if not is_instance_valid(node):
		return
	# One that is already standing in a pond walks out of it. They are placed
	# on dry ground and never choose a pond to walk to, but a pond can appear
	# under one: the eastern lake was dug where a cat was already living.
	var afloat := field.is_pond(node.position.x, node.position.z)
	# On a guest's phone, where the host says it is is where it goes, by the
	# ordinary way of walking there so that its legs move. The host's animal
	# has already been turned out of any pond.
	var told := following and float(animal.get("told_for", 0.0)) > 0.0
	if told:
		animal["told_for"] = float(animal["told_for"]) - delta
		var there: Vector3 = animal["told"]
		if Vector2(there.x - node.position.x, there.z - node.position.z).length() > TOLD_SNAP:
			node.position.x = there.x
			node.position.z = there.z
		there.y = _footing(there.x, there.z)
		animal["target"] = there
		animal["rest"] = 1.0
		# A fixed 1.4x pace let a fleeing or whistled animal outrun its copy: the
		# host's dog at 4-6 m/s left the guest's one at 2.7, the gap passed
		# TOLD_SNAP within seconds and the animal slid and then jumped. The speed
		# also grows with the gap (a gap of g closes in 0.4 s), so the copy keeps
		# up with whatever the host's animal does, and still walks at a walking
		# pace when the host's one stands about.
		var gap := Vector2(there.x - node.position.x, there.z - node.position.z).length()
		animal["speed"] = clampf(
			maxf(maxf(Animals.pace_of(animal["kind"]) * 1.4, SPEED), gap * TOLD_CATCH_UP),
			SPEED, FLEE_SPEED * RACKET_FLIGHT * 1.3
		)
	elif afloat:
		_head_for_the_bank(animal)
	animal["cooldown"] = maxf(0.0, float(animal["cooldown"]) - delta)

	var to_target: Vector3 = animal["target"] - node.position
	to_target.y = 0.0
	var distance := to_target.length()
	var speed: float = animal.get("speed", SPEED)
	var moving := float(animal.get("velocity", 0.0))
	var heading := float(animal.get("heading", node.rotation.y))

	if distance < 0.4:
		moving = move_toward(moving, 0.0, ACCEL * delta)
		# Arrived: whatever it was stuck on is behind it, so the patience
		# starts afresh rather than carrying a stale count through the rest.
		animal["stuck"] = 0.0
		# Nor does a sidestep carry over to the next errand: its hold only ran
		# down while walking, so one taken on the last step before arriving
		# was still in force, frozen, when the animal set off again, and it
		# turned away from its new target towards the old detour.
		animal["hold"] = 0.0
		animal["rest"] = float(animal["rest"]) - delta
		# A cow with her head down stays where the grass is: grazing is what
		# the rest is for, and it ends when she lifts her head.
		if float(animal["rest"]) <= 0.0 and not bool(animal.get("graze", false)):
			_pick_wander(animal)
	else:
		var direction := to_target / distance
		var forward := Vector3(-sin(heading), 0.0, -cos(heading))
		if obstacles != null:
			# Lean away from whatever is ahead, and along its side, so the
			# path bends round the slide rather than ending in it.
			var push := obstacles.steer_around(node.position, forward, direction, LOOK_AHEAD)
			if push.length_squared() > 0.0:
				direction = (direction + push).normalized()
		var wanted := atan2(-direction.x, -direction.z)
		var turn_rate := float(TURN_RATES.get(animal["kind"], TURN_RATE))
		var heading_before := heading
		heading = lerp_angle(heading, wanted, 1.0 - exp(-turn_rate * delta))
		forward = Vector3(-sin(heading), 0.0, -cos(heading))
		# Speed follows how squarely the body faces where it is going, and
		# eases off on arrival, so a turn is a curve and a stop is a stop.
		var aim := clampf(forward.dot(direction), 0.0, 1.0)
		var wanted_speed := speed * (0.25 + 0.75 * aim) * clampf(distance / 1.5, 0.3, 1.0)
		moving = move_toward(moving, wanted_speed, ACCEL * delta)
		var next := node.position + forward * moving * delta
		var blocked := blocked_at(next.x, next.z, 0.15)
		# Run down whether or not it is felt for this frame: standing against
		# something, or being out of range, must not freeze a sidestep.
		animal["hold"] = maxf(0.0, float(animal.get("hold", 0.0)) - delta)
		if not blocked and moving > 0.01 and _worth_feeling_for(node.position):
			# And whatever solid the world has put in the way that no list
			# knows about: fences, gates, the rides' platforms and frames,
			# houses a child has built. Felt for ahead, and walked along
			# rather than stopped at.
			# A sidestep, once taken, is kept for a moment. Without that the
			# heading swung back at the target the frame after, the feeler
			# found the fence again, and the animal flickered along it.
			var hold := float(animal.get("hold", 0.0))
			var base: Vector3 = animal.get("way", forward) if hold > 0.0 else forward
			var way := _clear_way(animal, node, base, direction, moving * delta)
			if way != Vector3.ZERO and (way != forward) and (hold <= 0.0 or way != base):
				animal["way"] = way
				hold = SIDESTEP_HOLD
			animal["hold"] = hold
			if way == Vector3.ZERO:
				blocked = true
			elif way != forward:
				# One turn this frame, from where it started, towards the
				# sidestep instead of the target: turning towards the target
				# and then again towards the sidestep wobbled along a fence.
				heading = lerp_angle(
					heading_before, atan2(-way.x, -way.z), 1.0 - exp(-turn_rate * delta)
				)
				next = node.position + way * moving * delta
				blocked = blocked_at(next.x, next.z, 0.15)
		# And not into a pond. Only the wander picks a spot that is dry; a
		# child at the water's edge, a flight from a motorcycle or a straight
		# line across a bend all name targets over the water, and the animal
		# waded in, was turned out by the check at the top of this function,
		# and was sent back in by the next call to `watch`. One already afloat
		# is let walk, or it could never get out.
		if not blocked and not afloat and field.is_pond(next.x, next.z):
			blocked = true
		if blocked:
			# Up against something despite the steering: stand and keep
			# turning — the heading is already swinging along its side — and
			# only after a while of that want somewhere else instead.
			moving = 0.0
			animal["stuck"] = float(animal.get("stuck", 0.0)) + delta
			if float(animal["stuck"]) > STUCK_PATIENCE:
				animal["stuck"] = 0.0
				animal["target"] = node.position
				animal["rest"] = 0.2
		else:
			node.position = next
			# And it leans with the slope it is walking down. A cow going
			# downhill stayed dead level, hanging in the air at the front and
			# buried at the back, which reads as a cardboard cut-out being slid
			# along rather than an animal walking.
			_lean_with_the_ground(animal, node, delta)
			animal["stuck"] = 0.0
		node.rotation.y = heading

	animal["heading"] = heading
	animal["velocity"] = moving

	# The gait: a slow breathing bob at rest, a quicker bounce on the move,
	# both as an offset from the ground worked out fresh each frame.
	#
	# It used to be added to the animal's height with `+=`, while the ground
	# was only read again while walking. Two centimetres a frame, sixty times
	# a second, for the seconds an animal stood still: they climbed into the
	# air and stayed there. Reported as animals flying, which is what it was.
	# Big animals stride slowly. The rate was the same for every kind, so a
	# cow trotted her legs at a squirrel's cadence while her body crawled.
	var cadence := 1.0 / sqrt(maxf(AnimalKinds.size_of(animal["kind"]), 0.2))
	animal["bob"] = float(animal["bob"]) + delta * (3.0 + moving * 6.0) * cadence
	var trot := clampf(moving / Animals.pace_of(animal["kind"]), 0.0, 1.0)
	var bob := float(animal["bob"])
	var kind: StringName = animal["kind"]
	var hops := kind == AnimalKinds.SQUIRREL
	node.position.y = (
		_ground_under(animal, node.position, delta)
		# Enough to keep a long animal on a steep hill out of the ground:
		# see the note in _lean_with_the_ground.
		+ float(animal.get("lift", 0.0))
		+ sin(bob) * 0.02 * (1.0 - trot)
		+ absf(sin(bob)) * (0.02 + minf(moving, 2.5) * (0.05 if hops else 0.02)) * trot * (1.0 + 0.5 * run_of(kind, moving))
		# A dog that is being fussed hops on the spot.
		+ (absf(sin(float(animal.get("answer_t", 0.0)) * 13.0)) * 0.1 * float(animal.get("thrill", 0.0)) if kind == AnimalKinds.DOG else 0.0)
	)
	_stride(animal, node, kind, bob, trot, delta)
	_head_and_tail(animal, node, kind, bob, moving, trot, delta)

## How long an animal that has not moved trusts the ground height it read last.
const GROUND_RECHECK := 1.0

## Where an animal's feet rest, read afresh only when it has moved or a second
## has gone by.
##
## `_footing` is the whole height field — noise, the pitch, the fairground, the
## lakes, the paths — and it was asked once a frame for every animal within
## a hundred and forty metres, nearly all of them standing about grazing on
## ground that has not changed since the last frame. The second's patience is
## for the one thing that changes the ground under a standing animal, a dam
## going up. The first look is staggered by chance, so the whole valley's
## animals do not come due on the same frame.
func _ground_under(animal: Dictionary, at: Vector3, delta: float) -> float:
	var age := float(animal.get("ground_age", randf() * GROUND_RECHECK)) + delta
	var seen: Vector2 = animal.get("ground_at", Vector2(INF, INF))
	if age < GROUND_RECHECK and seen.x == at.x and seen.y == at.z:
		animal["ground_age"] = age
		return float(animal["ground"])
	var ground := _footing(at.x, at.z)
	animal["ground"] = ground
	animal["ground_at"] = Vector2(at.x, at.z)
	animal["ground_age"] = 0.0
	return ground

## Which way a leg swings with the sine of the stride: diagonal pairs for a
## walk, every leg together for the squirrel's hop. The hop used to send the
## front legs forward as the hind ones went back, which is a stretch, not a
## bound.
static func leg_phase(index: int, hops: bool) -> float:
	if hops:
		return 1.0
	return 1.0 if (index == 0 or index == 3) else -1.0

## The legs and the body as the animal walks: legs swing in diagonal pairs
## — front-left with hind-right — as far as the kind's stride, or, for the
## squirrel, front and hind together in a hop; standing, they hang straight
## and the body breathes. What made them read as toys on strings was legs
## that never moved.
func _stride(animal: Dictionary, node: Node3D, kind: StringName, bob: float, trot: float, delta: float) -> void:
	var body := node.get_node_or_null("Body") as Node3D
	if body == null:
		return
	# Found once and kept: four name lookups an animal a frame add up.
	var legs: Array = animal.get("legs", [])
	if legs.is_empty():
		for i in 4:
			var found := body.get_node_or_null("Leg%d" % i) as Node3D
			if found != null:
				legs.append(found)
		animal["legs"] = legs
	var swing_amount := float(LEG_SWINGS.get(kind, 0.45))
	var hops := kind == AnimalKinds.SQUIRREL
	var run := run_of(kind, float(animal.get("velocity", 0.0)))
	for i in legs.size():
		var leg: Node3D = legs[i]
		var pair := leg_phase(i, hops)
		# Walking, the diagonal pairs swing against each other. Running, the
		# front pair and the hind pair each go together, one behind the other,
		# and the whole stride is longer: the blend runs from one to the
		# other as the speed rises, so a cat that bolts does not keep the
		# legs of a cat that is strolling.
		var offset := 0.0
		if not hops:
			offset = lerpf(0.0, GALLOP[i] - (PI if pair < 0.0 else 0.0), run)
		var swing := sin(bob + offset) * swing_amount * (1.0 + 0.6 * run) * trot * pair
		# Eased quickly enough to keep up: a run cycles the legs at a rate the
		# walk's easing smooths away to a third of their swing, which left a
		# bolting cat with legs that barely moved.
		leg.rotation.x = lerp_angle(leg.rotation.x, swing, 1.0 - exp(-(12.0 + 150.0 * run) * delta))
	body.scale.y = 1.0 + 0.015 * sin(bob * 0.5) * (1.0 - trot)
	# The back flexes in a run, and the squirrel's whole body in its hop.
	body.rotation.x = (sin(bob) * 0.04 if hops else sin(bob + 1.0) * 0.05 * run) * trot
	# Being touched: a cat arches its back into the hand, and a squirrel sits
	# up straighter to take what it is given.
	var thrill := float(animal.get("thrill", 0.0))
	if thrill > 0.0:
		if kind == AnimalKinds.CAT:
			body.scale.y += 0.14 * thrill
		elif hops:
			body.rotation.x += 0.25 * thrill

## Where in its stride each leg is when running, front-left first: the fronts
## land together and the hinds follow them, rather than the walk's diagonals.
const GALLOP: Array[float] = [0.0, 0.5, 2.6, 3.1]

## How far into a run an animal at this speed is, 0 at a walk and 1 flat out.
## A walk is its kind's own pace; the run begins well above it, so an animal
## easing in and out of a walk never breaks into one. Before, the legs knew
## only "how fast", clamped to the walking pace, and a cat bolting from a
## motorcycle at nearly three times its pace swung them exactly as it did
## strolling.
static func run_of(kind: StringName, speed: float) -> float:
	return clampf((speed / pace_of(kind) - 1.3) / 0.9, 0.0, 1.0)

## How far the head goes down to the grass, per kind that grazes, in radians
## about the foot of the neck. Chosen so the mouth is just above the ground:
## a check measures it off the drawn head. The necks are longer now and start
## higher on the shoulder, so the head has further to go.
const GRAZE_PITCH := {
	AnimalKinds.COW: 0.85,
	AnimalKinds.SHEEP: 1.1,
}

## How far to either side the head turns to look, and how far a head turns to
## follow somebody standing near.
const LOOK_YAW := 0.95
const WATCH_RANGE := 5.0

## Beyond this the head and the tail are left as they were. A head a few
## pixels across, forty-odd metres off, is not seen to turn, and the animals
## of all the tiles round the player were each paying for it every frame.
const DETAIL_RANGE := 45.0

## The head and the tail, which are nodes of their own.
##
## Standing, an animal used to be a statue that breathed: the head was part of
## the body and the tail part of it too. Now a cow or a sheep drops her head to
## graze for several seconds at a time and lifts it to look about; the others
## turn their heads to glance round, and all of them look at a child who comes
## near; and the tail of a cat, a dog, a squirrel and a cow moves. Walking, the
## head nods with the stride.
##
## It costs a handful of arithmetic and no allocation: the two nodes are found
## once and kept, and the choice of what to do next is made when the last has
## run out, every few seconds, not every frame.
func _head_and_tail(
	animal: Dictionary, node: Node3D, kind: StringName, bob: float, moving: float, trot: float, delta: float
) -> void:
	# Far from the child, nobody sees it. Before the player is known,
	# everywhere is near, as for `_worth_feeling_for`.
	if _has_player:
		var gap := node.position - _player
		if gap.x * gap.x + gap.z * gap.z > DETAIL_RANGE * DETAIL_RANGE:
			return
	if not animal.has("head"):
		animal["head"] = node.get_node_or_null("Head")
		animal["tail"] = node.get_node_or_null("Tail")
	var head := animal["head"] as Node3D
	var tail := animal["tail"] as Node3D
	var near_you := false
	var toward_you := 0.0
	# Being cared for: how far through its answer it is (0 to 1 and back).
	var thrill := _answering(animal, delta)
	if _has_player:
		var to_player := _player - node.position
		to_player.y = 0.0
		if to_player.length_squared() < WATCH_RANGE * WATCH_RANGE:
			near_you = true
			# Relative to the body: the head turns on the neck, and no neck
			# looks straight behind.
			toward_you = clampf(
				wrapf(atan2(-to_player.x, -to_player.z) - node.rotation.y, -PI, PI), -1.1, 1.1
			)

	if head != null:
		var yaw := 0.0
		var pitch := 0.0
		var graze := bool(animal.get("graze", false))
		if moving > 0.25:
			graze = false
			animal["look_t"] = 0.0
			yaw = 0.0
			# The head nods with the stride, a little more on the big ones.
			pitch = sin(bob) * (0.06 if GRAZE_PITCH.has(kind) else 0.035) * trot
		elif near_you:
			graze = false
			animal["look_t"] = 0.0
			yaw = toward_you
		else:
			var left := float(animal.get("look_t", 0.0)) - delta
			if left <= 0.0:
				# Time to do something else. A grazer mostly grazes; a glance
				# is a second or two, grazing five to ten.
				# Only one that has arrived: one already sent somewhere else
				# would be grazing with its mind on a walk.
				var settled := (animal["target"] as Vector3).distance_to(node.position) < 0.5
				graze = GRAZE_PITCH.has(kind) and settled and randf() < 0.6
				if graze:
					left = randf_range(5.0, 10.0)
				else:
					left = randf_range(1.2, 3.5)
					# Half the glances are back to straight ahead.
					animal["look_yaw"] = randf_range(-LOOK_YAW, LOOK_YAW) if randf() < 0.6 else 0.0
					animal["look_pitch"] = randf_range(-0.12, 0.2)
			animal["look_t"] = left
			if graze:
				pitch = float(GRAZE_PITCH[kind])
				# Chewing: the head bobs a little as it works along the grass.
				pitch += sin(bob * 5.0) * 0.05
				yaw = sin(bob * 0.4) * 0.15
			else:
				yaw = float(animal.get("look_yaw", 0.0))
				pitch = -float(animal.get("look_pitch", 0.0))
		if thrill > 0.0:
			# It has been touched: the head comes up and round to the child,
			# and then does what its kind does with a hand. A cat rubs its
			# head against it, a squirrel nods as it takes the cone.
			graze = false
			animal["look_t"] = 0.0
			var t := float(animal["answer_t"])
			pitch = lerpf(pitch, -0.3, thrill)
			match kind:
				AnimalKinds.CAT:
					pitch = lerpf(pitch, 0.25, thrill)
					yaw += sin(t * 11.0) * 0.3 * thrill
				AnimalKinds.SQUIRREL:
					pitch = lerpf(pitch, -0.15 + 0.3 * sin(t * 9.0), thrill)
				AnimalKinds.DOG:
					pitch = lerpf(pitch, -0.2 + 0.1 * sin(t * 12.0), thrill)
		animal["graze"] = graze
		# `pitch` is how far down; down is a negative turn about X, since a
		# positive angle lifts what is at -Z, which is the nose.
		var blend := 1.0 - exp((-3.0 if graze else -5.0) * delta)
		animal["head_x"] = lerpf(float(animal.get("head_x", 0.0)), -pitch, blend)
		head.rotation.x = float(animal["head_x"])
		head.rotation.y = lerpf(head.rotation.y, yaw, blend)

	if tail != null:
		var glad := near_you and kind == AnimalKinds.DOG
		var rate := 1.5
		var reach := 0.0
		match kind:
			AnimalKinds.DOG:
				# A wag that is fast and wide for somebody it knows, and an
				# easy sway when it is only walking.
				rate = 11.0 if glad else 4.0
				reach = 0.6 if glad else (0.3 if moving > 0.25 else 0.12)
				# Touched, it wags with the whole hind end, hard.
				rate = lerpf(rate, 17.0, thrill)
				reach = lerpf(reach, 1.0, thrill)
			AnimalKinds.CAT:
				rate = 2.0 + moving
				reach = 0.28
			AnimalKinds.SQUIRREL:
				rate = 7.0 if moving > 0.25 else 2.5
				reach = 0.16
			_:
				# A cow's tail swishes in bursts, at flies.
				rate = 2.2
				reach = 0.12 + 0.35 * maxf(0.0, sin(bob * 0.17))
		var wag := float(animal.get("wag", 0.0)) + delta * rate
		animal["wag"] = wag
		var amount := lerpf(float(animal.get("wag_reach", reach)), reach, 1.0 - exp(-6.0 * delta))
		animal["wag_reach"] = amount
		tail.rotation.y = sin(wag) * amount
		if kind == AnimalKinds.SQUIRREL:
			# A squirrel's flicks up and down, not side to side.
			tail.rotation.x = sin(wag) * amount
			tail.rotation.y = 0.0
		elif kind == AnimalKinds.CAT:
			# A cat being stroked puts its tail straight up.
			tail.rotation.x = -0.9 * thrill

## How long an animal that has been cared for answers, in seconds: a little
## longer than the child's own reach to it, which takes about a second.
const ANSWER_FOR := 1.5

## The child has just fed, stroked, milked or shorn this animal, reaching out
## from `from`. It stops what it was doing, comes to meet the hand if it is
## further off than a short step, and answers in its own way for a moment (see
## `_head_and_tail`, `_stride` and the hop in `_step`). A beaver that has been
## given a stick takes it off towards `errand`, the dam, when it is done.
func answer(animal: Dictionary, from: Vector3, errand := Vector3.INF) -> void:
	var node: Node3D = animal["node"]
	if not is_instance_valid(node):
		return
	animal["answer"] = ANSWER_FOR
	animal["answer_t"] = 0.0
	animal["errand"] = errand
	if following:
		return
	var kind: StringName = animal["kind"]
	var gap := from - node.position
	gap.y = 0.0
	var meet := clampf(AnimalKinds.body_size(kind).z * 0.3 + 0.5, 0.8, 1.4)
	var stand := node.position
	if gap.length() > meet:
		# Near enough to be touched by a child's short arm, and no nearer than
		# the animal's own length allows. An animal stops within 0.4 of its
		# mark, so the mark is that much nearer than `meet`.
		stand = from - gap.normalized() * (meet - 0.3)
		stand.y = _footing(stand.x, stand.z)
	animal["target"] = stand
	animal["speed"] = SPEED * 1.3
	animal["rest"] = ANSWER_FOR

## Where in its answer an animal is, as a weight that rises, holds and falls
## (0 when it is not answering). Run each frame by `_head_and_tail`; the clock
## it keeps is what the tail, the hop and the arch read.
func _answering(animal: Dictionary, delta: float) -> float:
	var left := float(animal.get("answer", 0.0))
	if left <= 0.0:
		animal["thrill"] = 0.0
		return 0.0
	left = maxf(left - delta, 0.0)
	animal["answer"] = left
	var t := ANSWER_FOR - left
	animal["answer_t"] = t
	var f := t / ANSWER_FOR
	var thrill := smoothstep(0.0, 0.2, f) * (1.0 - smoothstep(0.7, 1.0, f))
	animal["thrill"] = thrill
	if left <= 0.0:
		var errand: Vector3 = animal.get("errand", Vector3.INF)
		if errand.is_finite() and not following:
			errand.y = _footing(errand.x, errand.z)
			animal["target"] = errand
			animal["speed"] = SPEED
			animal["rest"] = randf_range(2.0, 4.0)
		animal["errand"] = Vector3.INF
	return thrill

## Tip an animal to the ground under it, front to back.
##
## Sampled over the animal's own length, so a sheep notices a bank a cat walks
## over, and held to a limit so nothing stands on its nose at the foot of a
## slope.
func _lean_with_the_ground(animal: Dictionary, node: Node3D, delta: float) -> void:
	var kind: StringName = animal["kind"]
	var half := AnimalKinds.body_size(kind).z * 0.5
	var facing := node.rotation.y
	var ahead := Vector3(-sin(facing), 0.0, -cos(facing)) * half
	# The two ends are read afresh only when the animal has moved a hand's
	# breadth, turned a little, or a second has gone by. A walking animal
	# covers two or three centimetres a frame, and the ground under a body's
	# length does not change its tilt by anything the eye can see in that
	# distance (the check measures it at under half a degree); the second is
	# for a dam going up under one that is standing still.
	var seen: Vector3 = animal.get("lean_seen", Vector3(INF, INF, INF))
	var age := float(animal.get("lean_age", 0.0)) + delta
	var front: float
	var back: float
	if (
		age < GROUND_RECHECK
		and absf(facing - seen.z) < LEAN_REUSE_TURN
		and Vector2(node.position.x - seen.x, node.position.z - seen.y).length_squared()
			< LEAN_REUSE_MOVE * LEAN_REUSE_MOVE
	):
		front = animal["lean_front"]
		back = animal["lean_back"]
		animal["lean_age"] = age
	else:
		front = _footing(node.position.x + ahead.x, node.position.z + ahead.z)
		back = _footing(node.position.x - ahead.x, node.position.z - ahead.z)
		animal["lean_front"] = front
		animal["lean_back"] = back
		animal["lean_seen"] = Vector3(node.position.x, node.position.z, facing)
		animal["lean_age"] = 0.0
	# front - back, not back - front.
	#
	# Rotating about the body's own X by a positive angle lifts what is at -Z,
	# and -Z is the animal's nose: so ground that falls away ahead was making
	# her put her nose up and drive her hindquarters into the hill. On a cow
	# that is nearly half a metre of animal underground, which is how it was
	# reported — "half the cow is stuck in the ground" — and it is the same
	# sign error as the cow who came down the slope looking horizontal.
	var pitch := clampf(atan2(front - back, half * 2.0), -LEANS_TO, LEANS_TO)
	# 1 - exp(-k*delta), like the leg swing two functions up and everything else
	# eased in this project. A flat 0.2 a frame settles twice as fast on a
	# 120 Hz phone as on a 60 Hz one — and since the height an animal stands at
	# is read back off this same rotation just below, a cow on a hill stood at a
	# different height depending on the screen she was drawn on.
	node.rotation.x = lerpf(node.rotation.x, pitch, 1.0 - exp(-12.0 * delta))

	# And how high she has to stand to be on the hill rather than in it.
	#
	# The body is tipped about the point between her feet, and the tip is
	# capped at LEANS_TO — so on anything steeper than that the downhill end
	# of a long animal is left under the ground. A positive turn lifts the
	# nose by half a body length times its sine and drops the tail by the
	# same, so the height that clears both ends is the larger of the two
	# demands. On a slope gentler than the cap this comes out at nought,
	# which is what it should: a cow on a gentle hill is not on stilts.
	var leaning := sin(node.rotation.x) * half
	var stand := maxf(front - leaning, back + leaning)
	# The ground under her feet is read here and handed on to `_ground_under`,
	# which asks for the same point a few lines later in the same step and
	# would otherwise walk the whole height field again for the same number.
	var ground := _footing(node.position.x, node.position.z)
	animal["ground"] = ground
	animal["ground_at"] = Vector2(node.position.x, node.position.z)
	animal["ground_age"] = 0.0
	animal["lift"] = maxf(0.0, stand - ground)

## How far an animal may walk, and how far it may turn, before the ground at
## either end of it is read again.
const LEAN_REUSE_MOVE := 0.03
const LEAN_REUSE_TURN := 0.02

## How far an animal will tip to the ground under it.
const LEANS_TO := deg_to_rad(22.0)

## What an animal's feelers stop for: the ground layer, where the fairground,
## the bridge and the houses stand, and the props layer, where fences, posts
## and furniture are.
const FEEL_MASK := TerrainSpec.LAYER_GROUND | TerrainSpec.LAYER_PROPS
## How far either side of straight ahead an animal looks for a way past
## something solid, nearest first.
## Beyond this many metres from the player, animals do not feel for solids.
const FEEL_RANGE := 60.0
## How long, in seconds, a sidestep is kept to before looking at the target again.
const SIDESTEP_HOLD := 0.6
const SIDESTEPS: Array[float] = [0.6, 1.2, 1.8]

## Which way to walk this step: straight on if nothing solid is there, else
## the first clear bearing to one side or the other, trying the side towards
## where it wants to go first, and keeping to that side once it has picked
## one so it follows a fence along rather than dithering at it. Nothing clear
## at all comes back as zero.
##
## Every solid thing the world builds has a collider, and almost none of them
## were on the animals' own lists: a cat walked through the fairground's gate,
## sheep stood inside the rides' platforms. Asking the physics world means a
## thing built tomorrow is walked round without anybody remembering to say so.
func _clear_way(animal: Dictionary, node: Node3D, forward: Vector3, toward: Vector3, stride := 0.0) -> Vector3:
	if not node.is_inside_tree():
		return forward
	var at := node.global_position
	if not _solid_ahead(animal, at, forward, stride):
		# Only when it is the way the animal was going anyway that is clear. A
		# sidestep being held is clear by definition, and forgetting the side
		# then let the next look at the fence pick it afresh from the target's
		# bearing, which can be the other side: the animal swung to and fro.
		if float(animal.get("hold", 0.0)) <= 0.0:
			animal.erase("side")
		return forward
	var side := float(animal.get("side", 0.0))
	if side == 0.0:
		side = 1.0 if forward.cross(toward).y >= 0.0 else -1.0
	for turn in SIDESTEPS:
		for sign: float in [side, -side]:
			var way := forward.rotated(Vector3.UP, turn * sign)
			if not _solid_ahead(animal, at, way, stride):
				animal["side"] = sign
				return way
	# Boxed in on every side by something it is standing in: a house raised
	# on the spot where it was grazing. Every feeler finds the wall it is
	# inside, so it stood there for good, wanting somewhere else and never
	# able to go. Like one already afloat, one already inside is let walk.
	if _solid_at(at):
		return forward
	return Vector3.ZERO

## Is this close enough to the player to be worth asking the physics world
## about? Before the player is known, everywhere is.
func _worth_feeling_for(at: Vector3) -> bool:
	if not _has_player:
		return true
	return _nearest_watcher_squared(at) <= FEEL_RANGE * FEEL_RANGE

## Flat distance squared from a point to whichever child is nearest it: this
## phone's own, or a guest's. Without the guests, the host's animals near a
## guest were stepped a quarter as often and walked through the fences the
## guest was standing beside, and the guest was told so.
func _nearest_watcher_squared(at: Vector3) -> float:
	var best := Vector2(at.x - _player.x, at.z - _player.z).length_squared()
	for other in companions:
		best = minf(best, Vector2(at.x - other.x, at.z - other.z).length_squared())
	return best

## Is there something solid within a stride ahead of this animal? Felt at two
## heights, a low one for platforms and kerbs and one at the body, for rails.
##
## `stride` is how far the animal is about to move. The box is lengthened to
## reach that far: a long step (a hitch in the frame rate, a flight at full
## pace) otherwise jumped clean over a thin fence the box ended short of.
func _solid_ahead(animal: Dictionary, at: Vector3, way: Vector3, stride := 0.0) -> bool:
	var space := _space()
	if space == null:
		return false
	var kind: StringName = animal["kind"]
	var size := AnimalKinds.body_size(kind)
	# One box as wide as the animal, laid just ahead of its nose, from the
	# shins to the top of the body: a single line down the middle let a cow
	# pass a post a hand's breadth off it with her flank in the post.
	var low := 0.15
	var high := maxf(AnimalKinds.size_of(kind) * 0.45 + size.y * 0.5, low + 0.1)
	var depth := 0.4 + maxf(stride, 0.0)
	_feeler_shape.size = Vector3(maxf(size.x, 0.1), high - low, depth)
	var query := _feeler
	var facing := Basis(Vector3.UP, atan2(-way.x, -way.z))
	query.transform = Transform3D(
		facing, at + way * (size.z * 0.5 - 0.15 + depth * 0.5) + Vector3(0.0, (low + high) * 0.5, 0.0)
	)
	query.collision_mask = FEEL_MASK
	query.exclude = []
	# A hit on something an animal walks through anyway is looked past, a few
	# times, in case a fence stands just behind it.
	for _look in 3:
		var found := space.intersect_shape(query, 8)
		var skip := query.exclude
		var seen := false
		for hit in found:
			var thing := hit["collider"] as Object
			if thing != null and thing.has_meta(TerrainSpec.ANIMALS_IGNORE):
				skip.append(hit["rid"])
				seen = true
			else:
				return true
		if not seen:
			break
		query.exclude = skip
	return false

## Is this spot inside something solid — somewhere not to wander to?
func _solid_at(spot: Vector3) -> bool:
	var space := _space()
	if space == null:
		return false
	var query := PhysicsPointQueryParameters3D.new()
	query.position = spot + Vector3(0.0, 0.35, 0.0)
	query.collision_mask = FEEL_MASK
	for found in space.intersect_point(query, 6):
		var thing := found["collider"] as Object
		if thing != null and not thing.has_meta(TerrainSpec.ANIMALS_IGNORE):
			return true
	return false

func _space() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree():
		return null
	var viewport := get_viewport()
	if viewport == null or viewport.world_3d == null:
		return null
	return viewport.world_3d.direct_space_state

## Somewhere else nearby to wander to, and a while to settle when it arrives.
## Constant motion reads as a machine; pauses read as an animal deciding. A
## spot inside the slide or the hedge is not somewhere to wander to, so a few
## are tried; if none is clear, the animal stays where it is a little longer.
func _pick_wander(animal: Dictionary) -> void:
	if _settle_if_walled_in(animal):
		return
	var home: Vector3 = animal["home"]
	var here: Vector3 = (animal["node"] as Node3D).position
	for _try in WANDER_TRIES:
		var angle := randf() * TAU
		var distance := randf() * ROAM
		var spot := home + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
		if blocked_at(spot.x, spot.z, 0.4):
			continue
		if _solid_at(Vector3(spot.x, _footing(spot.x, spot.z), spot.z)):
			continue
		# And not onto ground kept for people, unless it is a cat or a dog.
		if not _may_stand(animal["kind"], spot) or _crosses_forbidden(here, spot):
			continue
		# Not into a pond. An animal wades a river, which is shallow and has
		# two banks; a pond is deep still water, and a cat that walked into one
		# stood there in it up to its neck with nowhere to go.
		if field.is_pond(spot.x, spot.z):
			continue
		spot.y = _footing(spot.x, spot.z)
		animal["target"] = spot
		animal["rest"] = randf_range(1.5, 5.0)
		animal["speed"] = Animals.pace_of(animal["kind"])
		return
	animal["rest"] = randf_range(1.0, 2.0)

## Send an animal to the nearest dry ground. Its home moves too — otherwise it
## wanders straight back into the water it has just come out of.
func _head_for_the_bank(animal: Dictionary) -> void:
	var node: Node3D = animal["node"]
	# Called every step while it is afloat, and each call was up to a hundred and
	# forty-four height-field samples, to choose the bank it had already chosen.
	# Kept to until it gets there or something else (a whistle, an engine)
	# names a different target.
	var chosen: Vector3 = animal.get("bank", Vector3.INF)
	if chosen != Vector3.INF and animal["target"] == chosen \
			and Vector2(chosen.x - node.position.x, chosen.z - node.position.z).length() > 1.0:
		return
	for ring in 12:
		var out := 6.0 + 8.0 * float(ring)
		for step in 12:
			var bearing := TAU * float(step) / 12.0
			var spot := node.position + Vector3(cos(bearing), 0.0, sin(bearing)) * out
			if field.is_pond(spot.x, spot.z):
				continue
			if field.height_at(spot.x, spot.z) < field.water_level_at(spot.x, spot.z) + 0.2:
				continue
			spot.y = _footing(spot.x, spot.z)
			animal["home"] = spot
			animal["target"] = spot
			animal["bank"] = spot
			animal["rest"] = 0.0
			animal["speed"] = FLEE_SPEED
			return

## Fenced in on every side? Looked for with the same feeler the walk uses, in
## eight directions. Returns the first direction with a way out, or zero.
func _way_out(animal: Dictionary) -> Vector3:
	var node: Node3D = animal["node"]
	for i in 8:
		var bearing := TAU * float(i) / 8.0
		var way := Vector3(-sin(bearing), 0.0, -cos(bearing))
		if not _solid_ahead(animal, node.position, way, PENNED_LOOK):
			return way
	return Vector3.ZERO

## Called when an animal chooses somewhere new to go. One that has chosen three
## times without getting anywhere is looked at: if a wall stands on every side
## it is "boxed", and it stops trying.
##
## A pen a child built to keep animals in is a feature, and a sheep in a sealed
## room is a pity, and the two cannot be told apart from where the walls are;
## so the animal is neither let out by magic nor left to fight the fence. It
## stands quietly, is not thirsty (it cannot reach the river), still takes food
## and a stroke from a child at the fence, and looks again every few seconds:
## the moment a piece is taken down it walks out through the gap.
func _settle_if_walled_in(animal: Dictionary) -> bool:
	if float(animal.get("told_for", 0.0)) > 0.0:
		return false
	var node: Node3D = animal["node"]
	var last: Vector3 = animal.get("picked_at", Vector3.INF)
	animal["picked_at"] = node.position
	var boxed := bool(animal.get("boxed", false))
	if not boxed:
		if last == Vector3.INF or Vector2(
			node.position.x - last.x, node.position.z - last.z
		).length() > PENNED_PROGRESS:
			animal["unmoved"] = 0
			return false
		animal["unmoved"] = int(animal.get("unmoved", 0)) + 1
		if int(animal["unmoved"]) < PENNED_AFTER:
			return false
		animal["unmoved"] = 0
	var out := _way_out(animal)
	if out == Vector3.ZERO:
		animal["boxed"] = true
		animal["target"] = node.position
		animal["rest"] = PENNED_RECHECK
		return true
	if boxed:
		# A piece has come down: leave by it.
		animal["boxed"] = false
		var spot := node.position + out * PENNED_EXIT
		spot.y = _footing(spot.x, spot.z)
		animal["target"] = spot
		animal["rest"] = 1.0
		animal["speed"] = Animals.pace_of(animal["kind"])
		return true
	return false

## Picks that get nowhere before a look is taken, how far counts as getting
## somewhere, how far the feeler looks, how often a boxed animal looks again and
## how far it heads out through a gap.
const PENNED_AFTER := 3
const PENNED_PROGRESS := 0.8
const PENNED_LOOK := 1.0
const PENNED_RECHECK := 2.5
const PENNED_EXIT := 3.0

## May this kind be sent to stand here? The wander already asks; so must
## everything else that names a spot for an animal to go to, or a whistle, a
## friendly child or a motorcycle walks sheep onto the pitch and cows into the
## fairground, which nothing is meant to wander onto.
func _may_stand(kind: StringName, at: Vector3) -> bool:
	return (
		Animals.belongs_at(kind, kept_for_people(at.x, at.z))
		and not never_for_animals(at.x, at.z)
	)

## Called every frame with where the player is and what they are carrying.
##
## The animals watch rather than being told: nothing in the player or the
## inventory knows that animals exist.
## How long a whistle keeps animals coming, and how far it carries. It reaches
## much further than NOTICE because the point of the whistle is to bring in
## something you cannot see yet.
const WHISTLE_TIME := 6.0
const WHISTLE_RANGE := 46.0

var _whistle := 0.0

## How long an animal that is coming to the child, and is held against a wall,
## stands still before it tries for the child again.
const WAIT_AT_A_WALL := 3.0

## Blow the whistle. Every animal within earshot comes, shy ones included —
## which is the whole point: the squirrel is otherwise nearly uncatchable.
func call_animals() -> int:
	_whistle = WHISTLE_TIME
	var heard := 0
	for animal in _living:
		var node: Node3D = animal["node"]
		if is_instance_valid(node):
			heard += 1
	return heard

func whistle_active() -> bool:
	return _whistle > 0.0

func watch(player_position: Vector3, inventory: Inventory) -> void:
	_whistle = maxf(0.0, _whistle - get_process_delta_time())
	# On a guest's phone the host's animals have decided already.
	if following:
		return
	for animal in _living:
		var node: Node3D = animal["node"]
		if not is_instance_valid(node):
			continue
		# One that is walled in stays put: sent towards a child, a whistle or
		# away from an engine it can only press against the fence.
		if bool(animal.get("boxed", false)):
			continue
		var kind: StringName = animal["kind"]
		var offset := player_position - node.position
		offset.y = 0.0
		var distance := offset.length()
		var called := _whistle > 0.0 and distance <= WHISTLE_RANGE
		# An engine sends everything away — the tame ones, the shy ones and the
		# ones that were coming to be fed. This is what a motorcycle costs.
		if racket and distance <= RACKET_RANGE:
			var bolt := node.position + offset.normalized() * -1.0 * ROAM
			var den: Vector3 = animal["home"]
			if bolt.distance_to(den) > ROAM * 2.2 or not _may_stand(kind, bolt):
				bolt = den
			bolt.y = _footing(bolt.x, bolt.z)
			animal["target"] = bolt
			animal["speed"] = FLEE_SPEED * RACKET_FLIGHT
			animal["rest"] = 0.6
			continue
		if distance > NOTICE and not called:
			continue

		var wanted := AnimalKinds.want(kind)
		var offered := wanted == &"" or inventory.count(wanted) > 0
		# A whistled animal comes whether or not you are holding what it wants,
		# and whether or not it is shy. Otherwise the whistle would do nothing
		# for the squirrel, which is the animal it exists for.
		var tame := called or friends.has(kind) or offered

		if tame:
			# Come and meet the child, but stop short rather than walking into
			# them, which looks like a bug rather than like interest. Not onto
			# ground kept for people, though: a child standing on the football
			# pitch is not a reason for a cow to walk onto it.
			var meeting := player_position - offset.normalized() * REACH * 0.7
			# Held against a wall or a doorpost on the way to the child for
			# a moment already: stand and wait a few seconds rather than
			# re-aiming at the same spot every frame, which kept it pressing
			# on the wall until the child moved.
			if float(animal.get("stuck", 0.0)) > STUCK_PATIENCE * 0.5:
				animal["target"] = node.position
				animal["rest"] = WAIT_AT_A_WALL
				animal["waiting_until"] = Time.get_ticks_msec() + int(WAIT_AT_A_WALL * 1000.0)
				continue
			if int(animal.get("waiting_until", 0)) > Time.get_ticks_msec():
				continue
			if distance > REACH * 0.8 and _may_stand(kind, meeting):
				animal["target"] = meeting
				animal["target"].y = _footing(animal["target"].x, animal["target"].z)
				animal["speed"] = SPEED * (1.9 if called else 1.3)
				animal["rest"] = 0.5
			continue

		var shy: float = AnimalKinds.shyness(kind)
		if shy <= 0.0 or distance > NOTICE * (0.4 + shy * 0.6):
			continue
		# Back away, keeping to its own patch so it does not flee to the horizon
		# and vanish from the world.
		var home: Vector3 = animal["home"]
		var away := node.position + offset.normalized() * -1.0 * ROAM * 0.6
		if away.distance_to(home) > ROAM * 1.6 or not _may_stand(kind, away):
			away = home
		away.y = _footing(away.x, away.z)
		animal["target"] = away
		animal["speed"] = FLEE_SPEED * shy
		animal["rest"] = 0.4

## Every animal currently alive near a point. Read by the voices, which want to
## pick one at random to speak rather than the nearest.
func living_near(at: Vector3, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for animal in _living:
		var node = animal.get("node")
		if node == null or not is_instance_valid(node):
			continue
		if (node as Node3D).global_position.distance_to(at) <= reach:
			out.append(animal)
	return out

## The animal nearest the player that can be cared for right now, or empty.
func nearest_caring(player_position: Vector3, inventory: Inventory) -> Dictionary:
	var best := {}
	var best_distance := REACH
	for animal in _living:
		var node: Node3D = animal["node"]
		if not is_instance_valid(node) or float(animal["cooldown"]) > 0.0:
			continue
		# Out of reach first, before anything is asked about what it wants:
		# this runs every frame for every animal in the valley, and nearly all
		# of them are a long way off. Asking each whether it was thirsty meant
		# a look-up on the river's distance for every one of them.
		var distance := node.position.distance_to(player_position)
		if distance > best_distance:
			continue
		# An animal we cannot feed may still be one we can water, and the caller
		# decides which. Filtering on food alone hid every thirsty squirrel from
		# a player who had a full bottle but no cones.
		var kind: StringName = animal["kind"]
		# Livestock gives a thing rather than coins: wool from a sheep, milk
		# from a cow. A sheep is no use without shears, so it does not offer
		# itself to a child who has none.
		if AnimalKinds.gives(kind) == ItemKinds.WOOL and not has_shears:
			continue
		# Milk is drunk on the spot, so a child who is not tired would spend the
		# cow's two minutes on nothing.
		if AnimalKinds.gives(kind) == &"milk" and not needs_milk:
			continue
		var wanted := AnimalKinds.want(kind)
		if wanted != &"" and inventory.count(wanted) <= 0 and not (is_thirsty(animal) and has_water):
			continue
		best_distance = distance
		best = animal
	return best

## Whether the child has water to pour, and whether milk would do them any good.
## Set by the game each frame, like `has_shears`. A thirsty animal is only
## offered to a child with no food for it if there is a drink to give.
var has_water := true
var needs_milk := true

## Why the animal nearest the player, within reach, cannot be helped right now,
## so the care button can say so in a picture: `{"animal": ..., "why": ...}` or
## empty. `why` is &"rest" (on its cooldown), &"shears" (a sheep, and none),
## &"item" (it wants a stick or a cone and the bag has none) or &"full" (a cow,
## and the child is not tired). Only asked when `nearest_caring` found nobody.
func nearest_blocked(player_position: Vector3, inventory: Inventory) -> Dictionary:
	var best := {}
	var best_distance := REACH
	for animal in _living:
		var node: Node3D = animal["node"]
		if not is_instance_valid(node):
			continue
		var distance := node.position.distance_to(player_position)
		if distance > best_distance:
			continue
		var kind: StringName = animal["kind"]
		var why := &""
		if float(animal["cooldown"]) > 0.0:
			why = &"rest"
		elif AnimalKinds.gives(kind) == ItemKinds.WOOL and not has_shears:
			why = &"shears"
		elif AnimalKinds.gives(kind) == &"milk" and not needs_milk:
			why = &"full"
		elif AnimalKinds.want(kind) != &"" and inventory.count(AnimalKinds.want(kind)) <= 0:
			why = &"item"
		if why == &"":
			continue
		best_distance = distance
		best = {"animal": animal, "why": why}
	return best

## Thirst is separate from hunger: an animal far from the river wants a drink,
## and that is what makes carrying a bottle worth the twelve coins. Animals that
## live in the water are never thirsty, which is the joke and also the rule.
## How far from the river a beaver will settle. Past the water's own width, or
## the answer is the riverbed.
const BEAVER_BANK := 46.0

const THIRSTY_DISTANCE := 60.0

func is_thirsty(animal: Dictionary) -> bool:
	if animal.is_empty() or float(animal["cooldown"]) > 0.0:
		return false
	var kind: StringName = animal["kind"]
	if kind == AnimalKinds.BEAVER:
		return false
	# Nor one that is fenced in: it cannot walk to the river, so a thirst it
	# cannot do anything about would only be a nag. It can still be fed.
	if bool(animal.get("boxed", false)):
		return false
	# Nor livestock, which already has its own errand. A meadow cow far from the
	# river was "thirsty", so a child with a bottle who came to milk her or
	# shear a sheep poured water over her instead — no coins, no milk, no wool,
	# the bottle emptied and the hundred-second cooldown spent.
	if AnimalKinds.gives(kind) != &"":
		return false
	var node: Node3D = animal["node"]
	if not is_instance_valid(node):
		return false
	return field.distance_to_river(node.position.x, node.position.z) > THIRSTY_DISTANCE

## Give it a drink. Pays the same as feeding, and starts the same cooldown, so
## water is an alternative to food rather than a way around the cooldown.
func water_for(animal: Dictionary) -> int:
	if animal.is_empty() or float(animal["cooldown"]) > 0.0:
		return 0
	var kind: StringName = animal["kind"]
	animal["cooldown"] = AnimalKinds.cooldown(kind)
	var coins := AnimalKinds.coins(kind)
	var node: Node3D = animal["node"]
	cared_for.emit(kind, coins, node.position)
	if not friends.has(kind):
		friends[kind] = true
		befriended.emit(kind)
	return coins

## Feed or stroke it. Returns the coins earned, or zero.
func care_for(animal: Dictionary, inventory: Inventory) -> int:
	if animal.is_empty():
		return 0
	# The cooldown is checked here and not only in nearest_caring, because this
	# is the function that pays out. Guarding only the "who is nearby" query
	# left the payout itself open: two care presses landing in the same frame,
	# or any caller holding on to an animal it found a moment ago, would be paid
	# twice for one animal.
	if float(animal["cooldown"]) > 0.0:
		return 0
	var kind: StringName = animal["kind"]
	var wanted := AnimalKinds.want(kind)
	if wanted != &"":
		if not inventory.spend({wanted: 1}):
			return 0

	animal["cooldown"] = AnimalKinds.cooldown(kind)
	var coins := AnimalKinds.coins(kind)
	# What livestock hands over. The caller takes it from here rather than
	# from the coins, which are zero for these.
	last_gift = AnimalKinds.gives(kind)
	var node: Node3D = animal["node"]
	cared_for.emit(kind, coins, node.position)

	if not friends.has(kind):
		friends[kind] = true
		befriended.emit(kind)
	return coins

## What the last animal cared for handed over — an item rather than coins, for
## the sheep and the cow — or nothing.
var last_gift := &""

func to_data() -> Array:
	return friends.keys()

func from_data(kinds: Array) -> void:
	friends.clear()
	for kind in kinds:
		# Only kinds this game knows: a save from a version that had another
		# animal, or a damaged one, must not leave a friend nobody can see.
		if (kind is String or kind is StringName) and AnimalKinds.INFO.has(StringName(kind)):
			friends[StringName(kind)] = true
