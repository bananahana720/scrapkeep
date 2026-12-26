extends SceneTree

# Rule: there is one way out of Camp, and it is the one you see.
#   - whoever rolls out to the north, past the gate or far beside it, starts the run, and the ball keeps its
#     speed and its way; nothing pulls it into the gate;
#   - a ball that lies in the gate is thrown, however slowly it came;
#   - rolling about in Camp, all the way round the gate too, never starts a run, and neither does a ball that
#     slides into the gate or over the line while its player steers it back or straight at the rock beside it, one
#     that rolls while a page is open,
#     one that nobody steers as it slides down the rock beside the mouth,
#     or one in the dark that brings a fallen ball back;
#   - whoever can read the gate's prompt is thrown when they press it, by key or by pad;
#   - while a run waits behind Continue every way out leads back into it, and the prompt says so;
#   - on every other side the ground climbs, and full boost alone never carries a ball over the rim. Boost and jumps can:
#     whoever kicks from wall to wall long enough comes over it, and gets back like everybody else up there;
#   - THE RIM IS OPEN ON PURPOSE: a player who works their way up may look over the edge. Up there and beyond it they
#     have the rock they see under them, and they always come back: they roll home, or go out north and start the run,
#     or the dark brings them from the end of the land. No run starts out there for a ball that is not on its way north;
#   - a ball that does fall out of the world comes back behind a short dark, with the sound of a fall.
# PLANT --plant-thrown -> [full boost without a jump stays inside the rim]: the drive starts with a throw into the air
# PLANT --plant-nobody-steers -> [a ball beyond the rim comes back]: the player lets go of the keys up there for good
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Gate := preload("res://src/world/camp_gate.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const RunStore := preload("res://src/core/run_store.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")
const Drawn := preload("res://tests/support/camp_drawn.gd")

const RATES := [60, 90, 120]
const SAVED := "user://camp_way_out_test/run.json"

const DRIVE_S := 9.0
# How often the drive at the rock presses boost, every second time with a jump, and how long that jump is held.
const BOOST_EVERY_S := 1.0 / 3.0
const JUMP_HELD_S := 1.0 / 9.0
# Up the rock on the west and the east, where a ball can get out over the rim. How far the solid may be from the drawing.
const UP_THE_ROCK := [[Vector2(-60.0, 30.0), 270.0], [Vector2(60.0, 30.0), 90.0]]
const APART_M := 0.4
const BACK_S := 25.0
# From the west over the south to the east, in degrees: 0 is east, 90 is south.
# The slowest way home took 9.8 s.
const ROUND_HOME_S := 15.0
const THROWN_MPS := 60.0
const ROUND_THE_RIM := [-15.0, 15.0, 45.0, 75.0, 105.0, 135.0, 165.0, 195.0]
# Where the ball is driven at the rock from, and which way: the south, its corners, both sides.
const AT_THE_ROCK := [[Vector2(-4.0, 95.0), 180.0], [Vector2(10.0, 95.0), 172.0], [Vector2(-25.0, 90.0), 200.0],
	[Vector2(35.0, 80.0), 150.0], [Vector2(60.0, 30.0), 90.0], [Vector2(-60.0, 30.0), 270.0]]
# Beyond the line, where the rock under the ball turns a push straight at it to the north.
const ON_THE_ROCK := [Vector2(-46.0, -122.0), Vector2(141.0, -119.0)]
# On the slopes beside the mouth, where a ball that nobody steers slides north over the line.
const SLIDES_NORTH := [Vector2(-192.0, -107.0), Vector2(192.0, -107.0)]
const SLIDE_S := 8.0
# Just beyond the rim: the south, the east, the west.
const OVER_THE_RIM := [Vector2(-24.0, 200.0), Vector2(200.0, 52.0), Vector2(-200.0, 20.0)]
const HOME_S := 20.0
const HOME_AT_Z := 20.0
# A round through Camp, past everything and behind the gate.
const ROUND_MPS := 9.0
const ROUND := [Vector2(-14.0, -45.0), Vector2(-28.0, -84.0), Vector2(0.0, -92.0), Vector2(26.0, -84.0), Vector2(52.0, -62.0)]

var _t := T.new("camp_way_out_test")
var _game
var _hub
var _source := Intent.Scripted.new()
# Where the ball was a step ago: a run that starts has already carried it off.
var _was := Vector3.ZERO


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	_game.ctx.calm = true
	_game.screens.prologue_enabled = false
	_game.player.source = _source
	_hub = _game.camp_hub
	_rule()
	_game.screen_key(KEY_K)
	for i in 3:
		await process_frame
	for row: Array in UP_THE_ROCK:
		await _up_the_rock(row)
	await _fresh()
	await _round()
	await _turn_round()
	await _pull_back()
	await _page_open()
	await _fall()
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		await _on_the_rock(rate)
		await _left_alone(rate)
		await _over_the_rim(rate)
		await _rock(rate)
		await _round_the_rim(rate)
		await _way_out("beside the gate at %d Hz" % rate, Vector2(15.0, Gate.GONE_Z + 8.0), Vector3(3.0, 0.0, -19.0), false)
		await _way_out("far beside the gate, slowly, at %d Hz" % rate, Vector2(48.0, Gate.GONE_Z + 2.0), Vector3(1.0, 0.0, -4.0), false)
		await _way_out("in the gate, slowly, at %d Hz" % rate, Vector2(0.0, -70.0), Vector3(0.0, 0.0, -2.5), true)
	Engine.physics_ticks_per_second = usual
	for side: float in [-3.4, 0.0, 3.4]:
		await _press("the key %.1f m aside" % side, side, false)
	await _press("the pad", -1.0, true)
	await _saved_run()
	quit(_t.verdict())


func _rule() -> void:
	var out := Vector3(0.0, 1.0, Gate.GONE_Z - 1.0)
	_t.check("a ball out there that rolls on has left", Gate.leaves(out, Vector3(0.0, 0.0, -3.0)))
	_t.check("one that stands has not", not Gate.leaves(out, Vector3.ZERO))
	_t.check("one that comes back has not", not Gate.leaves(out, Vector3(0.0, 0.0, 20.0)))
	_t.check("one that crosses in front of the line has not", not Gate.leaves(Vector3(0.0, 1.0, -95.0), Vector3(5.0, 0.0, -30.0)))
	_t.check("one whose player steers on has left", Gate.leaves(out, Vector3(0.0, 0.0, -20.0), Vector3(0.6, 0.0, -0.8)))
	_t.check("one whose player turns it round has not", not Gate.leaves(out, Vector3(0.0, 0.0, -20.0), Vector3(0.9, 0.0, 0.3)))
	_t.check("one whose player barely touches the stick has left", Gate.leaves(out, Vector3(0.0, 0.0, -20.0), Vector3(0.05, 0.0, 0.05)))
	for x: float in [-300.0, -87.0, 250.0]:
		var beside := Vector3(x, 50.0, Gate.FAR_GONE_Z - 1.0)
		_t.check("over the rock at %.0f one that slides north on its way west has not" % x, not Gate.leaves(beside, Vector3(-30.0, 0.0, -16.0), Vector3.LEFT))
		_t.check("over the rock at %.0f one that is steered home has not" % x, not Gate.leaves(beside, Vector3(0.0, 0.0, -20.0), Vector3.BACK))
		_t.check("over the rock at %.0f one that nobody steers has not" % x, not Gate.leaves(beside, Vector3(4.0, 0.0, -20.0)))
		_t.check("over the rock at %.0f one that goes north has" % x, Gate.leaves(beside, Vector3(4.0, 0.0, -20.0), Vector3.FORWARD))
	_t.check("one that comes across the mouth from the rock beside it has not", not Gate.leaves(Vector3(-32.0, 52.0, -182.0), Vector3(50.0, 0.0, -2.0), Vector3.RIGHT)
		and not Gate.leaves(Vector3(151.0, 32.0, Gate.FAR_GONE_Z - 1.0), Vector3(-42.0, 0.0, -19.0), Vector3.LEFT))
	_t.check("but far enough out it has all the same", Gate.leaves(Vector3(0.0, 1.0, Gate.FAR_GONE_Z - 1.0), Vector3(0.0, 0.0, -20.0), Vector3.BACK))


func _set_down(at: Vector2, velocity := Vector3.ZERO) -> void:
	var spot: Vector3 = _hub.HUB_ORIGIN + Vector3(at.x, _hub.land.height(at.x, at.y) + 1.05, at.y)
	_game.player.reset_to(spot)
	_game.player.body().global_position = spot
	_game.player.set_velocity_now(velocity)


func _here() -> Vector3:
	return _hub.to_local_point(_game.player.ball_position())


func _fresh() -> void:
	while _hub.has_node("CampRescue"):
		await physics_frame
	if _hub.walking:
		_game.screen_key(KEY_K)
		for i in 3:
			await process_frame
	await _walk_in()


# Boost and jumps up the rock from a fresh walk in, then the keys are let go.
func _up_the_rock(row: Array) -> void:
	await _fresh()
	var turn := deg_to_rad(row[1])
	var way := Vector3(sin(turn), 0.0, -cos(turn))
	_set_down(row[0], way * 30.0)
	await physics_frame
	var drawn := Drawn.new(_hub.land)
	var end := "nowhere"
	var last := _here()
	var farthest := last
	var sunk := 0.0
	# How far the drawing is from the ball beyond the rim, and inside it, where the cliffs step back from the solid.
	var apart := 0.0
	var apart_at := Vector3.ZERO
	var inside := 0.0
	var nothing := 0
	var rate := Engine.physics_ticks_per_second
	for i in int((DRIVE_S + BACK_S) * rate):
		_game.camera.snap(way)
		if i < int(DRIVE_S * rate):
			_press_on(i)
		else:
			_source.hold = {}
			_source.press = {}
		await physics_frame
		if _game.launch_take.busy() or _game.flow.state_name() != "title":
			end = "run"
			break
		if _hub.has_node("CampRescue"):
			end = "dark"
			break
		last = _here()
		if maxf(absf(last.x), last.z) > maxf(absf(farthest.x), farthest.z):
			farthest = last
		sunk = maxf(sunk, _hub.land.height(last.x, last.z) - last.y)
		nothing += 0 if _solid_under() else 1
		if _game.player.state.grounded:
			var gap: float = drawn.gap(last, _game.player.state.contact_normal)
			if maxf(absf(last.x), last.z) <= _hub.land.SOLID_M:
				inside = maxf(inside, gap)
			elif gap > apart:
				apart = gap
				apart_at = last
		if i > int(DRIVE_S * rate) and maxf(absf(last.x), absf(last.z)) < 110.0 and last.y < 32.0:
			end = "in Camp"
			break
	# A ball that is let go may come to rest on a ledge. Its player has to get it home from there.
	if end == "nowhere":
		end = await _steered_home(HOME_S)
		last = _here()
	_source.hold = {}
	_source.press = {}
	var label := "up the rock from %s" % row[0]
	print("%s: %s at %s, as far as %s, %.2f m sunk, %.2f m from the drawing beyond the rim at %s and %.2f m inside it, %d steps over nothing" % [label, end, last.round(), farthest.round(), sunk, apart, apart_at.round(), inside, nothing])
	_t.check("%s there is rock under the ball all the way" % label, nothing == 0 and sunk < APART_M, "%d steps over nothing, %.2f m sunk" % [nothing, sunk])
	_t.check("%s it is the rock one sees beyond the rim" % label, apart <= APART_M, "%.2f m at %s" % [apart, apart_at.round()])
	_t.check("%s the ball comes back" % label, end == "in Camp" or end == "run" and last.z < Gate.GONE_Z or end == "dark" and maxf(absf(last.x), last.z) > _hub.TOO_FAR_M - 5.0, "%s at %s" % [end, last.round()])
	await _back_to_camp()


# The player steers home, and presses nothing else. Says how that ends.
func _steered_home(within_s: float) -> String:
	_was = _here()
	for i in int(within_s * Engine.physics_ticks_per_second):
		var here := _here()
		_game.camera.snap(Vector3(-here.x, 0.0, HOME_AT_Z - here.z).normalized())
		_source.hold = {} if T.plant_active("--plant-nobody-steers") else {"move": Vector2(0.0, 1.0)}
		await physics_frame
		here = _here()
		if _game.launch_take.busy() or _game.flow.state_name() != "title":
			return "run" if _was.z < Gate.GONE_Z else "run short of the line"
		if _hub.has_node("CampRescue"):
			return "dark"
		_was = here
		if maxf(absf(here.x), absf(here.z)) < 110.0 and here.y < 32.0:
			return "in Camp"
	return "nowhere"


func _back_to_camp() -> void:
	if _game.launch_take.busy():
		_game.launch_take.set_process(false)
		await _ride_out()
	if _game.flow.state_name() != "title":
		_game.flow.show_title()
		for i in 3:
			await process_frame


func _solid_under() -> bool:
	var from: Vector3 = _game.player.ball_position()
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5, from + Vector3.DOWN * 300.0, 1 << (Recipes.WORLD_LAYER - 1))
	return not root.world_3d.direct_space_state.intersect_ray(ray).is_empty()


