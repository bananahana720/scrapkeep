extends SceneTree
# smoke: fixed-fps=60
# guards: src/combat/five_stamp.gd _commit _plan _lay _clear_telegraph _live _step_counter _fill_lanes _blow _strike_in on_struck take_damage height_of _lifted _needs_active_physics _reset_tool_for_pool

# The stamp mill plays its real rounds against a ball that is put where it has to be. Red means that a player is hit
# without fair warning, or that the way to beat it is broken:
# - every lane is marked for a second or more, fills up to its own blow and is free road after it; the stamp is down then;
# - it aims at where the ball will be, and a push does not stop it; the lanes begin side by side, each under its stamp;
# - a blow hits once, only what lies in its lane, and a jump clears it; it pushes along the lane;
# - another stamp hangs in every round, and no two neighbours fall one after the other;
# - a ball close behind it gets one ring with all five;
# - a ram from beside or behind while it stamps jams it, and nothing else does; the logbook hears of it;
# - jammed, broken or called off, it leaves no mark and strikes no more; below half strength it is faster and two hang;
# - it hurts its own crew as its own blow, and the jam is the player's.

const Combat := preload("res://src/combat/combat.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")
const Foe := preload("res://src/combat/enemy.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const FiveStamp := preload("res://src/combat/five_stamp.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const LIMIT_S := 9.0
const FROM_M := 14.0
const STAMPS := 5
# When the blows fall, in seconds after the marks came up: at full strength, and below half of it.
const FALLS: Array[float] = [1.35, 1.67, 1.99, 2.31, 3.56]
const FALLS_FAST: Array[float] = [1.35, 1.59, 1.83, 2.78, 3.73]
const FAIR_S := 1.0
const LEADS_S := 0.8
# So far down its lane the ball lies: there the lanes are apart.
const OUT_M := 16.0
const HOPS_M := 4.0
# A stamp that is down may jump this much on the iron, and one that hangs is higher than this.
const DOWN_M := 0.13
const UP_M := 1.4
# By then the last of them is up.
const RISEN_S := 1.05
const JAM_HP := 70.0
const JAMMED_S := 3.8

var _t := T.new("five_stamp_test")
var _arena := Node3D.new()
var _ground := FlatGround.new()
var _ball := Ball.new()
var _holds := Holds.new()
var _fleet := Fleet.new()
var _ball_at := Vector3(0.0, 1.0, 0.0)
var _hits := 0
var _shoved := Vector3.ZERO


class FlatGround extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, lift := 0.0) -> Vector3:
		return Vector3(x, lift, z)


class Ball extends Node3D:
	var class_def: Object = null
	var speed := Vector3.ZERO

	func ball_position() -> Vector3:
		return global_position

	func planar_velocity() -> Vector3:
		return speed


# The mill, that also tells its lanes.
class Mill extends FiveStamp:
	func lanes() -> Array[Telegraph]:
		var out: Array[Telegraph] = []
		for lane in _lanes:
			out.append(lane as Telegraph)
		return out


class Holds extends Node:
	@warning_ignore("unused_signal")
	signal released(source_id: int, kind: String, reason: String)
	const PLAYER_BREAKS: Array[String] = []
	var player: Node3D

	func held(_unit: Node) -> bool:
		return false


class Strikes extends Node:
	var sources: Array[String] = []

	func strike(foe: Foe, _kind: String, damage: float, _part := "", source := "") -> void:
		sources.append(source)
		var _dealt: Variant = foe.take_damage(damage)


class Fleet extends Node:
	var combat := Strikes.new()
	var known: Array[String] = []

	func discover(id: String, _at: Vector3) -> void:
		known.append(id)


func _initialize() -> void:
	root.add_child(_arena)
	# No machine waits for its turn to strike.
	_arena.set_meta(AttackBudget.OFF_META, true)
	var floor_body := StaticBody3D.new()
	var plane := CollisionShape3D.new()
	plane.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(plane)
	_fleet.add_child(_fleet.combat)
	_holds.player = _ball
	for node: Node in [floor_body, _ball, _holds, _fleet]:
		_arena.add_child(node)
	_play.call_deferred()


func _play() -> void:
	for hz: int in [60, 90, 120]:
		await _round(hz, false)
	await _round(60, true)
	await _aims()
	await _lies_still()
	await _hangs()
	await _behind()
	await _jams()
	await _leaves_nothing()
	await _half()
	_arena.free()
	quit(_t.verdict())


func _check(what: String, good: bool, more := "") -> void:
	var _said: bool = _t.check(what, good, more)


func _eq(what: String, got: Variant, want: Variant) -> void:
	var _said: bool = _t.eq(what, got, want)


func _near(what: String, got: float, want: float, off: float) -> void:
	var _said: bool = _t.near(what, got, want, off)


