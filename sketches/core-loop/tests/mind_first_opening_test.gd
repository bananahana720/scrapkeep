extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# The first time the Mind opens in its second phase nothing strikes into the open way. From the second time on the glove
# does, as in every later phase with a beat.
#
# Evidence limit: the ball is put on its place every tick, on a circle round the clock, and beside the hand once that is
# marked: after a hand that hits the glove holds back anyway. Headless.

const ROUND_R := 25.0
const ROUND_SPEED := 14.0

var _t := T.new("mind_first_opening_test")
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
	_mod.jump_to_phase(2)
	_t.eq("second phase: slaps into its first three openings", await _slaps(3), [0, 1, 1])
	_game.free()
	quit(_t.verdict())


# How many times the glove was marked during each of the next openings.
func _slaps(openings: int) -> Array:
	var out := []
	var seen := {}
	var was_open := false
	var ticks := 0
	while ticks < 60 * Engine.physics_ticks_per_second and (out.size() < openings or was_open):
		await physics_frame
		ticks += 1
		var turned := ROUND_SPEED / ROUND_R * ticks / Engine.physics_ticks_per_second
		var way := Vector3.RIGHT.rotated(Vector3.UP, turned)
		for attack in _mod.attacks:
			if attack["family"] == "lane":
				way = attack["hazards"][0].side()
		var hub: Vector3 = _mod.warden.global_position
		_game.player.reset_to(_mod.drop_point(hub.x + way.x * ROUND_R, hub.z + way.z * ROUND_R, _game.tuning.RADIUS), Vector3.UP.cross(way) * ROUND_SPEED)
		var open: bool = _mod.guard_open()
		if open and not was_open:
			out.append(0)
		was_open = open
		for attack in _mod.attacks:
			var id: int = attack["hazards"][0].get_instance_id()
			if attack["family"] == "plate" and not seen.has(id):
				seen[id] = true
				if not out.is_empty():
					out[-1] += 1
	return out