# Boost against the rock, first without a jump, then with them. Whoever comes over the rim that way has to get back.
func _rock(rate: int) -> void:
	var thrown_back := []
	var over := []
	var started := []
	var lost := []
	var under := []
	for jumps: bool in [false, true]:
		for row: Array in AT_THE_ROCK:
			var turn := deg_to_rad(row[1])
			var way := Vector3(sin(turn), 0.0, -cos(turn))
			await _walk_in()
			_set_down(row[0], way * 30.0 + (Vector3.UP * THROWN_MPS if T.plant_active("--plant-thrown") else Vector3.ZERO))
			await physics_frame
			var last := _here()
			var left := false
			for i in int(DRIVE_S * rate):
				_game.camera.snap(way)
				_press_on(i)
				if not jumps:
					_source.hold["jump_held"] = false
					_source.press.erase("jump_pressed")
				await physics_frame
				# The wall may lead the ball along itself and out over the line in the north: that is the way out.
				if _game.launch_take.busy() or _game.flow.state_name() != "title":
					if last.z > Gate.GONE_Z:
						started.append([row, last.round()])
					left = true
					break
				if _here().distance_to(last) > 8.0:
					thrown_back.append([row, last.round()])
					break
				last = _here()
				if last.y < _hub.land.height(last.x, last.z) - 1.0:
					under.append([row, "with jumps" if jumps else "without", last.round()])
					break
			_source.press = {}
			if not left and maxf(absf(last.x), last.z) > _hub.land.SOLID_M - 3.0:
				if not jumps:
					over.append([row, last.round()])
				var end := await _steered_home(BACK_S)
				if end == "nowhere":
					lost.append([row, last.round(), _here().round()])
				elif end == "run short of the line":
					started.append([row, _was.round()])
			_source.hold = {}
			await _back_to_camp()
	_t.check("at %d Hz nobody is put back at the sides" % rate, thrown_back.is_empty(), str(thrown_back))
	_t.check("at %d Hz the rock keeps the ball above it, with jumps and without" % rate, under.is_empty(), str(under))
	_t.check("at %d Hz full boost without a jump stays inside the rim" % rate, over.is_empty(), str(over))
	_t.check("at %d Hz whoever kicks a way over it comes back" % rate, lost.is_empty(), str(lost))
	_t.check("at %d Hz none of that starts a run short of the line in the north" % rate, started.is_empty(), str(started))


