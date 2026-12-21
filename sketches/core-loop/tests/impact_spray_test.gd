extends SceneTree

const T := preload("res://tests/support/t.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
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
		_proc(spray, slots, hz)
		_stripes(spray, hz)
	spray.clear()
	for i in ImpactSpray.POOL + 1:
		spray.fire(Vector3.RIGHT * i, Vector3.FORWARD, 1.0, Color.WHITE, Vector3.ONE)
	_t.check("a pileup reuses the oldest draw", spray.get_children() == slots and slots[0].global_position.x == ImpactSpray.POOL
		and slots.all(func(c): return c.visible and c.multimesh == slots[0].multimesh))
	spray.clear()
	_t.check("stage clear drops every live burst", not spray.is_processing() and slots.all(func(c): return not c.visible)
		and spray.stripe_focus() == Vector4.ZERO)
	spray.free()
	quit(_t.verdict())


func _proc(spray: ImpactSpray, slots: Array, hz: int) -> void:
	spray.clear()
	var frost: Dictionary = ImpactLook.FINISH.frost
	spray.fire(Vector3.LEFT, Vector3.FORWARD, 1.0, Color.WHITE, Vector3.ONE)
	spray.fire(Vector3.UP, Vector3.FORWARD, 0.8, frost.color, Vector3.ONE, frost, true)
	spray.fire(Vector3.RIGHT, Vector3.FORWARD, 1.0, Color.WHITE, Vector3.ONE)
	spray.fire(Vector3.DOWN, Vector3.FORWARD, 0.8, frost.color, Vector3.ONE, frost, true)
	spray.fire(Vector3.DOWN, Vector3.FORWARD, 1.0, Color.WHITE, Vector3.ONE, {"idle_only": true})
	_t.check("a chain cannot evict a heavy impact at %d Hz" % hz, slots[0].global_position == Vector3.LEFT
		and slots[1].get_instance_shader_parameter("form") == ImpactLook.Form.ICE and slots[2].global_position == Vector3.RIGHT)
	for i in ceili(0.22 * hz):
		spray._process(1.0 / hz)
	_t.check("only the instant frost cut retires at %d Hz" % hz, slots[0].visible and not slots[1].visible and slots[2].visible)
	spray.fire(Vector3.BACK, Vector3.FORWARD, 0.8, Color.WHITE, Vector3.ONE, ImpactLook.FINISH.arc, true)
	_t.check("a spark uses the idle slot at %d Hz" % hz, slots[1].visible and slots[1].global_position == Vector3.BACK
		and slots[1].get_instance_shader_parameter("form") == ImpactLook.Form.SPARK)
	spray.clear()
	for i in ImpactSpray.POOL:
		spray.fire(Vector3.ZERO, Vector3.FORWARD, 1.0, Color.WHITE, Vector3.ONE)
	_t.check("steel never inherits the last element at %d Hz" % hz, slots.all(func(c):
		return c.get_instance_shader_parameter("form") == 0 and not c.get_instance_shader_parameter("brief")))



func _stripes(spray: ImpactSpray, hz: int) -> void:
	spray.clear()
	var anchor := Vector3(7.0, 1.4, -4.0)
	spray.fire(anchor, Vector3.RIGHT, 1.2, Color.WHITE, Vector3.ONE)
	var focus := spray.stripe_focus()
	var published = RenderingServer.global_shader_parameter_get(ImpactSpray.STRIPE_GLOBAL)
	_t.check("contact softens only a small patch of stripes at %d Hz" % hz,
		focus.x == anchor.x and focus.y == anchor.z and focus.z > 0.1 and focus.z < 0.25
		and focus.w > 0.4 and focus.w < 0.65 and (published == null or published.is_equal_approx(focus)))
	spray.fire(Vector3.ZERO, Vector3.RIGHT, 0.7, Color.WHITE, Vector3.ONE, ImpactLook.FINISH.arc, true)
	_t.eq("a stray arc cannot move the focus at %d Hz" % hz, spray.stripe_focus(), focus)
	var last := focus.w
	var fades := true
	var elapsed := 0.0
	while elapsed < 0.4 and last > 0.0:
		spray._process(1.0 / hz)
		elapsed += 1.0 / hz
		var strength := spray.stripe_focus().w
		fades = fades and strength <= last
		last = strength
	_t.check("stripes regain full contrast while the chips still fly at %d Hz" % hz,
		fades and spray.is_processing() and absf(elapsed - ImpactSpray.STRIPE_LIFE) < 1.1 / hz
		and spray.stripe_focus() == Vector4.ZERO)
