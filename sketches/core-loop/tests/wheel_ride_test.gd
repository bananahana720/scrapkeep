extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")

# The cables over the bullwheels of the player's fifth park are one long ride, at 60, 90 and 120 Hz:
#   - the ball goes on over every wheel, never slower than it came, and comes down in the bowl;
#   - Rivet's sprint along a cable and the cable's own ride never hold the ball together;
#   - letting go of the sprint does not drop the ball from the park's cable;
#   - a jump leaves the ride at any wheel, and the next cable does not catch the ball again;
#   - a ball that rides a cable back to its start is not turned round by the ring there.
#   - after a jump the sprint that still runs does not get on a cable again, a new press of sprint does;
#   - where two cables start at one wheel, the ball takes the one it is aimed at;
#   - a cable that drags the ball along a rock lets it go (first park).
# Planted: --plant-two (both rides at once), --plant-caught (a jump does not keep the cables off), --plant-again (the old
# sprint counts as new), --plant-ring (the other ring at the wheel is not kept off), --plant-held (a blocked ride stays).

const STAGE := 5
const RATES := [60, 90, 120]
const RIVET := "runner_gunner"
const OTHER := "remembered_cannon"
const EAST := ["bullwheel_east_1", "bullwheel_east_2", "bullwheel_east_3", "bullwheel_east_4"]
const WEST := ["bullwheel_west_1", "bullwheel_west_2", "bullwheel_west_3", "bullwheel_west_4"]
# Starts where the third one does. In a fight one of the two stands still.
const BRANCH := "bullwheel_west_5"
const BOWL := Vector3(0, 47, 520)
const BOWL_M := 180.0
const SPEED := 24.0
# A cable is left this near its wheel, just before the next one would take the ball.
const AT_WHEEL_M := 9.0
const FREE_S := 0.6
const WAIT_M := 40.0
const LEDGE := "ledge_cable"
# A blocked ride falls behind by 0.3 s before it lets go. At this speed the rock always stops the ball.
const LET_GO_S := 0.4
const SLOW := 14.0
# At this one the rock held it for 4.3 s. At 60 Hz the ball slips past the rock and rides the whole cable.
const FAST := 26.0
const FAST_RATES := [90, 120]
const TRAMS := ["long_tram", "roost_line", "bullwheel_east_1"]

var _t := T.new("wheel_ride_test")
var _game
var _source := Intent.Scripted.new()
var _rows := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(1.0e6)
	await _enter()
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		await _blocked(rate)
	Engine.physics_ticks_per_second = usual
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _enter()
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		for way: Array in [EAST, WEST]:
			_whole("%d Hz, Rivet sprints onto %s" % [rate, way[0]], way, await _ride(RIVET, way[0], 5.0, true, rate))
			_whole("%d Hz, Rivet rolls into %s" % [rate, way[0]], way, await _ride(RIVET, way[0], 0.0, true, rate, -1, 0.5))
			_whole("%d Hz, another pilot rolls into %s" % [rate, way[0]], way, await _ride(OTHER, way[0], 0.0, false, rate))
			for wheel in 3:
				var off := await _ride(RIVET, way[0], 5.0 if wheel == 0 else 0.0, true, rate, wheel)
				_t.check("%d Hz: a jump leaves %s at its wheel" % [rate, way[wheel]], off["cables"] == way.slice(0, wheel + 1), str(off))
		await _back(rate)
		for id: String in TRAMS:
			await _on_again(id, rate)
		for id: String in [WEST[2], BRANCH]:
			await _aimed(id, RIVET, 5.0, rate)
			await _aimed(id, OTHER, 0.0, rate)
	Engine.physics_ticks_per_second = usual
	quit(_t.verdict())


func _enter() -> void:
	for i in 60:
		await physics_frame
	_rows.clear()
	for row: Dictionary in _game.ctx.terrain.map().contraptions:
		if row["kind"] == "cable":
			_rows[row["id"]] = row


func _whole(what: String, way: Array, out: Dictionary) -> void:
	_t.check("%s: it goes over every wheel" % what, out["cables"] == way, str(out))
	_t.check("%s: no wheel slows it" % what, out["lost"] <= 0.5, str(out))
	_t.check("%s: one ride at a time" % what, out["both"] <= 1, str(out))
	_t.check("%s: it comes down in the bowl" % what, out["down"].distance_to(BOWL) < BOWL_M, str(out))


