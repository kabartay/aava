class_name Mounts
extends Node3D

## The horse that waits in the valley, and the bicycle once it is bought.
##
## Both are one node holding a mesh and a position. Riding is not a physics
## problem here: the player keeps its own body and the mount follows it, which
## avoids the whole class of bugs where a character controller is parented to a
## moving object and inherits its rotation.
##
## The horse stands where the world puts it and stays there until ridden. The
## bicycle appears at the camp once bought, because a bicycle that spawns
## wherever you happened to be standing feels like a cheat rather than a thing
## you own.

signal mounted(kind: StringName)
signal dismounted(kind: StringName)

## How close you must be to get on.
const REACH := 3.2

var field: HeightField
var riding := &""
## Which way each mount is pointed, remembered rather than read back off its
## basis: a basis with pitch and roll in it does not decompose into the
## heading that was put into it, and every mount here is tipped to its ground.
var _facings: Dictionary = {}

## Which way is up for this mount — its own up, not the world's.
##
## A mount lies over to the ground it is standing on, so the saddle on its back
## is not directly above the point it stands on: it is above it *and off to one
## side*. Whoever puts a rider in that saddle has to be told which way the
## horse thinks up is, rather than working it out from the rider's own lean,
## which is sampled over a different distance, clamped, and eased at a
## different rate — and so is never quite the same angle.
func up_of(kind: StringName) -> Vector3:
	if not _nodes.has(kind):
		return Vector3.UP
	var node: Node3D = _nodes[kind]
	if not is_instance_valid(node):
		return Vector3.UP
	# The ground's up, not the machine's: the lean into a corner is about the
	# line its tyres touch, and the rider is leaned with it by their own bank,
	# so counting it here as well would lean them twice.
	var bank := _bank if kind == riding else 0.0
	return (node.transform.basis * Basis(Vector3.BACK, -bank)).y.normalized()

## Which way a mount is pointed.
func facing_of(kind: StringName) -> float:
	return float(_facings.get(kind, 0.0))

## Whether the child owns a saddle. Set by the game from the purse, because a
## horse does not know what is in a shop and Mounts must not depend on one.
##
## A saddled horse takes ground a bareback one slides off: the steep shoulders
## between the valley floor and the shelves above it. It is the only thing in
## the shop that makes the map bigger rather than the journey shorter.
var saddled := false

## How much steeper a slope a saddle lets a horse take.
const SADDLE_GRIP := 0.22

var _nodes: Dictionary = {}
var _positions: Dictionary = {}

func _init(height_field: HeightField) -> void:
	# Animated in _process, so the engine's physics interpolation must not
	# touch it. See LESSONS.md: with interpolation on, a node's transform is
	# sampled once a physics tick and drawn a tick late, which throws away
	# everything moved between ticks — sixty-hertz motion on a hundred-and-
	# twenty-hertz screen, which is the flicker a child described as the world
	# coming in frames.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	field = height_field

## Put a mount into the world. Called for the horse and the boats at the
## start, and for the bicycle when it is bought. `kind` is a mount id — see
## MountKinds.kind_of. `facing` turns it, for a boat pointed out at the water.
func place(kind: StringName, at: Vector3, facing := 0.0) -> void:
	if _nodes.has(kind):
		var existing: Node3D = _nodes[kind]
		if is_instance_valid(existing):
			existing.queue_free()

	var node := MountKinds.build_node(kind)
	# Solid while it stands. The horse could be walked through, which from
	# the phone read as the horse not being there.
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = TerrainSpec.LAYER_PROPS
	# Animals already walk round a standing mount through Mounts.blocks().
	body.set_meta(TerrainSpec.ANIMALS_IGNORE, true)
	var box: Array = MountKinds.body_box(kind)
	var shape := BoxShape3D.new()
	shape.size = box[0]
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = Vector3(0.0, float(box[1]), 0.0)
	body.add_child(collider)
	node.add_child(body)
	add_child(node)
	var grounded := at
	grounded.y = _rest_height(kind, at)
	# Set through `position` rather than `global_position`: this node sits at
	# the world's origin, so the two are the same number, and asking for a
	# global transform before this node is itself in the tree is an error
	# Godot prints and then quietly answers with the identity.
	node.position = grounded
	# A parked machine lies on the ground it is parked on. One height sample
	# put the whole thing at the height of its middle, so on a slope one end
	# was buried and the other in the air.
	node.transform.basis = _lie_on_the_ground(grounded, facing, kind)
	_facings[kind] = facing
	_nodes[kind] = node
	_positions[kind] = grounded
	_blockers_stale = true
	_register(kind, node)

## Where a mount rests: on the ground, or, for a boat, on the water wherever
## the ground is under it. A boat left in the shallows sat on the bed with
## its hull half under, until this.
func _rest_height(kind: StringName, at: Vector3) -> float:
	# The surface it is standing on, which over the crossing is the deck and
	# not the riverbed three metres below it.
	var ground := field.standing_height_at(at.x, at.z, at.y)
	var level := field.water_level_at(at.x, at.z)
	if MountKinds.floats(kind):
		return maxf(ground, level)
	# A horse in water over its head swims: it floats with most of its barrel
	# under and its withers clear, rather than walking along the bottom. It
	# used to walk the bottom while its rider floated at the surface, and the
	# two came apart with a gap of open water between them.
	if swims(kind) and level - ground > MountKinds.HORSE_SWIMS_AT:
		return level - MountKinds.HORSE_DRAUGHT
	return ground

## Whether this mount swims when the water is deep: a horse does, a bicycle
## does not go in at all, and a boat is already on the surface.
static func swims(kind: StringName) -> bool:
	return MountKinds.fords_water(kind) and not MountKinds.floats(kind)

## Is this mount swimming where it stands right now? Read by the game, which
## has to hold the rider in the saddle rather than let them float free.
func afloat(kind: StringName, at: Vector3) -> bool:
	if not swims(kind):
		return false
	# Not while it is on the crossing.
	#
	# The water under the arch is three metres deep and a horse standing on the
	# planks over it is in none of it. Asked without this, a horse ridden
	# across the bridge was declared to be swimming: its rider was held down at
	# the waterline, the horse was put in the river at its own draught, and the
	# child carried on over on the deck without it. The bridge is not permeable
	# — this was the one question about it that had never been asked.
	#
	# standing_height_at already carries the same fact for anything on wheels,
	# and the comment above it describes this exact failure happening to a
	# motorcycle. A horse has a second door into the water that nothing else
	# here has, and it was not fitted with the same lock.
	if field.is_on_the_bridge(at):
		return false
	return (
		field.water_level_at(at.x, at.z) - field.height_at(at.x, at.z)
		> MountKinds.HORSE_SWIMS_AT
	)

## Whether a rider is held to the ground under their mount. Not in a boat: the
## water is under the hull, and the ground under the water is the bed. A rider
## held to the bed in anything shallower than about a metre sat below the
## surface, wet to the chest in a boat that was floating, and the pond's wading
## depth, where every boat waits, is exactly that.
static func held_to_the_ground(kind: StringName) -> bool:
	return not MountKinds.floats(kind)

## Where a rider *stands* while their mount swims — which is where the horse
## itself is, not where its saddle is.
##
## A rider's body is drawn `MountKinds.eye_lift` above their own position:
## on land they stand on the ground the horse stands on and the drawing puts
## them in the saddle. Held at the saddle's own height instead, that lift was
## added a second time and the child floated a body's length above the horse.
static func saddle_afloat(level := HeightField.WATER_LEVEL) -> float:
	return level - MountKinds.HORSE_DRAUGHT

## Launch `count` boats round the shore of a pond, each where the water is
## about `depth` deep — wading depth, so a child walks out to one — and each
## pointed out across the water. The shore is found by walking out from the
## middle of the pond along each bearing until the bed comes up to the depth.
func launch_boats(pond: int, count: int, depth := 0.7) -> void:
	var offset := pond * Lakes.POND_STRIDE
	var centre := Vector3(Lakes.PONDS[offset], 0.0, Lakes.PONDS[offset + 1])
	var reach := Lakes.PONDS[offset + 2] * (1.0 + Lakes.WOBBLE) + 4.0
	for i in count:
		var bearing := TAU * float(i) / float(count) + 0.4
		var direction := Vector3(cos(bearing), 0.0, sin(bearing))
		# The spot whose water is nearest the wading depth wanted, rather than
		# the last one deeper than it: the pond's shelf steepened when the
		# valley's dry ground was held above the waterline, and a half-metre
		# stride along it could step straight past the depth being looked for.
		var spot := centre
		var closest := 1e9
		var walked := 0.25
		while walked < reach:
			var probe := centre + direction * walked
			var under := field.water_level_at(probe.x, probe.z) - field.height_at(probe.x, probe.z)
			if under > 0.0 and absf(under - depth) < closest:
				closest = absf(under - depth)
				spot = probe
			walked += 0.25
		# Facing the middle of the pond: rotation about Y that sends -Z to
		# -direction.
		place(MountKinds.boat_id(i), spot, atan2(direction.x, direction.z))

## How many boats there are. For the checks.
func boat_count() -> int:
	var count := 0
	for kind in _nodes:
		if MountKinds.boat_index(kind) >= 0 and is_instance_valid(_nodes[kind]):
			count += 1
	return count

func exists(kind: StringName) -> bool:
	return _nodes.has(kind) and is_instance_valid(_nodes[kind])

func position_of(kind: StringName) -> Vector3:
	return _positions.get(kind, Vector3.ZERO)

