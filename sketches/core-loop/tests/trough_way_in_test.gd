# smoke: solo (it rolls the real ball down the flume at wall pace)
extends SceneTree
# guards: src/world/trough.gd beside_mouth seat_ground_line
# guards: src/world/activities.gd _build_surge

# The first minute of the flume's ride in the running game, with the ball under a player's hands: W held, and the camera
# turned towards a place further along, which cuts every corner.
# (a) from three speeds, and from both sides of the mouth, the ball stays in the trough through the first bend, where the
#     ground outside lies nearly level with a low rim;
# (b) no call without water: when the siren goes the water is there, 40 to 60 m behind the ball, and it has come nearer
#     three seconds later unless the ball is the faster one;
# (c) before the ride the goal is the way in, and from the siren to the end it is the end of the trough: ahead of the ball
#     all the way and never moved back. Near the Warden, who stands beside that end, only the Warden is marked.
# (d) the mouth is no ramp: until its walls have closed no tenth of a second costs the ball more than 1 m/s, and up to a
#     brisk pace it never leaves the floor. Read on the floor only, not up the curl beside it.
# (e) the crane that hunts the ball never stands in the trough ahead of it: it comes down beside the trough.
# PLANT --plant-crane-anywhere
# The crane does not know the ride: it waits in the mouth and lands in the trough.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const SLUICE_ID := "head_gate_sluice"
const ROLL_IN_M := 14.0
# Past the bend whose inside rim lies near the ground.
const PAST_M := 250.0
const TURNS_DEG := 90.0
const CALL_M := Vector2(40.0, 60.0)
# Speed, how far off the middle it rolls in, and how far ahead the player looks: 110 m is right across the first bend.
const RIDES := [[14.0, 0.0, 45.0], [24.0, -6.0, 110.0], [30.0, 0.0, 110.0], [30.0, 6.0, 80.0]]
const BLOW_S := 0.1
const BLOW_MPS := 1.0
const STAYS_DOWN_TO_MPS := 24.0
const HOP_S := 0.05
# Further down they look this far.
const LOOKS_M := 45.0

