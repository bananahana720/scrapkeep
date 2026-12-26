extends SceneTree
# The blast's clock, crank and lamp rows on a made-up slope, with a ball that is only a point.
# 0. The Pit's file of rows has every field, and a wrong one is found.
# 1. The first hit starts the siren, the next two wind it back to full, a third wind does nothing.
#    Before the first hit and from the first shot on, winding does nothing either.
# 2. One more lamp row is lit with each hit, and the rows stand along the front edge, one above the other.
# 3. A ball rolling through the crank turns it once per pass at 60, 90 and 120 Hz. One that is placed
#    there, one that leans on it and one that passes wide do not. The hook turns it too.
# 4. The face comes down at the same tick of its clock at every rate, and nothing in the module stands up.
# 5. The drawn bulbs: dark glass before the first hit, then white row by row, and no other light.
# 6. A ball that rocks to and fro on the crank counts once until it has really gone.
# 7. The red lane lies on the ground in front 2.5 s before the rock moves, as far and as wide as the rock runs,
#    and is gone when it rests.
# 8. The picture: slabs that touch share their corners, the boulders all leave and sink in, the dust is gone
#    after 5 s, the stones lie on the slope, the same seed breaks the same way, and none of it is solid.
# 9. Machines on the block and in front of it are sent out of the danger, the others are left alone.
# 10. The arms of the siren turn with the ball, and the horn swings only while it howls.

