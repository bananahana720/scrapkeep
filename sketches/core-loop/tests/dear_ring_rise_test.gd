# smoke: fixed-fps=60 timeout=330s (six parks at three clocks; roll-on seconds are counted in physics ticks)
extends SceneTree

# The relic ring rises with the free gates while the ball still rolls. In each park's real gate places, at 15, 25
# and 40 m/s in four directions and at 60, 90 and 120 Hz: it rises off the ball's course and at least DEAR_CLEAR_S
# of its rolling away, it takes no cogs before the ball has once been DEAR_READY_M from it, and a ball driven at it
# on purpose afterwards buys its relic at the price its sign shows. A ring that rises next to the ball anyway keeps
# its shutter shut and its sign dark until the ball has been away. The real Warden break comes last in each park.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const T := preload("res://tests/support/t.gd")

const STAGES := [1, 2, 3, 4, 5, 6]
const SPEEDS := [15.0, 25.0, 40.0]
const RATES := [60, 90, 120]
const ROLL_ON_S := 1.5
const ROLL_MIN_S := 0.5
const DRIVE_S := 4.0
const LIFT := 1.05
const SPARE_COGS := 500
# The break comes with the ball this far in front of the gates, rolling at them.
const BREAK_OUT_M := 60.0

var _t := T.new("dear_ring_rise_test")
var _game
var _build
var _source := Intent.Scripted.new()
var _rows: Array[String] = []
var _open_state := ""
var _shut_rises := 0


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	await _frames(2)
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_build = _game.ctx.build
	await _frames(3)
	_open_state = _game.flow.state_name()
	for stage in STAGES:
		await _park(stage)
	for row in _rows:
		print(row)
	Engine.physics_ticks_per_second = RATES[0]
	quit(_t.verdict())


func _park(stage: int) -> void:
	var began := Engine.get_physics_frames()
	await _enter(stage)
	var name: String = _game.ctx.terrain.map().title
	if not _t.check("%s is built" % name, _game.run.stage == stage and _game.ctx.terrain.is_ready(stage)):
		return
	_rows.append("%s: built in %d physics frames" % [name, Engine.get_physics_frames() - began])
	_shut_rises = 0
	# The gates' real places: open them once with the ball far off.
	_build.fabricators.clear()
	_build.gates.close()
	_place_ball(_game.ctx.terrain.spawn_point(stage), Vector3.FORWARD, 0.0)
	await _ticks(1)
	_rise()
	var offers: Array = _build.gates.offers.duplicate(true)
	if RingRows.dear_price(stage) <= 0:
		_t.check("%s raises no relic ring" % name, not _build.fabricators.has_kind(Fabricators.KIND_DEAR))
		_build.gates.close()
		return
	if not _t.check("%s opens its gates and a relic ring" % name, not offers.is_empty() and _dear() != null):
		return
	var facing: Vector3 = offers[0]["facing"]
	var side := facing.cross(Vector3.UP).normalized()
	var ends := _row_ends(offers, side)
	var mid: Vector3 = offers[offers.size() >> 1]["at"]
	# Where the ring rose before it asked where the ball was: beside the outermost gate, on the ball.
	var starts := {"on the old ring spot": ends[0] + side * RingRows.DEAR_SIDE_OFFSET, "in front of the gates": mid - facing * 4.0}
	var dirs := {"through the row": facing, "along the row": side, "along the row back": -side}
	for r in RATES.size():
		Engine.physics_ticks_per_second = RATES[r]
		for speed in SPEEDS:
			for start_name in starts:
				for dir_name in dirs:
					await _enter(stage)
					await _roll_on("%s %dHz %.0fm/s %s, %s" % [name, RATES[r], speed, start_name, dir_name], starts[start_name], dirs[dir_name], speed)
		await _drive_at("%s %dHz %.0fm/s" % [name, RATES[r], SPEEDS[r]], SPEEDS[r])
		await _enter(stage)
		await _net("%s %dHz" % [name, RATES[r]], stage, ends[0] + side * RingRows.DEAR_SIDE_OFFSET, facing)
	_rows.append("%s: %d of %d rings rose shut because no spot beside the gates was clear of the ball" % [name, _shut_rises, RATES.size() * SPEEDS.size() * starts.size() * dirs.size()])
	Engine.physics_ticks_per_second = RATES[0]
	await _enter(stage)
	await _warden_breaks(name, mid, facing)


# Into the park before its Warden breaks, again whenever a roll broke the Warden or took a gate.
func _enter(stage: int) -> void:
	var settled: bool = _game.run.stage == stage and _game.flow.state_name() == _open_state and not _build.gate_taken()
	if not settled:
		_game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	for i in 600:
		if _game.run.stage == stage and _game.ctx.terrain.is_ready(stage):
			break
		await physics_frame
	if not settled:
		await _ticks(3)
		_open_state = _game.flow.state_name()