# Set down beyond the rim, all the way round, rolling outwards: a player who steers home gets back.
func _round_the_rim(rate: int) -> void:
	for degrees: float in ROUND_THE_RIM:
		var way := Vector3(cos(deg_to_rad(degrees)), 0.0, sin(deg_to_rad(degrees)))
		var out: float = (_hub.land.SOLID_M + 7.0) / maxf(absf(way.x), absf(way.z))
		await _walk_in()
		_set_down(Vector2(way.x, way.z) * out, way * 15.0)
		var from := Engine.get_physics_frames()
		var end := await _steered_home(ROUND_HOME_S)
		_source.hold = {}
		_t.check("at %d Hz from %.0f degrees a ball beyond the rim comes back" % [rate, degrees],
			end in ["in Camp", "run", "dark"],
			"%s at %s after %.1f s" % [end, _was.round(), float(Engine.get_physics_frames() - from) / rate])
		await _back_to_camp()


# The player pushes at the rock, not on: only the slope under the ball points that push to the north.
func _on_the_rock(rate: int) -> void:
	for at: Vector2 in ON_THE_ROCK:
		await _walk_in()
		var way := Vector3(signf(at.x), 0.0, 0.0)
		_source.hold = {"move": Vector2(0.0, 1.0)}
		_game.camera.snap(way)
		_set_down(at, way * 6.0 + Vector3(0.0, 0.0, -14.0))
		var turned := false
		var beyond := true
		for i in rate / 2:
			_game.camera.snap(way)
			await physics_frame
			if _game.launch_take.busy() or _game.flow.state_name() != "title":
				break
			var steered: Vector3 = _game.player.drive_heading()
			turned = turned or _game.player.planar_velocity().z < -Gate.STANDS_MPS and -steered.normalized().z > Gate.ONWARD
			beyond = beyond and _here().z < Gate.GONE_Z and _here().z > Gate.FAR_GONE_Z
		_source.hold = {}
		var label := "pushed at the rock at %s at %d Hz" % [at, rate]
		_t.check("%s no run starts" % label, not _game.launch_take.busy() and _game.flow.state_name() == "title", str(_here().round()))
		_t.check("%s the slope did turn that push north" % label, turned and beyond, "turned %s, beyond the line %s" % [turned, beyond])