const PitBlast := preload("res://src/world/pit_blast.gd")
const BlastLamps := preload("res://src/world/blast_lamps.gd")
const BlastFlight := preload("res://src/world/blast_flight.gd")
const BlastSiren := preload("res://src/world/blast_siren.gd")
const BlastRows := preload("res://src/world/blast_rows.gd")
const BlastRock := preload("res://src/world/blast_rock.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

const ID := "face"
const ROW := {"id": ID, "at": [0, 0], "yaw_deg": 90, "size": [57, 20, 62], "post": [-5, 34], "siren_s": 9, "ground": "tailings"}
const HOME := Vector3(-60, 1, 0)

var _t := T.new("pit_blast_test")
var _blast: PitBlast
var _player: StubPlayer
var _events: StubEvents
var _lids := {}
var _told: Array[String] = []


class StubState:
	var velocity := Vector3.ZERO


class StubPlayer extends RefCounted:
	var state := StubState.new()
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at

	func add_external_accel(_accel: Vector3) -> void:
		pass


class StubGround extends RefCounted:
	var at: Callable

	func height(x: float, z: float) -> float:
		return at.call(x, z)


class StubOwner extends RefCounted:
	var rock: BlastRock


class StubMachine extends Node3D:
	var kind := "swarm"
	var spots: Array[Vector3] = []

	func is_dead() -> bool:
		return false

	func rally_to(spot: Vector3, _seconds: float) -> bool:
		spots.append(spot)
		return true


class StubEvents extends RefCounted:
	signal harpoon_bit(body: Node3D, at: Vector3)

	func bite(body: Node3D) -> void:
		harpoon_bit.emit(body, body.global_position)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_rows()
	_check_edges()
	_check_winding()
	_check_too_late()
	_check_lamps()
	_check_bulbs()
	for hz: int in [60, 90, 120]:
		_check_passes(hz)
		_check_fall(hz)
	_check_misses()
	_check_hook()
	_check_rocking()
	_check_mark()
	_check_break()
	_check_let_go()
	_check_dust()
	_check_flight()
	_check_siren()
	_drop()
	quit(_t.verdict())


# The hidden slope, and the block's top over it while the lid is on.
func _height(x: float, z: float) -> float:
	for lid: Array in _lids.values():
		if (lid[0] as Rect2).has_point(Vector2(x, z)):
			return lid[1]
	return -20.0 * clampf(x / 57.0, 0.0, 1.0)


func _set_lid(id: String, area: Rect2, top: float) -> void:
	if top == -INF:
		_lids.erase(id)
	else:
		_lids[id] = [area, top]


func _drop() -> void:
	if _blast != null:
		_blast.teardown()
		_blast.free()
		_blast = null
	_lids.clear()


func _fresh(draw := false, key := 1) -> void:
	_drop()
	_told.clear()
	_player = StubPlayer.new()
	_player.at = HOME
	_events = StubEvents.new()
	_blast = PitBlast.new()
	root.add_child(_blast)
	_blast.moment.connect(func(_id: String, what: String, _at: Vector3) -> void: _told.append(what))
	var ground := StubGround.new()
	ground.at = _height
	_blast.build([ROW], {"height": _height, "lid": _set_lid, "terrain": ground, "player": _player, "events": _events,
		"draw": draw, "seed": key}, {})


func _wait(seconds: float, hz := 90) -> void:
	for i in roundi(seconds * hz):
		_blast.step(1.0 / hz)


func _pass(speed: float, hz: int, wide := 0.0) -> void:
	var mid := _blast.post_of(ID) + Vector3.UP
	_player.state.velocity = Vector3(speed, 0, 0)
	for i in roundi(20.0 / speed * hz) + 1:
		_player.at = mid + Vector3(-10.0 + speed * i / hz, 0, wide)
		_blast.step(1.0 / hz)
	_player.state.velocity = Vector3.ZERO
	_player.at = HOME


func _check_rows() -> void:
	var data := BlastRows.read(BlastRows.PATH % "park_pit")
	_t.eq("the Pit's rows can be built", BlastRows.faults(data, "park_pit"), [] as Array[String])
	_t.eq("the Pit has one face", BlastRows.of("park_pit").size(), 1)
	_t.eq("a park without a file has none", BlastRows.of("park_dam"), [])
	var row: Dictionary = data["blast_rows"][0]
	for wrong: Array in [["a field nothing reads", {"sirens": 9.0}, ""], ["a misspelt field", {"sirens": 9.0}, "siren_s"], ["a missing field", {}, "post"], ["a wrong type", {"size": [57.0, 20.0]}, ""],
			["a word for a number", {"yaw_deg": "east"}, ""]]:
		var bad := row.merged(wrong[1], true)
		bad.erase(wrong[2])
		_t.check("%s is found" % wrong[0], not BlastRows.faults(data.merged({"blast_rows": [bad]}, true), "park_pit").is_empty())
	_t.check("a row that stands twice is found", not BlastRows.faults(data.merged({"blast_rows": [row, row]}, true), "park_pit").is_empty())
	_t.check("a file for another park is found", not BlastRows.faults(data, "park_dam").is_empty())


## A square edge of 2 cm throws a ball of 26 m/s up at 5 to 7 m/s, so every strip's top runs down at its rim.
func _check_edges() -> void:
	_fresh()
	var strips := 0
	var worst := -INF
	for body: Node in _blast.find_children("Blast_*_top*", "AnimatableBody3D", true, false):
		var solid := (body.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D).shape
		var points: PackedVector3Array = solid.get_debug_mesh().get_faces()
		var box := solid.get_debug_mesh().get_aabb()
		strips += 1
		for at in points:
			var in_x := minf(at.x - box.position.x, box.end.x - at.x)
			var in_z := minf(at.z - box.position.z, box.end.z - at.z)
			if minf(in_x, in_z) < 0.01:
				worst = maxf(worst, at.y - box.end.y)
	_t.check("the rim of every strip lies under its top", strips >= PitBlast.STRIPS and worst <= -0.04, "%d strips, rim at %.3f" % [strips, worst])


func _check_winding() -> void:
	_fresh()
	_t.check("winding before the first hit does nothing", not _blast.wind(ID) and _blast.phase_of(ID) == PitBlast.Phase.WHOLE)
	_t.check("the first hit starts the siren", _blast.crank(ID) and not _blast.crank(ID))
	for k in 2:
		_wait(5.0)
		_t.near("%d: five seconds are gone" % k, _blast.fuse_left(ID), 4.0, 0.02)
		_t.check("%d: winding works" % k, _blast.wind(ID))
		_t.near("%d: the siren has its full length again" % k, _blast.fuse_left(ID), 9.0)
		_t.eq("%d: the count can be read" % k, _blast.winds_of(ID), k + 1)
	_wait(5.0)
	_t.check("a third wind does nothing", not _blast.wind(ID) and _blast.winds_of(ID) == 2)
	_t.near("a third wind leaves the clock alone", _blast.fuse_left(ID), 4.0, 0.02)
	_t.eq("each wind is told once", _told.count("wound"), 2)


func _check_too_late() -> void:
	_fresh()
	_blast.crank(ID)
	_wait(9.1)
	_t.eq("the first shot has gone", _told.count("shot"), 1)
	_t.check("winding after the first shot does nothing", not _blast.wind(ID) and _blast.winds_of(ID) == 0)
	_wait(5.0)
	_t.check("the face is down and stays down", _blast.phase_of(ID) == PitBlast.Phase.DOWN and not _blast.wind(ID) and not _blast.crank(ID))


func _check_lamps() -> void:
	_fresh()
	var lit: Array[int] = [_blast.lamps_lit(ID)]
	_blast.crank(ID)
	lit.append(_blast.lamps_lit(ID))
	for k in 3:
		_blast.wind(ID)
		lit.append(_blast.lamps_lit(ID))
	_t.eq("one more row with each hit, three at most", lit, [0, 1, 2, 3, 3] as Array[int])
	var top := -INF
	for k in PitBlast.LAMP_ROWS:
		var row := _blast.lamp_row(ID, k)
		var places: PackedVector3Array = row.get_meta("places")
		var ends := [_blast.local_of(ID, row.global_transform * places[0]), _blast.local_of(ID, row.global_transform * places[-1])]
		_t.check("row %d runs along the front edge" % k, ends[0].z > 53.0 and ends[0].z < 57.0
			and absf(ends[0].x + ends[1].x) < 0.01 and absf(ends[0].x) > 26.0 and absf(ends[0].x) < 31.0, str(ends))
		_t.check("row %d stands above the one before" % k, ends[0].y > top + 1.0 and row.get_child_count() == 0, str(ends[0].y))
		top = ends[0].y


func _lit_rows() -> Array:
	return range(PitBlast.LAMP_ROWS).map(func(k: int) -> bool: return BlastLamps.is_lit(_blast.lamp_row(ID, k)))


func _check_bulbs() -> void:
	_fresh(true)
	_t.eq("no bulb shines before the first hit", _lit_rows(), [false, false, false])
	_blast.crank(ID)
	_t.eq("the first hit lights the lowest row", _lit_rows(), [true, false, false])
	_blast.wind(ID)
	_t.eq("the second hit lights the next", _lit_rows(), [true, true, false])
	_blast.wind(ID)
	_t.eq("the third hit lights the last", _lit_rows(), [true, true, true])
	_t.check("lit bulbs are white", BlastLamps.WHITE.s < 0.1 and BlastLamps.WHITE.v > 0.9)
	_t.eq("nothing but the bulbs gives light", _blast.find_children("*", "Light3D", true, false).size(), 0)
	for k in PitBlast.LAMP_ROWS:
		var row := _blast.lamp_row(ID, k)
		var box: AABB = row.get_node("Fittings").get_aabb()
		_t.near("row %d stands on the block" % k, row.position.y + box.position.y, 0.0, 0.05)
		_t.check("row %d stays on the block's width" % k, box.position.x > -31.0 and box.end.x < 31.0, str(box))
	_wait(13.0)
	_t.check("the lamps are gone with the rock", not _blast.lamp_row(ID, 0).is_visible_in_tree())


func _check_passes(hz: int) -> void:
	_fresh()
	for k in 3:
		_pass(30.0, hz)
		_t.eq("%d Hz: pass %d turns the crank once" % [hz, k + 1], _blast.lamps_lit(ID), k + 1)
	_pass(30.0, hz)
	_t.eq("%d Hz: a fourth pass does nothing" % hz, _blast.winds_of(ID), 2)


func _check_fall(hz: int) -> void:
	_fresh()
	_blast.crank(ID)
	var tops: Array[float] = []
	var rose := false
	for body in _blast.find_children("Blast_*_top*", "AnimatableBody3D", true, false):
		tops.append(body.position.y)
	var ticks := 0
	while _blast.phase_of(ID) != PitBlast.Phase.DOWN and ticks < 20 * hz:
		_blast.step(1.0 / hz)
		ticks += 1
		var i := 0
		for body in _blast.find_children("Blast_*_top*", "AnimatableBody3D", true, false):
			rose = rose or body.position.y > tops[i] + 0.0001
			tops[i] = body.position.y
			i += 1
	_t.near("%d Hz: it is down after the same time" % hz, float(ticks) / hz, 12.5, 0.03)
	_t.check("%d Hz: no solid rises" % hz, not rose and tops.size() == PitBlast.STRIPS)
	_t.eq("%d Hz: six shots, one slide, one rest" % hz, [_told.count("shot"), _told.count("slide"), _told.count("rest")], [6, 1, 1])
	_t.check("%d Hz: the block no longer counts as ground" % hz, _lids.is_empty())


func _check_misses() -> void:
	_fresh()
	_player.at = _blast.post_of(ID) + Vector3.UP
	_wait(1.0)
	_t.eq("a ball placed at the crank at rest does not turn it", _blast.phase_of(ID), PitBlast.Phase.WHOLE)
	_player.at = HOME
	_wait(0.1)
	_player.state.velocity = Vector3(14, 0, 0)
	_player.at = Vector3(40, 1, 34)
	_wait(0.1)
	_t.eq("a ball placed on the far side does not turn it", _blast.phase_of(ID), PitBlast.Phase.WHOLE)
	_pass(14.0, 90, 3.0)
	_t.eq("a ball that passes 3 m wide does not turn it", _blast.phase_of(ID), PitBlast.Phase.WHOLE)


func _check_hook() -> void:
	_fresh()
	var other := StaticBody3D.new()
	root.add_child(other)
	_events.bite(other)
	_t.eq("a hook in something else does nothing", _blast.phase_of(ID), PitBlast.Phase.WHOLE)
	other.free()
	var bites := _blast.find_children("Blast_*_crank", "StaticBody3D", true, false)
	_t.eq("the crank has one body for the hook", bites.size(), 1)
	_t.eq("only the hook finds it", bites[0].collision_layer, Augments.GRAPPLE_HANDLE_MASK)
	_events.bite(bites[0])
	_t.eq("the hook turns the crank", _blast.phase_of(ID), PitBlast.Phase.SIREN)
	_events.bite(bites[0])
	_t.eq("the hook winds it", _blast.winds_of(ID), 1)


func _check_rocking() -> void:
	_fresh()
	var mid := _blast.post_of(ID) + Vector3.UP
	_player.state.velocity = Vector3(14, 0, 0)
	for off: float in [0.0, 3.0, 0.0, -3.0, 0.0]:
		_player.at = mid + Vector3(off, 0, 0)
		_wait(0.05)
	_t.check("rocking on the crank counts once", _blast.phase_of(ID) == PitBlast.Phase.SIREN and _blast.winds_of(ID) == 0)
	for off: float in [5.0, 0.0]:
		_player.at = mid + Vector3(off, 0, 0)
		_wait(0.05)
	_t.eq("coming back from 5 m counts again", _blast.winds_of(ID), 1)


func _check_mark() -> void:
	_fresh()
	var ready := _marks()
	_t.check("the lane is laid before anyone cranks, and nobody sees it or is warned by it",
		ready.size() == 1 and not ready[0].is_visible_in_tree() and _shown_marks().is_empty() and get_nodes_in_group(Threat.GROUP).is_empty())
	_blast.crank(ID)
	_wait(8.5)
	_t.check("the same lane is the one that is shown", _shown_marks() == ready and ready[0].is_visible_in_tree())
	_blast.wind(ID)
	_t.check("winding the siren back takes the lane away", _shown_marks().is_empty() and ready[0].warn_fraction() == 0.0)
	_fresh()
	_blast.crank(ID)
	var laid := -1.0
	var moved := -1.0
	var whole := true
	for i in 13 * 90:
		_blast.step(1.0 / 90.0)
		var marks := get_nodes_in_group("telegraph").filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())
		if laid < 0.0 and not marks.is_empty():
			laid = i / 90.0
			for x: float in [57.5, 70.0, 80.5]:
				for z: float in [-30.5, 0.0, 30.5]:
					whole = whole and marks[0].contains(Vector3(x, -20.0, z))
			whole = whole and not marks[0].contains(Vector3(84.0, -20.0, 0.0)) and not marks[0].contains(Vector3(70.0, -20.0, 33.0))
			_t.check("the lane is a danger the player is warned of", marks.size() == 1 and marks[0].is_hostile())
			var band: Vector4 = marks[0].light().get_instance_shader_parameter("band")
			_t.check("and it stays on the floor, off the rock", band.y < PitBlast.MARK_UP_M + 0.001 and band.x < 0.0, str(band))
		if moved < 0.0 and _told.has("slide"):
			moved = i / 90.0
			_t.check("the lane still lies there when the rock moves", marks.size() == 1)
		if moved >= 0.0 and i == roundi((moved + 0.7) * 90.0):
			# 0.7 s in, the rock's front is some 14 m out.
			var dark: Vector4 = marks[0].light().get_instance_shader_parameter("extent")
			_t.check("no red where the rock already lies", not marks[0].contains(Vector3(66.0, -20.0, 0.0)) and dark.x < -9.0, str(dark))
			_t.check("whoever stands ahead of it still sees the red", marks[0].contains(Vector3(75.0, -20.0, 0.0)) and dark.x > -17.0 and marks[0].is_visible_in_tree(), str(dark))
			# gap_to() rounds a lane's end by half its width: 2 m behind that is 2 m away.
			var behind: Vector3 = marks[0].center + marks[0].dir * (-dark.x - marks[0].width * 0.5 - 2.0)
			_t.near("the way to the danger is measured from the rock's front", marks[0].gap_to(behind), 2.0, 0.01)
	_t.near("the lane is laid 2.5 s before the rock moves", moved - laid, 2.5, 0.03)
	_t.check("the lane covers what the rock runs over and no more", whole)
	_t.eq("the lane is gone when the rock rests", get_nodes_in_group("telegraph").filter(
		func(node: Node) -> bool: return not node.is_queued_for_deletion()).size(), 0)