## Where the nearest mount of a kind stands that a child could walk to and
## ride — not the one being ridden, nor one somebody else is on — or
## Vector3.INF if there is none. For the map's horse.
func nearest_standing(kind: StringName, from: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_distance := INF
	for id in _nodes:
		if MountKinds.kind_of(id) != kind or id == riding or _remote.has(id) or not exists(id):
			continue
		var at: Vector3 = _positions[id]
		var distance := Vector2(at.x - from.x, at.z - from.z).length()
		if distance < best_distance:
			best_distance = distance
			best = at
	return best

## The mount within reach, or an empty name. Never returns one already ridden.
## Sell one of a kind back: the one at the shop door if there is one there,
## and otherwise the one furthest from the child — that being the one they have
## decided they are not walking back for.
##
## Never the one being ridden: the game gets a child off a machine before
## selling it, and one sold from under them left them riding nothing at
## sixteen metres a second.
func sell_one(kind: StringName, from: Vector3) -> bool:
	var chosen := &""
	var furthest := -1.0
	for id in _nodes:
		if MountKinds.kind_of(id) != kind or not is_instance_valid(_nodes[id]):
			continue
		if _in_use(id):
			continue
		var node: Node3D = _nodes[id]
		var distance := node.global_position.distance_to(from)
		if distance > furthest:
			furthest = distance
			chosen = id
	if chosen == &"":
		return false
	_forget(chosen)
	return true

## Being ridden, by this child or by a visitor. A visitor's is hidden here and
## sits wherever they are, which may well be the furthest, and the shop took
## the other child's ride out from under them and left the one for sale
## standing.
func _in_use(id: StringName) -> bool:
	return id == riding or _remote.has(id)

## Whether the shop could take one of this kind away right now. The game asks
## before it pays: when every one of them is being ridden none can be sold, and
## the coins were paid all the same with the machine left standing, to be saved
## and ridden by a child who no longer owned it.
func can_sell_one(kind: StringName) -> bool:
	for id in _nodes:
		if MountKinds.kind_of(id) == kind and is_instance_valid(_nodes[id]) and not _in_use(id):
			return true
	return false

## Everything this node knows about one mount, gone.
##
## Selling took away the drawn machine and nothing else. Where it stood was
## still remembered, and where it stood is what is saved — so the next time the
## game was opened the machine was put back, the coins it was sold for were
## still in the purse, and a bicycle could be sold once and kept for ever.
func _forget(id: StringName) -> void:
	var node: Node3D = _nodes.get(id)
	if is_instance_valid(node):
		node.queue_free()
	_nodes.erase(id)
	_rigs.erase(id)
	_horses.erase(id)
	_boats.erase(id)
	_positions.erase(id)
	_facings.erase(id)
	_waiting_to_be_solid.erase(id)
	_found_blocked_at.erase(id)
	_remote.erase(id)
	_blockers_stale = true
	if _settling == id:
		_settling = &""

## Is a machine or an animal standing here, close enough to be in the way?
##
## Asked by the animals, which move by their own reckoning and not by physics:
## a sheep walked straight through a parked quad, because the only things they
## knew to walk round were the furniture of the places and a short list of what
## the world had built. A mount is neither, and it moves about.
##
## The ridden one does not count. A child is standing in it.
func blocks(x: float, z: float, margin: float) -> bool:
	if _blockers_stale:
		_rebuild_blockers()
	# Flat triples of x, z and girth for the mounts that count, so the walk is
	# over numbers already in hand and not a dictionary, a node and a lookup per
	# mount. The box round each goes first, as it always did: a pair of
	# subtractions turns most of them away without a square root.
	var blockers := _blockers
	var at := 0
	var end := blockers.size()
	while at < end:
		var reach := blockers[at + 2] + margin
		var dx := x - blockers[at]
		var dz := z - blockers[at + 1]
		at += 3
		if dx > reach or dx < -reach or dz > reach or dz < -reach:
			continue
		if dx * dx + dz * dz < reach * reach:
			return true
	return false

## Where the mounts that can block stand, as x, z, girth in turn. Rebuilt
## when `_blockers_stale` says something it was built from has moved: a mount
## placed, forgotten, dropped by a drifting current or moved to a clear spot,
## or one gaining or losing a rider (the child's, or a visitor's). The ridden
## mount moves every frame and is not in the list, so carrying it does not
## spoil the list. This node sits at the world's origin, so a mount's position
## is its global position (see `place`).
var _blockers := PackedFloat64Array()
var _blockers_stale := true

func _rebuild_blockers() -> void:
	_blockers_stale = false
	_blockers.clear()
	for id in _nodes:
		var node: Node3D = _nodes[id]
		if id == riding or not is_instance_valid(node) or _remote.has(id):
			continue
		_blockers.append(node.position.x)
		_blockers.append(node.position.z)
		_blockers.append(MountKinds.girth(id))

## The plain scan `blocks` replaced, kept for the checks to prove the list
## gives the same answer.
func blocks_plainly(x: float, z: float, margin: float) -> bool:
	for id in _nodes:
		var node: Node3D = _nodes[id]
		if id == riding or not is_instance_valid(node) or _remote.has(id):
			continue
		var reach := MountKinds.girth(id) + margin
		var dx := x - node.position.x
		var dz := z - node.position.z
		if dx > reach or dx < -reach or dz > reach or dz < -reach:
			continue
		if dx * dx + dz * dz < reach * reach:
			return true
	return false

## Mounts somebody else is riding, in another phone, by id.
##
## Such a mount goes where its rider goes, on this phone as on theirs, and is
## not drawn here: the visitor is drawn on a copy of it (see Visitors), which
## glides with them. It is not solid, nobody can get on it, and animals do not
## walk round it — it is as taken as one the child is riding.
var _remote: Dictionary = {}

func is_ridden_elsewhere(id: StringName) -> bool:
	return _remote.has(id)

## Somebody else is on this mount, and has just said where. Not while this
## child is on it: this phone does not take it from under them, and says so by
## returning false. Who gives way when two children got on in the same moment
## is not decided here but by the game (see Session.gives_way_on_a_mount), the
## same way on both phones.
func ride_remote(id: StringName, at: Vector3, facing: float) -> bool:
	if id == riding or not exists(id):
		return false
	var node: Node3D = _nodes[id]
	if not _remote.has(id):
		_remote[id] = true
		_blockers_stale = true
		_set_solid(id, false)
		_waiting_to_be_solid.erase(id)
		node.visible = false
	_stand_at(id, at, facing)
	return true

## Their rider got off, or went home: it is drawn and solid again, where it is
## if that is somewhere it can stand.
##
## "Where it is" is where its rider last was, which is not a place anybody
## chose for a machine: a rider who left the valley mid-ride left it among
## the trees, in a wall the other child built since, or on top of another
## machine, and the solid box that came back with it was round somebody's legs.
## It is set to the nearest clear ground instead (see `_clear_spot_near`).
func release_remote(id: StringName) -> void:
	if not _let_go_of(id):
		return
	var facing: float = _facings.get(id, 0.0)
	var spot := _clear_spot_near(id, _positions[id], facing)
	if spot != _positions[id]:
		_stand_at(id, spot, facing)

## Draw it and make it solid again, without choosing where. False if it was not
## somebody else's.
func _let_go_of(id: StringName) -> bool:
	if not _remote.erase(id) or not exists(id):
		return false
	_blockers_stale = true
	(_nodes[id] as Node3D).visible = true
	_waiting_to_be_solid[id] = true
	# Not `_settling = id`: there is one slot for the horse being eased back to
	# standing, and it belongs to the one this child got off. A guest's horse was
	# never strided on this phone, so it has nothing to settle, and taking the
	# slot left the child's own horse with its legs cocked out for good.
	return true

## The most of one kind of mount a valley holds: a herd of twenty is the most it
## has (see Session.MAX_MOUNT_NUMBER).
const MAX_OF_A_KIND := 20

func _count_of_kind(kind: StringName) -> int:
	var count := 0
	for id: StringName in _nodes:
		if MountKinds.kind_of(id) == kind and is_instance_valid(_nodes[id]):
			count += 1
	return count

## Somebody else got off a mount and left it here. A mount this phone has never
## heard of — a machine bought on the other one — is put into the valley.
##
## Not blindly where they say: their phone chose the spot with its own
## machines and its own copy of the valley, and a machine of this phone's, or a
## wall built a moment ago, may stand there now. The host's phone is the one
## that decides (see Main._on_remote_parked): it moves the machine to clear
## ground and sends the spot it chose back, and a guest, who is `told_by_the_host`,
## takes that spot as it is so that both phones have the machine in one place.
func park_remote(id: StringName, at: Vector3, facing: float, told_by_the_host := false) -> void:
	if id == riding or not RespawnSpot.in_the_world(at):
		return
	# A peer cannot fill the valley with machines: one a kind has that many of
	# already is not given another, however it is numbered.
	if not exists(id) and _count_of_kind(MountKinds.kind_of(id)) >= MAX_OF_A_KIND:
		return
	var was_ridden := _remote.has(id) and exists(id)
	var from := (_nodes[id] as Node3D).global_position if was_ridden else Vector3.ZERO
	_let_go_of(id)
	var spot := at if told_by_the_host else _clear_spot_near(id, at, facing)
	if not exists(id):
		place(id, spot, facing)
		return
	_stand_at(id, spot, facing)
	if was_ridden and MountKinds.kind_of(id) == MountKinds.HORSE:
		_glide(id, from)

## The nearest ground a mount can be put down on without standing in something:
## `at` itself if that is clear, else a ring of eight bearings a stride and
## further out, the first that is dry, not a cliff, in the world and clear of
## everything `spot_is_clear` knows. Nowhere clear leaves it where it was, to be
## unsolid until the ground is (see `watch`), as a dismounted machine is.
##
## Bearings start from the way the machine faces, so that the answer is the
## same on any phone that asks with the same valley.
func _clear_spot_near(kind: StringName, at: Vector3, facing: float) -> Vector3:
	if MountKinds.floats(kind) or spot_is_clear(kind, at):
		return at
	for reach: float in CLEAR_SEARCH:
		for step in 8:
			var bearing := facing + TAU * float(step) / 8.0
			var spot := at + Vector3(cos(bearing), 0.0, -sin(bearing)) * reach
			if RespawnSpot.in_the_world(spot) and _is_dry_footing(spot) and spot_is_clear(kind, spot):
				return spot
	return at

## Where a child who has just given a machine up can stand beside it: the same
## rings and bearings as `_clear_spot_near`, but never the machine's own spot,
## which the other child is on. Starts to the right of the way it faces, as a
## getting-off does (see `_where_to_leave_it`). Nowhere clear is a stride to the
## right all the same, which is beside it if not tidy.
func spot_beside(kind: StringName, at: Vector3, facing: float) -> Vector3:
	for reach: float in CLEAR_SEARCH:
		for step in 8:
			var bearing := facing + TAU * float(step) / 8.0
			var spot := at + Vector3(cos(bearing), 0.0, -sin(bearing)) * reach
			if RespawnSpot.in_the_world(spot) and _is_dry_footing(spot) and spot_is_clear(kind, spot):
				return spot
	return at + Vector3(cos(facing), 0.0, -sin(facing)) * CLEAR_SEARCH[0]

## How far out `_clear_spot_near` looks, in metres: a stride aside, then
## further, as far as a child would push a bicycle to be rid of it.
const CLEAR_SEARCH: Array[float] = [1.8, 2.9, 4.0, 5.5, 7.5]

## Every mount in the valley as the host has it, replacing this phone's own.
## The guest's own come back with the reload that ends the visit.
func adopt(data: Dictionary) -> void:
	for id in _nodes.keys():
		if id != riding:
			_forget(id)
	_remote.clear()
	_blockers_stale = true
	from_data(data)

func _stand_at(id: StringName, at: Vector3, facing: float) -> void:
	var node: Node3D = _nodes[id]
	var spot := at
	spot.y = _rest_height(id, at)
	node.position = spot
	node.transform.basis = _lie_on_the_ground(spot, facing, id)
	_facings[id] = facing
	_positions[id] = spot
	_blockers_stale = true

## The node a mount is drawn as. For the checks, and for anything that needs
## to reach inside it.
func node_of(kind: StringName) -> Node3D:
	return _nodes.get(kind)

## How many of a kind are standing in the world.
func count_of_kind(kind: StringName) -> int:
	var many := 0
	for id in _nodes:
		if MountKinds.kind_of(id) == kind and is_instance_valid(_nodes[id]):
			many += 1
	return many

## The id for one more of a kind: "bicycle:2" for the third bicycle.
##
## Machines used to be named by their kind alone, so there could only ever be
## one of each — buying a second bicycle replaced the first, wherever it was
## standing. They are numbered the way the boats and the horses are now.
func free_id(kind: StringName) -> StringName:
	# As many numbers as a peer may name (Session.MAX_MOUNT_NUMBER). It stopped
	# at sixteen and then handed out "kind:16" again and again, so the
	# eighteenth machine replaced the seventeenth where it stood.
	for index in FREE_ID_SEARCH:
		var id := StringName("%s:%d" % [kind, index])
		if not _nodes.has(id) or not is_instance_valid(_nodes[id]):
			return id
	return StringName("%s:%d" % [kind, FREE_ID_SEARCH])

## How many numbers `free_id` tries: 0 to 63, the most a peer may name.
const FREE_ID_SEARCH := 64

## Which row of a shop stand to leave the next machine on: the first whose spot
## has nothing standing on it.
##
## It was "how many of the kind are in the valley", which is only the same thing
## while every machine is still where it was left. Buy two bicycles (rows 0 and
## 1), sell the one at the door, and the count says one: the next purchase was
## put on row 1, exactly where the second bicycle still stood, and the two were
## one picture and one solid box again. `base` is the first row's spot in the
## world and `gap` the distance between rows, along the same line the rows run.
func free_row(base: Vector3, gap: float, rows := 16) -> int:
	for row in rows:
		var spot := base + Vector3(0.0, 0.0, -gap * float(row))
		var taken := false
		for id in _nodes:
			if not is_instance_valid(_nodes[id]):
				continue
			var there: Vector3 = _positions.get(id, Vector3.ZERO)
			if Vector2(there.x - spot.x, there.z - spot.z).length() < gap * 0.75:
				taken = true
				break
		if not taken:
			return row
	return rows

## A child who is put down where they were riding, as a game loaded mid-ride
## does, is standing on the machine: it is saved at their feet, and a machine
## placed solid under somebody is the physics pushing them into the air with it
## stuck beneath them (see `dismount`). Everything standing within reach of
## `at` is left unsolid until they step clear, as a machine just got off is.
func make_room_at(at: Vector3) -> void:
	for id in _nodes:
		if not exists(id) or not is_solid(id):
			continue
		var flat: Vector3 = _positions[id] - at
		flat.y = 0.0
		if flat.length() <= CLEAR_OF_IT:
			_set_solid(id, false)
			_waiting_to_be_solid[id] = true

func nearest(player_position: Vector3) -> StringName:
	if riding != &"":
		return &""
	var best := &""
	var best_distance := REACH
	for kind in _nodes:
		if not is_instance_valid(_nodes[kind]) or _remote.has(kind):
			continue
		var flat: Vector3 = _positions[kind] - player_position
		flat.y = 0.0
		var distance := flat.length()
		if distance < best_distance:
			best_distance = distance
			best = kind
	return best

func mount(kind: StringName) -> bool:
	# Nor one somebody on the other phone is already riding: two children on
	# one machine, each carrying it to themselves, is a tug of war.
	if riding != &"" or not exists(kind) or _remote.has(kind):
		return false
	riding = kind
	_blockers_stale = true
	# A horse the child has only just got off is still easing back to standing,
	# and there is one slot for that: cleared here, its legs stayed wherever
	# the last stride had put them for as long as the game was open. It is put
	# straight, then, not forgotten.
	if _settling != &"" and _settling != kind:
		_stand_at_ease(_settling)
	_settling = &""
	_set_solid(kind, false)
	_waiting_to_be_solid.erase(kind)
	# Its pace starts at nothing rather than at whatever it was last ridden
	# at, or a horse got on again breaks straight into a gallop on the spot.
	_pace = 0.0
	_rolling = 0.0
	_accel = 0.0
	_last_rolling = 0.0
	_pedalling = false
	_bank = 0.0
	_bars = 0.0
	_sprung = 0.0
	_spring_speed = 0.0
	_ground_known = false
	_carried_to = _positions[kind]
	_paced_from = _positions[kind]
	# And the last good ground is forgotten with it. It was remembered across
	# every ride a child ever took, so a bicycle stuck on a bank could set its
	# rider down on the last spot a *horse* had been happy — and a horse fords
	# the river, so that spot could be the middle of it, a hundred metres away.
	# Each ride starts with nowhere remembered, which falls back to putting a
	# child down where they actually are.
	_last_good = Vector3(1e9, 1e9, 1e9)
	# A horse is carried to the child (see `carry`), and comes to them rather
	# than being put under them.
	if MountKinds.kind_of(kind) == MountKinds.HORSE:
		_glide(kind, (_nodes[kind] as Node3D).global_position)
	# The mount stays visible and is carried along under the child. Hiding it
	# was the first version, on the reasoning that the player "becomes" the
	# horse — but the child's own body is still drawn, so what a rider actually
	# saw was the horse vanishing and themselves running very fast.
	mounted.emit(kind)
	return true

## Carry the mount along under the rider. Called every frame while riding.
##
## The mount follows rather than the player being parented to it, for the same
## reason as everywhere else here: a body parented to a moving node inherits its
## rotation and fights its own gravity.
func carry(at: Vector3, facing: float) -> void:
	if riding == &"" or not exists(riding):
		_bank = 0.0
		return
	var node: Node3D = _nodes[riding]
	var spot := at
	# `at` is where the rider's own body actually ended up after the physics
	# resolved it, not the smoothed height the seat was aiming for — which
	# matters, because on the bridge those are different numbers and only the
	# first of them is standing on the planks.
	spot.y = _rest_height(riding, at)
	node.global_position = spot
	# A ridden machine lies on the ground it is crossing, like a parked one.
	#
	# It was kept dead level here, and the reason it was kept level is worth
	# keeping: everything used to read `node.rotation.y` to know which way a
	# mount faces, and the Euler decomposition of a basis with pitch and roll
	# in it is not the heading that was put in. The heading is remembered
	# instead, so the basis is free to be the truth — and a quad coming down
	# a bank stays flat no longer. That was the report: "I came down the hill
	# on the quad and it was horizontal".
	#
	# And leans into a corner by whatever the rider is leaning, if it is a
	# machine that does (see `lean`).
	node.transform.basis = _lie_on_the_ground(spot, facing, riding) * Basis(Vector3.BACK, _bank)
	_facings[riding] = facing
	_positions[riding] = spot
	# How fast it is going is worked out in _process, where there is a delta
	# worth dividing by. It was worked out here from get_process_delta_time(),
	# which in a headless check is the editor's idle rate — 0.14 s — so a
	# horse carried three metres a second was measured at a third of one, and
	# the gait check passed a horse that barely moved its legs.
	_carried_to = spot

## How far the ridden machine is laid over into the corner it is taking, in
## radians about its own nose-to-tail line, and where its bars are over to (see
## Player.steer_angle). Told by the game each frame before `carry`, which is
## what leans the machine; the bars are what `_turn_the_wheels` turns.
var _bank := 0.0
var _bars := 0.0

func lean(bank: float, bars: float) -> void:
	_bank = bank
	_bars = bars

## The way a machine sits on the ground it is standing on: pointed along
## `facing`, pitched to the slope under its wheels and rolled to the slope
## across them.
##
## Sampled at the machine's own size rather than at a fixed distance: a quad is
## wider than a bicycle and should notice a rut a bicycle straddles.
func _lie_on_the_ground(at: Vector3, facing: float, kind: StringName) -> Basis:
	var turn := Basis(Vector3.UP, facing)
	# A boat lies on the water, which is flat, and not on the bed under it: the
	# pond shelves where the boats wait, and a hull tipped to the shelf stood
	# with one end in the air over perfectly level water.
	if MountKinds.floats(kind):
		return turn
	var ahead := turn * Vector3(0.0, 0.0, -1.0)
	var across := turn * Vector3(1.0, 0.0, 0.0)
	var half_long: float = (MountKinds.body_box(kind)[0] as Vector3).z * 0.5
	var half_wide := maxf(MountKinds.girth(kind), 0.2)

	# Asked of the surface it stands on rather than of the terrain: over the
	# crossing the ground is the riverbed, and a machine tipped to that on the
	# bridge would stand on its nose.
	var front := field.standing_height_at(
		at.x + ahead.x * half_long, at.z + ahead.z * half_long, at.y
	)
	var back := field.standing_height_at(
		at.x - ahead.x * half_long, at.z - ahead.z * half_long, at.y
	)
	var right := field.standing_height_at(
		at.x + across.x * half_wide, at.z + across.z * half_wide, at.y
	)
	var left := field.standing_height_at(
		at.x - across.x * half_wide, at.z - across.z * half_wide, at.y
	)

	# Held to a limit, so that a wheel over a boulder does not stand the
	# machine on its nose.
	#
	# A positive turn about the x axis lifts what points down -z, which is the
	# nose, so the nose goes up when the front is the higher end.
	var pitch := clampf(atan2(front - back, half_long * 2.0), -LIE_LIMIT, LIE_LIMIT)
	var roll := clampf(atan2(right - left, half_wide * 2.0), -LIE_LIMIT, LIE_LIMIT)
	return turn * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)