func _left_alone(rate: int) -> void:
	for at: Vector2 in SLIDES_NORTH:
		await _walk_in()
		_source.hold = {}
		_set_down(at)
		var north := at.y
		for i in int(SLIDE_S * rate):
			await physics_frame
			north = minf(north, _here().z)
			if _game.launch_take.busy() or _game.flow.state_name() != "title":
				break
		var label := "left alone at %s at %d Hz" % [at, rate]
		_t.check("%s no run starts" % label, not _game.launch_take.busy() and _game.flow.state_name() == "title", str(_here().round()))
		_t.check("%s the ball did slide over the line" % label, north < Gate.GONE_Z, "to %.0f" % north)


# Rolls on outwards from the rim, then steers home.
func _over_the_rim(rate: int) -> void:
	for at: Vector2 in OVER_THE_RIM:
		await _walk_in()
		var out := Vector3(at.x, 0.0, at.y).normalized()
		_set_down(at, out * 20.0)
		var deepest := 0.0
		var farthest := 0.0
		var fell := false
		var home := false
		for i in int(HOME_S * rate):
			var back := (Vector3(0.0, 0.0, 20.0) - _here()) * Vector3(1.0, 0.0, 1.0)
			_game.camera.snap(back.normalized() if i > rate else out)
			_source.hold = {"move": Vector2(0.0, 1.0), "shift_held": true}
			_source.press = {"shift_pressed": true} if i > rate and i % roundi(BOOST_EVERY_S * rate) == 0 else {}
			await physics_frame
			var here := _here()
			fell = fell or _hub.has_node("CampRescue")
			deepest = maxf(deepest, _hub.land.height(here.x, here.z) - here.y)
			farthest = maxf(farthest, maxf(absf(here.x), absf(here.z)))
			home = maxf(absf(here.x), absf(here.z)) < _hub.land.SOLID_M - 30.0
			if fell or home or _game.flow.state_name() != "title":
				break
		_source.hold = {}
		_source.press = {}
		var label := "over the rim at %s at %d Hz" % [at, rate]
		_t.check("%s the ball lies on the rock" % label, not fell and deepest < 1.0 and farthest > absf(at[at.abs().max_axis_index()]) + 5.0,
			"%.1f m under it, as far as %.0f, dark %s" % [deepest, farthest, fell])
		_t.check("%s it can roll home" % label, home and _game.flow.state_name() == "title", "%s, %s" % [_here().round(), _game.flow.state_name()])
		if _game.flow.state_name() != "title":
			_game.flow.show_title()
			for i in 3:
				await process_frame


