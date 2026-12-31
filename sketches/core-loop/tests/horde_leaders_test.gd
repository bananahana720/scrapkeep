extends SceneTree
@warning_ignore_start("unsafe_cast", "return_value_discarded")

# Run: godot --headless --path sketches/core-loop --script res://tests/horde_leaders_test.gd
# The throws of a horde's leaders: when one is called and thrown and from whom, whether the real ball can get out of the
# ring by a turn, the brake or a boost begun late, that speed is armour against an ordinary blow and none against a
# leader's, and that a shot called off is gone.
# guards: src/world/horde_leaders.gd step
# guards: src/world/horde_leaders.gd _thrower
# guards: src/combat/combat.gd leader_throws
# guards: src/combat/combat.gd _on_player_hit
# guards: src/combat/projectile.gd setup
# guards: src/combat/projectile.gd call_off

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
const SPEEDS := [16, 24, 30]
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


class Rings:
	func ring(_at: Vector3, _radius: float, _color: Color) -> void:
		pass


# What a built machine that carries a load hands a shell to fly, and everything it has handed out.
class Load:
	var made: Array[MeshInstance3D] = []

	func shot() -> MeshInstance3D:
		made.append(MeshInstance3D.new())
		return made.back()


class Lobber:
	extends Node3D
	var machine := Load.new()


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
var _thrown_before := 0
var _lobber: Lobber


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
func _throws(hz: int, seconds: float, leaders: Array[Node3D], on := true, course := Callable(), brain := HordeLeaders.new(),
		calls := [], falls_at := -1.0, frees := true) -> Array:
	var out := []
	var now := [0.0]
	var take := func(from: Node3D, landing: Vector3, flight: float) -> void: out.append([now[0], from, landing, flight])
	var winds := func(from: Node3D, wind_s: float) -> void:
		calls.append([now[0], from, wind_s])
	for i in roundi(seconds * hz):
		now[0] = float(i + 1) / hz
		# The first one called falls at `falls_at`: no longer among the living, and with `frees` gone from the park.
		if falls_at >= 0.0 and now[0] >= falls_at and not calls.is_empty() and is_instance_valid(calls[0][1]) and calls[0][1] in leaders:
			var fallen: Node = calls[0][1]
			leaders.erase(fallen)
			if frees:
				fallen.free()
		var ball: Array = course.call(now[0]) if course.is_valid() else [Vector3.ZERO, Vector3(0.0, 0.0, -SPEED)]
		brain.step(1.0 / hz, on, ball[0], ball[1], Vector3(0.0, 0.0, -1.0), WARN, leaders, take, winds)
	return out


func _schedule() -> void:
	var ahead: Array[Node3D] = [_leader_at(Vector3(0.0, 0.0, -40.0))]
	var counts := []
	for hz: int in RATES:
		var heard := []
		var seen := _throws(hz, 19.0, ahead, true, Callable(), HordeLeaders.new(), heard)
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
	for hz: int in RATES:
		var heard := []
		var seen := _throws(hz, 19.0, ahead, true, Callable(), HordeLeaders.new(), heard)
		var wrong := []
		for i in heard.size():
			# One call for each pair, before its first throw.
			var lead := float(seen[2 * i][0]) - float(heard[i][0]) if 2 * i < seen.size() else -1.0
			if absf(lead - HordeLeaders.WIND_S) > 1.5 / hz or heard[i][1] != seen[2 * i][1] or heard[i][2] != HordeLeaders.WIND_S:
				wrong.append("%.3f" % lead)
		told = _t.check("%d Hz: a call WIND_S before the first of each pair and none before the second" % hz, heard.size() * 2 == seen.size() and wrong.is_empty(), "%d calls for %d throws, wrong leads %s" % [heard.size(), seen.size(), wrong])
	var alone: Array[Node3D] = [_leader_at(Vector3(0.0, 0.0, -40.0))]
	var calls := []
	var none := _throws(90, 6.0, alone, true, Callable(), HordeLeaders.new(), calls, 1.4)
	told = _t.check("a leader who falls between call and throw throws nothing", calls.size() == 1 and none.is_empty(), "%d calls, %d throws" % [calls.size(), none.size()])
	var lying: Array[Node3D] = [_leader_at(Vector3(0.0, 0.0, -40.0))]
	calls = []
	none = _throws(90, 6.0, lying, true, Callable(), HordeLeaders.new(), calls, 1.4, false)
	told = _t.check("nor one who is down but still lies there", calls.size() == 1 and none.is_empty(), "%d calls, %d throws" % [calls.size(), none.size()])
	# Gone just after the call, halfway, and a tenth of a second before the throw: whoever throws instead was called first.
	for falls_at: float in [0.95, 1.2, 1.4]:
		var two: Array[Node3D] = [_leader_at(Vector3(0.0, 0.0, -40.0)), _leader_at(Vector3(5.0, 0.0, -40.0))]
		calls = []
		var next := _throws(90, 4.0, two, true, Callable(), HordeLeaders.new(), calls, falls_at)
		var lead := float(next[0][0]) - float(calls[1][0]) if calls.size() > 1 and not next.is_empty() else -1.0
		told = _t.check("gone at %.2f s: the one who throws instead was called WIND_S before" % falls_at, lead >= HordeLeaders.WIND_S - 0.02, "called %.2f s before its throw" % lead)
	for row: Array in [[51.0, true], [55.0, false]]:
		var angle := deg_to_rad(row[0])
		var side: Array[Node3D] = [_leader_at(Vector3(sin(angle) * 40.0, 0.0, -cos(angle) * 40.0))]
		calls = []
		var seen := _throws(90, 6.0, side, true, Callable(), HordeLeaders.new(), calls)
		told = _t.check("%.0f degrees off the heading %s" % [row[0], "calls and throws" if row[1] else "neither calls nor throws"],
			(not calls.is_empty() and not seen.is_empty()) if row[1] else (calls.is_empty() and seen.is_empty()), "%d calls, %d throws" % [calls.size(), seen.size()])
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
	for speed: int in SPEEDS:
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
			var velocity := Vector3(0.0, 0.0, -speed)
			player.drive_basis = Basis.looking_at(velocity)
			player.reset_to(Vector3(55.0 * _balls.size() - 560.0, 1.02, 0.0), velocity)
			source.hold = {"move": Vector2(0, 1)}
			_balls.append({"hand": hand, "speed": speed, "player": player, "source": source, "world": world})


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
			HordeLeaders.new().step(HordeLeaders.FIRST_S, true, from, player.planar_velocity(), Vector3(0, 0, -1), WARN, leader, take, func(_who: Node3D, _wind_s: float) -> void: pass)
		if _tick == thrown_at + roundi(REACTS_S * hz):
			var does: Array = HANDS[ball.hand]
			var source: Intent.Scripted = ball.source
			source.hold = {"move": does[0], "brake_held": does[1]}
			source.press = {"boost_pressed": true} if does[2] else {}
		if _tick == int(ball.get("lands", -1)):
			var off: Vector3 = player.ball_position() - ball.landing
			_got["%s %d %d" % [ball.hand, ball.speed, hz]] = [Vector2(off.x, off.z).length(), ball.v, ball.flight]
	if _tick < thrown_at + roundi(2.5 * hz):
		return
	if _rate == RATES.size() - 1:
		for speed: int in SPEEDS:
			for hand: String in HANDS:
				_judge(speed, hand)
	_next_rate()


