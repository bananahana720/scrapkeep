extends SceneTree
# smoke: solo timeout=240s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const FenderRows := preload("res://src/world/fender_rows.gd")
const FenderRun := preload("res://src/world/fender_run.gd")
const FenderView := preload("res://src/world/fender_view.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const T := preload("res://tests/support/t.gd")

# The fender drums of the Flume. A hit never takes speed and never turns the ball round; a player who steers against
# the kick wins before the next drum; the fourth hit is faster than the first; a missed drum can be fetched later;
# the field pays once; whoever rolls past a drum feels nothing. Rolled with a real ball at 60, 90 and 120 Hz.

const ROAD_CLEAR_M := 15.0
# The way a ball can roll from the siphon to the Warden. The lines on paper cross rock walls.
const ROAD := [[80, 188], [80, 228], [104, 268], [144, 308], [184, 348], [204, 388]]
const RIDE_FROM := Vector2(104.0, 252.0)
const RIDE_MPS := 24.0
const SLOW_MPS := 18.0
const FAST_MPS := 30.0
const OFF_M := 0.6
const FAR_OFF_M := 1.6
const HOLD_M := 8.0
# The first time through, without turning back for a drum.
const RIDE_S := 9.0
const AGAINST_S := 0.6
# The bowl before the Warden's yard, where fast balls come through, and the middle of the yard itself.
const BOWL := "forecourt_yard_bowl"
const YARD := "drum_forecourt"
const BOWL_CLEAR_M := 5.0
const YARD_CLEAR_M := 20.0
const ALONE_S := 3.0

var _t := T.new("fender_run_test")
var _source := Intent.Scripted.new()
var _game
var _run


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_places()
	_never_takes_speed()
	_sweeps()
	_flags_and_misses()
	_skin_answers()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	await _ticks(40)
	_run = _game.world.fender_run
	_t.check("the Flume has its drums", _run != null)
	if _run != null:
		_heard()
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			for off: float in ([-OFF_M, OFF_M] if hz != 90 else [-FAR_OFF_M, -OFF_M, OFF_M, FAR_OFF_M]):
				await _ride(hz, RIDE_MPS, off)
			await _against(hz)
			await _past(hz)
		Engine.physics_ticks_per_second = 90
		for off: float in [-OFF_M, OFF_M]:
			await _ride(90, SLOW_MPS, off)
			await _ride(90, FAST_MPS, off)
		await _left_alone()
	quit(_t.verdict())


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _bare() -> FenderRun:
	var run := FenderRun.new()
	run.setup(null, FenderRows.of("park_flume"), func(_x: float, _z: float) -> float: return 0.0, Callable())
	return run


func _places() -> void:
	var drums: Array = FenderRows.of("park_flume")["drums"]
	for i in drums.size():
		var at := Vector2(drums[i][0], drums[i][1])
		var road := INF
		for k in ROAD.size() - 1:
			road = minf(road, at.distance_to(Geometry2D.get_closest_point_to_segment(at, Vector2(ROAD[k][0], ROAD[k][1]), Vector2(ROAD[k + 1][0], ROAD[k + 1][1]))))
		_t.check("drum %d is off the road" % (i + 1), road >= ROAD_CLEAR_M, "%.1f m" % road)
		if i > 0:
			var gap := at.distance_to(Vector2(drums[i - 1][0], drums[i - 1][1]))
			_t.check("drum %d stands a breath after the last" % (i + 1), gap > 20.0 and gap < 30.0, "%.1f m" % gap)
	_t.check("a park without a field has none", FenderRows.of("park_dam").is_empty())


# Whatever way a ball meets a drum, what reaches it adds speed and bends its way by less than a fifth of a turn.
func _never_takes_speed() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var slowest := INF
	var most := 0.0
	for k in 2000:
		var turn := rng.randf_range(0.0, TAU)
		var velocity := Vector3(sin(turn), 0.0, cos(turn)) * rng.randf_range(8.0, 60.0)
		var off := rng.randf_range(0.0, TAU)
		var near := Vector3(sin(off), 0.0, cos(off)) * rng.randf_range(0.0, FenderRun.DRUM_R + FenderRun.BALL_R)
		var after := velocity + DamageRule.shove(velocity, FenderRun.kick(Vector3.ZERO, near, velocity))
		slowest = minf(slowest, Vector2(after.x, after.z).length() - velocity.length())
		most = maxf(most, rad_to_deg(velocity.angle_to(Vector3(after.x, 0.0, after.z))))
	_t.check("no hit takes speed", slowest >= -0.001, "worst %.3f m/s" % slowest)
	_t.check("no hit turns the ball by more than 17 degrees", most <= 17.0 and most > 5.0, "most %.1f" % most)


func _sweeps() -> void:
	for hz in [60, 90, 120]:
		var run := _bare()
		var at := run.foot(0)
		var struck := 0
		for k in range(-hz, hz):
			var z: float = 48.0 * k / hz
			struck += run.step(1.0 / hz, at + Vector3(1.2, 1.0, z), Vector3(0.0, 0.0, 48.0)).size()
		_t.eq("a fast ball strikes a drum once at %d Hz" % hz, struck, 1)
		run.free()


func _flags_and_misses() -> void:
	var run := _bare()
	var through := func(i: int) -> void:
		for k in range(-6, 7):
			run.step(0.02, run.foot(i) + Vector3(0.5, 1.0, k), Vector3(0.0, 0.0, 25.0))
	for i in [0, 1, 3]:
		through.call(i)
	_t.check("a missed drum keeps its flag down and the others stay up", run.flags_up() == 3 and not run.flag_up(2) and not run.paid)
	through.call(1)
	_t.check("a drum struck twice counts once", run.flags_up() == 3 and not run.paid)
	through.call(4)
	_t.check("the leaning one counts for nothing", run.flags_up() == 3 and not run.paid)
	through.call(2)
	_t.check("coming back for the missing one pays", run.flags_up() == 4 and run.paid)
	run.free()


func _roll_from(at: Vector2, way: Vector2, speed: float) -> void:
	var facing := Vector3(way.x, 0.0, way.y).normalized()
	_source.hold = {}
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.y, 1.05), facing * speed)
	_game.camera.snap(facing)
	_source.hold = {"move": Vector2(0.0, 1.0)}