# The keys of the drive in its step `i`: the same rhythm in seconds at every rate.
func _press_on(i: int) -> void:
	var rate := Engine.physics_ticks_per_second
	var boost := roundi(BOOST_EVERY_S * rate)
	_source.hold = {"move": Vector2(0.0, 1.0), "shift_held": true, "jump_held": i % (2 * boost) < roundi(JUMP_HELD_S * rate)}
	_source.press = {"shift_pressed": true, "jump_pressed": i % (2 * boost) == 0} if i % boost == 0 else {}


func _round() -> void:
	_set_down(ROUND[0])
	var reached := 0
	for i in int(40.0 * Engine.physics_ticks_per_second):
		var to := Vector3(ROUND[reached].x, 0.0, ROUND[reached].y) - _here()
		to.y = 0.0
		if to.length() < 6.0:
			reached += 1
			if reached == ROUND.size():
				break
			continue
		_game.camera.snap(to.normalized())
		_source.hold = {"move": Vector2(0.0, 1.0) if _game.player.planar_velocity().length() < ROUND_MPS else Vector2.ZERO}
		await physics_frame
		if _game.flow.state_name() != "title":
			break
	_source.hold = {}
	_t.check("a round behind the gate stays a round", reached == ROUND.size() and _game.flow.state_name() == "title", "%d of %d, at %s, %s" % [reached, ROUND.size(), _here().round(), _game.flow.state_name()])


