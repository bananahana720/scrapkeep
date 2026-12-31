extends SceneTree

# A guard that wears a part (part_guard.gd) and the pair's seat on the ball (pair_seat.gd), with no game.
# (a) it wears the half a hole asks for, else an ordinary part, and changes when a hole opens;
# (b) hooked, beaten or rammed from behind the part comes off, at 14, 24 and 30 m/s and 60, 90 and 120 Hz,
#     reaches the ball once, and nothing touches the ball; a ram from the front takes nothing off. Front and back are
#     those of the drawn model, however its body stands;
# (c) rolled past, the guard is met and keeps its part; a guard beaten far away leaves it lying, and is met once
#     the ball has left it there; a part on its way to the ball is not promised to a rack; a guard that never
#     stood is passed like any other; and one whose part was taken is gone when the park is built again;
# (d) its charge shows the pair's trick once each, and an ordinary part shows none;
# (e) the seat shows a hole in the missing outline, locks when it fills, says so once, and is right after a jump in state;
#     and it stays level at the back while the ball's level part turns, or takes the model's own place;
# (f) the block's arm fits through the ring's mouth, and once the ring has turned it no longer comes out.
# (g) from in front of the guard the worn half is the counterpart of the hole on the ball, not its mirror image; torn off
#     it turns and shrinks in small steps and ends where the seat's own half begins, which looks the same at first;
# (h) the line over it comes for a hole only, and never in a fight, a big one or an ordinary one;
# (i) it ends at once when the guard is beaten, puts on another part or loses this node, and the next guard's can start.