func _flat() -> Vector2:
	var v: Vector3 = _game.player.state.velocity
	return Vector2(v.x, v.z)


func _again() -> void:
	_run.stand_up()


# One ride through the field without turning back. `off` is how far beside the middle the player takes every drum, to
# the right above zero. The ball follows the view late, so a player looks past a drum by what is still missing, and
# holds the line for the last metres.
func _ride(hz: int, mps: float, off: float) -> void:
	_again()
	_game.build.scrap.clear()
	_roll_from(RIDE_FROM, Vector2(_run.foot(0).x, _run.foot(0).z) - RIDE_FROM, mps)
	var speeds: Array[float] = []
	var kept := true
	var next := 0
	var near := INF
	for k in roundi(RIDE_S * hz):
		if next == _run.count():
			break
		var ball: Vector3 = _game.player.shown_position()
		var to := Vector2(_run.foot(next).x - ball.x, _run.foot(next).z - ball.z)
		var gap := to.length()
		near = minf(near, gap)
		if near < HOLD_M and gap > near + 1.0:
			next += 1
			near = INF
			continue
		if gap > HOLD_M:
			to += Vector2(-to.y, to.x).normalized() * off
			to = to.rotated(clampf(_flat().angle_to(to), -0.7, 0.7))
			_game.camera.snap(Vector3(to.x, 0.0, to.y).normalized())
		var before := _flat().length()
		var up: int = _run.flags_up()
		await physics_frame
		if _run.flags_up() > up:
			await physics_frame
			speeds.append(_flat().length())
			kept = kept and speeds[-1] >= before - 0.2
	var ride := "%d Hz, from %.0f m/s, %.1f m to the %s" % [hz, mps, absf(off), "right" if off > 0.0 else "left"]
	var line := " ".join(speeds.map(func(v: float) -> String: return "%.1f" % v))
	_t.eq("%s: one ride raises all four flags" % ride, _run.flags_up(), 4)
	_t.check("%s: no hit takes speed from a rolling ball" % ride, kept, line)
	_t.check("%s: the fourth hit is clearly faster than the first" % ride, speeds.size() == 4 and speeds[3] >= speeds[0] + 4.0, line)
	_t.check("%s: the field throws its cogs, once" % ride, _run.paid and _game.build.scrap.cog_value() + _game.run.cogs >= 150, str(_game.build.scrap.cog_value()))


# The skin is in the moment it is struck, swings out past its rest, and is still again after a fifth of a second.
func _skin_answers() -> void:
	var out := 0.0
	for ms in 200:
		out = maxf(out, FenderView.skin_over(ms / 1000.0))
	_t.check("a struck skin dents at once", FenderView.skin_over(0.0) < FenderView.SKIN_REST * 0.5)
	_t.check("then it swings out well past its rest", out > FenderView.SKIN_REST * 2.0, str(out))
	_t.eq("and it is still after 0.2 s", FenderView.skin_over(0.2), FenderView.SKIN_REST)


