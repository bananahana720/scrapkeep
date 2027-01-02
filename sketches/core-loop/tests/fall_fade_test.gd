extends SceneTree
# smoke: timeout=300s fixed-fps=15

# A ball that falls out of a park goes back in the dark (src/core/fall_watch.gd, src/presentation/fall_view.gd). Rules:
# - the wind is there before the picture closes, and it is full by then
# - the picture closes in 0.15 s, the ball goes back only when it is closed, and the picture is dark for no more than
#   half a second in all, at 60, 90 and 120 Hz and in slow motion
# - within 2 s of the last time a ball goes back at once and nothing is shown or heard
# - a ball that comes back by itself before the picture is dark stays where it is
# - in the running game the ball gets the place and speed the park gives it, its health and the aim are left alone,
#   and it lands with one thump
# - a picture whose closing is broken off for a tick goes on closing and is still clear within half a second
# - no card that stops time opens in the dark, a ride does not carry the ball on after it went back, a ball on its flight
#   out of the park is not fetched back, nothing is shown in a boss arena, and nothing of a fall outlasts a retry
# Planted: a watch that opens slowly, one that shows every fall, one that moves the ball before the picture is dark.

const T := preload("res://tests/support/t.gd")
const FallWatch := preload("res://src/core/fall_watch.gd")
const FallView := preload("res://src/presentation/fall_view.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const RideRail := preload("res://src/world/ride_rail.gd")

const RATES: Array[int] = [60, 90, 120]
const DARK_MOST_S := 0.5
const TOLD_S := 0.15
# In the Dam: on the basin floor, and behind its east wall, where no way leads back.
const FLOOR_AT := Vector2(0.0, 545.0)
const BEHIND_AT := Vector2(334.0, 660.0)
# On the road in, where no Warden wakes.
const ROAD_AT := Vector2(128.0, -330.0)


class FakeAudio:
	extends RefCounted
	var live_output := false
	var thumps := 0

	func prepare_weather(_id: String) -> void:
		pass

	func note_cue(_kind: String, _sound: String, _db: float, _bus := "SFX") -> void:
		pass

	func play_at(_kind: String, _at: Vector3, _db := 0.0, _pitch := 1.0, _bus := "SFX", sound := "") -> bool:
		thumps += int(sound == FallView.THUMP)
		return true


# Its position is no number, as after a fault in the physics.
class PlacelessPlayer:
	extends "res://src/movement/player_ball.gd"
	var put := 0

	func ball_position() -> Vector3:
		return Vector3(NAN, 0.0, 0.0)

	func speed_tier() -> int:
		return 0

	func reset_to(_point: Vector3, _velocity := Vector3.ZERO) -> void:
		put += 1


var _t
var _audio := FakeAudio.new()
var _rates := RATES


func _initialize() -> void:
	_t = T.new("fall_fade_test")
	if _t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			_rates = [int(arg.trim_prefix("--hz="))]
	for hz in _rates:
		for slow: float in [1.0, 0.25]:
			_clock(hz, slow)
		_rescued(hz)
		_broken_off(hz)
		_placeless(hz)
	_planted()
	await _in_the_game()
	quit(_t.verdict())


# A ball that is lost for good at 1 s and again `again_s` after it went back, as the flow asks on every tick.
func _fall(watch, hz: int, slow: float, again_s := INF) -> Dictionary:
	var tick := 1.0 / hz
	var out := {"closed_in": 0.0, "shown_s": 0.0, "wind": 0.0, "backs": [], "darks": 0, "in_dark": true, "heard": []}
	watch.back.connect(func(shown: bool): out["heard"].append(shown))
	var lost_at := 1.0
	var clock := 0.0
	var was := 0.0
	while clock < 6.0:
		clock += tick
		watch.step(tick * slow, slow)
		if clock >= lost_at:
			if watch.dark <= 0.0 and out["backs"].is_empty():
				out["wind"] = watch.wind
			watch.gone(1.0)
			if watch.lost():
				if out["backs"].is_empty():
					out["closed_in"] = clock - lost_at
					out["in_dark"] = watch.dark >= 0.999
				out["backs"].append(clock)
				watch.went_back()
				lost_at = clock + again_s if out["backs"].size() == 1 else INF
		elif out["backs"].is_empty():
			watch.gone(clock)
		out["darks"] += int(watch.dark > 0.0 and was <= 0.0)
		out["shown_s"] += tick if watch.dark > 0.0 else 0.0
		was = watch.dark
	return out


func _clock(hz: int, slow: float) -> void:
	var at := "%d Hz%s: " % [hz, "" if slow == 1.0 else ", slow motion"]
	var one := _fall(FallWatch.new(), hz, slow)
	_t.check(at + "the ball goes back once, in full dark", one["backs"].size() == 1 and one["in_dark"], str(one))
	_t.near(at + "after 0.15 s", one["closed_in"], TOLD_S, 1.5 / hz)
	_t.check(at + "and the picture is clear again within half a second", one["shown_s"] <= DARK_MOST_S, "%.3f s" % one["shown_s"])
	_t.check(at + "the wind is up before the picture closes", one["wind"] > 0.8, "%.2f" % one["wind"])
	var soon := _fall(FallWatch.new(), hz, slow, 1.5)
	_t.check(at + "1.5 s later it goes back at once and nothing is shown", soon["heard"] == [true, false] and soon["darks"] == 1, str(soon))
	var later := _fall(FallWatch.new(), hz, slow, 2.2)
	_t.check(at + "2.2 s later the picture closes again", later["heard"] == [true, true] and later["darks"] == 2, str(later))


# Lost for less time than the picture needs to close.
func _rescued(hz: int) -> void:
	var watch := FallWatch.new()
	var asked := false
	var most := 0.0
	for i in hz:
		watch.step(1.0 / hz)
		most = maxf(most, watch.dark)
		if i < hz / 10:
			asked = watch.lost() or asked
	_t.check("%d Hz: a ball that comes back by itself is not moved, and the picture opens" % hz, not asked and most > 0.3 and most < 1.0 and watch.dark == 0.0, "%.2f" % most)


# The ball is lost, for one tick it is not, and then it is again.
func _broken_off(hz: int) -> void:
	var watch := FallWatch.new()
	var dark_at := []
	var shown := 0.0
	for i in hz:
		watch.step(1.0 / hz)
		if i != hz / 20 and dark_at.is_empty() and watch.lost():
			dark_at.append(watch.dark)
			watch.went_back()
		shown += 1.0 / hz if watch.dark > 0.0 else 0.0
	_t.check("%d Hz: a closing broken off for a tick still ends in full dark, and in time" % hz, dark_at.size() == 1 and dark_at[0] >= 0.999 and shown <= DARK_MOST_S + 0.001, "%s, %.3f s" % [dark_at, shown])
	var soon := watch.lost()
	watch.forget()
	_t.check("%d Hz: in another place the next fall is the first" % hz, soon and not watch.lost())


# A ball with no place at all cannot wait for the dark: it goes back at once, and the picture opens from the dark.
func _placeless(hz: int) -> void:
	var watch := FallWatch.new()
	watch.step(1.0 / hz)
	watch.went_back()
	var at_once := watch.dark
	var ticks := 0
	while watch.dark > 0.0 and ticks < hz:
		watch.step(1.0 / hz)
		ticks += 1
	_t.check("%d Hz: a ball with no place at all is back at once, behind the dark" % hz, at_once == 1.0 and float(ticks) / hz <= DARK_MOST_S, "%.2f, clear after %.3f s" % [at_once, float(ticks) / hz])


func _planted() -> void:
	var slow := _fall(_bent("const LIGHT_S := 0.25", "const LIGHT_S := 0.40"), 90, 1.0)
	_t.check("planted, a picture that opens slowly is found out", slow["shown_s"] > DARK_MOST_S, "%.3f s" % slow["shown_s"])
	var every := _fall(_bent("const AGAIN_S := 2.0", "const AGAIN_S := 0.0"), 90, 1.0, 1.5)
	_t.check("planted, a second dark within 2 s is found out", every["darks"] == 2, str(every["darks"]))
	var bare := _fall(_bent("return dark >= 1.0 - EPS", "return dark >= 0.3"), 90, 1.0)
	_t.check("planted, a ball moved in the light is found out", not bare["in_dark"])


func _bent(line: String, to: String):
	var script := GDScript.new()
	var source := FileAccess.get_file_as_string("res://src/core/fall_watch.gd")
	_t.check("planted: the line is there", line in source, line)
	script.source_code = source.replace(line, to)
	script.reload()
	return script.new()


func _in_the_game() -> void:
	StageLocks.active = false
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	var view := FallView.new()
	root.add_child(view)
	view.setup(game.flow.fall, game.player, _audio, game)
	for hz in _rates:
		Engine.physics_ticks_per_second = hz
		var ground: float = game.ctx.terrain.height(FLOOR_AT.x, FLOOR_AT.y)
		game.player.reset_to(Vector3(FLOOR_AT.x, ground + 1.1, FLOOR_AT.y), Vector3(0.0, 0.0, 20.0))
		for i in 2 * hz:
			await physics_frame
		var under := Vector3(FLOOR_AT.x, ground - Flow.RESCUE_DEPTH - 3.0, FLOOR_AT.y)
		await _thrown("%d Hz: under the floor" % hz, game, under, Vector3(3.0, -30.0, 0.0), 1.0, true)
		await _thrown("%d Hz: under the floor again, too soon" % hz, game, under, Vector3(3.0, -30.0, 0.0), 1.0, false)
		var behind := Vector3(BEHIND_AT.x, game.ctx.terrain.height(BEHIND_AT.x, BEHIND_AT.y) + 1.1, BEHIND_AT.y)
		var told: Dictionary = await _thrown("%d Hz: behind the wall" % hz, game, behind, Vector3.ZERO, 6.2, true)
		_t.check("%d Hz: behind the wall the wind rises for seconds and never drops before the picture closes" % hz, told["wind_s"] > 4.0 and told["steady"], str(told))
	Engine.physics_ticks_per_second = 90
	await _in_between(game)


# What else may happen while the picture closes.
func _in_between(game) -> void:
	var flow = game.flow
	var fall: FallWatch = flow.fall
	var on_floor := Vector3(ROAD_AT.x, game.ctx.terrain.height(ROAD_AT.x, ROAD_AT.y) + 1.1, ROAD_AT.y)
	var under := on_floor + Vector3.DOWN * (Flow.RESCUE_DEPTH + 4.1)
	var backs := [0]
	fall.back.connect(func(_shown: bool): backs[0] += 1)
	# The falls before this woke the Warden, and in its fight no card opens anyway.
	flow.retry_stage()
	game.player.reset_to(on_floor, Vector3.ZERO)
	var wait := 3 * Engine.physics_ticks_per_second
	while wait > 0 and flow.choice_blocked():
		await physics_frame
		wait -= 1
	_t.check("a card may open while the picture is clear", fall.dark == 0.0 and not flow.choice_blocked(), "riding %s, state %d, engaged %s" % [game.ctx.screen_busy.riding(), flow.state, flow.engaged()])
	# A ride keeps cards away by itself, so the first fall has none.
	game.player.reset_to(under, Vector3(10.0, 0.0, 0.0))
	var held: bool = await _until_back(flow, backs)
	_t.check("none opens while it is dark", held and backs[0] == 1 and fall.dark > 0.0 and flow.choice_blocked() and not game.ctx.screen_busy.held_back(),
		"back %d times, dark %.2f, held back %s" % [backs[0], fall.dark, game.ctx.screen_busy.held_back()])
	flow.retry_stage()
	backs[0] = 0
	game.player.reset_to(under, Vector3(10.0, 0.0, 0.0))
	game.world.ride = RideRail.line("cable", under, under + Vector3(60.0, 0.0, 0.0), 10.0, 10.0)
	await _until_back(flow, backs)
	_t.check("a ride does not carry the ball on once it is back", backs[0] == 1 and game.world.ride == null, "%d, %s" % [backs[0], game.world.ride])
	flow.retry_stage()
	_audio.thumps = 0
	game.player.reset_to(on_floor, Vector3.ZERO)
	for i in Engine.physics_ticks_per_second / 2:
		await physics_frame
	_t.check("after a retry the ball lands without the thump of the fall before", game.player.state.grounded and _audio.thumps == 0, "%d" % _audio.thumps)
	_t.check("and the picture is clear", fall.dark == 0.0)
	backs[0] = 0
	var state: int = flow.state
	var player = game.ctx.player
	flow.state = Flow.BOSS
	var placeless := PlacelessPlayer.new()
	game.ctx.player = placeless
	flow.physics_step(1.0 / Engine.physics_ticks_per_second)
	game.ctx.player = player
	_t.check("nothing is shown in a boss arena", placeless.put == 1 and backs[0] == 0 and fall.dark == 0.0, "put back %d times" % placeless.put)
	placeless.free()
	flow.state = Flow.LAUNCH
	game.ctx.events.launched.emit(Vector3.ZERO)
	player.reset_to(under, Vector3.ZERO)
	for i in int(0.5 * Flow.LAUNCH_FLIGHT * Engine.physics_ticks_per_second):
		await physics_frame
	_t.check("a ball on its flight out of the park is not fetched back", flow.state == Flow.LAUNCH and backs[0] == 0 and fall.dark == 0.0, "state %d, back %d times, dark %.2f" % [flow.state, backs[0], fall.dark])
	flow.state = state


# Waits for the ball to be back, a second at most. Gives whether every choice was blocked as long as the picture was dark.
func _until_back(flow, backs: Array) -> bool:
	var held := true
	var ticks := 0
	while backs[0] == 0 and ticks < Engine.physics_ticks_per_second:
		await physics_frame
		ticks += 1
		held = held and (flow.fall.dark <= 0.0 or flow.choice_blocked())
	return held


func _thrown(what: String, game, at: Vector3, velocity: Vector3, seconds: float, shown: bool) -> Dictionary:
	var fall: FallWatch = game.flow.fall
	var hz := Engine.physics_ticks_per_second
	_audio.thumps = 0
	var seen := {"backs": 0, "dark_at": -1.0, "closing_s": 0.0, "same": false, "shown_s": 0.0, "wind_s": 0.0, "steady": true, "hp": 0.0}
	# The park's machines shoot at the ball meanwhile, so its health is compared from tick to tick.
	var hp := [game.ctx.run.hp]
	var yaw: float = game.camera.yaw
	var pitch: float = game.camera.pitch
	var moved := func(_shown: bool) -> void:
		seen["backs"] += 1
		seen["dark_at"] = fall.dark
		seen["hp"] = game.ctx.run.hp - hp[0]
		var given: Dictionary = game.ctx.terrain.way_back(game.player.ball_position(), game.player.state.velocity)
		seen["same"] = game.player.ball_position().is_equal_approx(given["at"]) and game.player.active_body().linear_velocity.is_equal_approx(given["velocity"])
	fall.back.connect(moved)
	game.player.reset_to(at, velocity)
	var wind := 0.0
	var aim := true
	for i in int(seconds * hz):
		await physics_frame
		hp[0] = game.ctx.run.hp
		if seen["backs"] == 0 and fall.dark <= 0.0:
			seen["steady"] = seen["steady"] and fall.wind >= wind - 0.001
			wind = fall.wind
			seen["wind_s"] += 1.0 / hz if fall.wind > 0.05 else 0.0
		seen["shown_s"] += 1.0 / hz if fall.dark > 0.0 else 0.0
		seen["closing_s"] += 1.0 / hz if fall.dark > 0.0 and seen["backs"] == 0 else 0.0
		aim = aim and is_equal_approx(game.camera.yaw, yaw) and is_equal_approx(game.camera.pitch, pitch)
	fall.back.disconnect(moved)
	_t.check(what + ", the ball is back once, %s" % ("in the dark" if shown else "with the picture clear"), seen["backs"] == 1 and seen["dark_at"] == (1.0 if shown else 0.0), str(seen))
	_t.near(what + ", the seconds the picture closes before that", seen["closing_s"], TOLD_S if shown else 0.0, 2.5 / hz)
	_t.check(what + ", with the place and speed the park gives", seen["same"], str(game.player.state.velocity))
	_t.check(what + ", the picture is clear again within half a second", seen["shown_s"] <= DARK_MOST_S, "%.3f s" % seen["shown_s"])
	_t.eq(what + ", the thumps heard", _audio.thumps, 1 if shown else 0)
	_t.check(what + ", its health and the aim are as they were", seen["hp"] == 0.0 and aim, "health %+.1f" % seen["hp"])
	return seen