## How far a machine will tip to the ground under it.
const LIE_LIMIT := deg_to_rad(26.0)

## Roll the wheels of whatever is being ridden.
##
## They were part of the machine's one mesh, so a quad crossing a meadow slid
## along on tyres that never turned — the first thing anybody notices about
## something that is supposed to be rolling. How fast they turn is not chosen:
## it is the pace divided by the radius, which is what rolling without slipping
## means, so they cannot go round at a speed the machine is not doing.
func _turn_the_wheels(delta: float) -> void:
	if not exists(riding):
		return
	var radius := MountKinds.wheel_radius(riding)
	if radius <= 0.0:
		return
	var spin := _rolling / radius * delta
	_wheel_phase = fposmod(_wheel_phase + spin, TAU)
	var kind := MountKinds.kind_of(riding)
	var node := _nodes[riding] as Node3D
	# The cranks follow the wheel by the gearing, and only while somebody is
	# pedalling: a child who stops pedalling to coast or brake lets the pedals
	# rest, as a freewheel does, and the rider's feet stay on them.
	if kind == MountKinds.BICYCLE:
		if _pedalling:
			_crank = fposmod(_crank + spin * MountKinds.PEDAL_RATIO, TAU)
		var cranks := node.get_node_or_null("Cranks") as Node3D
		if cranks != null:
			cranks.rotation.x = _crank
		var steer := node.get_node_or_null("Steer") as Node3D
		if steer != null:
			steer.transform.basis = Basis(MountKinds.bicycle_steering_axis(), _bars)
	for child in node.get_children():
		_spin_wheel(child, kind)

## Turn one wheel by the distance rolled, and the quad's front pair by the bars.
func _spin_wheel(child: Node, kind: StringName) -> void:
	spin_wheel(child, kind, _wheel_phase, _bars)

## The same, for any machine and any state: what the other phone's copy of a
## ridden machine is turned by (see `animate_remote`).
static func spin_wheel(child: Node, kind: StringName, wheel_phase: float, bars: float) -> void:
	var wheel := child as Node3D
	if wheel == null or not wheel.name.begins_with("Wheel"):
		return
	# The quad's front wheels are the first two, and steer about their own
	# vertical axis, outside the roll: Godot composes a node's Euler angles as
	# yaw first, then pitch, which is the order a steered wheel wants.
	var steered := kind == MountKinds.QUAD and (wheel.name == &"Wheel0" or wheel.name == &"Wheel1")
	if kind == MountKinds.BICYCLE and wheel.name == &"Wheel0":
		# The bicycle's front wheel is carried round the head tube with the
		# forks it is hung from, then rolled in its own plane.
		var over := Basis(MountKinds.bicycle_steering_axis(), bars)
		var pivot := MountKinds.BICYCLE_HEAD_LOW
		wheel.transform = Transform3D(
			over * Basis(Vector3.RIGHT, fposmod(-wheel_phase, TAU)),
			pivot + over * (MountKinds.BICYCLE_WHEELS[0] - pivot)
		)
		return
	wheel.rotation = Vector3(fposmod(-wheel_phase, TAU), bars if steered else 0.0, 0.0)

## Draw the machine somebody else is riding as they ride it, from what this phone
## can see of them: where they are and which way they face, a frame at a time.
## Nothing extra goes over the wire. The wheels turn by the ground covered, the
## cranks follow the wheel while it is being driven, the bars (and a quad's
## front wheels) go over by the turn the heading is making for the pace — the
## same wheelbase arithmetic as Player — and a leaning machine leans into it.
## `state` is the caller's to keep between frames; `at` is the flat position,
## `facing` the heading in radians.
static func animate_remote(
	steed: Node3D, kind: StringName, state: Dictionary, at: Vector3, facing: float, delta: float
) -> void:
	var radius := MountKinds.wheel_radius(kind)
	if radius <= 0.0 or delta <= 0.0 or not is_instance_valid(steed):
		return
	if not state.has("at"):
		state["at"] = at
		state["facing"] = facing
		state["pace"] = 0.0
		state["bars"] = 0.0
		state["bank"] = 0.0
		state["wheel"] = 0.0
		state["crank"] = 0.0
	var last_at: Vector3 = state["at"]
	var rolled := Vector2(at.x - last_at.x, at.z - last_at.z)
	# Forwards or backwards along its own nose.
	var nose := Vector2(-sin(facing), -cos(facing))
	var along := rolled.dot(nose)
	var rate := angle_difference(float(state["facing"]), facing) / delta
	var speed := clampf(along / delta, -20.0, 20.0)
	var last_pace: float = state["pace"]
	var pace := lerpf(last_pace, speed, 1.0 - exp(-8.0 * delta))
	state["at"] = at
	state["facing"] = facing
	state["pace"] = pace
	var wanted := 0.0
	if absf(pace) > 0.5:
		wanted = clampf(
			atan(rate * MountKinds.wheelbase(kind) / pace), -MountKinds.FULL_LOCK, MountKinds.FULL_LOCK
		)
	var bars := lerpf(float(state["bars"]), wanted, 1.0 - exp(-10.0 * delta))
	state["bars"] = bars
	var spin := pace / radius * delta
	var wheel := fposmod(float(state["wheel"]) + spin, TAU)
	state["wheel"] = wheel
	var crank: float = state["crank"]
	if kind == MountKinds.BICYCLE and pace > 0.3 and (pace - last_pace) / delta > -0.6:
		crank = fposmod(crank + spin * MountKinds.PEDAL_RATIO, TAU)
		state["crank"] = crank
	var cranks := steed.get_node_or_null("Cranks") as Node3D
	if cranks != null:
		cranks.rotation.x = crank
	var steer := steed.get_node_or_null("Steer") as Node3D
	if steer != null:
		steer.transform.basis = Basis(MountKinds.bicycle_steering_axis(), bars)
	for child in steed.get_children():
		spin_wheel(child, kind, wheel, bars)
	var hard := -bars / MountKinds.FULL_LOCK * clampf(
		absf(pace) / maxf(MountKinds.speed(kind) * 0.6, 0.01), 0.0, 1.0
	)
	var bank := clampf(
		hard * Player.RIDE_BANK * MountKinds.lean_share(kind),
		-Player.RIDE_BANK * 1.4, Player.RIDE_BANK * 1.4
	)
	bank = lerpf(float(state["bank"]), bank, 1.0 - exp(-6.0 * delta))
	state["bank"] = bank
	steed.transform.basis = Basis(Vector3.BACK, bank)

