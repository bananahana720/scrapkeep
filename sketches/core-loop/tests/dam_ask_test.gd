# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# Whoever goes for the drum of the Dam's Warden where no water stands gets the water: the gate nearest to them opens next.
# Only a try counts. Shots, a ball that rolls by below and a ball that comes down beside it change nothing.

const Game := preload("res://src/game.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_ask_test")
var game
var w
var d
var hz := 90


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	for rate in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _leaps()
		await _hooks()
		await _nothing()
		await _while_it_stands()
	hz = 90
	Engine.physics_ticks_per_second = hz
	await _every_place()
	game.free()
	quit(t.verdict())


# A running fight, two seconds before the next lamp, the ball waiting in the yard.
func _fight() -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	# The water has carried the ball before: one gate opens at a time (dam_first_water_test.gd has the first one).
	d.count = Count.new()
	_ball(Vector3(0.0, 0.0, -90.0), Vector3.ZERO, true)
	game.ctx.spawner.strike(w, "bolt", 1.0)
	for i in hz:
		d.count.time = -2.0
		await physics_frame


# Puts the ball down, measured from the middle of the Warden's place.
func _ball(at: Vector3, speed: Vector3, ground := false) -> void:
	var spot: Vector3 = w.home + at
	spot.y = game.ctx.terrain.drop_point(spot.x, spot.z, 1.05).y if ground else at.y
	game.player.reset_to(spot, speed)


# Whether the next opening comes for the ball within a second.
func _opens() -> bool:
	for i in hz:
		if d.count.time < 0.0:
			d.count.time = minf(d.count.time, -1.0)
		await physics_frame
		if d.count.duration >= Count.ASKED_OPEN:
			return true
	return false


func _leaps() -> void:
	var label := "%d Hz: " % hz
	for case in [["into the drum", 0.0, 10.0, true], ["2.5 m past it", 8.1, 10.0, true], ["3.5 m past it on the other side", -9.1, 10.0, true],
			["7 m past it", 12.6, 10.0, false], ["below it, low over the ground", 0.0, 1.8, false]]:
		await _fight()
		_ball(Vector3(case[1], case[2], -28.0), Vector3.BACK * 30.0 + Vector3.UP * (5.0 if case[2] > 5.0 else 0.0))
		t.eq(label + "a leap %s: the gate opens" % case[0], await _opens(), case[3])
		if case[3]:
			t.eq(label + "at the ball", d.count.lane, 0)
			t.eq(label + "and no piece is lost", w.chunks_left(), 3)


func _hooks() -> void:
	var label := "%d Hz: " % hz
	for case in [["at the drum", 0.0, true], ["1.5 m past it", 6.1, true], ["5 m past it", 9.6, false]]:
		for side in [-1, 1]:
			await _fight()
			_ball(Vector3(24.0 * side, 0.0, -36.0), Vector3.ZERO, true)
			for i in hz:
				d.count.time = -2.0
				_look(_drawn(), case[1] * side)
				await physics_frame
			game.player.source.press = {"harpoon_pressed": true}
			t.eq(label + "a hook thrown %s from side %d: the gate opens" % [case[0], side], await _opens(), case[2])
			if case[2]:
				t.eq(label + "on the ball's side, though the hook held nothing", [d.count.lane, game.player.kit.hooked], [side, false])
				t.eq(label + "and no piece is lost to the hook", [w.chunks_left(), w.hp], [3, w.max_hp])
	await _fight()
	_ball(Vector3(-24.0, 0.0, -36.0), Vector3.ZERO, true)
	await physics_frame
	var ball: Vector3 = game.player.shown_position()
	game.events.grapple_fired.emit(ball + (_drawn() - ball) * 1.3)
	t.check(label + "a hook that bites behind the drum counts as well", await _opens() and d.count.lane == -1)


