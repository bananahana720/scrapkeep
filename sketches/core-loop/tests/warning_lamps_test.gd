extends SceneTree

const Hazard := preload("res://src/boss/hazard.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const WarningLamps := preload("res://src/presentation/warning_lamps.gd")
const T := preload("res://tests/support/t.gd")

# A machine's red lamp (presentation/warning_lamps.gd) is lit from the warning to the hit, whichever
# mark its blow lies under: its own Telegraph, or a Hazard such as the roof a prop crew brings down.
# A crew at work takes no lamp from the machines that come after it.

const WARN := 1.0


class Machine extends Node3D:
	var mark
	var half_height := 1.0

	func telegraph() -> Node3D:
		return mark


class Fall extends Node3D:
	var hazard


# The real crew's way to its mark, without its body.
class Crew extends "res://src/combat/prop_crew.gd":
	func _ready() -> void:
		set_physics_process(false)
		set_process(false)


class FlowStub extends RefCounted:
	var playing := true

	func in_play() -> bool:
		return playing


class CtxStub extends RefCounted:
	var flow := FlowStub.new()


var _t := T.new("warning_lamps_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_one_machine()
	await _behind_a_crew()
	await _flow_gate()
	quit(_t.verdict())


func _own_mark() -> Node3D:
	var mark := Telegraph.new()
	mark.type = Threat.Type.INSTANT
	mark.warn_seconds = WARN
	mark.progress = 0.4
	return mark


func _roof() -> Node3D:
	var roof := Hazard.new()
	roof.type = Threat.Type.INSTANT
	roof.warn_seconds = WARN
	roof.age = WARN * 0.4
	return roof


func _one_machine() -> void:
	var machine := Machine.new()
	_t.check("no mark, no lamp", not WarningLamps.warns(machine))
	var own := _own_mark()
	machine.mark = own
	_t.check("its own mark lights the lamp", WarningLamps.warns(machine))
	own.progress = 1.0
	_t.check("and it goes out at the hit", not WarningLamps.warns(machine))
	var roof := _roof()
	machine.mark = roof
	_t.check("a hazard it brings down lights the lamp too", WarningLamps.warns(machine))
	roof.age = WARN
	_t.check("and it goes out when that lands", not WarningLamps.warns(machine))
	own.free()
	roof.free()
	machine.free()


func _behind_a_crew() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var lamps := WarningLamps.new()
	lamps.setup(null)
	root.add_child(lamps)
	var fall := Fall.new()
	fall.hazard = _roof()
	var crew := Crew.new()
	crew.last_fall = fall
	var second := Machine.new()
	second.mark = _own_mark()
	for machine in [crew, second]:
		machine.add_to_group("enemy")
		root.add_child(machine)
	_t.eq("the crew stands first in the list", get_nodes_in_group("enemy"), [crew, second])
	await _frames()
	_t.eq("a crew at work and the machine after it both have their lamp", [lamps.lit(), lamps.multimesh.visible_instance_count], [2, 2])
	fall.hazard.age = WARN
	await _frames()
	_t.eq("when the roof lands only the crew's goes out", [lamps.lit(), lamps.multimesh.visible_instance_count], [1, 1])
	fall.hazard.free()
	second.mark.free()
	for node in [fall, crew, second, lamps, cam]:
		node.free()


func _flow_gate() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var ctx := CtxStub.new()
	var lamps := WarningLamps.new()
	lamps.setup(ctx)
	root.add_child(lamps)
	var first := Machine.new()
	first.mark = _own_mark()
	first.add_to_group("enemy")
	root.add_child(first)
	await _frames()
	_t.eq("in play lights the machine lamp", [lamps.lit(), lamps.multimesh.visible_instance_count], [1, 1])
	ctx.flow.playing = false
	await _frames()
	_t.eq("leaving play clears lit lamps and visible instances", [lamps.lit(), lamps.multimesh.visible_instance_count], [0, 0])
	var second := Machine.new()
	second.mark = _own_mark()
	second.add_to_group("enemy")
	root.add_child(second)
	await _frames()
	_t.eq("out of play skips enemy scans", [lamps.lit(), lamps.multimesh.visible_instance_count], [0, 0])
	ctx.flow.playing = true
	await _frames()
	_t.eq("returning to play resumes lighting lamps", [lamps.lit(), lamps.multimesh.visible_instance_count], [2, 2])
	first.mark.free()
	second.mark.free()
	for node in [first, second, lamps, cam]:
		node.free()


func _frames() -> void:
	for i in WarningLamps.SCAN_TICKS + 1:
		await physics_frame
	await process_frame
	await process_frame
