# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# The storm lights one dark thrower for a ball that found no bolt. In the whole game, at 60, 90 and 120 Hz: a ball that
# goes back and rests in the mouth of another dark thrower is warned for a second and thrown from there, in the middle and
# near the ring. One that rolls through, turns on the spot or rolls off in the warning is left alone, also when the help
# falls due just then. One that has fallen back and rolls to and fro across a dark thrower gets the help there, lit while
# the ball is outside, and is thrown the next time it rolls in; a short visit moves nothing. `-- hz=90` runs one clock alone.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const StrikeRing := preload("res://src/ui/strike_ring.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 6
const HERE := "thrower_yard"
const NEXT := "thrower_drum"
# Metres to the side of the middle of the mouth.
const PLACES := {"middle": 0.0, "near the ring": 8.0}
const SPARE_S := 0.5
const TURNS_MPS: Array[float] = [3.0, 9.0, 15.0]
const TURN_M := 6.0
const TURNS_FOR_S := 5.0
const SWING_M := 40.0
const SWING_S := 8.0

var _t := T.new("thrower_help_test")
var _game
var _field
var _thrown: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	var normal := Engine.physics_ticks_per_second
	var clocks := [60, 90, 120]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			clocks = [int(arg.trim_prefix("hz="))]
	for hz: int in clocks:
		Engine.physics_ticks_per_second = hz
		for place: String in PLACES:
			await _waits(hz, place)
		await _rolls_through(hz)
		for speed: float in TURNS_MPS:
			await _turns(hz, speed, false)
		await _turns(hz, TURNS_MPS[0], true)
		await _rolls_off(hz)
		await _swings_across(hz)
		await _looks_in(hz)
		await _storm_ends(hz)
		await _is_round_the_ball(hz)
		await _has_its_own_voice(hz)
	Engine.physics_ticks_per_second = normal
	_game.free()
	quit(_t.verdict())


# The help lies at the next thrower, as after a ball that has been past this one.
func _help_is_ahead() -> Dictionary:
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 10:
		await physics_frame
	_field = _game.world.strike_field()
	_thrown.clear()
	_field.carry.launched.connect(func(id: String, _source: String): _thrown.append(id))
	var machines: Contraptions = _game.world.contraptions[STAGE]
	var here: Dictionary = machines.launchers.filter(func(l): return l.spec.id == HERE)[0]
	var beyond: Vector3 = here.mouth + here.aim * 50.0
	_field.carry.step(Strike.RESCUE_S, beyond, Vector3.ZERO, true)
	machines.rescue_thrower(beyond)
	return here


func _put(at: Vector3, velocity := Vector3.ZERO) -> void:
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.05), velocity)
	await physics_frame


func _warned() -> bool:
	return _field.strikes_at(_game.player.shown_position()).is_equal_approx(_game.player.shown_position())


func _waits(hz: int, place: String) -> void:
	var label := "%d Hz, %s" % [hz, place]
	var here: Dictionary = await _help_is_ahead()
	_t.eq("%s: the help lies at the next thrower" % label, _field.carry.rescued(), NEXT)
	var at: Vector3 = here.mouth + here.aim.cross(Vector3.UP) * PLACES[place]
	var ticks := 0
	var warned := 0
	var tightens := true
	var left := 1.0
	while _thrown.is_empty() and ticks < (Contraptions.WAITS_S + SPARE_S) * hz:
		await _put(at)
		ticks += 1
		warned += int(_warned())
		if _warned():
			tightens = tightens and _field.thrower_warning() < left
			left = _field.thrower_warning()
	_t.eq("%s: a ball that waits is thrown from where it waits" % label, _thrown, [HERE] as Array[String])
	_t.check("%s: and not before it has waited" % label, ticks >= Contraptions.WAITS_S * hz, "%.2f s" % (float(ticks) / hz))
	_t.check("%s: the mark of the storm warns it for a second" % label, absf(float(warned) / hz - Strike.HUM_S) < 0.05, "%.2f s" % (float(warned) / hz))
	_t.check("%s: and draws tight until then" % label, tightens and left < 0.05, "%.2f left" % left)


func _rolls_through(hz: int) -> void:
	var here: Dictionary = await _help_is_ahead()
	var ticks := int(TURNS_FOR_S * hz)
	var pace: Vector3 = here.aim * 18.0 / TURNS_FOR_S
	for i in ticks:
		await _put(here.mouth + here.aim * lerpf(-9.0, 9.0, float(i) / ticks), pace)
	_left_alone("%d Hz, rolls through" % hz, NEXT)


func _swings_across(hz: int) -> void:
	var here: Dictionary = await _help_is_ahead()
	@warning_ignore("unsafe_method_access")
	var side: Vector3 = here.aim.cross(Vector3.UP)
	var ticks := 0
	var lit_at := -1.0
	while _thrown.is_empty() and ticks < SWING_S * 3.0 * hz:
		var turn := TAU * ticks / (SWING_S * hz)
		await _put(here.mouth + side * SWING_M * cos(turn), side * -SWING_M * TAU / SWING_S * sin(turn))
		ticks += 1
		@warning_ignore("unsafe_method_access")
		if lit_at < 0.0 and _field.carry.rescued() == HERE:
			lit_at = SWING_M * absf(cos(turn))
	@warning_ignore("return_value_discarded")
	_t.eq("%d Hz, rolls to and fro: the thrower it crosses throws it" % hz, _thrown, [HERE] as Array[String])
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz, rolls to and fro: lit while the ball is outside" % hz, lit_at > here.spec.radius, "%.1f m" % lit_at)