## How far round the ridden machine's wheels are, and its cranks: both are kept
## rather than read back off the nodes, because a rider's feet are put on the
## cranks and the checks ask where the wheels are.
var _wheel_phase := 0.0
var _crank := 0.0
var _pedalling := false
var _accel := 0.0
var _last_rolling := 0.0

## Where the cranks are, in radians, for the rider's feet to be put on.
func crank_phase() -> float:
	return _crank

## Whether the child is pedalling: rolling forwards and not slowing down by
## coasting or braking. For the cranks, and for the sound, which ticks over the
## freewheel when this is false.
func pedalling() -> bool:
	return _pedalling

## Where the ridden machine's wheels are in their turn, in radians.
func wheel_phase() -> float:
	return _wheel_phase

## How far the ridden machine's body is sprung over its wheels, in metres:
## positive is up. Only a machine with suspension has any (MountKinds), and it
## is what the rider's saddle is lifted by.
var _sprung := 0.0
var _spring_speed := 0.0
var _ground_y := 0.0
var _ground_rise := 0.0
var _ground_known := false

## How far each machine's body can move on its springs, in metres, up or down.
## A quad rides on big soft shocks and is the one that bobs; a bicycle and a
## motorcycle are drawn rigid, and what a rider feels there is tyres.
const SPRING_TRAVEL := {&"quad": 0.05}
## The spring's stiffness and damping: a bounce at about 1.7 Hz that dies in
## a third of a second, which is what a soft shock does, rather than a body that
## goes on bobbing after the bump has passed.
const SPRING_STIFFNESS := 120.0
const SPRING_DAMPING := 12.0
## How much of the ground's own upward acceleration the body feels.
const SPRING_FEEL := 0.35

## Sprung over the wheels: the ground under the machine rises and falls, and
## the body, which has weight, lags behind it. Done as a spring on the *relative*
## height rather than a vertical position of its own, so that crossing a hill
## does nothing and only a bump is felt; the body never leaves the wheels by
## more than the travel allows.
func _spring_over_the_bumps(delta: float) -> void:
	var travel: float = float(SPRING_TRAVEL.get(MountKinds.kind_of(riding), 0.0))
	var body := (_nodes[riding] as Node3D).get_node_or_null("Body") as Node3D
	if travel <= 0.0 or body == null or delta <= 0.0:
		return
	var y := _carried_to.y
	if not _ground_known:
		_ground_y = y
		_ground_rise = 0.0
		_ground_known = true
	var rise := (y - _ground_y) / delta
	# The change in the ground's vertical speed is what the body feels, taken as
	# a jolt of that size spread over this frame and capped as a jolt, not as an
	# acceleration: capped as an acceleration, a kerb crossed at thirty frames a
	# second gave the spring twice the push it got at sixty.
	var accel := clampf(rise - _ground_rise, -1.5, 1.5) / delta
	_ground_y = y
	_ground_rise = rise
	# Stepped in slices no longer than a sixtieth of a second, so a phone at
	# thirty frames a second does not overshoot a spring that is stable at sixty.
	var steps := maxi(1, ceili(delta * 60.0))
	var slice := delta / float(steps)
	for _i in steps:
		var push := -SPRING_STIFFNESS * _sprung - SPRING_DAMPING * _spring_speed - accel * SPRING_FEEL
		_spring_speed += push * slice
		_sprung += _spring_speed * slice
	_sprung = clampf(_sprung, -travel, travel)
	body.position.y = _sprung
	_saddle_lift = _sprung

## How fast the ridden mount is going, smoothed, and where in its stride it is.
var _pace := 0.0
## The same, signed: negative while the machine is going backwards.
var _rolling := 0.0
var _stride := 0.0

## Where in its stride the ridden horse is, in radians, for the rider to keep
## time with.
func stride() -> float:
	return _stride

var _idle := 0.0

## What the ridden horse's reins were last drawn for, and how far either may
## move before they are drawn again: five millimetres at the bit.
var _reins_drawn_on: MeshInstance3D = null
var _reins_turn := 0.0
var _reins_sway := Vector3.ZERO
const REINS_TOLERANCE := 0.005
## Where `carry` last put the ridden mount, and where it was the frame
## before: the two and the frame's own delta are what its speed is.
var _carried_to := Vector3.ZERO
var _paced_from := Vector3.ZERO

## Stride length in metres per full cycle, and how far a leg swings at full
## pace. A trot: the diagonal pairs move together.
##
## Shorter than the big horse's 2.6, which the pony replaced: its legs are
## half as long and the pace is the same (MountKinds.speed), so its feet have
## to go round faster to cover it — 3.0 strides a second at a canter against 2.1
## — and that is what makes a small animal read as fast.
const STRIDE_METRES := 1.8
const LEG_SWING := deg_to_rad(32.0)

## How far the ridden horse's body is lifted by its stride this frame, which is
## how far its saddle is: the rider goes up with it, or the saddle rises into
## them at every beat of a gallop.
var _saddle_lift := 0.0

func saddle_lift() -> float:
	return _saddle_lift

## How long a child takes to climb into a saddle, and to slide down out of it, in
## seconds. A short climb: long enough to be seen as one, not so long that a
## child who wants to be off and away is kept waiting. Every other mount is got
## on in the rig's own settling time.
const BOARD_TIME := 0.9
## How far beside the horse's middle a child stands to climb on or slides down,
## in metres: the barrel's half width (0.22) and a child's own, with a hand's
## breadth between.
const BOARD_OUT := 0.45

static func boarding_time(kind: StringName) -> float:
	# The other is RigMotion.SIT_TIME, written out: RigMotion reads this class.
	return BOARD_TIME if MountKinds.kind_of(kind) == MountKinds.HORSE else 0.2

## How far up the saddle's height a child is, 0 to 1, `progress` of the way
## through getting on (`up`) or off. Going up they are lifted beside the horse,
## a foot in the iron, and rise a little over the saddle as the leg swings across
## before they settle; going down they lean out, and then slide down the side,
## slowly at first and quicker as they go.
static func boarding_lift(progress: float, up: bool) -> float:
	if up:
		return smoothstep(0.1, 0.85, progress) + 0.05 * sin(PI * smoothstep(0.6, 1.0, progress))
	var gone := 1.0 - progress
	return 1.0 - smoothstep(0.25, 1.0, gone) * (0.6 + 0.4 * gone)

## How far to the side of the horse the child is, in metres, at the same
## moment: beside it on the ground, over it at the top.
static func boarding_out(progress: float, up: bool) -> float:
	# Nothing at either end: the child's own spot is where they begin and end,
	# and a step out and back in is what is between.
	if up:
		return BOARD_OUT * smoothstep(0.0, 0.15, progress) * (1.0 - smoothstep(0.5, 1.0, progress))
	var gone := 1.0 - progress
	return BOARD_OUT * smoothstep(0.0, 0.4, gone) * (1.0 - smoothstep(0.75, 1.0, gone))

## The horse's gait from how fast it is going, the same for the horse itself and
## for whoever sits on it. `effort` is the pace as a fraction of its top pace.
static func effort_of(pace: float) -> float:
	return clampf(pace / MountKinds.speed(MountKinds.HORSE), 0.0, 1.3)

## A trot up to about half pace, breaking into a gallop above it.
static func gallop_of(pace: float) -> float:
	return smoothstep(0.5, 0.95, effort_of(pace))

static func stride_metres(pace: float) -> float:
	return lerpf(STRIDE_METRES, STRIDE_METRES * 1.7, gallop_of(pace))

## How far a horse's body is lifted by its stride at `phase`: two beats to a
## cycle, the saddle highest at each.
static func saddle_bob(phase: float, pace: float) -> float:
	return absf(sin(phase)) * lerpf(0.05, 0.10, gallop_of(pace)) * effort_of(pace)

## How far a rider's hips are above the saddle, in metres, at that point of the
## stride. At a trot they rise out of it on one beat and sit down on the next,
## which is what a rider does to keep from being thrown up at every one; at a
## canter they sit deep, and sink into the saddle as it rises under them. Nothing
## at a walk, where the saddle hardly moves.
static func rider_heave(phase: float, pace: float) -> float:
	var gallop := gallop_of(pace)
	var trot := smoothstep(0.2, 0.4, effort_of(pace)) * (1.0 - gallop)
	return 0.09 * trot * maxf(sin(phase), 0.0) - 0.035 * gallop * absf(sin(phase))

## How far a rider's hands move with the horse's head, which nods in the stride:
## they hold the reins and give and take with them. Where the hands are, and
## where the reins end, are the same thing.
static func hand_sway(phase: float, pace: float) -> Vector3:
	var effort := effort_of(pace)
	return Vector3(0.0, 0.012 * effort * sin(phase + 0.6), 0.03 * effort * sin(phase + 0.6))

## A horse that has been got on or off glides between where it stood and where
## it now is, rather than being put there: where it stood, in the world, how
## far through the glide it is (0 to 1) and which horse.
var _glide_from := Vector3.ZERO
var _glide_k := 1.0
var _glide_id := &""
const GLIDE_TIME := 0.35

func _glide(id: StringName, from: Vector3) -> void:
	# One slot, as with settling: a second horse gliding takes it from the
	# first, which would be left drawn off to one side of where it stands.
	if _glide_id != &"" and _glide_id != id and exists(_glide_id):
		var old := (_nodes[_glide_id] as Node3D).get_node_or_null("Body") as Node3D
		if old != null:
			old.position.x = 0.0
			old.position.z = 0.0
	_glide_from = from
	_glide_k = 0.0
	_glide_id = id

func _glide_step(delta: float) -> void:
	if _glide_id == &"":
		return
	var body: Node3D = null
	if exists(_glide_id):
		body = (_nodes[_glide_id] as Node3D).get_node_or_null("Body") as Node3D
	if body == null:
		_glide_id = &""
		return
	_glide_k = minf(_glide_k + delta / GLIDE_TIME, 1.0)
	var node := _nodes[_glide_id] as Node3D
	# The body is put back by what is left of the distance, in the horse's own
	# frame, so that it is drawn where it stood and slides to where it is.
	var left := (_glide_from - node.global_position) * (1.0 - smoothstep(0.0, 1.0, _glide_k))
	var local := node.global_transform.basis.orthonormalized().transposed() * left
	body.position.x = local.x
	body.position.z = local.z
	if _glide_k >= 1.0:
		_glide_id = &""