# A ring rises with the gates while the ball rolls on; it must not take cogs before the ball has been away.
func _roll_on(label: String, start: Vector3, dir: Vector3, speed: float) -> void:
	_build.fabricators.clear()
	_build.gates.close()
	_place_ball(start, dir, speed)
	await _ticks(1)
	var ball: Vector3 = _game.player.ball_position()
	var velocity: Vector3 = _game.player.planar_velocity()
	_rise()
	var fab = _dear()
	_build.gates.close()
	if not _t.check("%s: a ring rises" % label, fab != null):
		return
	_game.run.cogs = _build.fabricators.price_of(fab) + SPARE_COGS
	var cogs: int = _game.run.cogs
	var at: Vector3 = fab.at
	var reach := _seconds_to(at, ball, velocity)
	var gap := _flat(at, ball)
	var clear := reach >= RingRows.DEAR_CLEAR_S and gap >= RingRows.DEAR_READY_M
	var rose_shut := Fabricators.shut(fab)
	if rose_shut:
		_shut_rises += 1
	_t.check("%s: it rises off the course and %.1f s of rolling away, or shut" % [label, RingRows.DEAR_CLEAR_S],
		clear or (rose_shut and gap < RingRows.DEAR_READY_M), "gap %.1f m, reached in %.2f s, shut %s" % [gap, reach, rose_shut])
	var far := ball.distance_to(at)
	var spent_at := -1.0
	var far_then := 0.0
	for i in roundi(ROLL_ON_S * Engine.physics_ticks_per_second):
		await physics_frame
		far = maxf(far, _game.player.ball_position().distance_to(at))
		if spent_at < 0.0 and _game.run.cogs < cogs:
			spent_at = float(i + 1) / Engine.physics_ticks_per_second
			far_then = far
		if float(i + 1) / Engine.physics_ticks_per_second >= ROLL_MIN_S and far >= RingRows.DEAR_READY_M:
			break
	_t.check("%s: no cogs before the ball has been away" % label, spent_at < 0.0 or far_then >= RingRows.DEAR_READY_M,
		"spent %d after %.2f s, ball at most %.1f m away" % [cogs - _game.run.cogs, spent_at, far_then])
	_t.check("%s: nothing spent while rolling on" % label, spent_at < 0.0, "spent after %.2f s" % spent_at)


# Afterwards the ball comes at the ring on purpose from beyond the distance where its sign drops the name.
func _drive_at(label: String, speed: float) -> void:
	var fab = _dear()
	if fab == null:
		_t.check("%s: a ring to drive at" % label, false)
		return
	_game.run.cogs = _build.fabricators.price_of(fab) + SPARE_COGS
	var cogs: int = _game.run.cogs
	var relics: int = _game.run.parts.count(fab.part_id)
	_place_ball(fab.at - fab.facing * (RingRows.DEAR_READY_M + 10.0), fab.facing, speed)
	await _ticks(1)
	var shown := ""
	var both_from := -1.0
	var both_to := -1.0
	var both_s := 0.0
	var crossed_at := -1
	var miss := ""
	for i in roundi(DRIVE_S * Engine.physics_ticks_per_second):
		var rel: Vector3 = _game.player.ball_position() - (fab.at as Vector3)
		if crossed_at < 0:
			# Steer as a player does: toward the hoop, against the drift a slope gives.
			var to: Vector3 = (fab.at as Vector3) + (fab.facing as Vector3) * 3.0 - _game.player.ball_position()
			to.y = 0.0
			var velocity: Vector3 = _game.player.planar_velocity()
			var push: Vector3 = to.normalized() * maxf(speed, velocity.length()) - velocity
			_game.camera.snap((push if push.length() > 1.0 else to).normalized())
			miss = "sideways %.1f m, up %.1f m" % [absf(rel.dot((fab.facing as Vector3).cross(Vector3.UP))), rel.y]
		var words: PackedStringArray = _build.fabricators.sign_words(fab)
		if not words.is_empty():
			shown = words[0]
		var dist: float = _game.player.ball_position().distance_to(fab.at)
		if crossed_at < 0 and _build.fabricators.sign_drawn_words().size() >= 2:
			both_from = dist if both_from < 0.0 else both_from
			both_to = dist
			both_s += 1.0 / Engine.physics_ticks_per_second
		await physics_frame
		if crossed_at < 0 and (_game.player.ball_position() - fab.at).dot(fab.facing) > 0.0:
			crossed_at = i
		if crossed_at >= 0 and i >= crossed_at + 3:
			break
	var paid: int = cogs - _game.run.cogs
	_t.check("%s: driven at on purpose, it sells its relic at the price shown" % label,
		crossed_at >= 0 and shown != "" and paid == int(shown) and _game.run.parts.count(fab.part_id) == relics + 1,
		"crossed %s (%s), shown %s, paid %d" % [crossed_at >= 0, miss, shown, paid])
	_game.run.remove_part(fab.part_id)
	_rows.append("%s: price and name drawn from %.1f m to %.1f m, %.2f s before the ring" % [label, both_from, both_to, both_s])


