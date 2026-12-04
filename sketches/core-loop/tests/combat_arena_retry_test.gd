extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

var _game
var _combat
var _source := Intent.Scripted.new()
var _failures := 0
var _step := 0
var _specials := 0
var _before_retry := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(check: String, ok: bool, detail: String) -> void:
	print("[%s] %s -> %s" % [check, detail, "PASS" if ok else "FAIL"])
	if not ok:
		_failures += 1


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	match _step:
		0:
			_combat = _game.ctx.spawner
			_game.ctx.calm = true
			_game.player.source = _source
			_game.events.special_used.connect(func(_id: String, _at: Vector3): _specials += 1)
			_game.flow.press_start()
			_game.flow.choose_class(1)
			_game.run.set_max_hp(99999.0)
			_game.flow.enter_boss(Vector3.ZERO)
		1:
			_source.press["special_pressed"] = true
		3:
			_before_retry = _specials
			_report("arena_special", _before_retry == 1 and _game.flow.in_arena,
				"overdrive in the arena: %d special, in_arena %s" % [_before_retry, _game.flow.in_arena])
			var picked: String = _game.player.abilities.select("line")
			_game.flow.retry_stage()
			_report("retry_pick_home", picked == "" and _game.player.abilities.selected == "weapon",
				"picked slot 3 (%s), after the retry %s is selected" % ["took" if picked == "" else picked, _game.player.abilities.selected])
		4:
			_source.press["special_pressed"] = true
		6:
			_report("retry_ready", _specials == _before_retry + 1,
				"F on the first tick after the arena retry: %d special(s) fired (cooldown would block it)" % (_specials - _before_retry))
			return _finish()
	_step += 1
	return false


func _finish() -> bool:
	var ok := _failures == 0
	print("combat_arena_retry_test: %s" % ("PASS" if ok else "FAIL"))
	_game.free()
	quit(0 if ok else 1)
	return true