func _process(delta: float) -> void:
	_saddle_lift = 0.0
	_glide_step(delta)
	_drift_the_boats(delta)
	# Every horse nobody is riding grazes, whether or not one of them is being
	# ridden: four horses frozen mid-mouthful while you ride the fifth is worse
	# than none of them grazing at all.
	_graze(delta)
	if riding == &"":
		_settle_the_last_one(delta)
		return
	# How fast whatever is being ridden is going, from how far it was carried
	# since the last frame. Smoothed, so one odd frame does not kick the legs
	# or spin the wheels.
	if delta > 0.0:
		var went := Vector2(
			_carried_to.x - _paced_from.x, _carried_to.z - _paced_from.z
		).length() / delta
		_pace = lerpf(_pace, minf(went, 20.0), 1.0 - exp(-8.0 * delta))
		# Which way along its own nose it went. A machine backing out of a wood
		# rolls its wheels backwards, and the pace alone cannot say so: it is a
		# length, and every machine reversed with its tyres turning forward.
		var nose := Vector2(-sin(facing_of(riding)), -cos(facing_of(riding)))
		var along := Vector2(
			_carried_to.x - _paced_from.x, _carried_to.z - _paced_from.z
		).dot(nose)
		var rolled := signf(along) * minf(absf(along) / delta, 20.0)
		_rolling = lerpf(_rolling, rolled, 1.0 - exp(-8.0 * delta))
		_paced_from = _carried_to
		_accel = lerpf(_accel, (_rolling - _last_rolling) / delta, 1.0 - exp(-6.0 * delta))
		_last_rolling = _rolling
		_pedalling = _rolling > 0.3 and _accel > -0.6
	_turn_the_wheels(delta)
	_spring_over_the_bumps(delta)
	if not exists(riding) or MountKinds.kind_of(riding) != MountKinds.HORSE:
		return
	var body := (_nodes[riding] as Node3D).get_node_or_null("Body") as Node3D
	if body == null:
		return
	# A stationary horse settles its legs and stands; a moving one strides,
	# faster the faster it goes, and its body rises and falls with each beat.
	var effort := effort_of(_pace)
	# A trot up to about half pace, breaking into a gallop above it: at a
	# trot the diagonal pairs move together; at a gallop the front legs reach
	# together and the hind legs drive together a beat behind, the stride
	# lengthens, and the whole body rocks and lifts. Blended, so the change
	# of gait is a change and not a switch.
	var gallop := gallop_of(_pace)
	_stride = fmod(_stride + delta * TAU * _pace / stride_metres(_pace), TAU)
	var reach := LEG_SWING * clampf(effort * 1.6, 0.0, 1.0) * lerpf(1.0, 1.5, gallop)
	if effort < 0.02:
		reach = 0.0
	var legs: Array[Node3D] = _rigs[riding]["legs"]
	for i in legs.size():
		var leg := legs[i]
		if leg == null:
			continue
		var diagonal := 1.0 if (i == 0 or i == 3) else -1.0
		var trot_swing := sin(_stride) * diagonal
		var is_front := i < 2
		var gallop_swing := sin(_stride if is_front else _stride + PI * 0.55) * (1.0 if is_front else -0.85)
		var swing := lerpf(trot_swing, gallop_swing, gallop) * reach
		leg.rotation.x = lerp_angle(leg.rotation.x, swing, 1.0 - exp(-14.0 * delta))
	body.position.y = saddle_bob(_stride, _pace)
	_saddle_lift = body.position.y
	body.rotation.x = sin(_stride) * lerpf(0.02, 0.06, gallop) * effort
	# The head nods with the stride and the tail swings behind; standing,
	# both stir a little, because a horse is never quite still.
	var head := body.get_node_or_null("Head") as Node3D
	if head != null:
		var idle_nod := sin(_idle * 0.9) * 0.03
		head.rotation.x = lerp_angle(head.rotation.x, sin(_stride + 0.6) * 0.06 * effort + idle_nod, 1.0 - exp(-10.0 * delta))
	var tail := body.get_node_or_null("Tail") as Node3D
	if tail != null:
		var sway := sin(_stride * 0.5) * 0.18 * effort + sin(_idle * 1.3) * 0.08
		tail.rotation.y = lerp_angle(tail.rotation.y, sway, 1.0 - exp(-8.0 * delta))
		tail.rotation.x = lerp_angle(tail.rotation.x, -0.15 * effort, 1.0 - exp(-4.0 * delta))
	# The reins run from the bit, which goes with the head, to the hands, which
	# give and take with it (RigMotion moves them by the same sway).
	var reins := body.get_node_or_null("Reins") as MeshInstance3D
	if reins != null:
		var turn := head.rotation.x if head != null else 0.0
		var sway := hand_sway(_stride, _pace)
		# A whole new mesh — a dozen cylinders, normals, an upload — is only
		# worth its cost when the rein has moved by enough to be seen. It was
		# made afresh every frame, standing still included, where the head's
		# idle nod alone moves it a few millimetres a second.
		if (
			reins != _reins_drawn_on or absf(turn - _reins_turn) > REINS_TOLERANCE
			or sway.distance_to(_reins_sway) > REINS_TOLERANCE
		):
			reins.mesh = MountKinds.horse_reins_mesh(turn, sway)
			_reins_drawn_on = reins
			_reins_turn = turn
			_reins_sway = sway
	_idle += delta

## A boat nobody is in goes with the river, as anything left on water would.
## Only where the river runs: the ponds have no current, so a boat left on one
## stays where it was left. It stops where the water gets too shallow to float
## it, rather than sliding up the bank.
## What the per-frame loops need to know about each mount, found once when it
## is placed: its parts, and the number that staggers its grazing. Every one
## of those was worked out afresh for every mount every frame — an id cut apart
## at its colon twice and up to four `get_node_or_null` name lookups — to learn
## things that change only when the mount is placed again. `_horses` and
## `_boats` are the ids those loops are about, so that they do not walk the
## bicycles and the quad to find the horses.
var _rigs: Dictionary = {}
var _horses: Array[StringName] = []
var _boats: Array[StringName] = []

func _register(id: StringName, node: Node3D) -> void:
	var body := node.get_node_or_null("Body") as Node3D
	# The legs are found once: the ridden horse swings all four every frame, and
	# each look-up was a formatted name and a walk down the children.
	var legs: Array[Node3D] = []
	if body != null and MountKinds.kind_of(id) == MountKinds.HORSE:
		for i in MountKinds.HORSE_HIPS.size():
			legs.append(body.get_node_or_null("Leg%d" % i) as Node3D)
	_rigs[id] = {
		"legs": legs,
		"body": body,
		"number": MountKinds.which(id),
		"offset": float(MountKinds.which(id)) * 3.1,
		"owed": 0.0,
		"head": body.get_node_or_null("Head") as Node3D if body != null else null,
		"reins": body.get_node_or_null("Reins") as MeshInstance3D if body != null else null,
		"tail": body.get_node_or_null("Tail") as Node3D if body != null else null,
	}
	_horses.erase(id)
	_boats.erase(id)
	if MountKinds.kind_of(id) == MountKinds.HORSE:
		_horses.append(id)
	if MountKinds.floats(id):
		_boats.append(id)

func _drift_the_boats(delta: float) -> void:
	for id in _boats:
		if id == riding or _remote.has(id):
			continue
		var node: Node3D = _nodes[id]
		if not is_instance_valid(node):
			continue
		var current := field.river_current_at(node.position.x, node.position.z)
		if current == Vector2.ZERO:
			continue
		var moved := node.position + Vector3(current.x, 0.0, current.y) * delta
		if not can_ride_over(id, moved):
			continue
		moved.y = _rest_height(id, moved)
		node.position = moved
		_positions[id] = moved
		_blockers_stale = true

## Where the ridden horse's legs are, for the checks: the swing of each, in
## radians.
func leg_swings() -> Array[float]:
	var out: Array[float] = []
	if riding == &"" or not exists(riding):
		return out
	var body := (_nodes[riding] as Node3D).get_node_or_null("Body") as Node3D
	if body == null:
		return out
	for i in MountKinds.HORSE_HIPS.size():
		var leg := body.get_node_or_null("Leg%d" % i) as Node3D
		out.append(0.0 if leg == null else leg.rotation.x)
	return out

## Get off. The mount is left standing beside where the player got off, which
## is how a child expects to find it again — beside, not underneath: put down
## on the spot and made solid in the same frame, its body had the child
## inside it, and the physics server pushed them up into the air with the
## horse stuck under their feet. It becomes solid again once the child has
## stepped clear; see `watch`.
func dismount(at: Vector3, facing := 0.0) -> StringName:
	if riding == &"":
		return &""
	var kind := riding
	riding = &""
	_blockers_stale = true
	# Its legs are wherever the last stride left them. A horse got off at a
	# gallop stood with its hind legs cocked out behind it for ever, because
	# nothing moved them once nobody was riding it.
	_settling = kind
	var node: Node3D = _nodes[kind]
	if is_instance_valid(node):
		# A stride to the rider's right: forward is (-sin, 0, -cos), so right
		# is (cos, 0, -sin).
		var spot := _where_to_leave_it(kind, at, facing)
		spot.y = _rest_height(kind, spot)
		if MountKinds.kind_of(kind) == MountKinds.HORSE:
			_glide(kind, node.global_position)
		node.global_position = spot
		node.transform.basis = _lie_on_the_ground(spot, facing, kind)
		_straighten(node)
		_facings[kind] = facing
		_positions[kind] = spot
	_bank = 0.0
	_bars = 0.0
	_waiting_to_be_solid[kind] = true
	dismounted.emit(kind)
	return kind

## Set a machine's springs and steering back to rest, for it to stand with its
## bars straight and its body down on its wheels once nobody is riding it.
func _straighten(node: Node3D) -> void:
	var body := node.get_node_or_null("Body") as Node3D
	if body != null:
		body.position.y = 0.0
	var steer := node.get_node_or_null("Steer") as Node3D
	if steer != null:
		steer.transform.basis = Basis()
	var front := node.get_node_or_null("Wheel0") as Node3D
	if front != null and steer != null:
		# The bicycle's front wheel, brought back from round the head tube.
		front.transform = Transform3D(
			Basis(Vector3.RIGHT, fposmod(-_wheel_phase, TAU)), MountKinds.BICYCLE_WHEELS[0]
		)
	else:
		for child in node.get_children():
			if child.name == &"Wheel0" or child.name == &"Wheel1":
				(child as Node3D).rotation.y = 0.0
	_sprung = 0.0
	_spring_speed = 0.0

## Where a mount got off is left: a stride to the rider's right, unless that
## is somewhere it cannot stand.
##
## It was always the right-hand side, so a child getting off a bicycle on the
## river bank with the water to their right left it a stride out in the river,
## its wheels under the surface, or in the pool, or in the shop. The left is
## tried next, then ahead and behind, then the rider's own spot, which is
## where the mount is known to have been rideable.
func _where_to_leave_it(kind: StringName, at: Vector3, facing: float) -> Vector3:
	var right := Vector3(cos(facing), 0.0, -sin(facing))
	var ahead := Vector3(-sin(facing), 0.0, -cos(facing))
	var ways: Array[Vector3] = [right, -right, ahead, -ahead]
	# Somewhere it can stand *and* nothing else is standing: tried a stride
	# aside first and then a stride and a half further out, which is what
	# a child does with a bicycle when there is a tree where it would go.
	for reach: float in [STEP_ASIDE, STEP_ASIDE * 1.6]:
		for way: Vector3 in ways:
			var spot := at + way * reach
			if can_ride_over(kind, spot) and spot_is_clear(kind, spot):
				return spot
	# Nowhere is both rideable and clear, so it stays where the old answer
	# puts it, and stays unsolid there until the ground is clear (see `watch`)
	# rather than being a solid box in a tree, a wall or another machine.
	for way: Vector3 in ways:
		var spot := at + way * STEP_ASIDE
		if can_ride_over(kind, spot):
			return spot
	# Nowhere beside them is any good, so the old answer stands unless their
	# own spot is better.
	return at if can_ride_over(kind, at) else at + right * STEP_ASIDE

## Things that stand in the world and that the mounts have no list of: the
## trees, the boulders, what the child has built. Each is asked "is anything
## of yours within `radius` of `at`?", as `func(at: Vector3, radius: float) ->
## bool`, and is wired up by whoever owns the thing (see World and Main), so
## that this script needs to know no more of them than a question.
var in_the_way: Array[Callable] = []

## How much room a machine takes on the ground, as the radius of a circle
## round it that holds the whole of it, wheels and nose included.
func footprint_radius(kind: StringName) -> float:
	var box: Vector3 = MountKinds.body_box(kind)[0]
	return maxf(box.x, box.z) * 0.5