func _marks() -> Array:
	return _blast.get_children().filter(func(node: Node) -> bool: return node is Telegraph and not node.is_queued_for_deletion())


func _shown_marks() -> Array:
	return get_nodes_in_group("telegraph").filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())


func _slabs() -> Array[MeshInstance3D]:
	var all: Array[MeshInstance3D] = []
	for body in _blast.find_children("Blast_*_top*", "AnimatableBody3D", true, false):
		all.append_array(body.find_children("*", "MeshInstance3D", false, false))
	return all


# The corners of a piece in the block's own space, to the millimetre.
func _corners(piece: MeshInstance3D) -> Dictionary:
	var found := {}
	for at: Vector3 in piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		found[Vector3i((at * 1000.0).round())] = true
	return found


func _check_break() -> void:
	_fresh()
	var solids := _blast.find_children("*", "CollisionObject3D", true, false).size()
	_fresh(true)
	_t.eq("the picture adds nothing solid", _blast.find_children("*", "CollisionObject3D", true, false).size(), solids)
	var slabs := _slabs()
	_t.eq("one slab for each strip", slabs.size(), PitBlast.STRIPS)
	for k in slabs.size() - 1:
		var front := _corners(slabs[k])
		var shared := _corners(slabs[k + 1]).keys().filter(func(at: Vector3i) -> bool: return front.has(at))
		_t.eq("slabs %d and %d meet in the same corners" % [k, k + 1], shared.size(), (BlastRock.SLAB_ALONG + 1) * (BlastRock.SLAB_DOWN + 1))
		var line := shared.filter(func(at: Vector3i) -> bool: return at.y > -500).map(func(at: Vector3i) -> int: return at.z)
		_t.check("the break between them is uneven", line.max() - line.min() > 1500, str(line.max() - line.min()))
	_blast.crank(ID)
	_wait(10.6)
	var first := _picture()
	_wait(6.5)
	_t.check("no slab and no boulder is left", _blast.find_children("*", "MeshInstance3D", true, false).filter(
		func(piece: MeshInstance3D) -> bool: return piece.is_visible_in_tree() and _is_rock(piece)).is_empty())
	var low := INF
	var high := -INF
	var stones := _blast.stones_of(ID)
	for at in stones:
		low = minf(low, at.y - _height(at.x, at.z))
		high = maxf(high, at.y - _height(at.x, at.z))
	_t.eq("five shapes of stone stay", stones.size(), BlastRock.STONE_MODELS.size() * BlastRock.STONES_EACH)
	_t.check("they lie on the slope", low > 0.0 and high < 0.2, "%.2f to %.2f" % [low, high])
	for other: int in [1, 2]:
		_fresh(true, other)
		_blast.crank(ID)
		_wait(10.6)
		_t.eq("seed %d breaks %s" % [other, "the same way again" if other == 1 else "another way"], _picture() == first, other == 1)