func _judge(speed: int, hand: String) -> void:
	var out := Projectile.BLAST_RADIUS
	var far := RATES.map(func(rate: int) -> float: return (_got.get("%s %d %d" % [hand, speed, rate], [-1.0]) as Array)[0])
	var row: Array = _got.get("%s %d %d" % [hand, speed, 90], [-1.0, 0.0, 0.0])
	var said := "%.2f / %.2f / %.2f m from the middle at 60/90/120 Hz, ring %.1f m, ball %.1f m/s, flight %.2f s" % [far[0], far[1], far[2], out, row[1], row[2]]
	if hand in ["holds W", "lets go"]:
		told = _t.check("%d m/s: a ball that %s is hit" % [speed, hand], far.all(func(d: float) -> bool: return d >= 0.0 and d <= out), said)
	elif hand in ["turns W+D", "turns D", "brakes", "boosts"]:
		told = _t.check("%d m/s: a ball that %s %.1f s after the throw gets out" % [speed, hand, REACTS_S], far.all(func(d: float) -> bool: return d > out), said)
	else:
		print("[horde_leaders_test] not checked, %d m/s, %s: %s" % [speed, hand, said])


# ---- speed is no armour against a leader

func _stage_armour() -> void:
	Engine.physics_ticks_per_second = 90
	_ctx = Ctx.new()
	_ctx.root = Node3D.new()
	root.add_child(_ctx.root)
	_combat = Combat.new()
	_combat.ctx = _ctx
	_combat.ground = Ground.new()
	_combat.effects = Rings.new()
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
	if _blows <= 5:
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
		7:
			# A shell left to fly, to show that the ball stands where it comes down.
			_thrown_before = _ctx.run.taken.size()
			_combat.leader_throws(_leader, Vector3.ZERO, HordeLeaders.FLIGHT_S, BoxMesh.new())
		10:
			told = _t.check("a leader's shell that flies to its end costs a hit", _ctx.run.taken.size() == _thrown_before + 1, "%d blows" % (_ctx.run.taken.size() - _thrown_before))
			_thrown_before = _ctx.run.taken.size()
			_combat.leader_throws(_leader, Vector3.ZERO, HordeLeaders.FLIGHT_S, BoxMesh.new())
			var shots := get_nodes_in_group("leader_shot")
			told = _t.check("its shell is in the group leader_shot", shots.size() == 1 and _ctx.root.get_child_count() >= 2, "%d in the group, %d nodes" % [shots.size(), _ctx.root.get_child_count()])
			for shot in shots:
				shot.call(&"call_off")
		12:
			told = _t.check("called off, the shell and its ring are gone", get_nodes_in_group("leader_shot").is_empty() and _ctx.root.get_child_count() == 0, "%d shells, %d nodes left" % [get_nodes_in_group("leader_shot").size(), _ctx.root.get_child_count()])
			told = _t.eq("and it costs nothing", _ctx.run.taken.size() - _thrown_before, 0)
			_loaded()
		13:
			var left := _lobber.machine.made.filter(func(node: Variant) -> bool: return is_instance_valid(node) and not (node as Node).is_inside_tree())
			told = _t.check("a thrower that carries a load leaks no node", left.is_empty(), "%d handed out, %d left outside the tree" % [_lobber.machine.made.size(), left.size()])
			for node: Node in left:
				node.free()
			_combat.free()
			_ctx.events.free()
			quit(_t.verdict())
			return true
	return false


func _loaded() -> void:
	_lobber = Lobber.new()
	root.add_child(_lobber)
	var shell := Projectile.new()
	shell.thing = BoxMesh.new()
	_ctx.root.add_child(shell)
	shell.setup(_ctx.player, _combat.ground, _ctx.root, Callable(_ctx.flow, "in_play"), Vector3(0.0, 3.0, -40.0), Vector3.ZERO, HordeLeaders.FLIGHT_S, _lobber)
	shell.call_off()