func _tick() -> void:
	_ball.global_position = _ball_at
	await physics_frame


# Plays on until it is so. False when it never came.
func _until(done: Callable, seconds := LIMIT_S) -> bool:
	for i in int(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await _tick()
	return done.call()


func _wait(seconds: float) -> void:
	var _never: bool = await _until(func() -> bool: return false, seconds)


func _spawn(unit: Foe, kind: String, at: Vector3) -> void:
	_arena.add_child(unit)
	unit.global_position = at
	unit.call(&"setup", _ball, _ground, _arena, Callable(), 1.0, {"kind": kind, "holds": _holds, "fleet": _fleet})


# A mill that has just begun its warning. The ball lies so far off, at this angle from straight before it.
func _mill(far := FROM_M, turned := 0.0, weak := false) -> Mill:
	_ball_at = Vector3(0.0, 1.0, 0.0)
	var mill := Mill.new()
	_spawn(mill, "five_stamp", Vector3(far, 2.0, 0.0))
	if weak:
		var _dealt: Variant = mill.take_damage(mill.max_hp * 0.6)
	mill.prime_attack()
	_hits = 0
	_fleet.combat.sources.clear()
	_fleet.known.clear()
	var _on := mill.hit_player.connect(func(_amount: float, shove: Vector3) -> void:
		_hits += 1
		_shoved = shove)
	for i in roundi(LIMIT_S * Engine.physics_ticks_per_second):
		if mill.phase == mill.Phase.WARN:
			break
		mill.global_position = Vector3(far, mill.global_position.y, 0.0)
		mill.rotation.y = -PI * 0.5 + turned
		await _tick()
	return mill


func _clear(units: Array) -> void:
	for unit: Variant in units:
		if is_instance_valid(unit):
			var node: Node = unit
			node.queue_free()
	await _tick()


func _in_lane(lane: Telegraph, up := 0.0) -> Vector3:
	return Vector3(lane.center.x, 1.0 + up, lane.center.z) + Vector3(lane.dir.x, 0.0, lane.dir.z).normalized() * OUT_M


# The marks on the ground that somebody can see.
func _marks() -> int:
	return _arena.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool:
		var mark := node as Telegraph
		return mark != null and mark.visible and not mark.is_queued_for_deletion()).size()


# The ball lies in the lane of every blow until it has fallen, and then in that of the next.
func _round(hz: int, weak: bool) -> void:
	Engine.physics_ticks_per_second = hz
	var label := "%d Hz%s: " % [hz, ", below half strength" if weak else ""]
	var mill: Mill = await _mill(FROM_M, 0.0, weak)
	var falls := FALLS_FAST if weak else FALLS
	var lanes := mill.lanes()
	var order: Array[int] = mill.order.duplicate()
	if lanes.size() != STAMPS or order.size() != STAMPS:
		_check(label + "five lanes are marked", false, "%d lanes" % lanes.size())
		await _clear([mill])
		return
	var tick := 1.5 / hz
	var clock := 0
	var fell: Array[float] = []
	var hits: Array[int] = []
	var stands := true
	var fills := true
	var free_after := true
	var hangs_high := true
	var lands := 0.0
	var after := 0.0
	_ball_at = _in_lane(lanes[order[0]])
	while fell.size() < STAMPS and clock < hz * 6:
		var seconds := float(clock) / hz
		for k in range(fell.size(), STAMPS):
			var lane := lanes[order[k]]
			stands = stands and is_instance_valid(lane) and lane.visible
			if stands and clock > 1:
				fills = fills and absf(lane.warn_fraction() - seconds / falls[k]) <= 2.0 / hz
			if seconds > RISEN_S and seconds < falls[k] - 0.2:
				hangs_high = hangs_high and mill.height_of(order[k]) > UP_M
		await _tick()
		clock += 1
		for k in fell.size():
			after = maxf(after, mill.height_of(order[k]))
		if mill.blows > fell.size():
			var k := fell.size()
			fell.append(float(clock) / hz)
			hits.append(_hits)
			lands = maxf(lands, mill.height_of(order[k]))
			if k < STAMPS - 1:
				free_after = free_after and not lanes[order[k]].visible
				_ball_at = _in_lane(lanes[order[k + 1]])
	_check(label + "every lane is marked until its blow", stands)
	_check(label + "every mark fills up to its own blow", fills)
	_check(label + "each blow comes when it is due, and a second or more after its mark", fell.size() == STAMPS and fell.min() >= FAIR_S
		and range(STAMPS).all(func(k: int) -> bool: return absf(fell[k] - falls[k]) <= tick), str(fell))
	_eq(label + "each blow hits the ball in its lane once", hits, [1, 2, 3, 4, 5])
	_check(label + "a lane is free road after its blow", free_after)
	_check(label + "a stamp hangs high until it falls", hangs_high)
	_check(label + "a stamp is down when its blow lands", lands <= DOWN_M, "%.2f m up" % lands)
	_check(label + "and stays down", after <= DOWN_M, "%.2f m up" % after)
	var over: bool = await _until(func() -> bool: return mill.phase == mill.Phase.ROAM, 1.0)
	await _tick()
	_eq(label + "the round ends and leaves no mark", [over, _marks()], [true, 0])
	await _clear([mill])
	Engine.physics_ticks_per_second = 60


