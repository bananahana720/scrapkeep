extends RefCounted
# One listener for what shows or sounds at the ball when a part is gained (SignalWire.listen_part_shown). A part that
# still flies to the ball (events.part_on_its_way_s) is shown when it lands, and a part gained meanwhile after it.
# `note` is asked when the part is gained and its answer handed on, for a listener that needs the parts of that moment.
# Nothing waits past the end of a run or a park, and a listener that was freed is dropped.

const OVER := ["title", "class_select", "summary", "dead"]

var shown: Callable
var _note: Callable
var _events: Object
var _waiting: Array[Dictionary] = []


func _init(events: Object, listener: Callable, note := Callable()) -> void:
	_events = events
	_note = note
	shown = listener
	events.connect("part_gained", _on_gained)
	var ends := {"run_started": _on_run_started, "run_ended": _on_run_ended, "stage_entered": _on_stage_entered, "flow_changed": _on_flow_changed}
	for fact in ends:
		if events.has_signal(fact):
			events.connect(fact, ends[fact])


func _on_gained(part_id: String, source: String) -> void:
	if not shown.is_valid():
		_leave()
		return
	var wait = _events.get("part_on_its_way_s")
	var flies: bool = wait != null and wait > 0.0
	if not flies and _waiting.is_empty():
		shown.callv(_told(part_id, source))
		return
	var part := {"told": _told(part_id, source), "landed": not flies}
	_waiting.append(part)
	if flies:
		_events.get_tree().create_timer(wait, false).timeout.connect(_land.bind(part))


func _land(part: Dictionary) -> void:
	part.landed = true
	while not _waiting.is_empty() and _waiting[0].landed:
		var next: Dictionary = _waiting.pop_front()
		if shown.is_valid():
			shown.callv(next.told)


func _told(part_id: String, source: String) -> Array:
	return [part_id, source] + ([_note.call()] if _note.is_valid() else [])


func _leave() -> void:
	_waiting.clear()
	_events.disconnect("part_gained", _on_gained)
	var all: Array = _events.get_meta("part_shows")
	all.erase(self)


func _on_run_started(_class_id: String) -> void:
	_waiting.clear()


func _on_run_ended(_won: bool) -> void:
	_waiting.clear()


func _on_stage_entered(_stage: int, _retry: bool) -> void:
	_waiting.clear()


func _on_flow_changed(state: String) -> void:
	if state in OVER:
		_waiting.clear()
