extends SceneTree
# smoke: solo timeout=300s fixed-fps=60
# The mark on the thing to hit dims while something stands before it. On the way in, posts and ridges cross that line for a
# moment each: the mark keeps its strength until its place has been covered or clear for a while. That is counted in
# seconds, so it is the same at 60, 90 and 120 frames. First with one place and a line of sight that is told what to
# say, then on three ways over the Sinkhole's floor to the plate, from 75 to 12 m.
# PLANT --plant=no-memory -> [a post for 0.2 s changes nothing], [each change follows a real covering or clearing] (time runs so fast that no delay is left).
#
# Evidence limit: on the three ways the ball and the lens are put on their place in every frame. Headless, so no picture is judged.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")

const SINKHOLE := 4
const RATES := [60, 90, 120]
const WAYS := {"north-east": Vector3(46.0, 0.0, -35.0), "north": Vector3(0.0, 0.0, -1.0), "north-west": Vector3(-46.0, 0.0, -35.0)}
const FROM_M := 75.0
const TO_M := 12.0
const SPEED := 20.0

var _t := T.new("ui_mark_steady_test")
var _fast := T.plant_active("--plant=no-memory")


class Marks:
	extends EdgeMarkers
	var places: Array[Dictionary] = []
	var clear := true
	var rays := 0

	func targets() -> Array[Dictionary]:
		return places

	func in_sight(_cam: Camera3D, _at: Vector3) -> bool:
		rays += 1
		return clear


class Flow:
	func in_play() -> bool:
		return true


class Ball:
	extends PlayerBall

	func shown_position() -> Vector3:
		return Vector3(0.0, 1.0, 0.0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _one_place()
	await _ways_in()
	quit(_t.verdict())


# One frame of the marks. Their own clock only knows what it is told here.
func _step(marks: EdgeMarkers, hz: int) -> void:
	marks._process(10.0 if _fast else 1.0 / hz)


# "full", "faint" or "none".
func _strength(marks: EdgeMarkers) -> String:
	for mark: Dictionary in marks.shown():
		if mark.has("box"):
			return "full" if mark.color.a > 0.5 else "faint"
	return "none"


# How many frames pass until the mark reads `want`, at most two seconds.
func _frames_until(marks: Marks, want: String, hz: int) -> int:
	for i in hz * 2:
		_step(marks, hz)
		if _strength(marks) == want:
			return i + 1
	return -1


func _hold(marks: Marks, clear: bool, seconds: float, hz: int) -> Array:
	marks.clear = clear
	var read := []
	for i in roundi(seconds * hz):
		_step(marks, hz)
		if not read.has(_strength(marks)):
			read.append(_strength(marks))
	return read


func _one_place() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 8.0, 14.0), Vector3(0.0, 1.0, 0.0))
	cam.make_current()
	for hz: int in RATES:
		var marks := Marks.new()
		var ball := Ball.new()
		marks.game = {"flow": Flow.new(), "player": ball, "camera": {"cam": cam}, "world": null, "beacon": null, "ctx": null, "hud": null}
		root.add_child(marks)
		marks.set_process(false)
		var near := {"at": Vector3(-6.0, 1.0, -8.0), "kind": "warden_engaged", "icon": "obj_warden", "mark": true}
		var other := near.merged({"at": Vector3(8.0, 1.0, -8.0)}, true)
		marks.places = [near]
		var at := " at %d frames" % hz
		_t.eq("a clear place has its full mark in the first frame" + at, _hold(marks, true, 1.0 / hz, hz), ["full"])
		_t.eq("a post for 0.2 s changes nothing" + at, _hold(marks, false, 0.2, hz), ["full"])
		_t.eq("nor do four posts with short gaps" + at, _posts(marks, hz), ["full"])
		_hold(marks, true, 0.1, hz)
		marks.clear = false
		_near("a covered place goes faint after 0.3 s" + at, _frames_until(marks, "faint", hz), EdgeMarkers.DIM_AFTER_S, hz)
		_t.eq("a gap of 0.1 s changes nothing" + at, _hold(marks, true, 0.1, hz), ["faint"])
		_hold(marks, false, 0.1, hz)
		marks.clear = true
		_near("a clear place is full again after 0.15 s" + at, _frames_until(marks, "full", hz), EdgeMarkers.FULL_AFTER_S, hz)

		marks.places = [other]
		_t.eq("another place of the same kind starts afresh" + at, _hold(marks, false, 1.0 / hz, hz), ["faint"])
		marks.places = [near, other]
		_t.eq("and one more beside it keeps nothing of the first" + at, _both(marks, hz), ["faint", "full"])
		marks.places = []
		_t.eq("a place that is gone takes its mark along at once" + at, _hold(marks, true, 1.0 / hz, hz), ["none"])
		marks.places = [near]
		marks.rays = 0
		_hold(marks, true, 0.5, hz)
		_t.eq("one line of sight for a mark in a frame" + at, marks.rays, roundi(0.5 * hz))
		marks.free()
		ball.free()
	cam.free()
	await process_frame


func _posts(marks: Marks, hz: int) -> Array:
	var read := []
	for i in 4:
		for strength in _hold(marks, true, 0.05, hz) + _hold(marks, false, 0.2, hz):
			if not read.has(strength):
				read.append(strength)
	return read