# Every hit is heard as thud and spring, each new flag higher than the last, and the last one brings the chord.
func _heard() -> void:
	_again()
	var audio = _game.presentation.audio
	audio.sound_ready = true
	audio.allow_spatial_without_live_output = true
	var steps := {"drop_thud": [], "shell_spring": []}
	var skins := 0
	var chord: Array[int] = []
	for i: int in _run.count():
		audio.clear_sound_gap()
		audio.cue_log.clear()
		_run.step(0.01, _run.foot(i) + Vector3.UP, Vector3(0.0, 0.0, 20.0))
		var notes := 0
		for cue: Array in audio.cue_log:
			if cue[2] == "now" and steps.has(cue[1]):
				steps[cue[1]].append(cue[4])
			skins += int(cue[1] == "fender_skin" and cue[2] == "now")
			notes += int(cue[0] == "posture_changed" and cue[2] == "now")
		chord.append(notes)
	audio.allow_spatial_without_live_output = false
	for sound: String in steps:
		var pitches: Array = steps[sound]
		var rises: bool = pitches.size() == _run.count()
		for i in range(1, pitches.size()):
			rises = rises and pitches[i] > pitches[i - 1]
		_t.check("every hit sounds its %s, each one higher" % sound, rises, str(pitches))
	_t.eq("every hit sounds the deep skin", skins, _run.count())
	_t.check("only the last flag brings the chord", chord[-1] >= 3 and chord.slice(0, -1).max() == 0, str(chord))


# Struck on its side, with the player steering the other way from that moment on.
func _against(hz: int) -> void:
	for hand: float in [-1.0, 1.0]:
		_again()
		var foot := Vector2(_run.foot(2).x, _run.foot(2).z)
		_roll_from(foot + Vector2(hand * 1.9, -14.0), Vector2.DOWN, 25.0)
		for k in 2 * hz:
			await physics_frame
			if _run.flags_up() == 1:
				break
		var thrown := _flat().x * hand
		# Facing +z the player's right is -x.
		_source.hold = {"move": Vector2(hand, 1.0).normalized()}
		var turned := -1.0
		for k in roundi(AGAINST_S * hz):
			await physics_frame
			if _flat().x * hand <= 0.0:
				turned = float(k + 1) / hz
				break
		_t.check("%d Hz: steering against a kick to the %s wins" % [hz, "left" if hand > 0.0 else "right"], thrown > 1.0 and turned >= 0.0, "thrown %.1f m/s aside, back after %.2f s" % [thrown, turned])


func _past(hz: int) -> void:
	_again()
	var foot := Vector2(_run.foot(2).x, _run.foot(2).z)
	_roll_from(foot + Vector2(3.4, -12.0), Vector2.DOWN, 25.0)
	var aside := 0.0
	for k in hz:
		await physics_frame
		aside = maxf(aside, absf(_flat().x))
	_t.check("%d Hz: rolling past a drum changes nothing" % hz, _run.flags_up() == 0 and aside < 0.3, "aside %.2f m/s" % aside)


# No drum stands within the bowl or by its rim, even lying flat, and none kicks a ball that steers nowhere into it or
# into the middle of the yard.
func _left_alone() -> void:
	var rows := {}
	for row: Dictionary in _game.ctx.terrain.map_for(2).park["park_rows"]:
		rows[row["id"]] = row
	var bowl := ParkStamps.frame(rows[BOWL])
	var yard := Vector2(rows[YARD]["at"][0], rows[YARD]["at"][1])
	for i in _run.count() + 1:
		var foot := Vector2(_run.foot(i).x, _run.foot(i).z)
		_t.check("fender %d stands clear of the bowl" % (i + 1), _from_rim(bowl, foot) >= BOWL_CLEAR_M + FenderRun.TALL_M, "%.1f m" % _from_rim(bowl, foot))
	var before := RIDE_FROM
	for i in _run.count():
		var foot := Vector2(_run.foot(i).x, _run.foot(i).z)
		var way := (foot - before).normalized()
		before = foot
		for hand: float in [-1.0, 1.0]:
			_again()
			_roll_from(foot - way * 14.0 + Vector2(-way.y, way.x) * hand * 1.9, way, 25.0)
			_source.hold = {}
			var near_bowl := INF
			var near_yard := INF
			for k in roundi(ALONE_S * Engine.physics_ticks_per_second):
				await physics_frame
				if _run.flags_up() > 0:
					var ball := Vector2(_game.player.shown_position().x, _game.player.shown_position().z)
					near_bowl = minf(near_bowl, _from_rim(bowl, ball))
					near_yard = minf(near_yard, ball.distance_to(yard))
			_t.check("a ball left alone after drum %d, struck on the %s, stays out of the bowl and the yard" % [i + 1, "right" if hand > 0.0 else "left"],
				near_bowl > 0.0 and near_bowl < INF and near_yard >= YARD_CLEAR_M, "%.0f m from the rim, %.0f m from the yard's middle" % [near_bowl, near_yard])


# How far outside the rim of the bowl a place lies. Below zero inside it.
func _from_rim(bowl: Dictionary, at: Vector2) -> float:
	if ParkStamps.inside(bowl, at.x, at.y):
		return -1.0
	var near := INF
	for k in 180:
		var a := TAU * k / 180.0
		var rim: Vector2 = bowl["at"] + bowl["along"] * bowl["length"] * 0.5 * cos(a) + bowl["across"] * bowl["width"] * 0.5 * sin(a)
		near = minf(near, at.distance_to(rim))
	return near
