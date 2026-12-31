extends SceneTree
# guards: src/combat/enemy.gd flash _apply_knock absorbs_hit

# A rolling ball rams a machine. When the machine feels it, it lights up. While it changes over and feels nothing,
# it stays as dark as it was.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const RUN_UP := 12.0
const SPEED := 30.0

var _t := T.new("futile_ram_test")
var _game
var _rams := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 30:
		await physics_frame
	var start: Vector3 = _game.player.shown_position()
	var feels := await _rammed(start, false)
	_t.check("a machine that feels the ram lights up and loses health", feels.rams > 0 and feels.light > 0.0 and feels.lost > 0.0, str(feels))
	var numb := await _rammed(start, true)
	_t.check("the ball reaches the machine that changes over", numb.rams > 0 and numb.lost == 0.0, str(numb))
	_t.eq("and it does not light up", numb.light, 0.0)
	quit(_t.verdict())


func _rammed(start: Vector3, turns: bool) -> Dictionary:
	var enemy = _game.ctx.spawner.spawn_enemy("miniboss", start + Vector3.FORWARD * RUN_UP)
	# It holds still, and what lights it up stays to be seen.
	enemy.set_physics_process(false)
	enemy.plating = 0.0
	if turns:
		enemy.enter_phase(2)
	await physics_frame
	var health: float = enemy.hp
	var ram := func(body: Node3D, kind: String, _force: float) -> void: _rams += int(body == enemy and kind == "ram")
	_game.player.struck.connect(ram)
	_rams = 0
	_game.player.reset_to(start, Vector3.FORWARD * SPEED)
	var light := 0.0
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		light = maxf(light, enemy.flash_amount())
	_game.player.struck.disconnect(ram)
	var out := {"rams": _rams, "light": light, "lost": health - enemy.hp}
	enemy.queue_free()
	await physics_frame
	return out
