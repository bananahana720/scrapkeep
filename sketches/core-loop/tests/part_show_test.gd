extends SceneTree
# What answers at the ball when a part is gained (part_show.gd, through SignalWire.listen_part_shown), on a bare bus:
# - It answers at once, unless the part still flies to the ball; then when the part lands.
# - Two parts within one flight are both shown, in the order they were gained.
# - A new run, the end of a run, the next park or the title screen: a part still flying is never shown.
# - A listener that needs the state of the moment the part was gained gets it handed on.
# - A freed listener is dropped without an error, and the others still hear the part.
# Break it to see it red: --plant-no-check calls a freed listener, --plant-keep keeps a flying part over a new run.

const GameEvents := preload("res://src/core/game_events.gd")
const PartShow := preload("res://src/core/part_show.gd")
const T := preload("res://tests/support/t.gd")
const FLIGHT := 0.1


class Ear extends Node:
	var heard: Array = []

	func hear(part_id: String, _source: String) -> void:
		heard.append(part_id)


class Unchecked extends PartShow:
	var calls_to_freed := 0

	func _on_gained(_part_id: String, _source: String) -> void:
		calls_to_freed += int(not shown.is_valid())


class Keeps extends PartShow:
	func _on_run_started(_class_id: String) -> void:
		pass


var _t := T.new("part_show_test")
var _events
var _plant := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		_plant = arg if arg.begins_with("--plant-") else _plant
	_run.call_deferred()


func _run() -> void:
	_bus()
	var ear := _ear()
	_gain("a")
	_t.check("a part without a flight is shown at once", ear.heard == ["a"], str(ear.heard))
	_gain("b", FLIGHT)
	_t.check("a flying part is not shown yet", ear.heard == ["a"], str(ear.heard))
	await _wait()
	_t.check("it is shown when it lands", ear.heard == ["a", "b"], str(ear.heard))

	ear.heard.clear()
	_gain("c", FLIGHT)
	_gain("d")
	_gain("e", FLIGHT * 0.3)
	_t.check("nothing overtakes a flying part", ear.heard.is_empty(), str(ear.heard))
	await _wait()
	_t.check("all three are shown in order", ear.heard == ["c", "d", "e"], str(ear.heard))
	_gain("f")
	_t.check("the next part is shown at once again", ear.heard == ["c", "d", "e", "f"], str(ear.heard))

	for over in [["a new run", func(): _events.run_started.emit("x")], ["the end of the run", func(): _events.run_ended.emit(false)],
			["the next park", func(): _events.stage_entered.emit(2, false)], ["the title screen", func(): _events.flow_changed.emit("title")]]:
		ear.heard.clear()
		_gain("old", FLIGHT)
		over[1].call()
		_gain("new")
		await _wait()
		_t.check("%s: the old part is not shown, the new one is" % over[0], ear.heard == ["new"], str(ear.heard))

	var held := []
	var noted := []
	var note_ear := func(_id: String, _source: String, at_gain: int) -> void: noted.append(at_gain)
	SignalWire.listen_part_shown(_events, note_ear, func() -> int: return held.size())
	_gain("one", FLIGHT)
	held.append("later")
	await _wait()
	_t.check("the note is taken when the part is gained, not when it lands", noted == [0], str(noted))

	_bus()
	var gone := _ear()
	var stays := _ear()
	SignalWire.listen_part_shown(_events, stays.hear)
	gone.free()
	_gain("g")
	var calls := 0
	for one in _events.get_meta("part_shows"):
		calls += one.calls_to_freed if one is Unchecked else 0
	_t.check("a freed listener is dropped, not called", calls == 0 and _events.get_meta("part_shows").size() == 1,
		"%d calls, %d listeners left" % [calls, _events.get_meta("part_shows").size()])
	_t.check("the other listener hears it once", stays.heard == ["g"], str(stays.heard))
	var late := _ear()
	_gain("h", FLIGHT)
	late.free()
	await _wait()
	_t.check("a listener freed during the flight is not called, the other hears it", stays.heard == ["g", "h"], str(stays.heard))
	_events.free()
	stays.free()
	ear.free()
	quit(_t.verdict())


func _bus() -> void:
	if is_instance_valid(_events):
		_events.free()
	_events = GameEvents.new()
	root.add_child(_events)


func _ear() -> Ear:
	var ear := Ear.new()
	root.add_child(ear)
	if _plant == "":
		SignalWire.listen_part_shown(_events, ear.hear)
		return ear
	if not _events.has_meta("part_shows"):
		_events.set_meta("part_shows", [])
	var shows: Array = _events.get_meta("part_shows")
	if _plant == "--plant-no-check":
		shows.append(Unchecked.new(_events, ear.hear))
	else:
		shows.append(Keeps.new(_events, ear.hear))
	return ear


func _gain(part_id: String, flight := 0.0) -> void:
	_events.part_on_its_way_s = flight
	_events.part_gained.emit(part_id, "test")
	_events.part_on_its_way_s = 0.0


func _wait() -> void:
	var left := FLIGHT * 1.5
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()
