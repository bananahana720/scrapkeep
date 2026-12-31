extends SceneTree

const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const Holds := preload("res://src/combat/holds.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# Holds' binding line and bracket must not tie with any threat_grammar draw layer
# (they once shared LIVE_PRIORITY, 41, and sorted arbitrarily), and a hostile P1 line
# reads on top: at or above the hot line layer.

const STEADY_PICTURES := 60

var _failures := 0


# Square metres of the triangles of a mesh.
func _covered(view: MeshInstance3D) -> float:
	var arrays := (view.mesh as ImmediateMesh).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var sum := 0.0
	for i in range(0, points.size(), 3):
		sum += (points[i + 1] - points[i]).cross(points[i + 2] - points[i]).length() * 0.5
	return sum


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _initialize() -> void:
	# Every int constant named *PRIORITY on the threat grammar, found by reflection so a
	# new layer is covered without editing this test.
	var used := {}
	var script: Script = load("res://src/combat/threat_grammar.gd")
	var constants: Dictionary = script.get_script_constant_map()
	for key in constants:
		if String(key).ends_with("PRIORITY"):
			used[key] = int(constants[key])
	_check("found layers", used.has("PRIORITY") and used.has("LIVE_PRIORITY") and used.has("LINE_UNDER_PRIORITY") and used.has("LINE_PRIORITY"),
		"threat priorities %s" % [used])
	var mine: int = Holds.DRAW_PRIORITY
	var ties := used.keys().filter(func(k): return used[k] == mine)
	_check("no tie", ties.is_empty(), "holds draws at %d; ties with %s" % [mine, ties])
	_check("on top", mine > Threat.LINE_PRIORITY, "holds %d above the hot P1 line layer %d" % [mine, Threat.LINE_PRIORITY])
	var holds := Holds.new()
	var ctx := _Ctx.new()
	ctx.events = GameEvents.new()
	holds.setup(ctx)
	var actual := []
	for line in holds.get_children():
		actual.append(line.material_override.render_priority)
	_check("materials use it", actual == [mine, mine], "line and bracket materials draw at %s" % [actual])
	root.add_child(holds)
	holds.player = _Ball.new()
	holds.immune_left = 1.0
	holds._process(0.0)
	var bracket := holds.get_child(1) as MeshInstance3D
	var centre := bracket.mesh.get_aabb().get_center()
	_check("free of holds: the bracket is on the ball", bracket.visible and centre.distance_to(_Ball.AT) < 1.0, "bracket at %s, ball at %s" % [centre, _Ball.AT])
	# A line one pixel thin is lost at speed: each arc is a band with a rim, and it stands without a flicker.
	holds.immune_left = Holds.TENACITY_IMMUNE
	var shown := 0
	for i in STEADY_PICTURES:
		holds._physics_process(1.0 / Engine.physics_ticks_per_second)
		holds._process(0.0)
		shown += int(bracket.visible)
	var first: float = _covered(bracket)
	holds.immune_left = 0.1
	holds._process(0.0)
	_check("free of holds: the bracket is steady", shown == STEADY_PICTURES, "drawn in %d of %d pictures" % [shown, STEADY_PICTURES])
	_check("free of holds: the arcs are bands", first > 0.8, "%.2f square metres of band" % first)
	_check("free of holds: they shorten as the time runs out", _covered(bracket) < first * 0.5, "%.2f square metres at the end" % _covered(bracket))
	var holder := Node3D.new()
	root.add_child(holder)
	BakeWarm.warm_wave_shaders(holder)
	var ready := false
	var band_ready := false
	for view in holder.get_children():
		if view is MeshInstance3D and view.mesh is ImmediateMesh and view.mesh.get_surface_count() > 0:
			var mat := view.material_override as StandardMaterial3D
			if mat and mat.no_depth_test and mat.render_priority == mine and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				if mat.vertex_color_use_as_albedo:
					band_ready = true
				else:
					ready = true
	_check("binding lines warm with the encounter", ready, "visible line mesh with the live material settings")
	_check("the bracket warms with the encounter", band_ready, "band mesh with the live material settings")
	holder.free()
	holds.free()
	ctx.events.free()
	print("holds_priority_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)


class _Ctx:
	extends RefCounted
	var player = null
	var events = null


class _Ball:
	const AT := Vector3(300, 5, 40)

	func shown_position() -> Vector3:
		return AT
