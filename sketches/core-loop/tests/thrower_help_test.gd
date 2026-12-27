# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# The storm lights one dark thrower for a ball that found no bolt. In the whole game, at 60, 90 and 120 Hz: a ball that
# goes back and waits in the mouth of another dark thrower gets the help there and is thrown, in the middle and near
# the ring. One that only rolls through gets nothing, and the help stays where it was. `-- hz=90` runs one clock alone.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 6
const HERE := "thrower_yard"
const NEXT := "thrower_drum"
# Metres to the side of the middle of the mouth.
const PLACES := {"middle": 0.0, "near the ring": 8.0}
const SPARE_S := 0.5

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


func _waits(hz: int, place: String) -> void:
	var label := "%d Hz, %s" % [hz, place]
	var here: Dictionary = await _help_is_ahead()
	_t.eq("%s: the help lies at the next thrower" % label, _field.carry.rescued(), NEXT)
	var at: Vector3 = here.mouth + here.aim.cross(Vector3.UP) * PLACES[place]
	var ticks := 0
	while _thrown.is_empty() and ticks < (Contraptions.WAITS_S + SPARE_S) * hz:
		_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.05))
		await physics_frame
		ticks += 1
	_t.eq("%s: a ball that waits is thrown from where it waits" % label, _thrown, [HERE] as Array[String])
	_t.check("%s: and not before it has waited" % label, ticks >= Contraptions.WAITS_S * hz, "%.2f s" % (float(ticks) / hz))


func _rolls_through(hz: int) -> void:
	var label := "%d Hz, rolls through" % hz
	var here: Dictionary = await _help_is_ahead()
	var ticks := int(Contraptions.WAITS_S * 0.9 * hz)
	for i in ticks:
		var at: Vector3 = here.mouth + here.aim * lerpf(-9.0, 9.0, float(i) / ticks)
		_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.05))
		await physics_frame
	_t.check("%s: nothing throws it, the help stays ahead" % label, _thrown.is_empty() and _field.carry.rescued() == NEXT, "%s, help at %s" % [_thrown, _field.carry.rescued()])