# Outside the mouth, but not for long enough.
func _looks_in(hz: int) -> void:
	var here: Dictionary = await _help_is_ahead()
	@warning_ignore("unsafe_method_access")
	var side: Vector3 = here.aim.cross(Vector3.UP)
	for i in int((Contraptions.FELL_BACK_S - SPARE_S) * hz):
		await _put(here.mouth + side * SWING_M)
	for i in int(SPARE_S * hz):
		await _put(here.mouth + here.aim * 50.0)
	for i in int(SPARE_S * 2.0 * hz):
		await _put(here.mouth + side * SWING_M)
	_left_alone("%d Hz, looks in for a moment" % hz, NEXT)


# `due`: the first help falls due while the ball turns, so none lies anywhere yet.
func _turns(hz: int, speed: float, due: bool) -> void:
	var here: Dictionary = await _help_is_ahead()
	if due:
		_field.carry.reset()
		_field.carry.step(Strike.RESCUE_S - 1.0, here.mouth, Vector3.ZERO, true)
	var warned := false
	for i in int(TURNS_FOR_S * hz):
		var way := Vector3.RIGHT.rotated(Vector3.UP, speed / TURN_M * i / hz)
		await _put(here.mouth + way * TURN_M, Vector3.UP.cross(way) * speed)
		warned = warned or _warned()
	var label := "%d Hz, turns at %d m/s%s" % [hz, speed, " as help falls due" if due else ""]
	_t.check("%s: no warning" % label, not warned)
	_left_alone(label, "" if due else NEXT)


func _rolls_off(hz: int) -> void:
	var here: Dictionary = await _help_is_ahead()
	for i in int((Contraptions.WAITS_S - Strike.HUM_S * 0.5) * hz):
		await _put(here.mouth)
	_t.check("%d Hz, rolls off: it was warned" % hz, _warned())
	for i in hz:
		await _put(here.mouth + here.aim * 6.0 * i / hz, here.aim * 6.0)
	_t.check("%d Hz, rolls off: the warning ends" % hz, not _warned() and _field.thrower_warning() < 0.0)
	_left_alone("%d Hz, rolls off" % hz, NEXT)


# The ring that warns lies round the ball itself, the plate with the bolt below it: both in the picture, wherever the
# ball is in it, and neither on the ball.
func _is_round_the_ball(hz: int) -> void:
	var here: Dictionary = await _help_is_ahead()
	var ring := StrikeRing.new()
	root.add_child(ring)
	for i in int((Contraptions.WAITS_S - Strike.HUM_S * 0.5) * hz):
		await _put(here.mouth)
	var ball: Vector3 = _game.player.shown_position()
	var cam: Camera3D = _game.camera.cam
	ring.track(cam, ball, _field)
	var on_screen := cam.unproject_position(ball)
	_t.check("%d Hz: the warning lies round the ball" % hz, ring.visible and ring.position.distance_to(on_screen) < 1.0, "%s, ball at %s" % [ring.position, on_screen])
	var plate := ring.plate_at()
	_t.check("%d Hz: its bolt lies below the ball, not on it" % hz, plate.y - StrikeRing.PLATE_PX > ring.ball_px() and is_zero_approx(plate.x), "%s" % plate)
	ring.free()


# The storm hums at a mark of its own when the warning begins: that one goes on, and the warning has a voice for itself.
func _has_its_own_voice(hz: int) -> void:
	var here: Dictionary = await _help_is_ahead()
	if _field.sounding().is_empty():
		_field.give_voices()
	var both := 0
	var warned := 0
	var early := 0
	for i in int((Contraptions.WAITS_S - Strike.CLOCK_EPS) * hz) - 2:
		_field.carry.mark_perch(here.mouth + here.aim * 55.0)
		await _put(here.mouth)
		warned += int(_warned())
		early += int(not _warned() and _field.sounding().has("ball"))
		both += int(_field.sounding().has("ball") and _field.sounding().has("mark"))
	_t.check("%d Hz: the warning sounds beside the storm's own mark, and only while it warns" % hz, warned > 0 and both >= warned - 1 and early == 0, "%d ticks of %d, %d early" % [both, warned, early])
	_field.release()
	_t.eq("%d Hz: the storm ends, and nothing sounds" % hz, _field.sounding(), [] as Array[String])


func _storm_ends(hz: int) -> void:
	var here: Dictionary = await _help_is_ahead()
	for i in int((Contraptions.WAITS_S - Strike.HUM_S * 0.5) * hz):
		await _put(here.mouth)
	var was := _warned()
	_field.release()
	_t.check("%d Hz, the storm ends in the warning: its mark goes" % hz, was and not _warned())


func _left_alone(label: String, help_at: String) -> void:
	_t.check("%s: nothing throws it, the help stays where it was" % label, _thrown.is_empty() and _field.carry.rescued() == help_at,
		"%s, help at '%s'" % [_thrown, _field.carry.rescued()])