func _is_rock(piece: MeshInstance3D) -> bool:
	return piece.mesh != null and piece.mesh.surface_get_material(0) != null and piece.mesh.surface_get_material(0).resource_name == BlastRock.ROCK_SLOT


func _picture() -> Array:
	return _blast.find_children("*", "MeshInstance3D", true, false).filter(_is_rock).map(
		func(piece: MeshInstance3D) -> Transform3D: return piece.global_transform)


# The game binds the face into the question, as here. A bare method would hold on to nobody.
func _flat(_at: Vector3, _owner: StubOwner) -> float:
	return -20.0


# The rock asks its owner for the ground while it is built. If it held on to it, neither would ever be freed.
func _check_let_go() -> void:
	var holder := Node3D.new()
	_t.check("a rock that is let go is freed with its owner", _built_and_let_go(holder).get_ref() == null)
	holder.free()


# In a call of its own, because a call keeps what it handed over until it ends.
func _built_and_let_go(holder: Node3D) -> WeakRef:
	var owner := StubOwner.new()
	owner.rock = BlastRock.new()
	owner.rock.build(holder, Transform3D.IDENTITY, Vector3(57, 20, 62), [holder] as Array[Node3D], {"shots": 6, "shot_gap_s": 0.25, "slide_at_s": 1.0,
		"run_m": 24.0, "run_s": 1.9}, _flat.bind(owner), null, 1)
	return weakref(owner)


