extends Node

# One key starts one thing. After it, every other press is swallowed until the next screen really stands,
# so nothing opens over a loading screen. Releases pass, or a key would seem held for ever.

# A press this soon after the screen stands was still meant for the one before.
const SETTLE_S := 0.25
# A screen that never comes must not take the keys for good.
const LONGEST_S := 30.0

var _stands := Callable()
var _left := 0.0
var _settle := 0.0


func _init() -> void:
	name = "KeyGate"
	process_mode = Node.PROCESS_MODE_ALWAYS


# `stands` answers whether the next screen is there.
func hold_until(stands: Callable) -> void:
	_stands = stands
	_left = LONGEST_S
	_settle = SETTLE_S
	hear_first(self)


func holding() -> bool:
	if _stands.is_valid() and (_left <= 0.0 or _stands.call()):
		_stands = Callable()
	return _stands.is_valid()


# The last child of the game hears a key before all the others.
static func hear_first(node: Node) -> void:
	var parent := node.get_parent()
	if parent != null and node.get_index() != parent.get_child_count() - 1:
		parent.move_child(node, -1)


func _process(delta: float) -> void:
	step(delta / maxf(Engine.time_scale, 0.01))


func step(delta: float) -> void:
	if holding():
		_left -= delta
		hear_first(self)
	else:
		_settle = maxf(0.0, _settle - delta)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) or not event.is_pressed():
		return
	if holding() or _settle > 0.0:
		get_viewport().set_input_as_handled()
