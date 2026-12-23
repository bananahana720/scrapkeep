extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# Two strikes of the Mind never land one after the other. A ball that only rolls on is hit, and the strike after that goes
# past it: in the phase where hand and glove strike in turn, and in the last one, where the glove strikes alone.
#
# Evidence limit: the ball is put on its place every tick, on a circle round the clock or before the last glove. Headless.

const STRIKES := 8
const ROUND_R := 25.0
const ROUND_SPEED := 14.0
const BEFORE_R := 12.0

var _t := T.new("mind_spares_test")
var _game
var _mod


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	_mod = Harness.module(_game, 3)
	for phase: int in [2, 4]:
		_mod.jump_to_phase(phase)
		var told := await _strikes(phase)
		var row := 0
		var twice := 0
		for landed: bool in told:
			row = row + 1 if landed else 0
			twice += int(row >= 2)
		_t.check("phase %d: a ball that only rolls on is hit again and again" % phase, told.count(true) >= 2, str(told))
		_t.eq("phase %d: and never by two strikes in a row" % phase, twice, 0)
	_game.free()
	quit(_t.verdict())


# Whether each of the next strikes landed, in the order they were marked.
func _strikes(phase: int) -> Array:
	var order := []
	var landed := {}
	var ticks := 0
	while ticks < 60 * Engine.physics_ticks_per_second:
		await physics_frame
		ticks += 1
		var hub: Vector3 = _mod.warden.global_position
		var out: Vector3 = _mod.gloves.facing * BEFORE_R
		var going := Vector3.ZERO
		if phase != 4:
			var turned := ROUND_SPEED / ROUND_R * ticks / Engine.physics_ticks_per_second
			out = Vector3.RIGHT.rotated(Vector3.UP, turned) * ROUND_R
			going = Vector3.UP.cross(out).normalized() * ROUND_SPEED
		_game.player.reset_to(_mod.drop_point(hub.x + out.x, hub.z + out.z, _game.tuning.RADIUS), going)
		if _mod.phase != phase:
			continue
		for attack in _mod.attacks:
			var id: int = attack["hazards"][0].get_instance_id()
			if not landed.has(id):
				order.append(id)
			landed[id] = attack["landed"]
		if order.size() > STRIKES and _mod.attacks.is_empty():
			break
	return order.map(func(id): return landed[id])