## Could this mount be put down at `at` without standing in something?
##
## A mount left a stride aside was only ever asked about water, slope, the
## shop and the pool, and so ended up inside a tree, a boulder, a wall the
## child had built, another machine or a ride's fence: unreachable at best, and
## at worst a solid box round somebody's legs. The ridden one never counts.
func spot_is_clear(kind: StringName, at: Vector3) -> bool:
	# A boat has the water to itself: nothing grows in a pond, and the boats
	# are moored close enough that they would refuse each other for ever.
	if MountKinds.floats(kind):
		return true
	var radius := footprint_radius(kind)
	for id in _nodes:
		if id == kind or id == riding or _remote.has(id) or not is_instance_valid(_nodes[id]):
			continue
		var there: Vector3 = _positions.get(id, (_nodes[id] as Node3D).global_position)
		if Vector2(there.x - at.x, there.z - at.z).length() < radius + footprint_radius(id) + 0.2:
			return false
	# The ground that belongs to the places: their furniture, the fairground
	# and its fence, the scoreboard and the signs. Not the bridge or the pitch,
	# which are somewhere a child may well get off.
	var camp := field.camp_centre()
	if PlaceSpec.reserved(at.x, at.z, camp) or KeepOut.inside_the_park(at.x, at.z):
		return false
	if Pitch.under_scoreboard(at.x, at.z, KeepOut.KEEP_BACK):
		return false
	var post := camp + Signpost.OFFSET
	if Vector2(at.x - post.x, at.z - post.z).length() < Signpost.KEEP_CLEAR + radius:
		return false
	for query in in_the_way:
		if query.is_valid() and query.call(at, radius):
			return false
	return true

## Turn `count` horses out across the valley: one near the camp, so the first
## afternoon has one to find, and the rest spread evenly round it at a
## distance, each on dry, gentle, unreserved ground.
##
## Spread by bearing rather than at random: five horses scattered at random
## cluster, and a child who walks half an hour in one direction should find
## one there rather than four behind them.
func turn_out_horses(count: int, camp: Vector3, near: Vector3) -> void:
	# Spread over the whole valley rather than round one ring: with five of
	# them a single ring read as a spread, and with twenty it reads as a fence.
	# Two rings and a drift outwards, each horse on its own bearing.
	for i in count:
		var spot: Vector3
		if i == 0:
			# The near one is put a few paces off, but it has to stand on the
			# same kind of ground as the rest: the fixed offset it used to get
			# put it in the shallows of the river on this seed, and nobody
			# noticed because nothing checked.
			spot = _nearby_grazing_spot(camp, near)
		else:
			# The golden angle, so however many there are they never line up.
			var bearing := TAU * float(i) * 0.618 + 0.6
			spot = _grazing_spot(camp, bearing, 110.0 + 24.0 * float(i % 7))
		# Facing worked out from where it stands rather than drawn at random:
		# two children on two phones share a valley, and a horse cannot be
		# facing two ways at once.
		place(MountKinds.horse_id(i), spot, fmod(spot.x * 0.37 + spot.z * 0.11, TAU))

## Somewhere within sight of where a child wakes up that a horse would stand.
## Tries a few paces off first, then rings further out.
func _nearby_grazing_spot(camp: Vector3, near: Vector3) -> Vector3:
	var offered := near + Vector3(7.0, 0.0, -5.0)
	if _stands_here(camp, offered):
		return offered
	for ring in 3:
		var out := 9.0 + 5.0 * float(ring)
		for step in 12:
			var bearing := TAU * float(step) / 12.0
			var at := near + Vector3(cos(bearing), 0.0, sin(bearing)) * out
			if _stands_here(camp, at):
				return at
	return offered

## Somewhere along a bearing from the camp that a horse would stand: dry,
## gentle, out of the places, and not in the middle of a wood. Walks outwards
## from the wanted distance until it finds one.
func _grazing_spot(camp: Vector3, bearing: float, wanted: float) -> Vector3:
	var out := Vector3(cos(bearing), 0.0, sin(bearing))
	var walked := wanted
	while walked < wanted + 220.0:
		var at := camp + out * walked
		if _stands_here(camp, at):
			return at
		walked += 12.0
	# Nothing along that bearing: cast about round the spot it should have
	# been. The old answer was to give up and return the point anyway, which
	# stood horses in the river and in the lake — with five of them the bearing
	# nearly always found somewhere, and with twenty it does not.
	for ring in 8:
		var radius := 20.0 + 25.0 * float(ring)
		for step in 16:
			var around := TAU * float(step) / 16.0 + float(ring)
			var at := camp + out * wanted + Vector3(cos(around), 0.0, sin(around)) * radius
			if _stands_here(camp, at):
				return at
	return _nearby_grazing_spot(camp, camp + out * (wanted * 0.4))

## Would a horse stand here? Dry and well clear of the river, gentle enough to
## graze on, below the trees, out of the fenced places and not in a thicket.
func _stands_here(camp: Vector3, at: Vector3) -> bool:
	# Not in a pond. A raised pond's bed is well above the world's waterline,
	# so a test against that alone called the middle of the lake dry meadow and
	# turned a horse out in it — where a child swimming past was trapped
	# between the animal and the bank.
	if field.is_pond(at.x, at.z):
		return false
	var ground := field.height_at(at.x, at.z)
	if ground < field.water_level_at(at.x, at.z) + 1.2 or ground > HeightField.TREELINE - 30.0:
		return false
	if field.steepness_at(at.x, at.z) > 0.3:
		return false
	# Ground that belongs to something else, asked of KeepOut rather than
	# listed again here. This was a third copy of that rule and it had the
	# same gap the other two were written to close: it knew about the camp's
	# places and the bridge, and nothing about the fairground, the pitch or
	# the signs. The park sits 110-170 m from camp, squarely inside the rings
	# horses are turned out along, and passed every remaining test — so a herd
	# could be grazing under the roller coaster and on the football pitch.
	if KeepOut.kept(at.x, at.z, camp, field.river_centre_x(at.z)):
		return false
	# And not on the deck itself, which is the real geometry rather than the
	# box KeepOut keeps clear around it.
	if not is_nan(field.bridge_deck_at(at.x, at.z)):
		return false
	if field.forest_density_at(at.x, at.z) > 0.35:
		return false
	return absf(at.x - field.river_centre_x(at.z)) > 24.0

## Is this somewhere a mount is stuck in the water?
##
## A pond, and only a pond. The river is fordable and a horse left standing in
## it is a horse where its rider left it — but a pond is still water with a
## bank round it, and a solid animal out in the middle of one is something a
## swimming child gets trapped against.
func _is_in_water(at: Vector3) -> bool:
	return field.is_pond(at.x, at.z)

## The nearest dry ground, searched outwards in rings. A mount found in the
## water is put on the bank rather than deleted: it is somebody's horse.
##
## Dry ground, not good grazing. The first version asked `_stands_here`, which
## wants ground a good metre above the water because that is where a horse is
## worth turning out — and a lake's beach stands half a metre above it, so
## every bank round the pond was refused and the horse stayed in the water.
func _walk_out_of_the_water(at: Vector3) -> Vector3:
	for ring in 30:
		var out := 4.0 + 5.0 * float(ring)
		for step in 16:
			var bearing := TAU * float(step) / 16.0
			var spot := at + Vector3(cos(bearing), 0.0, sin(bearing)) * out
			if _is_dry_footing(spot):
				return spot
	return at

## Somewhere a mount can simply stand: out of the water and not up a cliff.
func _is_dry_footing(at: Vector3) -> bool:
	if field.is_pond(at.x, at.z):
		return false
	if field.height_at(at.x, at.z) < field.water_level_at(at.x, at.z) + 0.2:
		return false
	return field.steepness_at(at.x, at.z) < 0.5

## How many horses are turned out. For the checks.
func horse_count() -> int:
	var count := 0
	for kind in _nodes:
		if MountKinds.kind_of(kind) == MountKinds.HORSE and is_instance_valid(_nodes[kind]):
			count += 1
	return count

## The last place riding was allowed, so that being put down never means being
## put down inside a hillside.
##
## A mount ridden somewhere it cannot go sets its rider on their feet, which is
## right — better than being stranded halfway up a cliff. But it did it where
## they were standing, and where they were standing was the slope that refused
## them: on a motorcycle a child ended up in the ground rather than on it.
var _last_good := Vector3(1e9, 1e9, 1e9)

## Remember somewhere a mount was happy. Called every frame by the game.
func note_good_ground(at: Vector3) -> void:
	_last_good = at

## Where to put a rider who has to be put down: the last ground their mount was
## willing to stand on, or where they are if there is no such place yet.
func safe_ground(at: Vector3) -> Vector3:
	if _last_good.x > 1e8:
		return at
	return _last_good

## How far aside a dismounted mount is put, and how far the child must be
## from it before it becomes something to bump into again.
const STEP_ASIDE := 1.8
const CLEAR_OF_IT := 2.4

## Mounts that have been got off and are not solid yet, by kind.
var _waiting_to_be_solid: Dictionary = {}

## How long a machine that found the ground not clear waits before asking
## again, in milliseconds. One that was left with nowhere clear to go asked
## every frame, a dozen questions of every tree, boulder and piece built, at
## sixty a second, for as long as the child stayed away from it.
const RECHECK_MSEC := 300

## When each waiting mount last found the ground not clear, by kind, in the
## engine's milliseconds.
var _found_blocked_at: Dictionary = {}

## Called every frame with where the child is. A mount just got off becomes
## solid again once they are clear of it.
func watch(player_position: Vector3) -> void:
	_watcher = player_position
	_has_watcher = true
	if _waiting_to_be_solid.is_empty():
		return
	var now := Time.get_ticks_msec()
	for kind in _waiting_to_be_solid.keys():
		if not exists(kind):
			_waiting_to_be_solid.erase(kind)
			_found_blocked_at.erase(kind)
			continue
		var flat: Vector3 = _positions[kind] - player_position
		flat.y = 0.0
		if flat.length() <= CLEAR_OF_IT:
			continue
		# Asked a few times a second, not every frame: the ground being
		# blocked is news that changes at the pace of somebody building, and
		# the machine is a picture to walk through in the meantime either way.
		if now - int(_found_blocked_at.get(kind, now - RECHECK_MSEC)) < RECHECK_MSEC:
			continue
		# Clear of the child *and* of everything else. A machine that had
		# nowhere clear to go (see `_where_to_leave_it`) stays a picture the
		# child can walk through until it is somewhere it can be solid.
		if spot_is_clear(kind, _positions[kind]):
			_set_solid(kind, true)
			_waiting_to_be_solid.erase(kind)
			_found_blocked_at.erase(kind)
		else:
			_found_blocked_at[kind] = now

## The same, all at once, for a horse whose turn at settling is being taken.
func _stand_at_ease(id: StringName) -> void:
	if not exists(id):
		return
	var body := (_nodes[id] as Node3D).get_node_or_null("Body") as Node3D
	if body == null:
		return
	for i in MountKinds.HORSE_HIPS.size():
		var leg := body.get_node_or_null("Leg%d" % i) as Node3D
		if leg != null:
			leg.rotation.x = 0.0
	body.position.y = 0.0
	body.rotation.x = 0.0
	var reins := body.get_node_or_null("Reins") as MeshInstance3D
	if reins != null:
		reins.mesh = MountKinds.horse_part("reins")
	var head := body.get_node_or_null("Head") as Node3D
	if head != null:
		head.rotation.x = 0.0
	var tail := body.get_node_or_null("Tail") as Node3D
	if tail != null:
		tail.rotation.x = 0.0
		tail.rotation.y = 0.0

## Bring a mount that has just been got off back to standing: legs straight,
## body level, head and tail still. Eased rather than snapped, so a horse
## that stops reads as one settling rather than one switching off.
var _settling := &""