# Over the bank at full roll, then steered back: the ball slides on beyond the line, and comes home.
func _turn_round() -> void:
	_set_down(Vector2(-8.0, -98.0), Vector3(0.0, 0.0, -22.0))
	var farthest := 0.0
	_source.hold = {"move": Vector2(0.0, 1.0)}
	for i in 8 * Engine.physics_ticks_per_second:
		_game.camera.snap(Vector3.FORWARD if _here().z > Gate.GONE_Z + 5.0 and farthest > Gate.GONE_Z + 5.0 else Vector3.BACK)
		await physics_frame
		farthest = minf(farthest, _here().z)
		if _game.flow.state_name() != "title" or _game.launch_take.busy() or farthest < Gate.GONE_Z and _here().z > Gate.GONE_Z + 20.0:
			break
	_source.hold = {}
	_t.check("a ball that is turned round beyond the line comes home", farthest < Gate.GONE_Z and _here().z > Gate.GONE_Z + 20.0
		and not _game.launch_take.busy() and _game.flow.state_name() == "title", "as far as %.0f, now %.0f" % [farthest, _here().z])


# Slides into the gate at a walking pace, already steered home again.
func _pull_back() -> void:
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_game.camera.snap(Vector3.BACK)
	_set_down(Vector2(0.0, -69.0), Vector3(0.0, 0.0, -3.0))
	var deepest := 0.0
	for i in 2 * Engine.physics_ticks_per_second:
		_game.camera.snap(Vector3.BACK)
		await physics_frame
		deepest = minf(deepest, _here().z)
		if _game.launch_take.busy() or _game.flow.state_name() != "title":
			break
	_source.hold = {}
	_t.check("a ball pulled back out of the gate is not thrown", Gate.takes(_in_gate(deepest), Vector3.FORWARD)
		and not _game.launch_take.busy() and _game.flow.state_name() == "title" and _here().z > deepest + 3.0, "as deep as %.1f, now %.1f" % [deepest, _here().z])