const PartGuard := preload("res://src/world/part_guard.gd")
const PairSeat := preload("res://src/build/pair_seat.gd")
const PairShapes := preload("res://src/build/pair_shapes.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Parts := preload("res://src/build/parts.gd")
const Augments := preload("res://src/movement/augments.gd")

const PAIR := "wrecking_ball"
const ROW := {"id": "test_guard", "enemy": "plated_brute", "at": [0, 0], "wears": "missing_half"}

const HZ := [60, 90, 120]

var t := preload("res://tests/support/t.gd").new("part_guard_test")
var _first := ""
var _second := ""


class FakeGround:
	func drop_point(x: float, z: float, up: float) -> Vector3:
		return Vector3(x, up, z)


class FakeEvents:
	signal enemy_struck(enemy: Node3D, kind: String, force: float)
	signal hunt_opened(pair_id: String)
	signal harpoon_bit(enemy: Node3D, at: Vector3)


class FakeState:
	var velocity := Vector3.ZERO


class FakePlayer:
	var at := Vector3(0, 1, 400)
	var state := FakeState.new()

	func ball_position() -> Vector3:
		return at

	func shown_position() -> Vector3:
		return at


class FakeRun:
	var parts: Array = []
	var gained: Array = []
	var met: Array = []
	var run_seed := 7
	var stage := 2

	func class_id() -> String:
		return "pylon_engineer"

	func add_part(id: String, source: String) -> void:
		parts.append(id)
		gained.append([id, source])

	func meet_guard(pair_id: String) -> void:
		if not pair_id in met:
			met.append(pair_id)


class FakeGuard extends Node3D:
	signal died(at: Vector3, scrap: int)
	var bounty_wake := 0.0
	var bounty_leash := 0.0
	var bounty_return_speed := 0.0
	var charging := false
	var out := false
	var dead := false
	var looks_on := 0.0
	var pivot := Node3D.new()

	func _init() -> void:
		add_child(pivot)

	func is_dead() -> bool:
		return dead

	func is_charging() -> bool:
		return charging

	func crowd_model_root() -> Node3D:
		return pivot

	func carry_bounty(_home: Vector3, _view: MeshInstance3D) -> void:
		pass

	func stand_out(on: bool) -> void:
		out = on

	func look_on_after_miss(seconds: float) -> void:
		looks_on = seconds

	func fall() -> void:
		dead = true
		died.emit(global_position, 8)


class FakeSpawner:
	var tree: SceneTree
	var made: Array = []

	func spawn_enemy(_kind: String, at: Vector3, _affix := "", _perch := Vector3.INF, _health := 1.0) -> Node3D:
		var guard := FakeGuard.new()
		tree.root.add_child(guard)
		guard.global_position = at
		made.append(guard)
		return guard


class FakeBuild:
	var shown: Array = []
	var seat: PairSeat

	func arrival_pose(part_id: String) -> Transform3D:
		return seat.arrival_pose(part_id) if seat != null else Transform3D.IDENTITY

	func show_trick(pair_id: String, _at: Vector3) -> void:
		shown.append(pair_id)


class FakeGiven:
	var ids: Array = []

	func taken(id: String) -> bool:
		return id in ids

	func take(id: String) -> void:
		ids.append(id)


class FakeFlow:
	var big := false

	func big_fight_on() -> bool:
		return big


class FakeBusy:
	var fight := false

	func fighting() -> bool:
		return fight


class FakeCtx:
	var flow := FakeFlow.new()
	var screen_busy := FakeBusy.new()
	var given := FakeGiven.new()
	var terrain := FakeGround.new()
	var events := FakeEvents.new()
	var player := FakePlayer.new()
	var run := FakeRun.new()
	var spawner := FakeSpawner.new()
	var build := FakeBuild.new()
	var calm := false
	var room := true

	func can_spawn() -> bool:
		return room


func _initialize() -> void:
	await process_frame
	_first = Hunts.halves(PAIR)[0]
	_second = Hunts.halves(PAIR)[1]
	_wears()
	_comes_off()
	_passed()
	_trick()
	_seat()
	_turns_in()
	_line()
	_line_ends()
	_fits()
	quit(t.verdict())


func _stand(held: Array, given := FakeGiven.new()) -> Array:
	var ctx := FakeCtx.new()
	ctx.given = given
	ctx.spawner.tree = self
	ctx.run.parts = held.duplicate()
	var post := PartGuard.new()
	root.add_child(post)
	post.setup(ctx, ROW, true)
	post.set_physics_process(false)
	return [post, ctx]


# The ball rolls down the post's z axis at `pace` until it stands at `to_z`.
func _roll(made: Array, to_z: float, pace: float, hz: int) -> void:
	var player: FakePlayer = made[1].player
	player.state.velocity = Vector3(0, 0, signf(to_z - player.at.z) * pace)
	while absf(player.at.z - to_z) > pace / hz:
		player.at += player.state.velocity / hz
		made[0]._physics_process(1.0 / hz)


func _drop(made: Array) -> void:
	for guard in made[1].spawner.made:
		guard.free()
	made[0].free()


func _wears() -> void:
	var made := _stand([_first])
	made[0]._physics_process(0.016)
	t.check("(a) nobody stands there while the ball is far", made[1].spawner.made.is_empty())
	_roll(made, 200.0, 24.0, HZ[0])
	t.eq("(a) it wears the missing half", made[0].part_id, _second)
	t.eq("(a) one guard", made[1].spawner.made.size(), 1)
	t.eq("(a) wearing it, it shows its back after a miss", made[1].spawner.made[0].looks_on, PartGuard.OPEN_BACK_S)
	_drop(made)
	made = _stand([_second])
	_roll(made, 200.0, 24.0, HZ[0])
	t.eq("(a) the other half held, it wears the first", made[0].part_id, _first)
	_drop(made)
	made = _stand([])
	_roll(made, 200.0, 24.0, HZ[0])
	t.check("(a) no hole, an ordinary part", Parts.has(made[0].part_id), made[0].part_id)
	made[1].run.parts.append(_first)
	made[1].events.hunt_opened.emit(PAIR)
	t.eq("(a) a hole opens in sight of it", made[0].part_id, _second)
	var sizes: Array = [150.0, 90.0, 60.0, 30.0].map(func(away: float):
		_roll(made, away, 24.0, HZ[0])
		return snappedf(made[1].spawner.made[0].get_meta(Augments.WORN)[0].scale.x / PartGuard.WORN_SIZE, 0.1))
	t.eq("(a) drawn larger from afar, at its true size wherever a hook reaches", sizes, [2.2, 1.5, 1.0, 1.0])
	_drop(made)


func _comes_off() -> void:
	for pace: float in [14.0, 24.0, 30.0]:
		for hz: int in HZ:
			var label := "(b) %d m/s %d Hz: " % [int(pace), hz]
			var made := _stand([_first])
			_roll(made, 3.0, pace, hz)
			made[1].spawner.made[0].fall()
			_after(label + "beaten", made, pace, hz)
			made = _stand([_first])
			_roll(made, -4.0, pace, hz)
			var guard: Node3D = made[1].spawner.made[0]
			made[1].events.enemy_struck.emit(guard, "shot", 9.0)
			t.eq(label + "a shot in the back takes nothing", made[0].state, PartGuard.WORN)
			made[1].events.enemy_struck.emit(guard, "ram", 9.0)
			_after(label + "rammed from behind", made, pace, hz)
			made = _stand([_first])
			_roll(made, 40.0, pace, hz)
			guard = made[1].spawner.made[0]
			made[1].events.harpoon_bit.emit(guard, Vector3.ZERO)
			t.eq(label + "a hook in its body takes nothing", made[0].state, PartGuard.WORN)
			var worn: Array = guard.get_meta(Augments.WORN)
			t.check(label + "it offers one part to the hook", worn.size() == 1 and Augments.is_worn(worn[0]))
			made[1].events.harpoon_bit.emit(worn[0], Vector3.ZERO)
			t.eq(label + "hooked off, it looks round at once again", guard.looks_on, 0.0)
			t.check(label + "hooked off, the guard offers no more", not guard.has_meta(Augments.WORN) and not Augments.is_worn(worn[0]))
			_after(label + "hooked", made, pace, hz)
	var front := _stand([_first])
	_roll(front, 3.0, 24.0, HZ[0])
	front[1].events.enemy_struck.emit(front[1].spawner.made[0], "ram", 9.0)
	t.eq("(b) a ram from the front takes nothing", front[0].state, PartGuard.WORN)
	front[1].events.enemy_struck.emit(null, "ram", 9.0)
	_drop(front)
	for body: float in [0.0, 0.5 * PI, PI]:
		for seen: float in [0.0, PI]:
			for side: float in [3.0, -4.0]:
				var turned := _stand([_first])
				_roll(turned, side, 24.0, HZ[0])
				var guard: FakeGuard = turned[1].spawner.made[0]
				guard.rotation.y = body
				guard.pivot.rotation.y = seen - body
				turned[1].events.enemy_struck.emit(guard, "ram", 9.0)
				var back := (side > 0.0) != (seen == 0.0)
				t.eq("(b) body %.1f, model %.1f, ball at %.0f: a ram into the seen %s" % [body, seen, side, "back frees it" if back else "front does not"],
					turned[0].state != PartGuard.WORN, back)
				_drop(turned)


func _after(label: String, made: Array, pace: float, hz: int) -> void:
	var player: FakePlayer = made[1].player
	var before := player.state.velocity
	t.check(label + ", it is off", made[0].state in [PartGuard.FALLEN, PartGuard.FLYING])
	t.eq(label + ", no rack is promised it on the way", made[1].run.met, [])
	for i in 2 * hz:
		player.at += before / hz
		made[0]._physics_process(1.0 / hz)
	t.eq(label + ", the half is on the ball once", made[1].run.gained, [[_second, "guard"]])
	t.eq(label + ", the guard counts as met", made[1].run.met, [PAIR])
	t.eq(label + ", the ball kept its speed", player.state.velocity, before)
	t.check(label + ", the speed is the one it came with", is_equal_approx(before.length(), pace))
	_drop(made)


func _passed() -> void:
	var made := _stand([_first])
	_roll(made, 70.0, 24.0, HZ[0])
	t.eq("(c) not met on the way in", made[1].run.met, [])
	_roll(made, -80.0, 24.0, HZ[0])
	t.eq("(c) not met just behind it", made[1].run.met, [])
	_roll(made, -100.0, 24.0, HZ[0])
	t.eq("(c) met once it is well behind", made[1].run.met, [PAIR])
	t.eq("(c) and it keeps the part", [made[0].state, made[1].run.gained], [PartGuard.WORN, []])
	_drop(made)
	made = _stand([_first])
	_roll(made, 80.0, 24.0, HZ[0])
	made[1].spawner.made[0].fall()
	for i in 3 * HZ[0]:
		made[0]._physics_process(1.0 / HZ[0])
	t.eq("(c) beaten from afar, the part lies there", [made[0].state, made[1].run.gained, made[1].run.met], [PartGuard.FALLEN, [], []])
	_roll(made, 100.0, 24.0, HZ[0])
	t.eq("(c) left lying, the guard is met", [made[0].state, made[1].run.met], [PartGuard.FALLEN, [PAIR]])
	_roll(made, 0.0, 24.0, HZ[0])
	t.eq("(c) until the ball comes by", made[1].run.gained, [[_second, "guard"]])
	_drop(made)
	made = _stand([_first])
	_roll(made, 100.0, 24.0, HZ[0])
	made[1].spawner.made.pop_back().free()
	_roll(made, 4.0, 24.0, HZ[0])
	t.eq("(c) a guard that is simply gone still leaves the part", made[1].run.gained, [[_second, "guard"]])
	var given: FakeGiven = made[1].given
	_drop(made)
	made = _stand([], given)
	_roll(made, -100.0, 24.0, HZ[0])
	t.eq("(c) built again, a guard whose part was taken stays gone", [made[1].spawner.made.size(), made[1].run.gained], [0, []])
	_drop(made)
	for held: Array in [[_first], []]:
		for why: String in ["calm", "room"]:
			made = _stand(held)
			made[1].set(why, why == "calm")
			_roll(made, -80.0, 24.0, HZ[0])
			t.eq("(c) never stood for %s, not met beside its post" % why, made[1].run.met, [])
			_roll(made, -100.0, 24.0, HZ[0])
			t.eq("(c) never stood for %s, met once its post is behind if a hole was open" % why,
				[made[1].spawner.made.size(), made[1].run.met], [0, [PAIR] if held == [_first] else []])
			_drop(made)


func _trick() -> void:
	for held: Array in [[_first], []]:
		var made := _stand(held)
		_roll(made, 40.0, 24.0, HZ[0])
		var guard: FakeGuard = made[1].spawner.made[0]
		for charge in 2:
			for on: bool in [true, true, false, false]:
				guard.charging = on
				made[0]._physics_process(1.0 / HZ[0])
		var wanted: Array = [PAIR, PAIR] if Hunts.pair_of(made[0].part_id) == PAIR else []
		t.eq("(d) two charges with %s" % made[0].part_id, made[1].build.shown, wanted)
		_drop(made)


func _seat() -> void:
	var ball := Node3D.new()
	root.add_child(ball)
	var seat := PairSeat.new()
	ball.add_child(seat)
	seat.show_parts(["rivet_plating"])
	t.eq("(e) nothing without a half", [seat.pair_shown(), seat.get_child_count()], ["", 0])
	seat.show_parts([_first])
	t.eq("(e) a hole for the second half", [seat.missing_side(), seat.locking()], [1, false])
	var closed: Array = []
	seat.closed.connect(func(pair_id: String): closed.append(pair_id))
	t.eq("(e) the first half alone closes nothing", [seat.take_in(_first, [_first]), seat.locking()], [false, false])
	t.eq("(e) filled, it locks", [seat.take_in(_second, [_first, _second]), seat.missing_side(), seat.locking()], [true, -1, true])
	t.eq("(e) not closed while it turns", closed, [])
	for i in HZ[0]:
		seat._process(1.0 / HZ[0])
	t.eq("(e) and has closed, once, in under a second", [seat.locking(), closed], [false, [PAIR]])
	seat.charge(true)
	t.check("(e) it burns until its first hit", seat.charged())
	seat.charge(false)
	t.check("(e) and not after", not seat.charged())
	seat.show_parts([_first])
	seat.charge(true)
	t.check("(e) an open pair cannot burn", not seat.charged())
	seat.show_parts([_second])
	t.eq("(e) begun again with the other half: a hole for the first", [seat.missing_side(), seat.locking()], [0, false])
	seat.show_parts([])
	seat.show_parts([_first, _second])
	t.eq("(e) loaded whole: no hole and no second lock", [seat.missing_side(), seat.locking()], [-1, false])
	seat.show_parts([_first])
	seat.show_parts([_first, _second])
	t.eq("(e) loaded whole over an open hole: the same", [seat.missing_side(), seat.locking(), closed], [-1, false, [PAIR]])
	t.eq("(e) both halves leave the ordinary places", PairSeat.rest(["a", _first, _second, _second]), ["a", _second])
	ball.free()
	var mount := Node3D.new()
	root.add_child(mount)
	var pod := Node3D.new()
	mount.add_child(pod)
	var ring := Node3D.new()
	ring.name = "WeaponRing"
	pod.add_child(ring)
	seat = PairSeat.new()
	mount.add_child(seat)
	seat.show_parts([_first])
	for turn: float in [0.0, 1.0, PI]:
		pod.rotation.y = turn
		seat._process(1.0 / HZ[0])
		var back := pod.basis.z
		t.check("(e) turned %.1f, it faces straight back and upright" % turn, seat.global_basis.y.is_equal_approx(back)
			and (-seat.global_basis.z).is_equal_approx(Vector3.UP) and seat.global_position.dot(back) > 0.8, str(seat.global_transform))
	mount.free()
	mount = Node3D.new()
	root.add_child(mount)
	var place := Node3D.new()
	place.name = PairSeat.PLACE
	place.position = Vector3(-0.23, -0.5, 0.9)
	mount.add_child(place)
	seat = PairSeat.new()
	mount.add_child(seat)
	seat.show_parts([_first])
	t.check("(e) a place the model names wins", Vector2(seat.position.x, seat.position.y).is_equal_approx(Vector2(-0.23, -0.5)), str(seat.position))
	mount.free()


func _fits() -> void:
	for pair_id in Hunts.ROWS:
		var outline := Hunts.outline(pair_id)
		var ring := PairShapes.polygon(outline, 0)
		var key := PairShapes.polygon(outline, 1)
		t.check("(f) %s: both outlines close" % pair_id, ring.size() > 8 and key.size() > 8, "%d %d" % [ring.size(), key.size()])
		t.eq("(f) %s: they go together without touching" % pair_id, Geometry2D.intersect_polygons(ring, key).size(), 0)
		var turned := Transform2D(PI * 0.5, Vector2.ZERO) * ring
		t.check("(f) %s: a quarter turn holds them" % pair_id, Geometry2D.intersect_polygons(turned, key).size() > 0)


func _turns_in() -> void:
	for held: String in [_first, _second]:
		for hz: int in HZ:
			var label := "(g) %d Hz, %s held: " % [hz, held]
			var ball := Node3D.new()
			root.add_child(ball)
			ball.position = Vector3(0, 1, -30)
			ball.rotation = Vector3(0.0, 1.2, 0.0)
			var seat := PairSeat.new()
			ball.add_child(seat)
			seat.show_parts([held])
			var made := _stand([held])
			made[1].build.seat = seat
			_roll(made, 40.0, 24.0, hz)
			var post: PartGuard = made[0]
			var view: MeshInstance3D = made[1].spawner.made[0].get_meta(Augments.WORN)[0]
			var worn := view.global_transform
			t.check(label + "its right and its top are those of whoever stands in front", worn.basis.x.normalized().is_equal_approx(Vector3.RIGHT)
				and worn.basis.z.normalized().is_equal_approx(Vector3.DOWN), str(worn.basis))
			var side := Hunts.side_of(post.part_id)
			t.check(label + "it has to turn at all", worn.basis.get_rotation_quaternion().angle_to(seat.global_basis.get_rotation_quaternion()) > 1.0)
			made[1].events.harpoon_bit.emit(view, Vector3.ZERO)
			var steps := [worn, view.global_transform]
			while post.state == PartGuard.FLYING:
				ball.position += Vector3(6.0, 0.0, 24.0) / hz
				post._physics_process(1.0 / hz)
				steps.append(view.global_transform)
			var pose := seat.arrival_pose(post.part_id)
			var turn := 0.0
			var shrink := 0.0
			for i in range(1, steps.size()):
				turn = maxf(turn, steps[i - 1].basis.get_rotation_quaternion().angle_to(steps[i].basis.get_rotation_quaternion()))
				shrink = maxf(shrink, absf(steps[i - 1].basis.x.length() - steps[i].basis.x.length()))
			t.check(label + "it turns and shrinks without a jump", turn < 14.0 / hz and shrink < 10.0 / hz, "%.3f rad, %.3f" % [turn, shrink])
			t.check(label + "it ends at the hole", steps[-1].is_equal_approx(pose), str([steps[-1], pose]))
			var look := view.material_override
			t.check(label + "the seat takes it in", seat.take_in(post.part_id, [_first, _second]))
			var middle := PairShapes.middle(Hunts.outline(PAIR), side)
			var half: Node3D = seat.get_children().filter(func(part): return part.mesh == PairShapes.half(Hunts.outline(PAIR), side))[0]
			var own: Transform3D = half.global_transform * Transform3D(Basis.IDENTITY, Vector3(middle.x, 0.0, middle.y))
			t.check(label + "the seat's half begins there", own.is_equal_approx(pose), str([own, pose]))
			var loose_edge: Node3D = view.get_node("DarkEdge")
			var edge: Node3D = half.get_node("DarkEdge")
			t.check(label + "as bright and with the same edge", half.material_override == look
				and edge.global_transform.is_equal_approx(pose * loose_edge.transform), str(edge.global_transform))
			var sunk := edge.position.y
			for i in hz:
				seat._process(1.0 / hz)
				if is_instance_valid(edge) and not edge.is_queued_for_deletion():
					t.check(label + "the edge only sinks", edge.position.y <= sunk)
					sunk = edge.position.y
			t.check(label + "closed, the edge is gone", not seat.locking() and edge.is_queued_for_deletion())
			_drop(made)
			ball.free()


func _eye() -> Camera3D:
	var eye := Camera3D.new()
	eye.far = 1000.0
	# No frame is drawn here: an interpolated camera would still stand at the origin.
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(eye)
	eye.look_at_from_position(Vector3(0, 8, -120), Vector3(0, 5, 0))
	eye.make_current()
	return eye


func _line() -> void:
	var eye := _eye()
	for case: Array in [["open sight", [_first], "", 3], ["an ordinary part", [_first, _second], "", 0], ["a big fight", [_first], "big", 0], ["an ordinary fight", [_first], "fight", 0]]:
		var made := _stand(case[1])
		made[1].player.at = Vector3(0, 1, -110)
		made[1].player.state.velocity = Vector3(0, 0, 14)
		if case[2] == "big":
			made[1].flow.big = true
		elif case[2] == "fight":
			made[1].screen_busy.fight = true
		var starts := 0
		var was := false
		for i in 30 * HZ[0]:
			made[0]._physics_process(1.0 / HZ[0])
			var now := not get_nodes_in_group(&"pair_loop_showing").is_empty()
			starts += int(now and not was)
			was = now
		t.eq("(h) %s: how often the line comes" % case[0], starts, case[3])
		_drop(made)
	eye.free()


func _line_ends() -> void:
	var eye := _eye()
	for how: String in ["beaten", "another part", "its node gone"]:
		var made := _showing()
		t.eq("(i) %s: one line shows before" % how, _lines(), 1)
		var guard: FakeGuard = made[1].spawner.made[0]
		match how:
			"beaten":
				guard.fall()
			"another part":
				made[1].run.parts = [_second]
				made[1].events.hunt_opened.emit(PAIR)
				var worn: Node3D = guard.get_meta(Augments.WORN)[0]
				t.eq("(i) another part: it is the one worn part", [made[0].part_id, String(worn.name), guard.pivot.get_child_count()], [_first, "WornPart", 1])
			"its node gone":
				root.remove_child(made[0])
				t.eq("(i) its node gone: the guard that outlives it shows no back any more", guard.looks_on, 0.0)
		t.eq("(i) %s: no line in the same tick" % how, _lines(), 0)
		var next := _showing()
		t.eq("(i) %s: the next guard's line comes" % how, _lines(), 1)
		_drop(next)
		_drop(made)
	eye.free()


func _lines() -> int:
	return get_nodes_in_group(&"pair_loop_showing").size()


# A guard whose line has just come, or never came in five seconds.
func _showing() -> Array:
	var made := _stand([_first])
	made[1].player.at = Vector3(0, 1, -110)
	made[1].player.state.velocity = Vector3(0, 0, 14)
	for i in 5 * HZ[0]:
		made[0]._physics_process(1.0 / HZ[0])
		if _lines() > 0:
			break
	return made
