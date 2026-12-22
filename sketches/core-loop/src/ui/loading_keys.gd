extends Node

# While something loads, only the keys the screen shows count. Every other press is swallowed,
# also one made while the picture stood still that arrives when the load is already over.
# A screen that waits adds itself once: waits() says whether it is waiting now, and answer(event)
# gets each press meanwhile and acts on the ones it shows.

const LIVELY_USEC := 100000

var _screens: Array[Dictionary] = []
var _catching_up := false
var _last_frame := 0


func _ready() -> void:
	name = "LoadingKeys"
	process_mode = Node.PROCESS_MODE_ALWAYS


func add(waits: Callable, answer := Callable()) -> void:
	_screens.append({"waits": waits, "answer": answer})


func waiting() -> bool:
	return _screens.any(func(screen: Dictionary) -> bool: return screen.waits.call())


func _process(_delta: float) -> void:
	step(Time.get_ticks_usec())


# A press from a frozen frame is delivered at the start of the next one. So the keys come back
# only after a frame that was short.
func step(now: int) -> void:
	var lively := now - _last_frame < LIVELY_USEC
	_last_frame = now
	if waiting():
		_catching_up = true
		# The last node hears a press first.
		if get_index() < get_parent().get_child_count() - 1:
			get_parent().move_child(self, -1)
	elif lively:
		_catching_up = false


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) or not event.is_pressed():
		return
	var asking := _screens.filter(func(screen: Dictionary) -> bool: return screen.waits.call())
	if asking.is_empty() and not _catching_up:
		return
	get_viewport().set_input_as_handled()
	for screen in asking:
		if screen.answer.is_valid():
			screen.answer.call(event)
