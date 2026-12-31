extends SceneTree
@warning_ignore_start("unsafe_cast", "return_value_discarded")

# Run: godot --headless --path sketches/core-loop --script res://tests/horde_leaders_test.gd
# The throws of a horde's leaders: when one comes and from whom, whether the real ball can get out of the ring by a turn,
# the brake or a boost begun late, and that speed is armour against an ordinary blow and none against a leader's.
# guards: src/world/horde_leaders.gd step
# guards: src/world/horde_leaders.gd _thrower
# guards: src/combat/combat.gd leader_throws
# guards: src/combat/combat.gd _on_player_hit

const T := preload("res://tests/support/t.gd")
const HordeLeaders := preload("res://src/world/horde_leaders.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const Combat := preload("res://src/combat/combat.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const SPEED := 16.0
const REACTS_S := 0.6
const SETTLE_S := 0.1
# The shortest warning any stage gives, so that the flight is the shortest there is.
const WARN := 1.0
# What a hand does from the moment it reacts: the stick, the brake key, a boost.
const HANDS := {
	"holds W": [Vector2(0, 1), false, false],
	"lets go": [Vector2.ZERO, false, false],
	"turns W+D": [Vector2(1, 1), false, false],
	"turns D": [Vector2(1, 0), false, false],
	"brakes": [Vector2.ZERO, true, false],
	"brakes on W": [Vector2(0, 1), true, false],
	"boosts": [Vector2(0, 1), false, true],
}

var _t := T.new("horde_leaders_test")
var told := true


class Player:
	var velocity := Vector3(0.0, 0.0, -16.0)
	var state := self

	func planar_velocity() -> Vector3:
		return velocity

	func ball_position() -> Vector3:
		return Vector3(0.0, 1.0, 0.0)

	func crowd_control(_what: String, _by: Vector3) -> void:
		pass


class Run:
	var stage := 1
	var class_def: Object = null
	var companion := ""
	var guarded := false
	var taken: Array[float] = []

	func shielded() -> bool:
		return guarded

	func damage(amount: float, _source: String, _blow := {}) -> void:
		taken.append(amount)


class Flow:
	func in_play() -> bool:
		return true

	func in_stage() -> bool:
		return true


class Ctx:
	var player := Player.new()
	var run := Run.new()
	var flow := Flow.new()
	var tuning := Tuning.new()
	var events := GameEvents.new()
	var root: Node3D
	var calm := true


class Ground:
	func height(_x: float, _z: float) -> float:
		return 0.0


var _tick := 0
var _rate := -1
var _balls := []
var _got := {}
var _combat: Combat
var _ctx: Ctx
var _leader: EnemyBase
var _blows := 0


func _initialize() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)


func _physics_process(_delta: float) -> bool:
	if _rate < 0:
		_schedule()
		_next_rate()
		return false
	if _rate < RATES.size():
		_roll()
		return false
	_tick += 1
	return _armour()


# ---- when, and from whom

func _leader_at(at: Vector3) -> Node3D:
	var node := Node3D.new()
	root.add_child(node)
	node.global_position = at
	return node


# `course` answers [ball, velocity] at a time. Answers [time, from, landing, flight] for every throw.
func _throws(hz: int, seconds: float, leaders: Array[Node3D], on := true, course := Callable(), brain := HordeLeaders.new()) -> Array:
	var out := []
	var now := [0.0]
	var take := func(from: Node3D, landing: Vector3, flight: float) -> void: out.append([now[0], from, landing, flight])
	for i in roundi(seconds * hz):
		now[0] = float(i + 1) / hz
		var ball: Array = course.call(now[0]) if course.is_valid() else [Vector3.ZERO, Vector3(0.0, 0.0, -SPEED)]
		brain.step(1.0 / hz, on, ball[0], ball[1], Vector3(0.0, 0.0, -1.0), WARN, leaders, take)
	return out


