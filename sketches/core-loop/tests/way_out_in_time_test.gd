# smoke: solo timeout=1800s fixed-fps=60
extends SceneTree
# guards: src/combat/way_out.gd _first _safest _ground_after
# A rolling ball that obeys the way-out arrow is rarely hit and rarely falls. In the six real parks at 60, 90 and 120 Hz a
# ball rolls at 10 to 12 m/s near an edge. A mark is laid ahead of it as in play: a ring, or a lane that crosses its line
# or runs along it, with the blow due soon. The pilot holds the way of the arrow while it shows, and turns against the roll
# afterwards. Not every try can end well: near an edge there is often no heading that avoids both the blow and the fall.
# --stages= and --rates= pick some of it, --seed= takes other places and headings, --count prints and judges nothing.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")

const STAGES := [1, 2, 3, 4, 5, 6]
const RATES := [60, 90, 120]
# All of it takes longer than a job on GitHub has. The limits below are for one rate, so each file has a rate of its own.
const SHARES := {"way_out_in_time_test": [60], "way_out_in_time_90_test": [90], "way_out_in_time_120_test": [120]}
const PLACES := 6
const APART_M := 14.0
const FALL_M := 4.0
const HEADINGS := [0.0, 0.6, 1.2, 1.57, 2.2, -0.6, -1.2, -1.57]
const MARKS := ["ring", "across", "along"]
const SPEEDS := [10.0, 12.0]
const WARN_S := [0.7, 1.0]
# The most hits and falls of one rate over the 864 tries of the six parks.
# Hits: the arrow that knew of no drops had 32, with 122 falls. Five more are allowed, for in many tries nothing is safe.
# Falls: the arrow that thought of drops alone had 36, with 219 hits. Five more are allowed for the same reason.
const MOST_HITS := 37
const MOST_FALLS := 41
# An arrow that points this much against a roll faster than this sends the ball back.
const BACK := 0.3
const FAST := 8.0

var _t := T.new(Shares.suite(self))
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _some(key: String, all: Array) -> Array:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--%s=" % key):
			return Array(word.get_slice("=", 1).split(",")).map(func(s: String) -> int: return int(s))
	return all


func _run() -> void:
	var file := Shares.suite(self)
	if file == "way_out_in_time_test":
		Shares.check_whole(_t, SHARES, RATES)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var counts := OS.get_cmdline_user_args().has("--count")
	var other: int = _some("seed", [0])[0]
	var all := {}
	for stage: int in _some("stages", STAGES):
		Engine.physics_ticks_per_second = 90
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 10:
			await physics_frame
		_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
		_game.world.process_mode = Node.PROCESS_MODE_DISABLED
		_game.presentation.process_mode = Node.PROCESS_MODE_DISABLED
		_game.hud.process_mode = Node.PROCESS_MODE_DISABLED
		for enemy in get_nodes_in_group("enemy"):
			enemy.queue_free()
		var places := _edges(stage, other)
		for hz: int in _some("rates", SHARES[file]):
			Engine.physics_ticks_per_second = hz
			var sum := {"tries": 0, "arrows": 0, "hits": 0, "falls": 0, "backs": 0}
			for i in places.size():
				for k in HEADINGS.size():
					for m in MARKS.size():
						await _try(places[i], HEADINGS[k] + (0.3 if other else 0.0), MARKS[m], SPEEDS[(i + k) % 2], WARN_S[(i + m) % 2], hz, sum)
			print("ROW stage %d %d Hz: %d edges %s" % [stage, hz, places.size(), sum])
			var where := "stage %d, %d Hz" % [stage, hz]
			_t.check(where + ": the pilot is still in play and sees arrows", _game.flow.in_play() and sum.arrows > sum.tries / 2, str(sum))
			var total: Dictionary = all.get_or_add(hz, {"tries": 0, "arrows": 0, "hits": 0, "falls": 0, "backs": 0})
			for key: String in sum:
				total[key] += sum[key]
	for hz: int in all:
		print("ALL %d Hz: %s" % [hz, all[hz]])
		if not counts:
			_t.check("%d Hz: no more than %d hits" % [hz, MOST_HITS], all[hz].hits <= MOST_HITS, str(all[hz]))
			_t.check("%d Hz: no more than %d falls" % [hz, MOST_FALLS], all[hz].falls <= MOST_FALLS, str(all[hz]))
	_game.free()
	quit(_t.verdict())


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _game.player.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, 1, [_game.player.active_body().get_rid()]))