# Which cable has the ball: Rivet's own ride, or the park's.
func _cable() -> String:
	var world = _game.world
	if world.on_cable():
		for id: String in _rows:
			if (_rows[id]["from"] as Vector3).is_equal_approx(world.ride.cable_from) \
					and (_rows[id]["to"] as Vector3).is_equal_approx(world.ride.cable_to):
				return id
	return _game.combat.get_node("RivetKit").ridden_rail()


func _start(pilot: String, at: Vector3, way: Vector3, sprint: bool, rate: int) -> void:
	var def: Resource = ClassDef.by_id(pilot)
	_source.press = {}
	_source.hold = {}
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.world.let_ride_go()
	_game.camera.snap(way, 0.0)
	# Out of every ring's reach, and long enough that each takes a ball again.
	@warning_ignore("integer_division")
	for i in rate * 5 / 4:
		_game.player.reset_to(at + Vector3.UP * WAIT_M)
		await physics_frame
	_game.player.reset_to(at, way * SPEED)
	_source.press = {"shift_pressed": sprint}
	_source.hold = {"shift_held": sprint, "move": Vector2(0, 1)}


# From the ring of `first`, or so many metres behind it, until the ball is down. `leave`: the wheel at which it jumps.
func _ride(pilot: String, first: String, behind: float, sprint: bool, rate: int, leave := -1, let_go_s := INF) -> Dictionary:
	var player = _game.player
	var kit = _game.combat.get_node("RivetKit")
	var from: Vector3 = _rows[first]["from"]
	var along: Vector3 = (_rows[first]["to"] - from).normalized()
	await _start(pilot, from + along * behind + Vector3.DOWN * 0.6, (along * Vector3(1, 0, 1)).normalized(), sprint, rate)
	var out := {"cables": [], "lost": 0.0, "both": 0, "down": Vector3.INF}
	var fastest := 0.0
	var jumped := INF
	for i in rate * 25:
		await physics_frame
		_source.press = {}
		var clock := float(i) / rate
		if clock > let_go_s:
			_source.hold = {"move": Vector2(0, 1)}
		var on := _cable()
		var cables: Array = out["cables"]
		if T.plant_active("--plant-two") and kit.ridden_rail() != "" and not _game.world.on_cable():
			_game.world.ride = kit.rail_ride["ride"]
		if on != "":
			if cables.is_empty() or cables[-1] != on:
				cables.append(on)
			out["both"] += int(kit.ridden_rail() != "" and _game.world.on_cable())
			# On the line itself: the ball's speed, against the fastest so far.
			var speed: float = player.planar_velocity().length()
			out["lost"] = maxf(out["lost"], fastest - speed)
			fastest = maxf(fastest, speed)
			if leave >= 0 and is_inf(jumped) and cables.size() == leave + 1 \
					and player.ball_position().distance_to(_rows[on]["to"]) < AT_WHEEL_M:
				_source.press = {"jump_pressed": true}
				jumped = clock
		if clock > jumped + FREE_S:
			break
		if T.plant_active("--plant-caught") and not is_inf(jumped):
			_game.world.contraptions[STAGE].cables.map(func(c: Dictionary) -> void: c["shunned"] = 0.0)
		if on == "" and not cables.is_empty() and player.state.grounded:
			out["down"] = player.ball_position()
			break
	return out


# Down the first cable toward its ring.
func _back(rate: int) -> void:
	var row: Dictionary = _rows[EAST[0]]
	var way: Vector3 = ((row["from"] - row["to"]) as Vector3).normalized()
	await _start(RIVET, row["from"] - way * 40.0 + Vector3.DOWN * 0.6, (way * Vector3(1, 0, 1)).normalized(), true, rate)
	var rode := false
	var turned := false
	for i in rate * 2:
		await physics_frame
		_source.press = {}
		rode = rode or _cable() != ""
		turned = turned or _game.player.state.velocity.dot(way) < 0.0
	_t.check("%d Hz: Rivet rides the first cable back to its ring" % rate, rode)
	_t.check("%d Hz: the ring does not turn the ball round" % rate, not turned)


func _flat(way: Vector3) -> Vector3:
	return (way * Vector3(1, 0, 1)).normalized()