func _schedule() -> void:
	var ahead: Array[Node3D] = [_leader_at(Vector3(0.0, 0.0, -40.0))]
	var counts := []
	for hz: int in RATES:
		var seen := _throws(hz, 19.0, ahead)
		counts.append(seen.size())
		var wrong := []
		var last := 0.0
		for i in seen.size():
			var want := HordeLeaders.FIRST_S if i == 0 else HordeLeaders.PAIR_S if i % 2 == 1 else HordeLeaders.EVERY_S - HordeLeaders.PAIR_S
			var gap: float = seen[i][0] - last
			last = seen[i][0]
			if absf(gap - want) > 1.5 / hz:
				wrong.append("%.3f for %.2f" % [gap, want])
		told = _t.check("%d Hz: the first after FIRST_S, then pairs with their gaps" % hz, seen.size() > 4 and wrong.is_empty(), "%d throws, first at %.3f s, wrong %s" % [seen.size(), seen[0][0] if not seen.is_empty() else -1.0, wrong])
	told = _t.check("as many throws at 60, 90 and 120 Hz", counts[0] == counts[1] and counts[1] == counts[2], str(counts))
	told = _t.eq("none while no horde is on", _throws(90, 10.0, ahead, false).size(), 0)
	told = _t.eq("none without a leader", _throws(90, 10.0, [] as Array[Node3D]).size(), 0)
	for place: Array in [["too near", Vector3(0, 0, -HordeLeaders.NEAR_M + 2.0)], ["too far", Vector3(0, 0, -HordeLeaders.FAR_M - 5.0)], ["behind", Vector3(0, 0, 40.0)]]:
		var there: Array[Node3D] = [_leader_at(place[1])]
		told = _t.eq("none from a leader %s" % place[0], _throws(90, 10.0, there).size(), 0)
	var brain := HordeLeaders.new()
	var before := _throws(90, 1.0, ahead, true, Callable(), brain).size() + _throws(90, 0.1, ahead, false, Callable(), brain).size()
	var again := _throws(90, 3.0, ahead, true, Callable(), brain)
	told = _t.check("a horde that begins again waits FIRST_S again", before == 0 and not again.is_empty() and absf(again[0][0] - HordeLeaders.FIRST_S) < 0.02, "%.2f s" % (again[0][0] if not again.is_empty() else -1.0))
	# The ball turns between the two of a pair.
	var turning := func(at: float) -> Array:
		var way := Vector3(0.0, 0.0, -SPEED) if at < HordeLeaders.FIRST_S + 0.3 else Vector3(SPEED, 0.0, 0.0)
		return [way * at, way]
	var pair := _throws(90, 2.5, ahead, true, turning)
	var aimed := pair.size() == 2
	var said := "%d throws" % pair.size()
	if aimed:
		for one: Array in pair:
			var ball: Array = turning.call(one[0])
			aimed = aimed and (one[2] as Vector3).distance_to(ball[0] + ball[1] * float(one[3])) < 0.01
		said = "%s then %s" % [pair[0][2], pair[1][2]]
	told = _t.check("the second of a pair is aimed anew, where the ball goes then", aimed, said)


# ---- can the ball get out

func _next_rate() -> void:
	for ball: Dictionary in _balls:
		(ball.world as Node).queue_free()
	_balls.clear()
	_rate += 1
	_tick = 0
	if _rate >= RATES.size():
		_stage_armour()
		return
	Engine.physics_ticks_per_second = RATES[_rate]
	for hand: String in HANDS:
		var world := Node3D.new()
		root.add_child(world)
		var events := GameEvents.new()
		world.add_child(events)
		var player := PlayerBall.new()
		world.add_child(player)
		player.setup(Tuning.new(), events, Vector3.ZERO)
		var source := Intent.Scripted.new()
		player.source = source
		var velocity := Vector3(0.0, 0.0, -SPEED)
		player.drive_basis = Basis.looking_at(velocity)
		player.reset_to(Vector3(55.0 * _balls.size() - 160.0, 1.02, 0.0), velocity)
		source.hold = {"move": Vector2(0, 1)}
		_balls.append({"hand": hand, "player": player, "source": source, "world": world})