var _game
var _course
var _site
var _calls := 0
var _t := T.new("trough_way_in_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.events.event_announced.connect(func(id: String, _s: float, _at: Vector3) -> void: _calls += int(id == SLUICE_ID))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in RIDES.size():
		await _ride(RIDES[i], i == RIDES.size() - 1)
	_game.free()
	await physics_frame
	quit(_t.verdict())


func _goal() -> Vector3:
	for target in _game.hud.edge_markers.targets():
		if target.kind == "surge_run":
			return target.at
	return Vector3.INF


func _ride(plan: Array, whole: bool) -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, _course != null)
	for i in 4:
		await physics_frame
	_game.run.set_max_hp(99999.0)
	_site = _game.world.activities.site("surge_run")
	_course = _site.course
	while not _course.ready_to_ride():
		await physics_frame
	var line = _course.trough.line
	var sign_at: Vector3 = _site.view.sign_post.global_position
	var sign_on: Vector3 = line.locate(sign_at)
	_t.check("(c) the sign stands on the ground beside the mouth, not in the way", absf(sign_on.y) > _course.trough.half_width(sign_on.x) + 1.0 and absf(sign_at.y - _game.ctx.terrain.height(sign_at.x, sign_at.z)) < 0.1, str(sign_on))
	var name := "%.0f m/s, %.0f m off the middle: " % [plan[0], plan[1]]
	var from: float = _course.trough.mouth_m - ROLL_IN_M
	var at: Vector3 = line.at(from) + line.side(from) * float(plan[1])
	at.y = maxf(at.y, _game.ctx.terrain.height(at.x, at.z)) + 1.2
	_game.player.reset_to(at, line.tangent(from) * float(plan[0]))
	_game.camera.snap(line.tangent(from))
	_calls = 0
	var hz := Engine.physics_ticks_per_second
	var before := _goal()
	var called := -1.0
	var gap := INF
	var later := INF
	var top := 0.0
	var out := ""
	var goals := {}
	var in_the_way := ""
	var planted: Node3D = null
	var behind := 0
	var speeds := []
	var blow := Vector2.ZERO
	var settles := 0
	var air := 0
	var hop := 0
	for frame in 75 * hz:
		var ball: Vector3 = _game.player.shown_position()
		var on: Vector3 = line.locate(ball)
		var looks: Vector3 = line.at(on.x + (float(plan[2]) if on.x < PAST_M else LOOKS_M)) - ball
		_game.camera.yaw = rotate_toward(_game.camera.yaw, atan2(-looks.x, -looks.z), deg_to_rad(TURNS_DEG) / hz)
		_game.player.source.hold = {"move": Vector2(0, 1)}
		await physics_frame
		var time := float(frame) / hz
		var crane = _game.world.rogue
		if is_instance_valid(crane) and crane != planted and T.plant_active("--plant-crane-anywhere"):
			planted = crane
			crane.keep_beside(Callable())
			var stand: Array = crane.place.at
			crane.global_position = _game.ctx.terrain.drop_point(float(stand[0]), float(stand[1]), 4.8)
		if is_instance_valid(crane) and in_the_way == "" and not crane.goes_to.is_finite() and crane.act != crane.Act.TOW:
			var stands: Vector3 = crane.global_position
			var place: Vector3 = line.locate(stands)
			if place.x > on.x and _course.trough.room_inside(stands) > -crane.radius:
				in_the_way = "%s when the ball is %.0f m along" % [place.round(), on.x]
		if _calls > 0 and called < 0.0:
			called = time
			gap = on.x - _course.model.front if _course.model.phase == _course.TroughRide.RUNNING else INF
		if called >= 0.0 and time < called + 3.0:
			top = maxf(top, _game.player.state.velocity.length())
			later = on.x - _course.model.front
		if on.x > _course.trough.mouth_m - 2.0 and on.x < _course.trough.mouth_m + _course.trough.mouth_len_m:
			# Up the curl a ball swaps speed for height, and off it it jumps and comes down hard, on any floor. So only the
			# floor is read, and anew after a landing.
			var on_floor: bool = absf(on.y) <= _course.trough.half_width(on.x) - _course.trough.radius
			settles = settles - 1 if on_floor and _game.player.state.grounded else roundi(BLOW_S * hz)
			if settles > 0:
				speeds.clear()
			speeds.append(_game.player.state.velocity.length())
			var lost: float = speeds[maxi(speeds.size() - 1 - roundi(BLOW_S * hz), 0)] - speeds[-1]
			if lost > blow.x:
				blow = Vector2(lost, on.x)
			air = 0 if _game.player.state.grounded or not on_floor else air + 1
			hop = maxi(hop, air)
		if on.x > _course.trough.mouth_m + 8.0 and on.x < PAST_M and out == "" and not _course.model.in_trough(on) and absf(on.y) > _course.trough.half_width(on.x):
			out = "%.0f m along at %s" % [on.x, ball.round()]
		var goal := _goal()
		if _site.surge_live and (goal.is_finite() or not _game.hud.edge_markers.near_warden()):
			goals[goal.round()] = true
			behind += int(goal == Vector3.INF or line.locate(goal).x < on.x)
		if _site.done or not whole and on.x > PAST_M or _course.model.finished():
			break
	var reached: float = line.locate(_game.player.shown_position()).x
	_t.check("(a) %sthe ball is still in the trough past the first bend" % name, out == "" and reached > PAST_M - 5.0, "out %s, reached %.0f m" % [out, reached])
	_t.check("(d) %sthe mouth takes no speed in a blow" % name, not speeds.is_empty() and blow.x < BLOW_MPS, "%.2f m/s at %.0f m" % [blow.x, blow.y])
	if plan[0] <= STAYS_DOWN_TO_MPS:
		_t.check("(d) %sand the ball stays on its floor" % name, float(hop) / hz <= HOP_S, "%.2f s in the air" % (float(hop) / hz))
	_t.check("(e) %sno crane stands in the trough ahead of the ball" % name, in_the_way == "", in_the_way)
	_t.check("(b) %swhen the siren goes the water is 40 to 60 m behind" % name, _calls == 1 and gap >= CALL_M.x and gap <= CALL_M.y, "%d calls, %.0f m" % [_calls, gap])
	_t.check("(b) %sand three seconds later it is nearer, or the ball is the faster one" % name, later < gap or top > _course.TroughRide.FRONT_MPS, "%.0f m, ball up to %.0f m/s" % [later, top])
	_t.check("(c) %sbefore it the goal is the way in" % name, before.distance_to(_site.global_position) < 1.0, str(before))
	_t.check("(c) %sand then the end, ahead of the ball all the way" % name, goals.size() == 1 and behind == 0 and goals.keys()[0].distance_to(line.at(line.total)) < 2.0,
		"%s, behind the ball for %d frames, up to %.0f m" % [goals.keys(), behind, reached])