# Metres of level ground along `way` until it falls away, no more than `most`; -1 with a wall on it.
func _ground(at: Vector3, way: Vector3, most: int) -> int:
	var foot := at
	for m in range(1, most + 1):
		var next := Vector3(at.x + way.x * m, foot.y, at.z + way.z * m)
		if not _ray(foot + Vector3.UP * 0.8, next + Vector3.UP * 0.8).is_empty():
			return -1
		var hit := _ray(next + Vector3.UP * 1.5, next + Vector3.DOWN * FALL_M)
		if hit.is_empty():
			return m
		next.y = hit.position.y
		foot = next
	return most


# Places 4 to 11 m from an edge, as {at, over}, `over` pointing to the edge.
func _edges(stage: int, other: int) -> Array:
	var land = _game.ctx.terrain
	var start: Vector3 = land.spawn_point(stage)
	var spots := []
	for x in range(-240, 241, 3):
		for z in range(-240, 241, 3):
			spots.append(Vector2(start.x + x, start.z + z))
	var rng := RandomNumberGenerator.new()
	rng.seed = 21 + stage + other
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: Vector2 = spots[i]
		spots[i] = spots[j]
		spots[j] = held
	var out := []
	for spot: Vector2 in spots:
		if out.size() == PLACES:
			break
		if out.any(func(p: Dictionary) -> bool: return Vector2(p.at.x, p.at.z).distance_to(spot) < APART_M):
			continue
		var at := Vector3(spot.x, land.height(spot.x, spot.y), spot.y)
		var hit := _ray(at + Vector3.UP * 1.5, at + Vector3.DOWN * 1.5)
		if hit.is_empty() or hit.normal.y < 0.95 or not _ray(at + Vector3.UP * 1.5, at + Vector3.UP * 8.0).is_empty():
			continue
		at.y = hit.position.y
		var nearest := 12
		var over := Vector3.ZERO
		for i in 8:
			var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / 8.0)
			var metres := _ground(at, way, 12)
			if metres > 0 and metres < nearest:
				nearest = metres
				over = way
		if over != Vector3.ZERO and nearest >= 4 and _ground(at, -over, 12) == 12:
			out.append({"at": at, "over": over})
	return out


func _try(place: Dictionary, turn: float, kind: String, speed: float, warn: float, hz: int, sum: Dictionary) -> void:
	_game.run.set_max_hp(1.0e6)
	_source.hold = {}
	var at: Vector3 = place.at + Vector3.UP * (Tuning.RADIUS + 0.05)
	var way: Vector3 = place.over.rotated(Vector3.UP, turn)
	_game.player.reset_to(at)
	await physics_frame
	_game.player.reset_to(at, way * speed)
	await physics_frame
	var ahead: Vector3 = place.at + way * speed * warn * 0.6
	var mark: Node3D
	match kind:
		"ring":
			mark = Telegraph.ring(_game.combat, _game.ctx.terrain, Threat.Type.INSTANT, ahead, 4.0)
		"across":
			var side := way.cross(Vector3.UP)
			mark = Telegraph.lane(_game.combat, _game.ctx.terrain, Threat.Type.LANE, ahead - side * 6.0, side, 12.0, 4.0)
		"along":
			mark = Telegraph.lane(_game.combat, _game.ctx.terrain, Threat.Type.LANE, place.at - way * 2.0, way, 16.0, 3.2)
	mark.warn_seconds = warn
	var from := at.y
	var shown := false
	var last := Vector3.ZERO
	var fell := false
	var hit := false
	var due := int(warn * hz)
	for tick in due + int(1.2 * hz):
		if tick < due:
			mark.set_progress(float(tick) / due)
		elif tick == due:
			hit = mark.contains(_game.player.ball_position())
			mark.free()
		var arrow: Vector3 = _game.combat.near_miss.escape().get("dir", Vector3.ZERO) if tick < due else Vector3.ZERO
		var rolls: Vector3 = _game.player.planar_velocity()
		if arrow != Vector3.ZERO:
			if not shown and rolls.length() > FAST and arrow.dot(rolls.normalized()) < -BACK:
				sum.backs += 1
			shown = true
			last = arrow
		elif shown:
			last = -rolls.normalized() if rolls.length() > 1.5 else Vector3.ZERO
		_hold(last)
		await physics_frame
		if _game.player.state.grounded:
			from = _game.player.ball_position().y
		fell = fell or from - _game.player.ball_position().y > FALL_M
	_source.hold = {}
	sum.tries += 1
	sum.arrows += int(shown)
	# Only what happens to a pilot who had an arrow to obey counts.
	sum.hits += int(hit and shown)
	sum.falls += int(fell and shown)


func _hold(way: Vector3) -> void:
	if way == Vector3.ZERO:
		_source.hold.erase("move")
		return
	var basis: Basis = _game.player.drive_basis
	var right := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	var on := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
	_source.hold["move"] = Vector2(way.dot(right), way.dot(on))