# The far place keeps the faint mark it has, the new one is clear and shows it.
func _both(marks: Marks, hz: int) -> Array:
	marks.clear = true
	_step(marks, hz)
	var read := marks.shown().filter(func(mark: Dictionary) -> bool: return mark.has("box")).map(func(mark: Dictionary) -> String:
		return "full" if mark.color.a > 0.5 else "faint")
	read.sort()
	return read


func _near(what: String, frames: int, seconds: float, hz: int) -> void:
	_t.check(what, frames > 0 and absf(float(frames) / hz - seconds) <= 1.01 / hz, "%d frames, %.3f s" % [frames, float(frames) / hz])


func _ways_in() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.force_warden = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.flow.enter_stage(SINKHOLE, Vector3.ZERO, false)
	for i in 6000:
		if game.ctx.terrain.rows_ready(SINKHOLE) and game.ctx.terrain.is_ready(SINKHOLE) and game.flow.state_name() == "stage":
			break
		await physics_frame
	game.flow.wake_warden()
	for i in 40:
		await physics_frame
	var fight = game.flow.warden.mount_driver.caisson
	# The fight calls the plate once the ball has come near.
	for i in 600:
		_put(game, fight.centre, WAYS.north, 40.0)
		await physics_frame
		if fight.job() == "knock_caisson":
			break
	var plate: Vector3 = fight.targets(game.flow.warden)[0].at
	var marks: EdgeMarkers = game.hud.edge_markers
	var flips := 0
	var changes := 0
	for way: String in WAYS:
		for hz: int in RATES:
			var seen := await _way_in(game, marks, plate, WAYS[way].normalized(), "%s at %d frames" % [way, hz], hz)
			flips += seen.x
			changes += seen.y
	_t.check("(premise) the line of sight changes oftener than the mark", flips > changes, "%d against %d" % [flips, changes])
	game.queue_free()
	await process_frame


func _put(game: Game, plate: Vector3, way: Vector3, far: float) -> void:
	var at := plate + way * far
	at.y = game.ctx.terrain.height(at.x, at.z) + Tuning.RADIUS + 0.05
	game.player.reset_to(at, Vector3.ZERO)
	game.ctx.camera.snap(-way, -0.2)


# One roll toward the plate. Returns how often the line of sight and how often the mark changed.
func _way_in(game: Game, marks: EdgeMarkers, plate: Vector3, way: Vector3, name: String, hz: int) -> Vector2i:
	marks.set_process(true)
	for i in 300:
		_put(game, plate, way, FROM_M)
		await process_frame
		if i > 60 and _strength(marks) != "none":
			break
	marks.set_process(false)
	var cam: Camera3D = root.get_camera_3d()
	_step(marks, hz)
	var shown := _strength(marks)
	_t.check("(premise) the plate wears its mark from %d m, %s" % [FROM_M, name], shown != "none")
	var clear := marks.in_sight(cam, plate)
	var steady := 0
	var flips := 0
	var changes := 0
	var early := []
	var gaps := []
	var blind := 0
	var blind_run := 0
	var longest_blind := 0
	var frames := 0
	var far := FROM_M
	while far > TO_M:
		far -= SPEED / hz
		_put(game, plate, way, far)
		await process_frame
		var now := marks.in_sight(cam, plate)
		steady = steady + 1 if now == clear else 1
		flips += int(now != clear)
		clear = now
		_step(marks, hz)
		var read := _strength(marks)
		frames += 1
		# Put down beside a rock, the lens can start so close to the ball that the ball itself is out of the picture. The
		# mark makes way for the ball there, with or without its memory.
		var ball: Vector3 = game.player.shown_position()
		if read == "none" and (cam.is_position_behind(ball) or not cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(ball))):
			blind += 1
			blind_run += 1
			longest_blind = maxi(longest_blind, blind_run)
			continue
		blind_run = 0
		if read == "none":
			gaps.append("%.1f m: in the picture %s, targets %d, engaged %s, open %s, panels %d" % [far,
				not cam.is_position_behind(plate) and cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(plate)),
				marks.targets().size(), marks.engaged, marks.foe_open, marks.avoid_rects().size()])
		elif read != shown:
			changes += 1
			var wanted := EdgeMarkers.DIM_AFTER_S if read == "faint" else EdgeMarkers.FULL_AFTER_S
			if clear != (read == "full") or float(steady + 1) / hz < wanted:
				early.append("%.1f m to %s after %.2f s" % [far, read, float(steady) / hz])
			shown = read
	_t.check("each change follows a real covering or clearing, " + name, early.is_empty(), "; ".join(early))
	# Every frame here is a new place, so each rock on the way can do it once.
	_t.check("(premise) the lens leaves the ball out for one frame at a time and one in fifty at most, " + name, longest_blind <= 1 and blind * 50 <= frames,
		"%d of %d frames, %d in a row" % [blind, frames, longest_blind])
	_t.check("the mark is there in every frame, " + name, gaps.is_empty(), "%d frames, first: %s" % [gaps.size(), "; ".join(gaps.slice(0, 3))])
	print("%s: the line of sight changed %d times, the mark %d times" % [name, flips, changes])
	return Vector2i(flips, changes)
