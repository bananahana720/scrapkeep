# smoke: timeout=240s fixed-fps=90
# slow: a horde has to come, and everything a park makes ready before it
extends "res://tools/park_meshes.gd"
# guards: src/presentation/bake_warm.gd src/presentation/first_meshes.gd tools/park_meshes.gd tools/first_meshes.gd assets/generated/park_meshes_park_pit.tres
# A horde must draw nothing that no list holds, or the picture waits for the graphics driver in the middle of a fight.
# A look is missing: godot --headless --fixed-fps 90 --path . --script res://tools/park_meshes.gd -- --seconds=40
# Planted: bake_warm.gd without its `_ask_list(_map_of(stage + 1))` -> FAIL on "the park before asks for it".

const T := preload("res://tests/support/t.gd")
const STAGE := 3
const HORDE_S := 8.0

var _t := T.new("park_meshes_test")
var _asked := false


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "untyped_declaration")
func _run() -> void:
	await _start()
	var known := Meshes.new()
	_know(known, load(Meshes.OUT))
	for row: Dictionary in _game.ctx.stages.DEFS:
		var path := FirstMeshes.of_park(String(row.map))
		_t.check("park %d has its list" % int(row.stage), ResourceLoader.exists(path))
		if int(row.stage) <= STAGE:
			_know(known, load(path))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var warm = _game.get_node("BakeWarm")
	var step := "meshes:" + FirstMeshes.of_park(String(_game.ctx.stages.of(STAGE + 1).map))
	var watch := func() -> void: _asked = _asked or step in warm.extra_queue_tags()
	process_frame.connect(watch)
	await _play(STAGE, 0.0)
	process_frame.disconnect(watch)
	_t.check("the park before asks for it", _asked)
	_looks = Meshes.new()
	_looks.skip(known.kinds())
	await _hordes(HORDE_S)
	var missed := _looks.file.materials.map(func(paint: Material) -> String: return Meshes.Materials.kind_of(paint).left(120).c_escape())
	_t.eq("a horde of park %d draws only what the lists hold. Run tools/park_meshes.gd" % STAGE, missed, [])
	_looks = null
	_game.free()
	quit(_t.verdict())