# Off by a jump with the sprint held, for as long as that sprint lasts. Then the ball is put on the cable and sprint is
# pressed anew.
func _on_again(id: String, rate: int) -> void:
	var player = _game.player
	var way: Vector3 = ((_rows[id]["to"] - _rows[id]["from"]) as Vector3).normalized()
	var on_it: Vector3 = _rows[id]["from"] + way * 20.0 + Vector3.DOWN * 0.6
	await _start(RIVET, on_it, _flat(way), true, rate)
	for i in int(rate * 0.3):
		await physics_frame
		_source.press = {}
	var rode := _cable()
	_source.press = {"jump_pressed": true}
	await physics_frame
	var again := []
	var sprinted := 0.0
	while player.kit.sprinting and sprinted < 3.0:
		_source.press = {"movement_pressed": true} if T.plant_active("--plant-again") else {}
		await physics_frame
		sprinted += 1.0 / rate
		if _cable() != "" and not again.has(_cable()):
			again.append(_cable())
	_t.check("%d Hz: after a jump off %s the same sprint does not get on again" % [rate, id],
		rode == id and sprinted > 1.0 and again.is_empty(), "on %s, then %.1f s of sprint, on %s" % [rode, sprinted, again])
	_source.hold = {"move": Vector2(0, 1)}
	player.abilities.refill()
	await physics_frame
	player.reset_to(on_it, _flat(way) * SPEED)
	_source.press = {"shift_pressed": true}
	_source.hold = {"shift_held": true, "move": Vector2(0, 1)}
	var anew := false
	@warning_ignore("integer_division")
	for i in rate / 4:
		await physics_frame
		_source.press = {}
		anew = anew or _cable() == id
	_t.check("%d Hz: a new sprint gets on %s again" % [rate, id], anew)
	player.reset_to(on_it + Vector3.UP * WAIT_M)
	await physics_frame
	await physics_frame
	_t.eq("%d Hz: a ball that is put elsewhere has left %s" % [rate, id], _cable(), "")


# From the wheel where two cables start, along one of them.
func _aimed(id: String, pilot: String, behind: float, rate: int) -> void:
	var way: Vector3 = ((_rows[id]["to"] - _rows[id]["from"]) as Vector3).normalized()
	await _start(pilot, _rows[id]["from"] + way * behind + Vector3.DOWN * 0.6, _flat(way), pilot == RIVET, rate)
	var rode := []
	var bend := 0.0
	for i in rate:
		await physics_frame
		_source.press = {}
		if T.plant_active("--plant-ring"):
			_game.world.contraptions[STAGE].cables.map(func(c: Dictionary) -> void: c["shunned"] = 0.0)
		if _cable() != "" and not rode.has(_cable()):
			rode.append(_cable())
		bend = maxf(bend, rad_to_deg(_flat(way).angle_to(_flat(_game.player.state.velocity))))
	_t.check("%d Hz: %s takes the cable it is aimed at, %s" % [rate, "Rivet" if pilot == RIVET else "another pilot", id],
		rode == [id] and bend < 5.0, "%s, turned by %.0f degrees" % [rode, bend])


# Rivet gets on a few metres past the start, where a rock stands beside the cable.
func _blocked(rate: int) -> void:
	var slow := await _against_the_rock(SLOW, rate)
	_t.check("%d Hz: a rock beside the cable does not hold the ball" % rate, slow.rode > 0.0 and slow.rode < 1.0 and slow.behind <= LET_GO_S, "%.2f s on it, %.2f s behind" % [slow.rode, slow.behind])
	if rate in FAST_RATES:
		var fast := await _against_the_rock(FAST, rate)
		_t.check("%d Hz: nor a fast one" % rate, fast.rode > 0.0 and fast.rode < 1.0, "%.2f s on it" % fast.rode)


func _against_the_rock(speed: float, rate: int) -> Dictionary:
	var way: Vector3 = ((_rows[LEDGE]["to"] - _rows[LEDGE]["from"]) as Vector3).normalized()
	await _start(RIVET, _rows[LEDGE]["from"] + way * 5.0 + Vector3.DOWN * 0.6, _flat(way), true, rate)
	var start: Vector3 = _game.player.ball_position()
	_game.player.set_velocity_now(_flat(way) * speed)
	var rode := 0.0
	var behind := 0.0
	for i in rate * 5:
		await physics_frame
		_source.press = {}
		if T.plant_active("--plant-held") and not _game.combat.get_node("RivetKit").rail_ride.is_empty():
			_game.combat.get_node("RivetKit").rail_ride["ride"].time = 0.0
		if _cable() == "":
			continue
		rode += 1.0 / rate
		# How long ago a free ball would have been this far, at the speed it came with.
		behind = maxf(behind, rode - (_game.player.ball_position() - start).dot(way) / SPEED)
	return {"rode": rode, "behind": behind}
