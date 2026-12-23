extends Node

# Everybody quiet, for a scene: from the moment it starts no line of anybody goes up, and what
# was waiting is let go, not kept for later. Whatever a fight says itself (events.boss_spoke,
# a flourish row) does not ask here. A scene that reports itself through events.quiet_scene
# needs no call.

# The quiet has just started.
signal began

# How long the quiet goes on after a scene says it is over.
const AFTER_SCENE_S := 4.0

var _left := 0.0
var _scene := false


func setup(events) -> void:
	name = "Hush"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# A death in mid-scene must not leave anybody dumb, so every new start ends it.
	events.run_started.connect(func(_class_id: String): end())
	events.run_ended.connect(func(_won: bool): end())
	events.stage_entered.connect(func(_stage: int, _retry: bool): end())
	events.stage_content_cleared.connect(func(_reason: String): end())
	if events.has_signal("quiet_scene"):
		events.connect("quiet_scene", _on_quiet_scene)


# From now, for `seconds`. Asked again, the later end holds.
func hush(seconds: float) -> void:
	var was := hushed()
	_left = maxf(_left, seconds)
	if not was and hushed():
		began.emit()


func hushed() -> bool:
	return _scene or _left > 0.0


func end() -> void:
	_scene = false
	_left = 0.0


func _on_quiet_scene(on: bool) -> void:
	if not on:
		_scene = false
		hush(AFTER_SCENE_S)
		return
	var was := hushed()
	_scene = true
	if not was:
		began.emit()


func step(delta: float) -> void:
	_left = maxf(0.0, _left - delta)


func _physics_process(delta: float) -> void:
	step(delta)