func _settle_the_last_one(delta: float) -> void:
	if _settling == &"" or not exists(_settling):
		_settling = &""
		return
	var body := (_nodes[_settling] as Node3D).get_node_or_null("Body") as Node3D
	if body == null:
		_settling = &""
		return
	var weight := 1.0 - exp(-6.0 * delta)
	var still := true
	for i in MountKinds.HORSE_HIPS.size():
		var leg := body.get_node_or_null("Leg%d" % i) as Node3D
		if leg == null:
			continue
		leg.rotation.x = lerp_angle(leg.rotation.x, 0.0, weight)
		if absf(leg.rotation.x) > 0.005:
			still = false
	body.position.y = lerpf(body.position.y, 0.0, weight)
	body.rotation.x = lerpf(body.rotation.x, 0.0, weight)
	# The reins hang as they were made, with nobody's hands in them.
	var reins := body.get_node_or_null("Reins") as MeshInstance3D
	if reins != null:
		reins.mesh = MountKinds.horse_part("reins")
		# So the next ride draws them for its own hands rather than trusting
		# the picture remembered from the last.
		if _reins_drawn_on == reins:
			_reins_drawn_on = null
	var head := body.get_node_or_null("Head") as Node3D
	if head != null:
		head.rotation.x = lerp_angle(head.rotation.x, 0.0, weight)
	var tail := body.get_node_or_null("Tail") as Node3D
	if tail != null:
		tail.rotation.y = lerp_angle(tail.rotation.y, 0.0, weight)
		tail.rotation.x = lerp_angle(tail.rotation.x, 0.0, weight)
	if still and absf(body.position.y) < 0.005:
		_settling = &""

## How far the nose drops to graze, how long it stays down, and how long the
## horse lifts it to look around: a grazing animal is mostly nose-down with the
## occasional glance up, and the difference between those two is the whole of
## what grazing looks like from across a meadow.
##
## A drop, not a rotation: the head is drawn out along -Z, so turning the joint
## by a positive angle about +X throws the nose UP and back over the withers,
## which is what the first version did — a horse rearing its head at the sky
## rather than one eating grass. The angle goes in negative, and a check
## measures where the nose actually ends up rather than what the angle says.
##
## Sixty degrees is as far as it goes, and the limit is the horse rather than
## the number. The neck is about half the length a real horse of this height
## has, and the joint it turns on is the shoulder, so the further the nose
## drops the closer it comes to the chest: at fifty-two the muzzle hung level
## with the chest and read as an animal sniffing the air, and at seventy-four
## it folded into the chest and the neck disappeared. Sixty puts the nose a
## metre down and still clear in front of the body, which is what a check
## holds it to — derived from the body's own box, so a later, longer-necked
## horse can graze lower without anybody retuning a number by eye.
const GRAZE_DOWN := deg_to_rad(60.0)
const GRAZE_LOOKS_UP_EVERY := 9.0
const GRAZE_LOOKS_UP_FOR := 2.6

var _grazing_time := 0.0

## Where the child was last said to be (see `watch`), so that a horse a long way
## off can graze in fewer, longer steps, as the far animals do. Until the game
## has said, every horse is near.
var _watcher := Vector3.ZERO
var _has_watcher := false
var _graze_frame := 0
## Further than this from the child a horse's grazing is stepped every fourth
## frame, with the time it missed. A head dipping and a tail swinging on a horse
## sixty metres away are a few pixels, and every horse in the valley was paying
## for them sixty times a second.
const GRAZE_NEAR := 60.0
const GRAZE_FAR_EVERY := 4

## Every horse nobody is riding grazes: head down, up now and then, tail
## swinging. Cheap — a rotation each on a handful of nodes.
func _graze(delta: float) -> void:
	_grazing_time += delta
	_graze_frame += 1
	for kind in _horses:
		if kind == riding:
			continue
		if not is_instance_valid(_nodes[kind]):
			continue
		var rig: Dictionary = _rigs[kind]
		# The one just got off is being eased back to standing; it can put its
		# head down once it has.
		if kind == _settling:
			continue
		var body := rig["body"] as Node3D
		if body == null:
			continue
		# A horse far from the child is stepped on every fourth frame, staggered
		# by its number so they do not all come due together, with the time it
		# has missed. What it does is drawn from the clock and eased towards
		# it, so a longer step lands in the same place.
		var step := delta
		if _has_watcher:
			var gap := (_positions[kind] as Vector3) - _watcher
			if gap.x * gap.x + gap.z * gap.z > GRAZE_NEAR * GRAZE_NEAR:
				var owed := float(rig["owed"]) + delta
				if (_graze_frame + int(rig["number"])) % GRAZE_FAR_EVERY != 0:
					rig["owed"] = owed
					continue
				rig["owed"] = 0.0
				step = owed
		# Each on its own clock, so a field of horses does not lift its heads
		# in unison.
		var offset := float(rig["offset"])
		var cycle := fmod(_grazing_time + offset, GRAZE_LOOKS_UP_EVERY)
		var looking_up := cycle < GRAZE_LOOKS_UP_FOR
		var head := rig["head"] as Node3D
		if head != null:
			var wanted := 0.0 if looking_up else -GRAZE_DOWN
			head.rotation.x = lerp_angle(head.rotation.x, wanted, 1.0 - exp(-2.5 * step))
			# The reins hang from the bit, which goes down with the head. Left
			# as they were made they floated in the air where the head had been.
			var reins := rig["reins"] as MeshInstance3D
			if reins != null:
				var drawn := _reins_for_head(head.rotation.x)
				if reins.mesh != drawn:
					reins.mesh = drawn
		var tail := rig["tail"] as Node3D
		if tail != null:
			tail.rotation.y = sin((_grazing_time + offset) * 1.3) * 0.14

## One drawing of the reins for each few hundredths of a radian of head turn,
## shared by every grazing horse: twenty horses each building a new mesh as
## their heads sank would be a hitch for nothing, and nobody can see a rein
## that is out by a hair at the bit.
const GRAZE_REINS_STEP := 0.05
var _graze_reins: Dictionary = {}

func _reins_for_head(turn: float) -> Mesh:
	var step := roundi(turn / GRAZE_REINS_STEP)
	if not _graze_reins.has(step):
		# Head level is the horse as it was made, which is the standing mesh.
		_graze_reins[step] = (
			MountKinds.horse_part("reins") if step == 0
			else MountKinds.horse_reins_mesh(float(step) * GRAZE_REINS_STEP, Vector3.ZERO)
		)
	return _graze_reins[step]

## How far a horse's nose is dropped from level, in radians: positive when it
## is down where the grass is. For the checks.
func head_angle(kind: StringName) -> float:
	var head := _head_of(kind)
	return 0.0 if head == null else -head.rotation.x

## Where the horse's nose is, in world space. This is what tells a head put
## down to graze from one thrown back over the withers — the angle alone
## cannot, which is how the first version of grazing shipped.
func nose_at(kind: StringName) -> Vector3:
	var head := _head_of(kind)
	if head == null or head.mesh == null:
		return Vector3.ZERO
	# The muzzle is the far end of the head's own box, out along -Z.
	var box := head.mesh.get_aabb()
	var muzzle := Vector3(box.get_center().x, box.get_center().y, box.position.z)
	return head.global_transform * muzzle

## How far the muzzle is out in front of the horse itself, along the way it is
## facing. This is the other half of telling grazing from rearing: turning the
## joint down brings the nose closer to the chest as well as lower, but it
## stays in front of the animal — a head thrown back over the withers does not.
func nose_ahead(kind: StringName) -> float:
	var head := _head_of(kind)
	if head == null:
		return 0.0
	var node: Node3D = _nodes[kind]
	var forward := Vector3.FORWARD.rotated(Vector3.UP, facing_of(kind))
	return (nose_at(kind) - node.global_position).dot(forward)

func _head_of(kind: StringName) -> MeshInstance3D:
	if not exists(kind):
		return null
	var body := (_nodes[kind] as Node3D).get_node_or_null("Body") as Node3D
	if body == null:
		return null
	return body.get_node_or_null("Head") as MeshInstance3D

## Whether a standing mount stops the child. Off while it is ridden, or the
## collider carried under the child would shove them along.
func _set_solid(kind: StringName, solid: bool) -> void:
	if not exists(kind):
		return
	var body := (_nodes[kind] as Node3D).get_node_or_null("Solid") as StaticBody3D
	if body != null:
		body.collision_layer = TerrainSpec.LAYER_PROPS if solid else 0

## Is this mount solid right now? For the checks.
func is_solid(kind: StringName) -> bool:
	if not exists(kind):
		return false
	var body := (_nodes[kind] as Node3D).get_node_or_null("Solid") as StaticBody3D
	return body != null and body.collision_layer != 0

## Whether the ground here can be ridden over on the current mount. A bicycle
## refuses a steep hill and deep water; a horse takes both; a boat wants
## water under its keel and nothing else — which is how it puts a child down
## on the far shore.
func can_ride_over(kind: StringName, at: Vector3) -> bool:
	if MountKinds.floats(kind):
		return (
			field.height_at(at.x, at.z)
			< field.water_level_at(at.x, at.z) - MountKinds.BOAT_DRAFT
		)
	# Not into the swimming pool, and not inside its fence either. A horse
	# fords a river, but the pool is a hole with walls: one ridden into it
	# stuck in the excavation while its rider floated free of it. Stopping at
	# the water's edge was not enough — the poolside inside the fence is
	# ordinary ground, so a horse could be ridden in through the gate and stand
	# among the loungers, and a rider who got in that way was never asked for a
	# ticket.
	# The bridge. It is the one place a wheeled machine may be over water, and
	# the one place the ground underneath it has nothing to say about whether
	# it can be ridden: the deck is level enough for anything, and the bank it
	# arches over is not.
	if field.at_the_crossing(at):
		return true

	var camp := field.camp_centre()
	# Nothing is ridden indoors. A quad went into the shop and stood between
	# the shelves, which is funny once and then is a machine parked on the
	# floor of a building a child has to walk round.
	# Inside the walls, not against them: a machine stopped at the outside of a wall
	# stands a body's width off it, which the generous test the grass uses counted as
	# indoors, and a child who had ridden into the café's wall was put down for it.
	if PlaceSpec.indoors(at.x, at.z, camp, -0.4):
		return false
	if PlaceSpec.excavation(at.x, at.z, camp) > 0.4:
		return false
	if PlaceSpec.inside_the_pool_fence(at.x, at.z, camp):
		return false
	if MountKinds.fords_water(kind):
		# A river is a ford; a pond is deep still water. The horse was asked
		# only about the slope, so it could be ridden into the middle of one,
		# where it is left (and saved) as a solid animal in a swimmer's way.
		if field.is_pond(at.x, at.z):
			return false
		return field.steepness_at(at.x, at.z) <= steepest_ground(kind)
	# In the water, not merely low-lying.
	#
	# This compared the *rider's own height* against the waterline plus a
	# generous margin, which is not a test for water at all: the flood plain
	# east of the camp sits four tenths of a metre above the sea, so a whole
	# meadow sixty metres from the river refused every machine in the valley.
	# What matters is whether there is water over the ground here.
	var ground := field.height_at(at.x, at.z)
	if ground < field.water_level_at(at.x, at.z) + WHEELS_STAY_DRY:
		return false
	return field.steepness_at(at.x, at.z) <= steepest_ground(kind)

## How far ahead of `at`, along `dir`, ground this mount may be ridden on goes on
## for, for a machine doing `pace` metres a second: infinite when it is all
## ridable as far as the machine could need to stop in. Sampled at spaced
## distances rather than every metre, close together near the machine and
## further apart beyond, because it is asked every frame a machine is moving
## and each sample is a height-field lookup.
func clear_ahead(kind: StringName, at: Vector3, dir: Vector3, pace: float) -> float:
	if MountKinds.floats(kind):
		return INF
	var reach := pace * pace / (2.0 * Player.SOFT_DECEL) + 3.0
	var last := 0.0
	for step: float in AHEAD_STEPS:
		var sample := at + dir * step
		if not can_ride_over(kind, sample):
			# Somewhere between the last good sample and this one: narrowed down,
			# so that the machine is not stopped a body's length too late.
			var good := last
			var bad := step
			for _narrow in 3:
				var middle := (good + bad) * 0.5
				if can_ride_over(kind, at + dir * middle):
					good = middle
				else:
					bad = middle
			return good
		last = step
		if step > reach:
			break
	return INF

const AHEAD_STEPS: Array[float] = [1.0, 2.0, 3.0, 4.5, 6.5, 9.0, 12.0]

## How far above the water the ground has to be before something on wheels
## will ride over it. A hand's breadth: enough to keep them out of the shallows
## at the edge of the river, little enough to leave the flood plain rideable.
const WHEELS_STAY_DRY := 0.08