func _in_gate(z: float) -> Vector3:
	return _hub.yard.places["gate"].transform.affine_inverse() * Vector3(0.0, 1.0, z)


func _page_open() -> void:
	_game.screens.toggle_achievements()
	await process_frame
	var open: bool = _game.screens.page_open()
	for at: Vector2 in [Vector2(0.0, -70.0), Vector2(15.0, Gate.GONE_Z - 1.0)]:
		_set_down(at, Vector3(0.0, 0.0, -3.0))
		for i in 10:
			await physics_frame
	_t.check("nothing starts while a page is open", open and not _game.launch_take.busy() and _game.flow.state_name() == "title", _game.flow.state_name())
	# Back in the yard before the page shuts: past the line the ball would rightly leave.
	_set_down(Vector2(0.0, 20.0))
	await physics_frame
	_game.screens.toggle_achievements()
	await process_frame
	_t.check("the page is shut again, and Camp goes on", not _game.screens.page_open() and _hub.walking and _game.flow.state_name() == "title")


func _fall() -> void:
	_set_down(Vector2(0.0, 20.0))
	var audio = _game.audio()
	var mark: int = audio.cue_log_total
	_game.player.reset_to(_hub.HUB_ORIGIN + Vector3(0.0, -40.0, 20.0))
	_game.player.body().global_position = _hub.HUB_ORIGIN + Vector3(0.0, -40.0, 20.0)
	await physics_frame
	await physics_frame
	_t.check("a ball that fell out goes dark first", _hub.has_node("CampRescue") and _here().y < -20.0)
	_t.eq("and is heard once", audio.cues_since(mark).filter(func(cue: Array): return cue[1] == "ring_out_fall").size(), 1)
	_set_down(Vector2(0.0, -70.0), Vector3(0.0, 0.0, -2.5))
	await physics_frame
	await physics_frame
	var dark_stays: bool = _hub.has_node("CampRescue")
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if not _hub.has_node("CampRescue"):
			break
	_t.check("no run started in the dark", dark_stays and _game.flow.state_name() == "title" and not _game.launch_take.busy())
	_t.check("and wakes at the start, in the light", not _hub.has_node("CampRescue")
		and _game.player.ball_position().distance_to(_hub.spawn_position()) < 6.0, str(_here()))


func _walk_in() -> void:
	_game.launch_take.force_live = true
	if not _hub.walking:
		_game.screen_key(KEY_K)
		for i in 3:
			await process_frame


# Plays the take that has begun to its end.
func _ride_out() -> void:
	for i in 600:
		if not _game.launch_take.busy():
			break
		_game.launch_take.advance(1.0 / Engine.physics_ticks_per_second)
		await process_frame


# The ball lies beside the cradle, where the prompt can still be read, and its player presses.
func _press(label: String, side: float, pad: bool) -> void:
	await _walk_in()
	var at: Vector3 = _hub.to_local_point(_hub.zone_position("gate")) + _hub.yard.places["gate"].transform.basis.x.normalized() * side
	_set_down(Vector2(at.x, at.z))
	for i in 12:
		await physics_frame
		if _hub.inside("gate"):
			break
	var read: bool = _hub.inside("gate") and not _game.launch_take.busy()
	if pad:
		var button := InputEventJoypadButton.new()
		button.button_index = JOY_BUTTON_A
		button.pressed = true
		root.push_input(button)
	else:
		_game.screen_key(KEY_SPACE)
	_game.launch_take.set_process(false)
	var from := _here()
	for i in int(0.4 * Engine.physics_ticks_per_second):
		await physics_frame
	_t.check("%s throws the ball" % label, read and _game.launch_take.busy() and _here().y > from.y + 1.0 and _here().z < from.z - 4.0,
		"prompt %s, from %s to %s" % [read, from.snapped(Vector3.ONE * 0.1), _here().snapped(Vector3.ONE * 0.1)])
	await _ride_out()
	_t.check("%s starts the run" % label, _game.flow.in_stage() and _game.run.stage == 1, _game.flow.state_name())
	_game.flow.show_title()
	for i in 3:
		await process_frame


