# smoke: fixed-fps=60
extends SceneTree
# guards: src/ui/screen_busy.gd _name_fight _enemy_fighting _end_named_fights

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

# A named fight lasts as long as its own enemy: of two of a kind, the second's fight outlives the
# first's death, and an enemy that goes without dying takes its fight with it.

const FAR_M := 150.0
const TURN_S := 3.0

var _t := T.new("card_fight_kinds_test")
var _game
var _busy
var _clock := 0.0
var _stood := 0


func _initialize() -> void:
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _settle(seconds: float) -> void:
	var until := _clock + seconds
	while _clock < until:
		await process_frame
		_clock += _game.get_process_delta_time()


# Out of the crowd's range, so that only the named fight can count.
func _stand(kind: String) -> Node3D:
	_stood += 1
	var at: Vector3 = _game.player.shown_position() + Vector3(FAR_M, 2.0, 20.0 * _stood)
	return _game.ctx.spawner.spawn_enemy(kind, at)


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _settle(0.1)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _settle(0.1)
	ClearScreen.now(_game)
	await _settle(1.0)
	_busy = _game.ctx.screen_busy

	var first := _stand("miniboss")
	var second := _stand("miniboss")
	await _settle(0.2)
	first.enter_phase(2)
	second.enter_phase(2)
	_t.check("planted control: two minibosses in phase two are a fight", _busy.fighting(), "fighting %s" % _busy.fighting())
	# A phase turn takes no damage.
	await _settle(TURN_S)
	first.take_damage(1.0e9)
	_t.check("planted control: the first one is dead", first.is_dead(), "dead %s" % first.is_dead())
	await _settle(0.3)
	_t.check("the other's fight still counts", _busy.fighting(), "fighting %s" % _busy.fighting())
	second.take_damage(1.0e9)
	await _settle(0.3)
	_t.check("both dead, the fight is over", not _busy.fighting(), "fighting %s" % _busy.fighting())

	for kind in ["miniboss", "rogue_crane"]:
		var gone := _stand(kind)
		await _settle(0.2)
		gone.enter_phase(2)
		_t.check("planted control: a %s in phase two is a fight" % kind, _busy.fighting(), "fighting %s" % _busy.fighting())
		gone.queue_free()
		await _settle(0.3)
		_t.check("a %s that goes without dying ends its fight" % kind, not _busy.fighting(), "fighting %s" % _busy.fighting())
		_busy.fight_over()
	quit(_t.verdict())