# Whatever hits the drum gets the water, from wherever and however fast it comes.
# The last two places lie on either side of the banked wall before the west gate.
func _every_place() -> void:
	for at in [Vector2(0, -44), Vector2(0, -30), Vector2(14, -40), Vector2(-14, -40), Vector2(26, -30), Vector2(-26, -30), Vector2(8, -22),
			Vector2(-8, -22), Vector2(20, -16), Vector2(-20, -26), Vector2(-14, 8)]:
		await _fight()
		_ball(Vector3(at.x, 0.0, at.y), Vector3.ZERO, true)
		for i in hz:
			d.count.time = -2.0
			_look(_drawn(), 0.0)
			await physics_frame
		game.player.source.press = {"harpoon_pressed": true}
		t.check("a hook thrown at the drum from %s opens a gate" % at, await _opens())
	# The drum hangs 70 m from this place: nobody throws from there in earnest.
	await _fight()
	_ball(Vector3(0.0, 0.0, -80.0), Vector3.ZERO, true)
	for i in hz:
		d.count.time = -2.0
		_look(_drawn(), 0.0)
		await physics_frame
	var far: float = _drawn().distance_to(game.player.shown_position())
	game.player.source.press = {"harpoon_pressed": true}
	t.check("a hook thrown at the drum from 70 m opens nothing", not await _opens() and absf(far - 70.0) < 2.0, "%.1f m" % far)
	for leap in [[0.0, -28.0, 12.0], [0.0, -28.0, 20.0], [0.0, -28.0, 30.0], [0.0, -28.0, 45.0], [0.0, -24.0, 60.0], [20.0, -30.0, 20.0],
			[-20.0, -30.0, 20.0], [24.0, -14.0, 30.0], [-24.0, -14.0, 30.0], [0.0, 6.0, 20.0]]:
		await _fight()
		var from := Vector3(w.home.x + leap[0], 10.0, w.home.z + leap[1])
		game.player.reset_to(from)
		await physics_frame
		# Flies straight at the drum, so that speed and direction are the only difference.
		var opened := false
		for i in 3 * hz:
			d.count.time = minf(d.count.time, -1.0) if d.count.time < 0.0 else d.count.time
			if i < hz * 2 and not opened and game.player.shown_position().distance_to(w.family_point_at()) > 5.0:
				game.player.body().linear_velocity = game.player.shown_position().direction_to(w.family_point_at()) * float(leap[2])
			await physics_frame
			if d.count.duration >= Count.ASKED_OPEN:
				opened = true
				break
		t.check("a ball that flies into the drum from %s at %.0f m/s opens a gate" % [Vector2(leap[0], leap[1]), leap[2]], opened)


# Where the player sees the drum hang.
func _drawn() -> Vector3:
	var view = w.get_node_or_null("GateWinch")
	return view.wreck_at() if view != null else w.family_point_at()


# The drawn drum rises with a camera that looks up, so the look closes in on it.
func _look(at: Vector3, aside: float) -> void:
	var from: Vector3 = game.camera.aim_origin()
	var way := (at - from).normalized()
	way = (at + way.cross(Vector3.UP).normalized() * aside - from).normalized()
	var now: float = asin(game.camera.aim_forward().y)
	game.camera.snap(way * Vector3(1, 0, 1), clampf(now + 0.2 * (asin(way.y) - now), -1.0, 1.0))


func _nothing() -> void:
	var label := "%d Hz: " % hz
	await _fight()
	for i in 10:
		game.ctx.spawner.strike(w, "bolt", 30.0)
		game.events.shot_fired.emit("rapid_laser", game.player.shown_position(), w.family_point_at())
	t.check(label + "shots open nothing", not await _opens())
	await _fight()
	_ball(Vector3(0.0, 0.0, -50.0), Vector3.BACK * 30.0, true)
	t.check(label + "nor does a ball that rolls by below", not await _opens())
	await _fight()
	_ball(Vector3(0.0, 6.0, -22.0), Vector3.DOWN * 6.0)
	t.check(label + "nor one that comes down before it", not await _opens())
	await _fight()
	_ball(Vector3(0.0, 7.0, -20.0), Vector3.FORWARD * 20.0)
	t.check(label + "nor one that flies away from it", not await _opens())


# The drum is hit from above while the water of another gate stands: the gates keep their word. Its open face takes such
# a ball (dam_open_face_test.gd).
func _while_it_stands() -> void:
	await _fight()
	d.count.time = Count.COUNT
	await physics_frame
	var turns: int = d.count.turns
	_ball(Vector3(0.0, 14.0, -12.0), Vector3.DOWN * 12.0)
	t.check("%d Hz: while water stands a touch changes nothing" % hz, not await _opens() and d.count.turns == turns and w.chunks_left() == 3)