func _roll() -> void:
	var hz: int = RATES[_rate]
	_tick += 1
	var thrown_at := roundi(SETTLE_S * hz)
	for ball: Dictionary in _balls:
		var player: PlayerBall = ball.player
		if _tick == thrown_at:
			var from := player.ball_position()
			var leader: Array[Node3D] = [_leader_at(from + Vector3(0.0, 0.0, -40.0))]
			var take := func(_who: Node3D, landing: Vector3, flight: float) -> void:
				ball.landing = landing
				ball.lands = _tick + roundi(flight * hz)
				ball.flight = flight
				ball.v = player.planar_velocity().length()
			HordeLeaders.new().step(HordeLeaders.FIRST_S, true, from, player.planar_velocity(), Vector3(0, 0, -1), WARN, leader, take)
		if _tick == thrown_at + roundi(REACTS_S * hz):
			var does: Array = HANDS[ball.hand]
			var source: Intent.Scripted = ball.source
			source.hold = {"move": does[0], "brake_held": does[1]}
			source.press = {"boost_pressed": true} if does[2] else {}
		if _tick == int(ball.get("lands", -1)):
			var off: Vector3 = player.ball_position() - ball.landing
			_got["%s %d" % [ball.hand, hz]] = [Vector2(off.x, off.z).length(), ball.v, ball.flight]
	if _tick < thrown_at + roundi(2.0 * hz):
		return
	var out := Projectile.BLAST_RADIUS
	for hand: String in HANDS:
		var far := RATES.map(func(rate: int) -> float: return (_got.get("%s %d" % [hand, rate], [-1.0]) as Array)[0]) if _rate == RATES.size() - 1 else []
		if far.is_empty():
			break
		var row: Array = _got.get("%s %d" % [hand, 90], [-1.0, 0.0, 0.0])
		var said := "%.2f / %.2f / %.2f m from the middle at 60/90/120 Hz, ring %.1f m, ball %.1f m/s, flight %.2f s" % [far[0], far[1], far[2], out, row[1], row[2]]
		if hand in ["holds W", "lets go"]:
			told = _t.check("a ball that %s is hit" % hand, far.all(func(d: float) -> bool: return d >= 0.0 and d <= out), said)
		elif hand in ["turns W+D", "turns D", "brakes", "boosts"]:
			told = _t.check("a ball that %s %.1f s after the throw gets out" % [hand, REACTS_S], far.all(func(d: float) -> bool: return d > out), said)
		else:
			print("[horde_leaders_test] not checked, %s: %s" % [hand, said])
	_next_rate()


# ---- speed is no armour against a leader

func _stage_armour() -> void:
	Engine.physics_ticks_per_second = 90
	_ctx = Ctx.new()
	_ctx.root = Node3D.new()
	root.add_child(_ctx.root)
	_combat = Combat.new()
	_combat.ctx = _ctx
	_combat.ground = Ground.new()
	_leader = EnemyBase.new()
	root.add_child(_leader)
	_leader.global_position = Vector3(0.0, 1.0, -40.0)


# One thrown by the leader, landed on the ball: what combat makes of it.
func _leader_hits() -> void:
	_combat.leader_throws(_leader, Vector3.ZERO, HordeLeaders.FLIGHT_S, BoxMesh.new())
	for shell in _ctx.root.get_children():
		if shell.has_signal("hit_player") and not shell.is_queued_for_deletion():
			shell.emit_signal("hit_player", Projectile.DAMAGE, Vector3(0.0, 3.0, 5.0))
			shell.queue_free()


# What one blow took. Blows stand a second apart, so that the gap between two hits spends none of them.
func _cost(leader: bool) -> float:
	var before := _ctx.run.taken.size()
	if leader:
		_leader_hits()
	else:
		_combat.call(&"_on_player_hit", 12.0, Vector3(0.0, 0.0, 5.0), "chaser")
	var sum := 0.0
	for i in range(before, _ctx.run.taken.size()):
		sum += _ctx.run.taken[i]
	return sum


func _armour() -> bool:
	# The book of blows counts only the ticks in which it is asked, as the game asks it in each.
	var _now := LandingBook.now()
	if _tick % 90 != 0:
		return false
	_blows += 1
	# Else a blow would be spent on the gap between two hits and cost nothing for that reason.
	told = _t.check("blow %d: another hit may land" % _blows, LandingBook.open(), "")
	var full := DamageRule.ordinary(LandingBook.hit_share(1))
	match _blows:
		1:
			told = _t.eq("an ordinary blow at cruise speed costs nothing", _cost(false), 0.0)
		2:
			var took := _cost(true)
			told = _t.check("a leader's costs an ordinary hit at %.0f m/s" % SPEED, took > 0.0 and is_equal_approx(took, full), "%.1f, ordinary %.1f" % [took, full])
		3:
			told = _t.eq("the next ordinary blow glances again", _cost(false), 0.0)
		4:
			_ctx.run.guarded = true
			told = _t.eq("a leader's blow on a shield is refused", _cost(true), 0.0)
			_ctx.run.guarded = false
		5:
			told = _t.eq("and the blow after the refused one glances", _cost(false), 0.0)
			_combat.free()
			_ctx.events.free()
			quit(_t.verdict())
			return true
	return false
