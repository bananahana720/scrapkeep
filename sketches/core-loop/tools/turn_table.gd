extends SceneTree

# Rolls through a yard pack without steering and writes down every warning: who, when, and whether the ball's
# own line runs through the mark at the moment it strikes.
# Use: godot --headless --fixed-fps 90 --path sketches/core-loop -s res://tools/turn_table.gd -- --yard=trio
# --way=, --speed= and times=4 run one part, or each roll several times. "steer" rolls straight and answers
# the first mark with one turn, "answer" turns away from every mark. --turn= is how far, in degrees. "short" as a last word leaves out the warnings.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const WAYS := ["straight", "steer", "answer", "curve", "brake"]
const SPEEDS := [14.0, 20.0, 28.0]
const SIDES := [-4.0, 0.0, 4.0]
# Out of everybody's reach, or whoever reaches furthest starts before the ball is seen to roll.
const RUN_UP := 78.0
const ROLL_S := 10.0
# How far before and after the strike the ball's line is looked along, in seconds.
const LOOK_S := 2.0
const LOOK_STEP := 0.05
# A player sees the mark, then turns this far with the stick, as fast as the ball turns by itself.
const SEES_S := 0.3
const TURN_DEG := 25.0

var _game
var _yard
var _hurt := 0.0
var _caught := 0
var _by := {}
var _met := 0
# One entry for each warning: the enemy, its name, when, and the mark as it was last seen.
var _open := {}
var _done: Array[String] = []
var _most := 0
var _most_marks := 0
# The turn under way: when it starts, to which side, and how far it has come.
var _turn_at := INF
var _turn_side := 0.0
var _turned := 0.0
var _turns := 0
var _most_turned := 0.0
var _seen := {}
var _turn_deg := TURN_DEG


func _initialize() -> void:
	SimClock.ticks = true
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _yard == null:
		await physics_frame
		_yard = Yard.open(_game)
	_game.player.source = Intent.Scripted.new()
	_game.events.player_hit.connect(func(amount, source):
		_hurt += amount
		_by[source] = _by.get(source, 0.0) + amount)
	# A lunging chaser that meets the ball throws it far and dies of it, so those rolls are counted apart.
	_game.events.enemy_struck.connect(func(enemy, kind, _force):
		_met += int(kind == "ram" and enemy.has_method("state_name") and enemy.state_name() == "lunge"))
	_game.events.hold_started.connect(func(_kind, _at): _caught += 1)
	print("turn | way | speed | side | who | starts s | ball off m | ball m/s | strikes after s | line is in the mark, s from the strike | came of it")
	_turn_deg = float(_only("--turn=", [TURN_DEG])[0])
	for way in _only("--way=", WAYS):
		for speed in _only("--speed=", SPEEDS):
			for i in int(_only("times=", [1])[0]):
				for side in SIDES:
					await _roll(String(way), float(speed), side)
	quit(0)


func _only(flag: String, all: Array) -> Array:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(flag):
			return [arg.trim_prefix(flag)]
	return all


func _roll(way: String, speed: float, side: float) -> void:
	var player = _game.player
	player.source.hold = {}
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(9999.0)
	# Everybody rests a moment after arriving. The ball waits out of reach until then: a stage starts it rolling.
	var mid: Vector2 = YardMap.MIDDLE
	player.reset_to(_game.ctx.terrain.drop_point(mid.x + side, mid.y - RUN_UP, 1.0))
	for i in roundi(1.6 * Engine.physics_ticks_per_second):
		player.set_velocity_now(Vector3(0.0, player.state.velocity.y, 0.0))
		await physics_frame
	player.set_velocity_now(Vector3.BACK * speed)
	_hurt = 0.0
	_caught = 0
	_by.clear()
	_met = 0
	_most = 0
	_most_marks = 0
	_turn_at = INF
	_turned = 0.0
	_turns = 0
	_most_turned = 0.0
	_seen.clear()
	_open.clear()
	_done.clear()
	var hz := Engine.physics_ticks_per_second
	var heading := Vector3.BACK
	var label := "%s | %.0f | %.0f" % [way, speed, side]
	for i in roundi(ROLL_S * hz):
		var at: Vector3 = player.ball_position()
		if way == "curve" and at.z > mid.y - 30.0:
			heading = heading.rotated(Vector3.UP, 0.5 / hz)
		if way == "brake" and at.z > mid.y - 14.0:
			player.set_velocity_now(player.state.velocity.move_toward(Vector3(0.0, player.state.velocity.y, 0.0), 24.0 / hz))
		elif i / float(hz) >= _turn_at:
			heading = _turn(player, heading)
		elif player.kit != null and _caught == 0:
			# Holding the stick straight on, nothing else: the pace is the ball's own.
			var v: Vector3 = heading * speed
			player.set_velocity_now(Vector3(v.x, player.state.velocity.y, v.z))
		await physics_frame
		_look(label, i / float(hz))
		if way == "answer" or (way == "steer" and _turns == 0):
			_answer(i / float(hz), heading, speed)
		if at.z > mid.y + 26.0:
			break
	for id in _open.keys():
		_close(label, id, "still going")
	if not "short" in OS.get_cmdline_user_args():
		for line in _done:
			print("turn | " + line)
	print("roll | %s | hurt %.0f | caught %d | warnings %d | most at once %d | marks at once %d | turns %d | turned %.0f deg | rams on a lunge %d | hurt by %s | order %s" % [
		label, _hurt, _caught, _done.size(), _most, _most_marks, _turns, _most_turned, _met, _by, _order()])
	_yard.pack.clear()
	_game.flow.retry_stage()