func _check_dust() -> void:
	_fresh(true)
	var cloud: MultiMeshInstance3D = _blast.find_children("BlastDust", "MultiMeshInstance3D", true, false)[0]
	var lattice: Texture2D = cloud.multimesh.mesh.surface_get_material(0).get_shader_parameter("lattice")
	var tones := {}
	if lattice != null:
		for byte in lattice.get_image().get_data():
			tones[byte] = true
	_t.check("the wisps have their noise", tones.size() > 200, str(tones.size()))
	_blast.crank(ID)
	_wait(8.9)
	_t.check("no dust before the first shot", not cloud.visible)
	_wait(0.2)
	_t.check("dust from the first shot on", cloud.visible)
	var last := _blast.dust_ends_s(ID)
	_t.check("the last puff is gone 4 to 5 s after the rock moves", last > 5.0 and last < 6.0, str(last))
	_wait(6.0)
	_t.check("then the cloud is put away", not cloud.visible)


func _check_flight() -> void:
	_fresh()
	var places := {"on top": Vector3(40, 1, 5), "in front": Vector3(68, -19, 20), "at the far end of the lane": Vector3(79, -19, 0),
		"behind": Vector3(-20, 1, 0), "beside": Vector3(30, 1, 45), "far off": Vector3(120, -19, 0)}
	var machines := {}
	for name: String in places:
		var machine := StubMachine.new()
		root.add_child(machine)
		machine.add_to_group("enemy")
		machine.global_position = places[name]
		machines[name] = machine
	_wait(2.0)
	_t.check("nobody runs before the siren", machines.values().all(func(m: StubMachine) -> bool: return m.spots.is_empty()))
	_blast.crank(ID)
	_wait(2.5)
	for name: String in places:
		var spots: Array[Vector3] = machines[name].spots
		var safe := not spots.is_empty() and BlastFlight.way_out(_blast.local_of(ID, spots[0]), Vector3(57, 20, 62), PitBlast.RUN_M) == Vector3.ZERO
		_t.check("the machine %s %s" % [name, "runs to safety" if name in ["on top", "in front", "at the far end of the lane"] else "stays"],
			safe if name in ["on top", "in front", "at the far end of the lane"] else spots.is_empty(), str(spots.slice(0, 1)))
		machines[name].free()