## The steepest ground this mount will take here and now — its own limit, plus
## the saddle if there is one under the rider. Only a horse is helped: a girth
## does nothing for a bicycle.
##
## And never steeper than a child manages on their own two feet, whatever the
## table says.
##
## That ceiling is not a safety margin, it is the rule: wherever a machine can
## be ridden, it will one day be left, and a machine left on ground its owner
## slides off is a machine they cannot walk back up to. A quad was allowed onto
## 55 degrees and a child onto 52; it was put down on a bank in that band, the
## child was put down beside it, the child slid to the bottom of the hill and
## the quad stayed where it was. Player.CLIMBS_TO says as much in its own note
## — "a machine that climbs better than legs would be a strange thing to put in
## a valley children are meant to walk about in" — and nothing enforced it.
##
## With the saddle on, a horse reaches exactly that ceiling, which is a thing
## worth being able to say: a saddled horse goes anywhere you could walk.
func steepest_ground(kind: StringName) -> float:
	var limit := MountKinds.max_slope(kind)
	if saddled and MountKinds.kind_of(kind) == MountKinds.HORSE:
		limit += SADDLE_GRIP
	return minf(limit, no_steeper_than_a_child())

## The steepest ground a child stands on, in the units the mounts declare
## theirs in. A function rather than a constant because it is worked out from
## Player.CLIMBS_TO, and GDScript will not call anything to build a const.
static func no_steeper_than_a_child() -> float:
	return HeightField.steepness_of(Player.CLIMBS_TO)

func to_data() -> Dictionary:
	var out: Dictionary = {}
	for kind in _positions:
		var at: Vector3 = _positions[kind]
		# Which way it points goes after the position, so a save written before
		# this is still read: the loader only insists on the first three.
		out[String(kind)] = [at.x, at.y, at.z, facing_of(kind)]
	return out

func from_data(data: Dictionary) -> void:
	for key in data:
		var entry = data[key]
		if not (entry is Array and entry.size() >= 3):
			continue
		var id := StringName(key)
		# Saves written before there was a herd name their one horse "horse".
		# It becomes the first of the herd rather than a sixth animal with no
		# number, which nothing else would ever look for.
		if id == MountKinds.HORSE:
			id = MountKinds.horse_id(0)
		# Only mounts this game knows, and no more of a kind than a valley
		# holds: a hand-edited or newer save naming "dragon" would look up a
		# kind that is not in the table, and a thousand bicycles would all be
		# built and made solid.
		if not MountKinds.INFO.has(MountKinds.kind_of(id)):
			continue
		if not _nodes.has(id) and _count_of_kind(MountKinds.kind_of(id)) >= MAX_OF_A_KIND:
			continue
		var at := Vector3(float(entry[0]), float(entry[1]), float(entry[2]))
		# A damaged or hand-edited save may name a place no valley has: a
		# number that is not a number, or one in the millions, where the
		# terrain would be sampled and a machine streamed towards. Not a
		# place at all is skipped; one past the edge is brought back to it.
		if not at.is_finite():
			continue
		at.x = clampf(at.x, -RespawnSpot.WORLD_HALF, RespawnSpot.WORLD_HALF)
		at.z = clampf(at.z, -RespawnSpot.WORLD_HALF, RespawnSpot.WORLD_HALF)
		at.y = clampf(at.y, -RespawnSpot.WORLD_HALF, RespawnSpot.WORLD_HALF)
		# A horse saved standing in water comes out of it. Worlds written
		# before the ponds had their own water level have horses in the middle
		# of a lake — the test for dry ground compared against the world's
		# waterline, and a raised pond's bed is well above that — and a solid
		# animal out in the water is something a swimming child gets trapped
		# against. Boats stay where they are; a boat in a lake is a boat.
		if not MountKinds.floats(id) and _is_in_water(at):
			at = _walk_out_of_the_water(at)
		# And one left on ground it cannot stand on walks off it.
		#
		# A machine or a horse is left wherever its rider got off, and a rider
		# can get off on the side of a cliff — where the animal then stands
		# for ever at an angle with nothing to do, which is what "the horse is
		# stuck" meant. Nothing in the game could reach it to put it right, so
		# it is put right on the way in: the nearest footing that is not a
		# cliff and not a pond, which is a stride or two away in the ordinary
		# case and leaves everything else exactly where it was.
		if not MountKinds.floats(id) and not _is_dry_footing(at):
			at = _walk_out_of_the_water(at)
		# Pointed the way it was left. It was put back facing north, so a herd
		# that had been standing every which way came out of a reload lined up
		# like a fence, and a bicycle left across the path stood along it.
		var facing := float(entry[3]) if entry.size() >= 4 and (entry[3] is float or entry[3] is int) else 0.0
		if not is_finite(facing):
			facing = 0.0
		# And one saved where something now stands — a house built over the
		# place it was left, a boulder, another machine — comes out beside it
		# rather than inside it, as one got off beside a wall does.
		at = _clear_spot_near(id, at, facing)
		place(id, at, facing)

## How fast the ground a rider is held to may rise *faster than the slope says
## it should*, in metres a second. A wheel meeting a step — the edge of a
## levelled place, a boulder under one wheel — should not fire its rider
## upwards; a machine climbing a bank should take them with it, however steep
## and however fast, which is why this is measured from the slope and not from
## nothing.
const RIDER_LIFTS := 6.0

## How quickly the height a rider is held to settles onto the ground. Low enough
## to take the tremble out of a fast machine, high enough that a hummock at a
## walk is felt.
const HELD_SETTLES := 9.0

## The height a rider is held to this frame, given where they were held last.
##
## Two things at once: the ground's own shape, followed, and its bumps, smoothed
## away. The smoothing was an easing towards the ground, and an easing trails
## anything that keeps moving — ground that falls away at a steady rate under
## a galloping horse was followed a third of a second late, every frame, which
## on a ten-degree bank held the rider sixty centimetres above the saddle. On a
## steeper one the gap passed the metre and a fifth past which the seat lets go
## altogether, and the rider dropped onto the horse, was caught, rose away from
## it and dropped again, all the way down. "I am sitting on it but hanging in
## the air beside it" was this.
##
## So the slope is predicted rather than chased: how fast the ground rises or
## falls under the machine, from how steep it is along the way it is going and
## how fast it is going. The easing then only has the bumps to deal with, which
## is all it was ever for — and on ground that keeps falling it no longer
## falls behind.
##
## `last` is what this returned last frame: the height in x and how fast it
## was moving in y, with Player.NOT_HELD for the height on the first frame. The
## answer comes back the same way.
##
## The rate is taken as it is, not smoothed. Measured over ten thousand frames
## of real slopes: smoothing it cut none of the shiver — that comes from the
## easing below, and stays a third of the raw ground's — and only put the lag
## back. What a rider still feels is the hills themselves, which is right.
static func held_height(
	field: HeightField, kind: StringName, at: Vector3, velocity: Vector3,
	facing: float, last: Vector2, delta: float
) -> Vector2:
	var flat := Vector2(velocity.x, velocity.z)
	var under := ground_under(field, kind, at, facing, flat.length())
	if last.x < Player.NOT_HELD * 0.5:
		return Vector2(under, 0.0)
	var rate := ground_rate(field, kind, at, velocity, facing)
	var expected := last.x + rate * delta
	# Steps are limited, slopes are not: a rise beyond what the slope accounts
	# for is the edge of something, and is climbed rather than leapt.
	under = minf(under, expected + RIDER_LIFTS * delta)
	# Slower the faster it is going: at a walk a rider should follow every
	# hummock, and at sixteen metres a second the same response is a shiver.
	var settles := lerpf(
		HELD_SETTLES, HELD_SETTLES * 0.45,
		clampf(flat.length() / maxf(MountKinds.speed(kind), 0.1), 0.0, 1.0)
	)
	return Vector2(lerpf(expected, under, 1.0 - exp(-settles * delta)), rate)

## How fast the ground a machine of this kind is held to is rising under it,
## moving at `velocity` — falling, if negative — in metres a second.
##
## Taken from ground_under itself, a little ahead and a little behind, rather
## than from the slope at one point. What is predicted has to be the rate of
## the very thing being followed: ground_under averages the ground along the
## whole machine, and the slope under its middle says something else wherever
## the ground curves. In a hollow the two disagreed every frame, the
## disagreement accumulated, and the rider was held below the ground.
static func ground_rate(field: HeightField, kind: StringName, at: Vector3, velocity: Vector3, facing: float) -> float:
	var flat := Vector2(velocity.x, velocity.z)
	var speed := flat.length()
	if speed < 0.05:
		return 0.0
	var along := flat / speed
	var shift := Vector3(along.x, 0.0, along.y) * RATE_REACH
	var ahead := ground_under(field, kind, at + shift, facing, speed)
	var behind := ground_under(field, kind, at - shift, facing, speed)
	return (ahead - behind) / (RATE_REACH * 2.0) * speed

## How far ahead and behind the rate is measured. Short, so it is the rate here
## and now; not so short that one sample landing either side of a terrain
## triangle's edge reads as a cliff.
const RATE_REACH := 0.75

## The surface a machine of this kind, standing here and pointed this way, is
## riding on — the height its rider is held to. Averaged along the way it is
## pointing: a horse two and a half metres long rides out the stones between its
## front and back feet, and so should its rider.
##
## It lives here rather than in the game loop because a check cannot start a
## game loop, and this is exactly the kind of answer that has to be checked:
## get it wrong by a metre and the rider is dragged through whatever he is
## standing on, which the physics then shoves him back out of sideways.
static func ground_under(
	field: HeightField, kind: StringName, at: Vector3, facing: float, speed: float
) -> float:
	# Over the machine's own length, and never less than RIDES_OUT: a bicycle
	# is barely two metres long, so averaging over its wheelbase alone left
	# nearly every stone in the ground still arriving as a jolt, and riding one
	# was being shaken about in the saddle.
	# Over a longer stretch the faster it is going: at speed the ground under a
	# machine changes quickly, and five samples over three metres still handed
	# the rider a tremble. A machine doing sixteen metres a second rides out
	# what is under six of them.
	# On the bridge, the deck itself, and no averaging at all.
	#
	# The deck is a smooth arch by construction — there is nothing on it to
	# ride out — and averaging over it did active harm. A sample taken a
	# couple of metres off the machine's nose leaves the planks as soon as the
	# machine is pointed even slightly across the crossing, and off the planks
	# the surface is the riverbed three metres below: the average dropped, the
	# rider was held below the deck he was standing on, and the physics pushed
	# him back out through whichever face of the deck's prism was nearest —
	# usually a side one. That push is the sliding, and being pushed sideways
	# on a six-metre deck is what put a motorcycle into the handrail.
	var deck := field.bridge_deck_at(at.x, at.z)
	if not is_nan(deck) and absf(at.y - deck) < BridgeSpec.ON_DECK_REACH:
		return deck

	var span := maxf((MountKinds.body_box(kind)[0] as Vector3).z, RIDES_OUT)
	span += clampf(speed * 0.2, 0.0, 3.0)
	var reach: float = span * 0.5
	var along := Vector3(-sin(facing), 0.0, -cos(facing)) * reach
	# Nine samples, weighted towards the middle, so a bump under one wheel
	# counts for less than the ground the whole machine is on. Five left a
	# tremble at speed: every sample that leaves the window at one end is a
	# step in the average, and the fewer there are the bigger each step is.
	#
	# The surface under it, which on the bridge is the deck. Asked with the
	# rider's own height, because the ground under the crossing is the
	# riverbed and a rider held to that is a rider pulled through the planks.
	var total := field.standing_height_at(at.x, at.z, at.y) * 2.0
	var weight := 2.0
	for step: float in [-1.0, -0.75, -0.5, -0.25, 0.25, 0.5, 0.75, 1.0]:
		var sample := at + along * step
		var share := 1.0 if absf(step) < 0.6 else 0.6
		total += field.standing_height_at(sample.x, sample.z, at.y) * share
		weight += share
	return total / weight

## The shortest length of ground a rider is carried over, whatever they are
## riding. A machine shorter than this still rides out what is under it.
const RIDES_OUT := 3.2