# The ball stays in one place for a whole round: in the first lane, between two lanes, over a lane.
func _lies_still() -> void:
	for place: String in ["in the first lane", "between two lanes", "over a lane"]:
		var mill: Mill = await _mill()
		var lanes := mill.lanes()
		var first := lanes[mill.order[0]]
		var way := first.dir
		var foe := Chaser.new()
		_spawn(foe, "chaser", _in_lane(first))
		foe.set_physics_process(false)
		if place == "in the first lane":
			_ball_at = _in_lane(first)
		elif place == "between two lanes":
			_ball_at = (_in_lane(lanes[2]) + _in_lane(lanes[3])) * 0.5
		else:
			_ball_at = _in_lane(first, HOPS_M)
		var hp := foe.hp
		var _over: bool = await _until(func() -> bool: return mill.phase == mill.Phase.ROAM)
		if place == "in the first lane":
			_check("the blow pushes the ball down the lane and off the ground", _shoved.dot(way) > 5.0 and _shoved.y > 0.0, str(_shoved))
		_eq("a ball that stays %s: hits in a round" % place, [mill.blows, _hits], [STAMPS, 1 if place == "in the first lane" else 0])
		_eq("the blow hurts another machine once, as its own", _fleet.combat.sources.map(func(source: String) -> bool: return source in Combat.BY_ITSELF), [true])
		_check("and that machine loses health", not is_instance_valid(foe) or foe.hp < hp)
		await _clear([mill, foe])


func _aims() -> void:
	for speed: Vector3 in [Vector3.ZERO, Vector3(0.0, 0.0, 8.0)]:
		_ball.speed = speed
		# It does not look straight at the ball as it begins.
		var mill: Mill = await _mill(FROM_M, 0.6)
		var goal := (_ball_at + speed * LEADS_S - mill.global_position) * Vector3(1.0, 0.0, 1.0)
		var lanes := mill.lanes()
		_check("its middle lane goes to where a ball at %.0f m/s will be" % speed.length(), lanes[2].dir.angle_to(goal) < 0.02, "%.2f rad off" % lanes[2].dir.angle_to(goal))
		var apart: Array[float] = []
		for i in range(1, STAMPS):
			apart.append(lanes[i].center.distance_to(lanes[i - 1].center))
		_check("its lanes begin side by side", apart.min() > 1.0 and apart.max() < 2.0, str(apart))
		mill.knock(Vector3.RIGHT, 200.0)
		var _live: bool = await _until(func() -> bool: return mill.blows > 0, 2.0)
		var nose := mill.global_basis.orthonormalized().z
		_check("a push does not stop it, and it turns to its lanes", mill.blows == 1 and nose.angle_to(goal) < 0.1, "%d blows, %.2f rad off" % [mill.blows, nose.angle_to(goal)])
		await _clear([mill])
	_ball.speed = Vector3.ZERO


func _hangs() -> void:
	var mill: Mill = await _mill()
	mill.set_lod_horde_context(5, true)
	await _wait(0.2)
	_check("far down a crowd it still has its turn every tick", mill.is_physics_processing())
	var late: Array[int] = []
	var whole := true
	var jumps := true
	for i in STAMPS:
		var _warns: bool = await _until(func() -> bool: return mill.phase == mill.Phase.WARN)
		late.append(mill.order[-1])
		var sorted: Array[int] = mill.order.duplicate()
		sorted.sort()
		whole = whole and sorted == [0, 1, 2, 3, 4]
		for k in range(1, STAMPS):
			jumps = jumps and absi(mill.order[k] - mill.order[k - 1]) > 1
		mill.break_attack()
		mill.prime_attack()
		await _tick()
	var apart := range(1, STAMPS).all(func(i: int) -> bool: return late[i] != late[i - 1])
	_check("another stamp hangs in every round, and each lane gets one blow", apart and whole, str(late))
	_check("no two neighbours fall one after the other", jumps)
	await _clear([mill])