# A run left in its second park waits. Nothing on the way out may begin another over it.
func _saved_run() -> void:
	DirAccess.make_dir_recursive_absolute(SAVED.get_base_dir())
	for file in DirAccess.get_files_at(SAVED.get_base_dir()):
		DirAccess.remove_absolute(SAVED.get_base_dir().path_join(file))
	_game.flow.store = RunStore.new(SAVED)
	# Somebody else sits at the gate than the one whose run waits.
	var next: Resource = _game.gate_pilot()
	var others: Array = _game.flow.classes.filter(func(def): return def.id != next.id)
	var saved: Resource = others[0]
	_game.flow.launch_from_title(saved)
	_game.ctx.profile.set_last_pilot(next.id)
	_game.run.add_cogs(7)
	_game.flow.enter_stage(2, Vector3(0.0, 0.0, 14.0), false)
	var id: String = _game.run.run_id
	var cogs: int = _game.run.cogs
	for way: String in ["rolling out", "the gate", "the prompt"]:
		_game.flow.show_title()
		for i in 3:
			await process_frame
		_t.check("%s: the run waits" % way, _game.flow.continue_ready)
		await _walk_in()
		if way == "rolling out":
			_set_down(Vector2(15.0, Gate.GONE_Z + 4.0), Vector3(2.0, 0.0, -19.0))
		elif way == "the gate":
			_set_down(Vector2(0.0, -70.0), Vector3(0.0, 0.0, -2.5))
		else:
			_set_down(Vector2(0.0, -66.5))
			for i in 12:
				await physics_frame
			_t.check("another pilot than the saved one would start anew", _game.gate_pilot().id == next.id and next.display_name != saved.display_name)
			_t.eq("the prompt says whose run goes on", _hub.prompt_words(), ["Continue as %s" % saved.display_name])
			_game.screen_key(KEY_SPACE)
		for i in 2 * Engine.physics_ticks_per_second:
			if _game.launch_take.busy():
				break
			await physics_frame
		_game.launch_take.set_process(false)
		await _ride_out()
		_t.check("%s leads back into the same run" % way, _game.flow.in_stage() and _game.run.run_id == id and _game.run.stage == 2 and _game.run.cogs == cogs
			and _game.run.class_def.id == saved.id,
			"%s, stage %d, %s for %s, %d cogs" % [_game.flow.state_name(), _game.run.stage, _game.run.run_id, id, _game.run.cogs])
		_t.eq("%s leaves the save as it was" % way, String(RunStore.new(SAVED).load().get("run_id", "")), id)
		_t.check("%s ends the walk" % way, not _hub.walking)
	_game.flow.show_title()


func _way_out(label: String, at: Vector2, velocity: Vector3, thrown: bool) -> void:
	var take = _game.launch_take
	await _walk_in()
	_set_down(at, velocity)
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		if take.busy():
			break
	take.set_process(false)
	_t.check("rolling out %s starts the run" % label, take.busy() and take.phase == LaunchTake.WIND)
	if thrown:
		await physics_frame
		await physics_frame
		_t.check("%s the ball is thrown" % label, _game.player.state.velocity.y > 5.0, str(_game.player.state.velocity))
	else:
		var before: Vector3 = _game.player.planar_velocity()
		for i in int(0.4 * Engine.physics_ticks_per_second):
			await physics_frame
		var after: Vector3 = _game.player.planar_velocity()
		_t.check("%s the ball keeps its speed" % label, absf(after.length() - before.length()) < maxf(1.0, before.length() * 0.1), "%.1f then %.1f" % [before.length(), after.length()])
		_t.check("%s it keeps its way" % label, before.angle_to(after) < deg_to_rad(6.0), "%.1f degrees" % rad_to_deg(before.angle_to(after)))
	await _ride_out()
	_t.check("%s the run stands on stage 1" % label, _game.flow.in_stage() and _game.run.stage == 1 and not _hub.walking, _game.flow.state_name())
	_game.flow.show_title()
	for i in 3:
		await process_frame