func _check_siren() -> void:
	for hz: int in [60, 90, 120]:
		_fresh(true)
		var siren: Node3D = _blast.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node.has_method("horn_swing"))[0]
		_wait(1.0, hz)
		_t.near("%d Hz: the arms rest" % hz, siren.spin, 0.0)
		var mid := _blast.post_of(ID) + Vector3.UP
		_player.state.velocity = Vector3(0, 0, 20)
		for i in hz / 2 + 1:
			_player.at = mid + Vector3(0, 0, -5.0 + 20.0 * i / hz)
			_blast.step(1.0 / hz)
			if i == hz / 4:
				_t.near("%d Hz: the arms go as fast as the ball" % hz, absf(siren.spin) * BlastSiren.SHAFT.z, 20.0, 0.1)
				var arm: Vector3 = siren.global_basis * Vector3.UP.cross(-BlastSiren.SHAFT) * siren.spin
				_t.check("%d Hz: and the same way" % hz, arm.z > 19.0, str(arm))
		_player.state.velocity = Vector3.ZERO
		_player.at = HOME
		var most := 0.0
		for i in 4 * hz:
			_blast.step(1.0 / hz)
			most = maxf(most, absf(siren.horn_swing()))
		_t.check("%d Hz: the horn swings while it howls" % hz, most > 0.4, str(most))
		_wait(14.0, hz)
		_t.near("%d Hz: it stands still afterwards" % hz, siren.horn_swing(), 0.0)
		_t.near("%d Hz: and so do the arms" % hz, siren.spin, 0.0, 0.05)