func _behind() -> void:
	# Close behind it, close before it, and far behind it.
	for row: Array in [[6.0, PI, 0, 1], [6.0, 0.0, STAMPS, 0], [16.0, PI, STAMPS, 0]]:
		var far: float = row[0]
		var turned: float = row[1]
		var mill: Mill = await _mill(far, turned)
		var name := "ball %.0f m off, %s it: " % [far, "behind" if turned > 0.0 else "before"]
		_eq(name + "lanes and marks", [mill.lanes().size(), _marks()], [row[2], STAMPS if row[2] > 0 else 1])
		if row[2] == 0:
			var ring := mill.telegraph() as Telegraph
			var foe := Chaser.new()
			_spawn(foe, "chaser", mill.global_position + Vector3(0.0, -1.0, 5.0))
			foe.set_physics_process(false)
			_check(name + "it lies in the ring", ring != null and ring.contains(_ball_at))
			var from := Engine.get_physics_frames()
			var _struck: bool = await _until(func() -> bool: return mill.blows > 0)
			_near(name + "seconds to the blow", (Engine.get_physics_frames() - from) / 60.0, FALLS[0], 0.03)
			_eq(name + "all five stamps, one hit", [mill.blows, _hits, _fleet.combat.sources.size()], [STAMPS, 1, 1])
			_eq(name + "and no mark after it", _marks(), 0)
			await _wait(0.6)
			_eq(name + "nothing comes later", [_hits, mill.phase], [1, mill.Phase.ROAM])
			await _clear([foe])
		await _clear([mill])


# Puts the ball so many degrees round from straight before it.
func _ball_round(mill: Mill, degrees: float) -> void:
	var way := (mill.global_basis.orthonormalized().z * Vector3(1.0, 0.0, 1.0)).normalized().rotated(Vector3.UP, deg_to_rad(degrees))
	_ball_at = Vector3(mill.global_position.x, 1.0, mill.global_position.z) + way * 4.0


func _jams() -> void:
	# When, with what and from where it is struck, and whether that jams it.
	for row: Array in [[true, "ram", 180.0, true], [true, "slam", 95.0, true], [true, "ram", -95.0, true], [true, "ram", 0.0, false],
			[true, "ram", 60.0, false], [true, "shell", 180.0, false], [false, "ram", 180.0, false]]:
		var stamping: bool = row[0]
		var hit: String = row[1]
		var degrees: float = row[2]
		var jam: bool = row[3]
		var mill: Mill = await _mill()
		if stamping:
			var _live: bool = await _until(func() -> bool: return mill.blows == 2)
		_ball_round(mill, degrees)
		await _tick()
		var hp := mill.hp
		var hits := _hits
		var blows := mill.blows
		mill.on_struck(hit, "", {})
		await _tick()
		var name := "%s at %.0f degrees %s: " % [hit, degrees, "while it stamps" if stamping else "in the warning"]
		_eq(name + "jams, stunned, told", [mill.jams, mill.stunned(), _fleet.known], [int(jam), jam, ["late_stamp"] if jam else []])
		if jam:
			_check(name + "it stands still for four seconds", mill.stun_left > JAMMED_S, "%.2f s" % mill.stun_left)
			_eq(name + "that costs it health, as the player's blow", [hp - mill.hp, _fleet.combat.sources], [JAM_HP, [""]])
			mill.on_struck(hit, "", {})
			await _wait(JAMMED_S - 0.3)
			_eq(name + "no mark, no blow, no hit and no second jam after it", [_marks(), mill.blows, _hits, mill.jams, mill.stunned()], [0, blows, hits, 1, true])
		else:
			var _on: bool = await _until(func() -> bool: return mill.blows == STAMPS)
			_eq(name + "it stamps on", mill.blows, STAMPS)
		await _clear([mill])


func _leaves_nothing() -> void:
	for stamping: bool in [false, true]:
		for how: String in ["broken", "called off"]:
			var mill: Mill = await _mill()
			_ball_at = _in_lane(mill.lanes()[mill.order[-1]])
			if stamping:
				var _live: bool = await _until(func() -> bool: return mill.blows == 2)
			var had := _marks()
			if how == "broken":
				var _dealt: Variant = mill.take_damage(mill.max_hp * 10.0)
			else:
				mill.drop_everything()
			await _tick()
			var left := _marks()
			# Not so long that it could begin a new round.
			await _wait(1.0)
			_eq("%s %s: marks before and after, hits" % [how, "while it stamps" if stamping else "in the warning"], [had, left, _marks(), _hits], [3 if stamping else STAMPS, 0, 0, 0])
			await _clear([mill])


func _half() -> void:
	var mill: Mill = await _mill()
	var _first: Variant = mill.take_damage(mill.max_hp * 0.49)
	var before := mill.second
	var falls: Array[float] = mill.falls_at.duplicate()
	var _more: Variant = mill.take_damage(mill.max_hp * 0.02)
	_eq("it changes at half its strength, and not in the middle of a round", [before, mill.second, mill.falls_at == falls], [false, true, true])
	mill.reset_for_pool()
	_check("a mill that comes back is whole again", not mill.second and mill.order.is_empty())
	await _clear([mill])