# A ring that rises right on the ball anyway: shut and dark, it lets the ball through for nothing, then sells.
func _net(label: String, stage: int, at: Vector3, facing: Vector3) -> void:
	_build.fabricators.clear()
	_build.gates.close()
	var foot: Vector3 = _game.ctx.terrain.drop_point(at.x, at.z, 0.0)
	_place_ball(foot + facing * 8.0, -facing, 25.0)
	await _ticks(1)
	var fab: Dictionary = _build.fabricators.add_dear_ring(foot, facing, "quick_fuse", stage, _game.player.ball_position())
	_game.run.cogs = _build.fabricators.price_of(fab) + SPARE_COGS
	var cogs: int = _game.run.cogs
	await _ticks(2)
	var iris: MeshInstance3D = fab.get("shutter_iris")
	_t.check("%s: a ring risen on the ball is shut, its sign dark" % label,
		_build.fabricators.sign_words(fab).is_empty() and is_instance_valid(iris) and iris.visible and not (fab.glyph as Node3D).visible)
	var crossed := false
	for i in roundi(1.0 * Engine.physics_ticks_per_second):
		await physics_frame
		crossed = crossed or (_game.player.ball_position() - foot).dot(facing) < -2.0
	_t.check("%s: the ball rolls through it for nothing" % label, crossed and _game.run.cogs == cogs, "crossed %s, spent %d" % [crossed, cogs - _game.run.cogs])
	# Saved before it was seen, it comes back shut, and still opens.
	var kept: Dictionary = _build.fabricators.sales()
	_build.fabricators.clear()
	_build.fabricators.stand_sold(kept)
	fab = _dear()
	_t.check("%s: closed before it was seen, Continue brings it back shut" % label, fab != null and Fabricators.shut(fab) and not fab.closed)
	if fab == null:
		return
	_place_ball(foot - facing * (RingRows.DEAR_READY_M + 6.0), facing, 25.0)
	await _ticks(2)
	_t.check("%s: once the ball has been away it opens" % label, not Fabricators.shut(fab) and not _build.fabricators.sign_words(fab).is_empty())
	var older: Dictionary = _build.fabricators.sales()
	older[Fabricators.KIND_DEAR].erase("unseen")
	_build.fabricators.clear()
	_build.fabricators.stand_sold(older)
	_t.check("%s: an older save without the shutter state brings it back open" % label, _dear() != null and not Fabricators.shut(_dear()))


# The real break: the ball rolls at the gates, the gates rise when the park shows them, the ring with them.
func _warden_breaks(name: String, mid: Vector3, facing: Vector3) -> void:
	_build.fabricators.clear()
	_build.gates.close()
	_place_ball(mid - facing * BREAK_OUT_M, facing, SPEEDS[0])
	await _ticks(1)
	_game.flow.unseal()
	var waited := 0
	while _dear() == null and waited < 6 * Engine.physics_ticks_per_second:
		await physics_frame
		waited += 1
	var fab = _dear()
	if not _t.check("%s: the Warden breaks and the ring rises" % name, fab != null and _game.flow.state_name() == "gates"):
		return
	var ball: Vector3 = _game.player.ball_position()
	var gap := _flat(fab.at, ball)
	var reach := _seconds_to(fab.at, ball, _game.player.planar_velocity())
	_t.check("%s: after the break it rises clear of the ball" % name, gap >= RingRows.DEAR_READY_M and reach >= RingRows.DEAR_CLEAR_S,
		"rose %.2f s after the break, %.1f m away, reached in %.2f s" % [float(waited) / Engine.physics_ticks_per_second, gap, reach])
	_rows.append("%s: the ring rose %.2f s after the break, %.1f m from the ball, open %s" % [name, float(waited) / Engine.physics_ticks_per_second, gap, not Fabricators.shut(fab)])


func _rise() -> void:
	_game.ctx.events.flow_changed.emit("gates")


func _dear():
	for fab in _build.fabricators.records():
		if fab.kind == Fabricators.KIND_DEAR:
			return fab
	return null


func _place_ball(at: Vector3, dir: Vector3, speed: float) -> void:
	var foot: Vector3 = _game.ctx.terrain.drop_point(at.x, at.z, LIFT)
	_game.player.reset_to(foot, dir * speed)
	_game.player.body().global_position = foot
	_game.camera.snap(dir)
	_source.hold = {"move": Vector2(0.0, 1.0)} if speed > 0.0 else {}


static func _row_ends(offers: Array, side: Vector3) -> Array:
	var ends: Array = [offers[0]["at"], offers[0]["at"]]
	for offer in offers:
		if (offer["at"] as Vector3).dot(side) > (ends[0] as Vector3).dot(side):
			ends[0] = offer["at"]
		if (offer["at"] as Vector3).dot(side) < (ends[1] as Vector3).dot(side):
			ends[1] = offer["at"]
	return ends


# Seconds until a ball rolling on straight would pass through a ring at `at`; INF when its course misses it.
static func _seconds_to(at: Vector3, ball: Vector3, velocity: Vector3) -> float:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 0.5:
		return INF
	var dir := flat.normalized()
	var rel := Vector3(at.x - ball.x, 0.0, at.z - ball.z)
	var ahead := rel.dot(dir)
	if ahead <= 0.0 or (rel - dir * ahead).length() > Fabricators.WIDTH * 0.5 + 1.5:
		return INF
	return ahead / flat.length()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
