extends SceneTree

const Accretion := preload("res://src/build/accretion.gd")
const Events := preload("res://src/core/game_events.gd")
const Game := preload("res://src/game.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const Motion := preload("res://src/core/motion_prefs.gd")
const PanelFx := preload("res://src/presentation/panel_fx.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const T := preload("res://tests/support/t.gd")

var checks := T.new("accretion_jackpot_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for heft in [1, 2]:
		checks.check("the lattice grows at heft %d" % (heft + 1),
			Accretion.shell_scale(heft + 1, true) > Accretion.shell_scale(heft, true))
	var guard := Guard.on
	var reduced := Motion.reduced_motion
	await _check_ribbon()
	var events := Events.new()
	var fx := PanelFx.new()
	root.add_child(fx)
	fx.setup({"events": events, "run": null}, null)
	fx.get_node("InductionVanes").set_process(false)
	Guard.on = true
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _check_pickup(events, fx)
	Engine.physics_ticks_per_second = rate
	Guard.on = guard
	Motion.reduced_motion = reduced
	fx.free()
	events.free()
	quit(checks.verdict())


func _check_ribbon() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	Guard.on = false
	Motion.reduced_motion = false
	game.presentation.vfx.add_ring("probe", Color.WHITE)
	var view = game.player.juice_node().get_node("SynergyRing")
	var ribbon := view.get_active_material(0) as ShaderMaterial
	checks.check("the ribbon starts at discovery opacity",
		ribbon != null and is_equal_approx(ribbon.get_shader_parameter("opacity"), Vfx.RING_ALPHA))
	if ribbon != null:
		for frame in ceili((Vfx.RING_READ + Vfx.RING_SETTLE + 0.2) * Engine.physics_ticks_per_second):
			await physics_frame
		checks.check("the arcs travel and settle faint",
			not is_zero_approx(ribbon.get_shader_parameter("travel"))
			and is_equal_approx(ribbon.get_shader_parameter("opacity"), Vfx.RING_ALPHA * Vfx.RING_REST))
		Motion.reduced_motion = true
		Guard.on = true
		for frame in ceili(0.15 * Engine.physics_ticks_per_second):
			await physics_frame
		checks.check("comfort settings stop the arcs and dim the ribbon",
			is_zero_approx(ribbon.get_shader_parameter("travel"))
			and is_equal_approx(ribbon.get_shader_parameter("opacity"), Guard.info(Vfx.RING_ALPHA * Vfx.RING_REST)))
	game.queue_free()
	await process_frame
	await process_frame


func _check_pickup(events: Events, fx: PanelFx) -> void:
	var at := Vector3(30, 5, -12)
	for calm in [false, true]:
		Motion.reduced_motion = calm
		events.panel_gained.emit("probe", 1, at, false)
		checks.check("ordinary pickups have no shower", _shower(fx).is_empty())
		events.panel_gained.emit("probe", 2, at, true)
		var pieces := _shower(fx)
		checks.check("jackpot has a visible shower", not pieces.is_empty())
		checks.check("the pickup uses nearby, guarded geometry", pieces.all(func(piece):
			var mat: StandardMaterial3D = piece.get_active_material(0)
			return piece.mesh is ArrayMesh and piece.global_position.distance_to(at) < 6.0 \
				and mat.emission_enabled and mat.emission_energy_multiplier <= Guard.emit(2.0)))
		var start: Vector3 = pieces[0].global_position if not pieces.is_empty() else at
		for frame in Engine.physics_ticks_per_second:
			await physics_frame
			if frame == Engine.physics_ticks_per_second / 5 and not pieces.is_empty():
				checks.eq("only full motion scatters the shards", pieces[0].global_position.is_equal_approx(start), calm)
		checks.check("the shower releases its meshes", pieces.all(func(piece): return not is_instance_valid(piece)))


func _shower(fx: Node) -> Array:
	return fx.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.is_visible_in_tree())