# The stick held to one side until the ball itself runs far enough round. Setting its velocity on the way
# would take the turn back each tick, so it rolls freely until then.
func _turn(player, heading: Vector3) -> Vector3:
	player.source.hold = {"move": Vector2(_turn_side, 1.0).normalized()}
	var v: Vector3 = player.planar_velocity()
	if v.length() < 1.0:
		return heading
	_turned = rad_to_deg(heading.angle_to(v))
	_most_turned = maxf(_most_turned, _turned)
	if _turned < _turn_deg:
		return heading
	_turn_at = INF
	player.source.hold = {}
	return v.normalized()


# A new mark: turn to the side that leaves it, or away from whoever made it when both do.
func _answer(now: float, heading: Vector3, speed: float) -> void:
	if _turn_at != INF:
		return
	for id in _open:
		if _seen.has(id):
			continue
		_seen[id] = true
		var enemy = _open[id].enemy
		if not is_instance_valid(enemy):
			continue
		var mark: Node3D = enemy.telegraph()
		if mark == null:
			continue
		var ball: Vector3 = _game.player.ball_position()
		var right := heading.cross(Vector3.UP)
		_turn_side = -1.0 if right.dot(enemy.global_position - ball) > 0.0 else 1.0
		var strikes: float = enemy.strikes_in() if enemy.has_method("strikes_in") else 0.9
		var there := _after_turn(ball, heading, speed, strikes, _turn_side)
		if mark.contains(there) and not mark.contains(_after_turn(ball, heading, speed, strikes, -_turn_side)):
			_turn_side = -_turn_side
		_turn_at = now + SEES_S
		_turns += 1
		return


func _after_turn(ball: Vector3, heading: Vector3, speed: float, seconds: float, side: float) -> Vector3:
	var aside := heading.rotated(Vector3.UP, -side * deg_to_rad(_turn_deg))
	return ball + heading * speed * minf(seconds, SEES_S) + aside * speed * maxf(0.0, seconds - SEES_S)


func _order() -> String:
	var names: Array[String] = []
	for line in _done:
		var part := line.split(" | ")
		names.append("%s@%s" % [part[3], part[4]])
	names.sort_custom(func(a: String, b: String) -> bool: return float(a.get_slice("@", 1)) < float(b.get_slice("@", 1)))
	return ",".join(names)


func _look(label: String, now: float) -> void:
	var player = _game.player
	var warning := 0
	for enemy in _yard.pack:
		if not is_instance_valid(enemy) or enemy.is_dead():
			continue
		var id: int = enemy.get_instance_id()
		var state: String = enemy.state_name() if enemy.has_method("state_name") else ""
		var starts := state in ["warn", "windup"]
		warning += int(starts)
		if starts and not _open.has(id):
			var off: Vector3 = player.ball_position() - enemy.global_position
			_open[id] = {"who": enemy.kind, "at": now, "off": Vector2(off.x, off.z).length(), "pace": player.planar_velocity().length(),
				"hurt": _hurt, "caught": _caught, "strikes": -1.0, "line": "", "enemy": enemy}
		if not _open.has(id):
			continue
		var entry: Dictionary = _open[id]
		if entry.strikes < 0.0 and state in ["live", "lunge"]:
			entry.strikes = now - entry.at
			entry.line = _line(enemy.telegraph())
		elif entry.strikes >= 0.0 and not state in ["live", "lunge"]:
			_close(label, id, "")
		elif entry.strikes < 0.0 and not starts:
			_close(label, id, "broken off")
	_most = maxi(_most, warning)
	_most_marks = maxi(_most_marks, get_nodes_in_group("telegraph").filter(func(mark: Node) -> bool: return not mark.is_queued_for_deletion()).size())


func _close(label: String, id: int, how: String) -> void:
	var entry: Dictionary = _open[id]
	_open.erase(id)
	if how == "":
		var enemy = entry.enemy
		how = "hurt %.0f" % (_hurt - entry.hurt) if _hurt > entry.hurt else ("caught" if _caught > entry.caught else "missed")
		if is_instance_valid(enemy) and enemy.get("broken_by") != null and enemy.broken_by != "":
			how += ", " + String(enemy.broken_by)
	_done.append("%s | %s | %.2f | %.1f | %.1f | %s | %s | %s" % [label, entry.who, entry.at, entry.off, entry.pace,
		"%.2f" % entry.strikes if entry.strikes >= 0.0 else "-", entry.line, how])


# When the ball, rolling on as it does now, is inside this mark: "-0.40 to -0.10" is gone before it strikes.
func _line(mark: Node3D) -> String:
	if mark == null:
		return "no mark"
	var ball: Vector3 = _game.player.ball_position()
	var v: Vector3 = _game.player.planar_velocity()
	var first := INF
	var last := -INF
	for i in roundi(2.0 * LOOK_S / LOOK_STEP) + 1:
		var t := i * LOOK_STEP - LOOK_S
		if mark.contains(ball + v * t):
			first = minf(first, t)
			last = maxf(last, t)
	return "never" if first == INF else "%.2f to %.2f" % [first, last]
