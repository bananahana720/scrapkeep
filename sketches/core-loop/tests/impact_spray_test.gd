extends SceneTree

const T := preload("res://tests/support/t.gd")
const ImpactSpray := preload("res://src/presentation/impact_spray.gd")
const FxBudget := preload("res://src/presentation/fx_budget.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

var _t := T.new("impact_spray_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var spray := ImpactSpray.new()
	root.add_child(spray)
	var slots := spray.get_children()
	_t.eq("one draw per prebuilt spray", slots.size(), FxBudget.ceiling("impact_spray"))
	_t.check("starts cold", not spray.is_processing() and slots.all(func(c): return not c.visible))
	_t.check("reused slots cannot interpolate between enemies", slots.all(func(c): return not c.is_physics_interpolated()))
	_t.check("warning lines draw over the burst", slots.all(func(c): return c.material_override.render_priority < Threat.LINE_UNDER_PRIORITY))
	for hz in [60, 90, 120]:
		var dt := 1.0 / float(hz)
		spray.clear()
		spray.fire(Vector3.ONE, Vector3.RIGHT + Vector3.UP, 1.4, Color.WHITE, Vector3.ONE)
		var first := slots[0] as MultiMeshInstance3D
		_t.check("spray leaves the contact at %d Hz" % hz, first.visible and first.global_position == Vector3.ONE
			and (-first.global_basis.z).is_equal_approx(Vector3.RIGHT) and spray.is_processing())
		for i in floori(ImpactSpray.LIFE * hz):
			spray._process(dt)
		_t.check("chips outlast the flash at %d Hz" % hz, first.visible)
		spray._process(dt)
		_t.check("returns idle at %d Hz" % hz, not first.visible and not spray.is_processing())
		spray.fire(Vector3.ZERO, Vector3.UP, 1.4, Color.WHITE, Vector3(0.4, 0.6, 0.5))
		for i in ceili(ImpactSpray.LIFE * hz * 0.5):
			spray._process(dt)
		_t.check("shorter when a warning is live at %d Hz" % hz, not spray.is_processing() and slots[1].global_basis.is_finite())
	spray.clear()
	for i in ImpactSpray.POOL + 1:
		spray.fire(Vector3.RIGHT * i, Vector3.FORWARD, 1.0, Color.WHITE, Vector3.ONE)
	_t.check("a pileup reuses the oldest draw", spray.get_children() == slots and slots[0].global_position.x == ImpactSpray.POOL
		and slots.all(func(c): return c.visible and c.multimesh == slots[0].multimesh))
	spray.clear()
	_t.check("stage clear drops every live burst", not spray.is_processing() and slots.all(func(c): return not c.visible))
	spray.free()
	quit(_t.verdict())
