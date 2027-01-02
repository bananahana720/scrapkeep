extends Node3D

signal bolt(from: Vector3, to: Vector3)
signal fracture(at: Vector3)
# One beat of the post that waits for the bolt, and how much of the fuse is gone.
signal called(at: Vector3, burnt: float)

const FlashGuard := preload("res://src/core/flash_guard.gd")
const HitMarks := preload("res://src/core/hit_marks.gd")
const Rig := preload("res://src/world/events/perch_rig.gd")
const Phrase := preload("res://src/world/events/perch_phrase.gd")
const Mind := preload("res://src/combat/warden_mind.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const FOOT := Mind.FOOT_M
const GAP := Mind.GAP_M
const RISE_S := 0.68
# The last bolt lies this far in front of the spire, on the line to the gates.
const FRONT_M := 70.0
# The spire takes the last bolt from a ball that enters its lane, this far from its middle.
const LANE_M := 22.0
const LEAN := 0.21
const LEAN_S := 2.0
# A ball this near a leg of the broken spire has not left the room the leg stands in.
const LEG_ROOM_M := 2.0
# The road is there to be rolled on: only a ball that touches the room it rises into keeps it open.
const ROAD_ROOM_M := 1.0
# The stone of the road ends this far inside its outer edges, and so does what carries the ball.
const ROAD_RIM_M := 0.6
# The beaten hand comes down this far beyond the spire's middle, beside the lane. A ball at full speed covers half of it
# before he is down, and he still has to be in its picture after that. Further off he is too small for a slow ball.
const CRASH_M := 58.0
# The road to the gates rises no nearer to the spire's middle than this.
const ROAD_FROM_M := 30.0
# It rises this far ahead of the ball, and its far end stays this far before the arches, or it would stand in their mouths.
const ROAD_AHEAD_M := 23.0
const ROAD_GATES_M := 20.0
const STAND_M := 9.0
# Every hit pulls the hand down to where the ball looks: this far ahead of where the ball is by then, and so far beside
# its line that no finger reaches the ball, however the hand is turned.
const PULL_AHEAD_M := 22.0
const PULL_BESIDE_M := 14.0
const PULL_SPEED_MAX := 32.0
const PULL_RIM_M := 95.0
const PULL_SPIRE_M := 23.0
# A ring is a band that lies on the ground. The one of the post that waits for the bolt beats brighter than a dark one.
const RING_FLAT := 0.3
const RING_GLOW := 1.35
const ROAD_M := 40.0
# How far the road's far end lies under the ground before it rises.
const ROAD_FLAT := PI / 2.0
const ROAD_UP := 1.29
const TOPPLE_S := 0.9
# The foot that gives way is this high.
const FOOT_HIGH_M := 38.0
const HELP_S := 20.0
# Before the first delivery the help comes sooner.
const FIRST_HELP_S := 8.0
# A ball this near the bolt is coming for it.
const COMING_M := 60.0
const CALL_SLOW_S := 1.1
const CALL_FAST_S := 0.5
const SOURCE := Color("80faff")
const SINK := Color("fff3a6")
const COLD := Color("637485")

var active := false
var phrase: Phrase
# Where the hand lies, until it gets up.
var _lies_at := Vector3.INF
var pull_beside_m := PULL_BESIDE_M
var _struck := Vector3.INF
# How far the road may begin from the spire's middle on the way to the gates.
var road_last_m := INF
var source := Vector3.INF
var destination := Vector3.INF
var _feet: Array[Vector3] = []
var _rings: Array[MeshInstance3D] = []
var _arrows: Array[Node3D] = []
var _center := Vector3.ZERO
var _gap_arrow: Node3D
# The ring of a bolt that lies between the halves of the spire.
var _gap_ring: MeshInstance3D
var _beam: MeshInstance3D
var _call_wait := 0.0
var _beat := 0.0
var _idle := 0.0
var _split := false
var _mouth := 0.0
var _lined_up := false
var _crashing := false
var _hand
var _carry
var _rows
var _terrain
var _rig: Rig
# The cups on the posts, where the park has raised them already. They stay the park's.
var posts: Rig
var _hidden: Array[Node3D] = []
var _front := Vector3.INF
# The way through the spire to the gates.
var _onward := Vector3.BACK
var _rise := 0.0
# The road lies where the ball has just been, and rises once the ball is out of that place.
var _road_waits := false
var _toe := Vector3.INF
var _ahead := Vector3.BACK
var _slabs: Array[StaticBody3D] = []
# Everything that tips over: the piece, how it stood, the edge it turns on, the axis, the angle and the seconds.
var _tipping: Array[Dictionary] = []
var _shapes: Array[CollisionShape3D] = []
var _solids: Array[Dictionary] = []
var _halves: Array[StaticBody3D] = []
# Stone that stands already and still lets the ball through, and how near a ball may be when it turns solid.
var _hollow := {}
var _shells: Array[Node3D] = []
# The meshes the spire's halves had before their rods were cut.
var _whole := {}


func start(hand, carry, terrain, rows) -> void:
	_hand = hand
	# The bolt shows the hit. No word or number stands before it.
	hand.set_meta(HitMarks.QUIET, true)
	_carry = carry
	_terrain = terrain
	_rows = rows
	var mind = hand.mount_driver
	for offset: Vector3 in mind.perch_offsets:
		var at: Vector3 = hand.home + offset
		at.y = terrain.height(at.x, at.z)
		_feet.append(at)
		_rings.append(_ring(at))
		_arrows.append(_arrow(at))
		_arrows[-1].name = "Arrows%d" % (_arrows.size() - 1)
	_take_place()
	_gap_arrow = Node3D.new()
	add_child(_gap_arrow)
	_gap_arrow.global_position = _center
	_gap_arrow.visible = false
	Rig.arrows(_gap_arrow, SOURCE, 2, GAP + 9.5)
	_gap_ring = _ring(_center)
	_gap_ring.material_override.albedo_color = SOURCE
	_gap_ring.hide()
	_beam = Rig.beam()
	add_child(_beam)
	mind.start_relay(hand, _center, Vector3(_center.x, hand.home.y, _center.z) - _onward * STAND_M)
	if not _rig.has_posts():
		_rig.raise_posts(_feet, hand.home.y)
	_rig.string_links()
	var crack := _spire_piece("crack") as MeshInstance3D
	if crack != null:
		_rig.hold_crack(crack)
	# The place of the last bolt, unseen until then.
	_front = _center - _onward * FRONT_M
	_front.y = terrain.height(_front.x, _front.z)
	_feet.append(_front)
	_rings.append(_ring(_front))
	_rings[-1].hide()
	_arrows.append(_arrow(_front))
	phrase = Phrase.new(hand, carry)
	Phrase.ready_jar(self)
	var _strikes := phrase.struck.connect(_aimed)
	var _called := phrase.called.connect(mind.show_sign)
	mind.blow_named = phrase.coming_blow
	var _fed := phrase.fed.connect(bolt.emit)
	hand.goal = guide
	mind.took_off.connect(_hop)
	mind.lightning_at.connect(_aimed)
	_carry.mark_perch(Vector3.INF)
	active = true
	# A ball that comes with a bolt on it brings the first one: it belongs to the post he sits on.
	if _carry.seconds_left() > 0.0:
		destination = _feet[mind.perch]
		_rig.light_post(mind.perch)
	_show_feet()


# Where the spire stands, which way it opens, and the stone it opens into.
func _take_place() -> void:
	var map = _terrain.map()
	var mark: Vector2 = map.beacon
	_center = Vector3(mark.x, _terrain.height(mark.x, mark.y), mark.y)
	_onward = _way_out(map)
	road_last_m = INF
	for slot in (map.gate_slots if "gate_slots" in map else []):
		var arch := Vector3(slot["at"].x - mark.x, 0.0, slot["at"].y - mark.y)
		road_last_m = minf(road_last_m, arch.dot(_onward) - ROAD_GATES_M - ROAD_M)
	_rig = posts
	if _rig == null:
		_rig = Rig.new()
		add_child(_rig)
	for i in 4:
		_shells.append(_rig.stone(-1 if i % 2 == 0 else 1, _center, i < 2))
		_shells[-1].hide()


# The spire as a won fight leaves it, for a run that goes on after the win. The road lies on the way to the gates.
func stand_won(terrain, rows) -> void:
	_terrain = terrain
	_rows = rows
	_take_place()
	_ahead = _onward
	_split = true
	_open_gap()
	_part_halves()
	_tip(INF)
	var crack := _spire_piece("crack")
	if crack != null:
		_retire(crack)
	_lay_road(ROAD_FROM_M)
	_raise(RISE_S)


func _aimed(at: Vector3) -> void:
	if active:
		bolt.emit(_hand.global_position, at)


func _hop(previous: int, next: int) -> void:
	if not active:
		return
	var mind = _hand.mount_driver
	_rig.light_post(next)
	_rig.jump(_hand.home + mind.perch_offsets[previous], _hand.home + mind.perch_offsets[next], mind.ARC_RISE)
	var last: bool = next == _feet.size() - 1
	destination = _center if last else _feet[next]
	source = _front if last else (_center if _split else _feet[previous])
	_carry.mark_perch(source)
	_flash()
	_show_feet()


func _flash() -> void:
	if _split:
		bolt.emit(_center + Vector3(-GAP, 2, 0), _center + Vector3(GAP, 2, 0))
	else:
		bolt.emit(source + Vector3.UP * 70.0, source)


# For a player who has done nothing for a while: from where the bolt is to the post it belongs to. One that came from
# the road is on the ball.
func _help(ball: Vector3) -> void:
	if source.is_finite():
		_flash()
		bolt.emit(source + Vector3.UP, destination + Vector3.UP)
	else:
		bolt.emit(destination + Vector3.UP * 70.0, destination)
		bolt.emit(ball, destination + Vector3.UP)


# One place at a time: first where the bolt is, then, with the bolt on the ball, the post it belongs to.
func _show_feet() -> void:
	var goal := target()
	var carrying: bool = _carry.seconds_left() > 0.0
	for i in _feet.size():
		var here: bool = _feet[i] == goal
		# The front place has a ring only for the last bolt, and while the ball carries only its goal has one.
		_rings[i].visible = here or not carrying and (i == _feet.size() - 1) == (destination == _center)
		_rings[i].material_override.albedo_color = (SINK if carrying else SOURCE) if here else COLD
		_arrows[i].visible = here
		if here:
			Rig.tint(_arrows[i], SINK if carrying else SOURCE)
			Rig.stamp(_arrows[i], 1.0, carrying)
	_gap_arrow.visible = _split and goal == _center
	if _gap_arrow.visible:
		Rig.tint(_gap_arrow, SINK if carrying else SOURCE)
	# A ball that brings the last bolt has the whole lane for it, and no ring.
	_gap_ring.visible = _gap_arrow.visible and not carrying
	if is_instance_valid(_hand):
		_hand.fetch_bolt = not carrying
		_hand.guard_words = _hand.spec.get("fetch_line" if not carrying else ("last_line" if destination == _center else "guard_line"), "")
	_beam.visible = goal.is_finite()
	if _beam.visible:
		_beam.global_position = goal + Vector3.UP * (Rig.BEAM_FROM_M + Rig.BEAM_M * 0.5)
		_beam.material_override.albedo_color = Color(SINK if carrying else SOURCE, 0.6)


# The bolt is lost, but the same place gives a new one at once.
func expire() -> void:
	if not active or not is_instance_valid(_hand):
		return
	phrase.clear()
	_hand.mount_driver.waits = false
	if source.is_finite():
		_carry.mark_perch(source)
		_flash()
	else:
		# The bolt came from the road, and no place here gives it again. He hops on and calls the next one down.
		destination = Vector3.INF
		_rig.light_post(-1)
	_show_feet()


# While the ball carries the bolt its post calls: a beat with a bell, a flash and the arrows stamping down round it,
# faster as the fuse burns.
func _call(delta: float) -> void:
	_beat += delta
	_call_wait -= delta
	var burnt: float = 1.0 - _carry.seconds_left() / _carry.FUSE_S
	if _call_wait <= 0.0:
		_call_wait = lerpf(CALL_SLOW_S, CALL_FAST_S, burnt)
		_beat = 0.0
		called.emit(destination, burnt)
	for i in _feet.size():
		if _feet[i] == destination:
			Rig.stamp(_arrows[i], _beat / CALL_FAST_S, true)
			_rings[i].material_override.albedo_color = SINK * FlashGuard.spike(1.0, lerpf(RING_GLOW, 1.0, minf(_beat / CALL_FAST_S, 1.0)))


func step(delta: float, ball: Vector3) -> void:
	_rig.step(delta)
	_tip(delta)
	_harden(ball)
	if _road_waits and _off_road(ball):
		_road_waits = false
		_rise = RISE_S
	if _rise > 0.0:
		_raise(delta)
		if _rise == 0.0:
			fracture.emit(_toe)
	if not active or not is_instance_valid(_hand):
		return
	if _crashing:
		if _hand.mount_driver.phase == "down":
			_gets_up()
			_crashing = false
			_hand.finish_strike()
			_after_hit()
		return
	if _split:
		# Hold the chosen end around the midline and keep pointing into
		# the slot until the roller has actually drifted out of it.
		var d := ball - _center
		if _mouth == 0.0 or d.z * _mouth < -7.5:
			_mouth = 1.0 if d.z > 0.0 else -1.0
		_lined_up = absf(d.x) <= (GAP - 1.0 if _lined_up else GAP - 2.5)
	_idle += delta
	var carrying: bool = _carry.seconds_left() > 0.0
	# The hand stays on the post it was called to, or the ball would chase it round the bowl.
	_hand.mount_driver.waits = carrying or _wanted(ball)
	_gets_up()
	if not destination.is_finite():
		_hand.mount_driver.conducts = phrase.calling()
		phrase.step(delta)
		return
	if carrying:
		_call(delta)
	elif not (_hand.mount_driver.waits and phrase.fetch(source, destination, _center)):
		phrase.hush()
	_hand.mount_driver.conducts = carrying or phrase.calling()
	phrase.step(delta)
	if _idle + 0.000001 >= (FIRST_HELP_S if _hand.chunks_left() == BossPosture.CHUNKS else HELP_S):
		_idle = 0.0
		_help(ball)
	if _carry.seconds_left() == 0.0:
		if _carry.live() and _inside(ball, source, FOOT) and _carry.take():
			bolt.emit(source + Vector3.UP * 4.0, ball)
			bolt.emit(ball, destination + Vector3.UP * 4.0)
			_call_wait = 0.0
			phrase.carry(destination, _center, source)
			_show_feet()
	elif _inside(ball, destination, FOOT) if destination != _center else _in_lane(ball):
		_deliver(ball, destination)


func _gets_up() -> void:
	if _hand.mount_driver.phase == "down":
		_lies_at = _hand.global_position
	elif _lies_at.is_finite() and _lies_at.distance_to(_hand.global_position) > 0.1:
		phrase.shut(_lies_at)
		_lies_at = Vector3.INF


# A ram on the hand while it is down keeps it quiet until the ball has the next bolt.
func rammed(enemy: Node3D, kind: String, _force: float) -> void:
	if active and enemy == _hand and kind == "ram" and (phrase.open() or _lies_at.is_finite()):
		phrase.dazed = true


# Each hop takes the bolt to another post. It lies still until the first delivery, and later while the ball comes for it.
func _wanted(ball: Vector3) -> bool:
	if not _carry.live() or not source.is_finite():
		return false
	return _hand.chunks_left() == BossPosture.CHUNKS or Vector2(ball.x - source.x, ball.z - source.z).length() < COMING_M


func touch_hand(ball: Vector3) -> void:
	if active and not _crashing and is_instance_valid(_hand) and _carry.seconds_left() > 0.0:
		_deliver(ball, _hand.global_position)


func _deliver(ball: Vector3, at: Vector3) -> void:
	var top: Vector3 = _hand.global_position
	var last := destination == _center
	if last:
		_ahead = _onward if (ball - _center).dot(_onward) < 0.0 else -_onward
		_hand.mount_driver.pull_down_to(_hand, _center + _ahead * CRASH_M + _drift_free_side() * (GAP + pull_beside_m))
	else:
		_hand.mount_driver.pull_down_to(_hand, _in_view(ball))
	if not _hand.receive_strike():
		return
	phrase.clear()
	_carry.spend()
	_struck = at
	bolt.emit(ball, at)
	if _hand.fleet != null:
		_hand.fleet.discover("bolt_home", at)
	if at != top:
		bolt.emit(at, top)
	_crashing = is_instance_valid(_hand) and _hand.mount_driver.phase == "knocked"
	if last:
		_break_spire(top)
	if _crashing:
		_show_feet()
	else:
		_after_hit()


# The post the bolt was brought to last.
func struck() -> Vector3:
	return _struck


# Where the hand is while a bolt tears it off its post, until it lies and the piece breaks. INF at any other time.
func pulled() -> Vector3:
	return _hand.global_position if _crashing and is_instance_valid(_hand) else Vector3.INF


# Ahead of the ball and beside its line, on the side the hand comes from, so it neither crosses the ball's way nor
# lies in it.
func _in_view(ball: Vector3) -> Vector3:
	var travel: Vector3 = _hand.target.planar_velocity()
	var toward: Vector3 = (destination if destination.is_finite() else _hand.global_position) - ball
	var way := travel if travel.length() > 1.0 else Vector3(toward.x, 0.0, toward.z)
	way = way.normalized() if way.length() > 0.1 else _onward
	return landing(ball, way, travel.length(), _hand.global_position, _center, pull_beside_m)


# Off the spire and inside the rim, and never nearer to the ball's line than `aside`. The hand's own side comes first.
static func landing(ball: Vector3, way: Vector3, speed: float, hand_at: Vector3, center: Vector3, aside: float) -> Vector3:
	var beside := way.cross(Vector3.UP)
	if beside.dot(hand_at - ball) < 0.0:
		beside = -beside
	var first := Vector3.INF
	for side: Vector3 in [beside, -beside]:
		var at := ball + way * (minf(speed, PULL_SPEED_MAX) * Mind.KNOCK_SECONDS + PULL_AHEAD_M) + side * aside
		var out := Vector3(at.x - center.x, 0.0, at.z - center.z)
		out = out.normalized() * clampf(out.length(), PULL_SPIRE_M, PULL_RIM_M) if out.length() > 0.1 else side * PULL_SPIRE_M
		at = center + out
		at += side * maxf(0.0, aside - (at - ball).dot(side))
		if Vector2(at.x - center.x, at.z - center.z).length() >= PULL_SPIRE_M - 0.01:
			return at
		if not first.is_finite():
			first = at
	return first


# The side of the lane the ball is not rolling towards.
func _drift_free_side() -> Vector3:
	var side := _ahead.cross(Vector3.UP)
	return -side if side.dot(_hand.target.planar_velocity()) > 0.0 else side


static func _inside(ball: Vector3, foot: Vector3, radius: float) -> bool:
	var d := ball - foot
	return d.y >= -2.0 and d.y <= 7.0 and d.x * d.x + d.z * d.z <= radius * radius


func _after_hit() -> void:
	_idle = 0.0
	source = Vector3.INF
	destination = Vector3.INF
	if is_instance_valid(_hand):
		_hand.mount_driver.waits = false
	_show_feet()
	if not active or not is_instance_valid(_hand):
		return
	if _hand.chunks_left() == 2:
		_split = true
		_rig.split()
		fracture.emit(_center)
		_open_gap()
		_flash()


func target() -> Vector3:
	if not active or _crashing:
		return Vector3.INF
	# A crew can take the charge between hops. The old pickup is then dark.
	return destination if _carry.seconds_left() > 0.0 else _carry.needle()


func seeking_gap() -> bool:
	return _split and target() == _center


# The electrical contact stays at the centre. The visible marker leads
# around the near corner first, including a landing outside a side post.
func guide(ball: Vector3) -> Vector3:
	if not seeking_gap():
		return target()
	var d := ball - _center
	var x := absf(d.x)
	if _lined_up or x <= GAP - 2.5:
		return _center
	var side := signf(d.x)
	for foot in _feet:
		var post := foot - _center
		if post.x * side < GAP or d.z >= post.z + 14.0:
			continue
		if x > absf(post.x) + 3.0 and d.z < post.z + 7.5:
			return foot + Vector3(side * 9, 0, 10.5)
		if x > absf(post.x) - 6.0:
			return foot + Vector3(-side * 12, 0, 10.5)
	var end := _mouth if _mouth != 0.0 else (1.0 if d.z > 0.0 else -1.0)
	var corner := side * maxf(GAP + 11.0, x) if absf(d.z) < 11.5 and x > GAP else 0.0
	return _center + Vector3(corner, 0, end * 17.5)


func _ring(at: Vector3) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var hoop := TorusMesh.new()
	hoop.outer_radius = FOOT
	hoop.inner_radius = FOOT - 1.2
	ring.mesh = hoop
	ring.material_override = Rig.paint(COLD)
	add_child(ring)
	ring.global_position = at + Vector3.UP * 0.35
	ring.scale.y = RING_FLAT
	return ring


func _arrow(at: Vector3) -> Node3D:
	var marker := Node3D.new()
	add_child(marker)
	marker.global_position = at
	marker.visible = false
	Rig.arrows(marker, SINK)
	return marker


func _retire(piece: Node3D) -> void:
	_hidden.append(piece)
	piece.hide()
	_let_through(piece)


func _let_through(piece: Node3D) -> void:
	for shape: CollisionShape3D in piece.find_children("*", "CollisionShape3D", true, false):
		if not shape.disabled:
			_shapes.append(shape)
			shape.set_deferred("disabled", true)
	# The park's posts hold their solids on the body itself, not as nodes under it.
	for body: StaticBody3D in piece.find_children("*", "StaticBody3D", true, false):
		for id in body.get_shape_owners():
			if not body.is_shape_owner_disabled(id) and not body.shape_owner_get_owner(id) is CollisionShape3D:
				_solids.append({"body": body, "id": id})
				body.shape_owner_set_disabled.call_deferred(id, true)


func _open_gap() -> void:
	if is_instance_valid(_rows) and is_instance_valid(_rows.landmark):
		# Only the foot gives way. The spire above it stays.
		var foot := _spire_piece("foot")
		_let_through(_rows.landmark)
		_retire(foot if foot != null else _rows.landmark)
		for part in ["left", "right", "crack"]:
			_shorten(_spire_piece(part))
		var stones := _spire_piece("detail2")
		if stones != null:
			_retire(stones)
	for i in _shells.size():
		var side := -1 if i % 2 == 0 else 1
		var half := _block(Vector3(8, ROAD_M, 15), _center + Vector3(side * (GAP + 4.0), 19, 0))
		_shells[i].reparent(half, false)
		_shells[i].transform = Transform3D.IDENTITY
		_shells[i].show()
		if i < 2:
			_halves.append(half)
			_let_in(half, LEG_ROOM_M)
		else:
			# The road waits under the ground until the end.
			_slabs.append(half)
			half.collision_layer = 0
			half.hide()
			var stone := half.get_child(0) as CollisionShape3D
			(stone.shape as BoxShape3D).size.x -= ROAD_RIM_M
			stone.position.x = -side * ROAD_RIM_M * 0.5


# The rods and the crack that ran down over the foot end where the foot has gone.
func _shorten(half: Node3D) -> void:
	if not half is MeshInstance3D:
		return
	_whole[half] = half.mesh
	var cut: float = FOOT_HIGH_M - half.position.y
	Rig.reshape(half, func(at: Vector3): return Vector3(at.x, maxf(at.y, cut), at.z))


func _spire_piece(part: String) -> Node3D:
	return _rows.landmark.find_child("landmark_spire_" + part, true, false) if is_instance_valid(_rows) and is_instance_valid(_rows.landmark) else null


func _block(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	body.global_position = at
	return body


func _in_lane(ball: Vector3) -> bool:
	return _inside(ball, _center, LANE_M) and absf(ball.x - _center.x) <= GAP


static func _way_out(map) -> Vector3:
	var slots: Array = map.gate_slots if "gate_slots" in map else []
	if slots.is_empty():
		return Vector3.BACK
	var gate: Vector2 = slots[slots.size() >> 1]["at"]
	return Vector3(gate.x - map.beacon.x, 0, gate.y - map.beacon.y).normalized()


# The last hit: the light runs up the crack, both halves of the spire lean apart from the lane outwards, and a post
# that stands in the way out goes over with them. Nothing here touches the ball.
func _break_spire(top: Vector3) -> void:
	var face := _center - _ahead * 15.5
	_rig.climb(top, face + Vector3.UP * 340.0)
	fracture.emit(_center + Vector3.UP * 4.0)
	_part_halves()
	var crack := _spire_piece("crack")
	if crack != null:
		_hidden.append(crack)


# Both halves lean apart, and the post that stands in the way out goes over with the cup on it.
func _part_halves() -> void:
	for i in _halves.size():
		var side := -1 if i == 0 else 1
		_let_in(_halves[i], LEG_ROOM_M)
		var edge := _center + Vector3(side * GAP, -1, 0)
		_tip_over(_halves[i], edge, Vector3.BACK, -side * LEAN, LEAN_S)
		_tip_over(_spire_piece("left" if side < 0 else "right"), edge, Vector3.BACK, -side * LEAN, LEAN_S)
	if not is_instance_valid(_rows):
		return
	for post in _rows.get_children():
		if post in _hidden or not post.has_meta("park_recipe") or post == _rows.landmark:
			continue
		var way: Vector3 = post.global_position - _center
		if way.dot(_ahead) > 0.0 and way.dot(_ahead) < FRONT_M and absf(way.dot(_ahead.cross(Vector3.UP))) < GAP + 6.0:
			_let_through(post)
			var edge := Vector3(post.global_position.x, _center.y - 3.0, post.global_position.z)
			for piece in [post, _rig.let_go(post.global_position)]:
				_tip_over(piece, edge, Vector3.UP.cross(_ahead), PI * 0.5, TOPPLE_S)


func _tip_over(piece: Node3D, edge: Vector3, axis: Vector3, angle: float, seconds: float) -> void:
	if piece != null:
		_tipping.append({"piece": piece, "stood": piece.global_transform, "edge": edge, "axis": axis, "angle": angle, "seconds": seconds, "age": 0.0})


func _tip(delta: float) -> void:
	for row in _tipping:
		if row.age >= row.seconds or not is_instance_valid(row.piece):
			continue
		row.age = minf(row.age + delta, row.seconds)
		var share: float = row.age / row.seconds
		var turn := Transform3D(Basis(row.axis, row.angle * (1.0 - pow(1.0 - share, 2.0))), Vector3.ZERO)
		row.piece.global_transform = Transform3D(Basis.IDENTITY, row.edge) * turn * Transform3D(Basis.IDENTITY, -row.edge) * row.stood


func _let_in(stone: StaticBody3D, room_m: float) -> void:
	stone.collision_layer = 0
	_hollow[stone] = room_m


# Stone stops a ball once it has come to rest and none is in the room it stands in, so that none is ever shut in.
func _harden(ball: Vector3) -> void:
	for leg: StaticBody3D in _hollow.keys():
		if _tipping.any(func(row): return row.piece == leg and row.age < row.seconds):
			continue
		var stone := leg.get_child(0) as CollisionShape3D
		var off := (stone.global_transform.affine_inverse() * ball).abs() - (stone.shape as BoxShape3D).size * 0.5
		if maxf(off.x, maxf(off.y, off.z)) > _hollow[leg]:
			leg.collision_layer = 1
			_hollow.erase(leg)


func won() -> void:
	if not active:
		return
	active = false
	phrase.clear()
	_carry.spend()
	_carry.mark_perch(Vector3.INF)
	for ring in _rings:
		ring.hide()
	for marker in _arrows:
		marker.hide()
	_gap_arrow.hide()
	_gap_ring.hide()
	_beam.hide()
	_rig.light_post(-1)
	if _slabs.is_empty() or not is_instance_valid(_hand):
		return
	# The running face is local -Z. Bury its leading edge by 35 cm so a sphere coming off level ground cannot hit a step.
	var along: float = maxf((_hand.target.shown_position() - _center).dot(_ahead) + ROAD_AHEAD_M, ROAD_FROM_M)
	# No room is left between a ball this far on and the arches. The road rises behind it then.
	_road_waits = _ahead.dot(_onward) > 0.0 and along > road_last_m
	_lay_road(ROAD_FROM_M if _road_waits else along)
	_rise = 0.0 if _road_waits else RISE_S
	_raise_to(0.0)


# The road's near edge lies this far beyond the middle of the spire.
func _lay_road(along: float) -> void:
	_toe = _center + _ahead * along
	_toe.y = _terrain.height(_toe.x, _toe.z) - 0.35
	for slab in _slabs:
		slab.show()


# Whether the ball is neither over the place of the road nor about to roll onto it.
func _off_road(ball: Vector3) -> bool:
	var from := ball - _toe
	var along := from.dot(_ahead)
	return along < -ROAD_AHEAD_M or along > ROAD_M + LEG_ROOM_M or absf(from.dot(_ahead.cross(Vector3.UP))) > GAP + LEG_ROOM_M


# The road heaves up out of the ground on its near edge, ahead of the ball.
func _raise(delta: float) -> void:
	_rise = maxf(0.0, _rise - delta)
	_raise_to(1.0 - _rise / RISE_S)
	if _rise == 0.0:
		for slab in _slabs:
			_let_in(slab, ROAD_ROOM_M)


func _raise_to(share: float) -> void:
	var axes := Basis.looking_at(-_ahead, Vector3.UP) * Basis(Vector3.RIGHT, lerpf(ROAD_FLAT, ROAD_UP, 1.0 - pow(1.0 - share, 2.0)))
	var mid := _toe - axes * Vector3(0, -ROAD_M * 0.5, -7.5)
	for i in _slabs.size():
		_slabs[i].global_transform = Transform3D(axes, mid + axes.x * (-4.0 if i == 0 else 4.0))


func restore() -> void:
	active = false
	if phrase != null:
		phrase.clear()
	_rise = 0.0
	_road_waits = false
	for row in _tipping:
		if is_instance_valid(row.piece):
			row.piece.global_transform = row.stood
	_tipping.clear()
	_hollow.clear()
	if is_instance_valid(_rig):
		_rig.chill()
	for piece in _hidden:
		if is_instance_valid(piece):
			piece.show()
	for half: MeshInstance3D in _whole:
		half.mesh = _whole[half]
	_whole.clear()
	for shape in _shapes:
		if is_instance_valid(shape):
			shape.set_deferred("disabled", false)
	for solid in _solids:
		if is_instance_valid(solid.body):
			solid.body.shape_owner_set_disabled.call_deferred(solid.id, false)
	_solids.clear()
	for half in _halves + _slabs:
		half.collision_layer = 0


func _exit_tree() -> void:
	if is_instance_valid(_rig):
		_rig.chill()
	Rig.strip(self)
