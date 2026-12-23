extends SceneTree
## Starts a normal run and puts the ball on the Dam's canyon lip, rolling at the powerhouse, so a
## player can drive the pipes straight away. Backspace goes back to the lip.
## Run it through `npm run drive:pipes`, which keeps it away from real saves.

const Game := preload("res://src/game.gd")
const AppShell := preload("res://src/core/app_shell.gd")

const LIP_Z := 215.0
const LIP_SPEED := 14.0
## A frame or two after the stage starts, so its own entrance has placed the ball first.
const SETTLE_FRAMES := 20

var _game
var _lane := 135.0
var _settled := 0
var _placed := false
var _back_down := false


func _initialize() -> void:
	_lane = float(AppShell.flag_value("--lane=", str(_lane), true))
	_game = Game.new()
	root.add_child(_game)


func _process(_delta: float) -> bool:
	var flow = _game.flow
	if flow == null:
		return false
	if not _placed:
		match flow.state:
			flow.TITLE:
				flow.press_start()
			flow.CLASS_SELECT:
				flow.choose_class(0)
			flow.STAGE:
				_settled += 1
				if _settled >= SETTLE_FRAMES and _game.world != null and _game.world.pipe_works != null:
					_to_lip()
					_placed = true
	var back := Input.is_physical_key_pressed(KEY_BACKSPACE)
	if back and not _back_down and _placed and flow.state == flow.STAGE:
		_to_lip()
	_back_down = back
	return false


func _to_lip() -> void:
	_game.world.rebuild_pipe_works()
	var ground: float = _game.ctx.terrain.height(_lane, LIP_Z)
	var ahead: float = _game.ctx.terrain.height(_lane, LIP_Z + 4.0)
	var along := Vector3(0.0, ahead - ground, 4.0).normalized()
	_game.player.reset_to(Vector3(_lane, ground + 1.15, LIP_Z), along * LIP_SPEED)
	_game.camera.snap(Vector3.BACK)
