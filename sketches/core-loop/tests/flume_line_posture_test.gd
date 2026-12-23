# smoke: solo timeout=240s
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Pump := preload("res://src/combat/warden_flume.gd")
const LOD_DISTANCE_M := 60.0
const View := preload("res://src/presentation/flume_pump.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("flume_line_posture_test")
var game
var writes := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame


# Near enough to see the ring's line, for longer than it takes to fade.
func _beside_the_ring() -> void:
	var ring = game.flow.beacon
	var at: Vector3 = game.world.terrain.drop_point(ring.global_position.x, ring.global_position.z - ring.radius - 40.0, 1.0)
	for i in 6:
		game.player.reset_to(at)
		await _frames(8)


func _enter() -> void:
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(4)
	var w = game.flow.warden
	game.ctx.spawner.strike(w, "ram", 400.0)
	await physics_frame
	t.check("fresh mounted pump", w.mount_driver is Pump and w.chunks_left() == 3 and w.mount_driver.swing.lift == 0.0)


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await _frames(3)
	await _enter()
	var w = game.flow.warden
	var prior = w.mount_driver
	var readiness := game.flow.beacon.get_node("ReadinessRing") as MeshInstance3D
	game.flow.beacon.show_progress(0.5)
	await _beside_the_ring()
	t.check("the drum owns the floor even after a charge update", game.flow.engaged() and not readiness.visible)
	await _enter()
	w = game.flow.warden
	prior = w.mount_driver
	t.check("no second ring round the eye", not w.has_node("WardenRing"))
	t.eq("three tracks", w.chunk_count(), 3)
	t.eq("one hook", prior.plate_targets(w), [{"at": w.global_position, "what": "latch"}])
	for i in 60:
		game.ctx.spawner.strike(w, "bolt", 100.0)
	t.check("shooting a closed lid cannot pay", w.posture() == 0.0 and w.chunks_left() == 3)
	await _framing(w)
	await _pump_view(w)
	prior.swing.lift = 0.5
	game.run.damage(1000000.0, "warden")
	await physics_frame
	game.flow.retry_stage()
	await _frames(4)
	w = game.flow.warden
	t.check("death resets the line", w.mount_driver != prior and w.mount_driver.swing.lift == 0.0 and not w.mount_driver.swing.hooked)
	w.mount_driver.swing.lift = 0.6
	game.flow.enter_stage(3, Vector3.ZERO, false)
	await _beside_the_ring()
	t.check("the next park has its readiness ring", readiness.visible)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(3)
	t.check("no pump on the Dam", not game.flow.warden.mount_driver is Pump)
	var all := ClassDef.all()
	t.eq("pilot roster", all.size(), 7)
	for i in all.size():
		var pilot = all[i]
		game.run.begin(pilot)
		game.events.run_started.emit(pilot.id)
		await _enter()
		await _swing(pilot.id, [14.0, 20.0, 27.0][i % 3])
		# Calm setup omits the surge site and the trestle it owns.
		game.ctx.calm = false
		await _enter()
		game.ctx.calm = true
		await _bank(pilot.id)
	game.free()
	await _frames(4)
	quit(t.verdict())


func _framing(w) -> void:
	var rig = game.camera
	var eye: Vector3 = w.mount_driver.core_point()
	game.player.reset_to(eye + Vector3(-27, -1.35, 0))
	rig.snap(Vector3.RIGHT, 0.0)
	await _frames(roundi(0.65 * Engine.physics_ticks_per_second))
	var cam: Camera3D = rig.cam
	var ball: Vector3 = game.player.shown_position()
	var pod := cam.unproject_position(ball)
	var radius := pod.distance_to(cam.unproject_position(ball + cam.global_basis.x))
	t.check("the eye clears the shell at bank range", pod.y - cam.unproject_position(eye).y > radius * 1.5)
	t.check("the lift leaves the shot level", rig.aim_forward().dot(Vector3.RIGHT) > 0.9999)
	game.player.reset_to(eye + Vector3(-15, -1.35, 0))
	rig.snap(Vector3.RIGHT, 0.38)
	await _frames(roundi(0.65 * Engine.physics_ticks_per_second))
	ball = game.player.shown_position()
	pod = cam.unproject_position(ball)
	radius = pod.distance_to(cam.unproject_position(ball + cam.global_basis.x))
	t.check("looking up the line keeps the eye beside the shell", absf(pod.x - cam.unproject_position(eye).x) > radius * 1.5)
	t.near("the sight still points up the line", rig.aim_forward().y, sin(0.38), 0.001)


func _machine(view: View, w) -> void:
	var driver = w.mount_driver
	var ring := view.find_child("Handle", true, false) as MeshInstance3D
	var heat := view.find_child("HeatRing", true, false) as MeshInstance3D
	var cap := view.find_child("WhistleCap", true, false) as MeshInstance3D
	var pipe := view.find_child("OutletLong", true, false) as MeshInstance3D
	var origin: Vector3 = driver.pressure.origin
	t.near("the vent starts above the column", cap.global_position.y - origin.y, 21.85)
	t.near("west pipe breaks at its flange", pipe.global_position.distance_to(origin + Vector3(-3, 5, 0)), 0.0)
	t.eq("four banks of ten lamps", view.find_children("Lens", "MeshInstance3D", true, false).size(), 40)
	t.check("shut pump has a bright pressure band", heat.is_visible_in_tree() and heat.material_override.emission_enabled)
	t.near("pin meets the rope", ring.global_position.distance_to(w.anchor_point(w.global_position)), 0.0)
	t.near("ring starts six metres up", ring.global_position.y - origin.y, 6.0)
	var radial := ring.global_position - origin
	radial.y = 0.0
	t.near("ring clears the bell", radial.length(), 5.4)
	t.near("open face points out", radial.normalized().dot(ring.global_basis.z), 1.0)
	driver.swing.help_left = 1.0
	view.pose(w, driver)
	t.near("offer puts the ring on the pin", ring.global_position.distance_to(driver.grip_point()), 0.0)
	t.near("offer extends to seven metres", ring.global_position.distance_to(origin + Vector3.UP * 3.5), 7.0)
	var camera: Camera3D = game.camera.cam
	var bell := view.find_child("Bell", true, false) as MeshInstance3D
	var metal := bell.get_active_material(0) as BaseMaterial3D
	t.check("bell has no specular flare", metal.specular_mode == BaseMaterial3D.SPECULAR_DISABLED)
	var before := camera.global_position
	var detail := ring.mesh
	camera.global_position = origin + Vector3.LEFT * 70.0
	view.pose(w, driver)
	var low := ring.mesh
	t.check("far ring has fewer triangles", low.get_faces().size() < detail.get_faces().size())
	t.near("offer survives the swap", ring.global_position.distance_to(driver.grip_point()), 0.0)
	camera.global_position = origin + Vector3.LEFT * LOD_DISTANCE_M
	view.pose(w, driver)
	t.eq("far ring stays put on the boundary", ring.mesh, low)
	camera.global_position = origin + Vector3.LEFT * 55.0
	view.pose(w, driver)
	t.eq("near ring comes back", ring.mesh, detail)
	camera.global_position = before
	driver.swing.help_left = 0.0


func _pump_view(w) -> void:
	var view := View.new()
	w.add_child(view)
	view.build(w)
	_machine(view, w)
	var heat := view.find_child("HeatRing", true, false) as MeshInstance3D
	var glass := view.find_child("CoreGlass", true, false) as MeshInstance3D
	var driver = w.mount_driver
	driver.swing.lift = 0.99
	driver.clock += 0.5
	view.pose(w, driver)
	t.check("raised bell still has a dark gate", view.get_node("Shutters").visible and not view.get_node("Glass").visible and not view.get_node("Pool").visible)
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	driver.clock += 0.15
	view.pose(w, driver)
	t.check("open glass has no red edge", glass.is_visible_in_tree() and not heat.visible)
	t.check("only a live eye lights the floor", not view.get_node("Shutters").visible and view.get_node("Glass").visible and view.get_node("Pool").visible)
	w.posture_model().step(9.0)
	driver.clock += 0.15
	view.pose(w, driver)
	t.check("band returns when the glass goes dark", heat.is_visible_in_tree() and not glass.is_visible_in_tree())
	t.check("glass goes dark when time runs out", view.get_node("Shutters").visible and not view.get_node("Glass").visible and not view.get_node("Pool").visible)
	var pressure = driver.pressure
	pressure.change(game.world.activities.pump_loop(pressure.origin))
	pressure.step_surge(2.0, Vector3.ZERO, Vector3.ZERO)
	view.pose(w, driver)
	var pool := view.get_node("Flood/Basin") as MeshInstance3D
	var bore := view.find_child("Bore", true, false) as MeshInstance3D
	t.near("water at contact height", pool.global_position.y - pressure.origin.y, pressure.WATER_TOP)
	t.near("lip at contact height", bore.material_override.get_shader_parameter("top"), pressure.WATER_TOP)
	pressure.change(null)
	var mix := AudioServer.get_bus_effect_count(0)
	view.break_span(3, w.world_root)
	await _frames(roundi(Engine.physics_ticks_per_second * 0.45))
	t.check("spent column stays dark", not heat.visible)
	var cut := AudioServer.get_bus_effect_count(0) == mix + 1
	if cut:
		var effect := AudioServer.get_bus_effect(0, mix) as AudioEffectAmplify
		cut = effect != null and effect.volume_db <= -60.0
	t.check("the bell falls in silence", cut)
	await _frames(roundi(Engine.physics_ticks_per_second * 0.5))
	t.eq("mix restored for the river", AudioServer.get_bus_effect_count(0), mix)
	view.free()


func _swing(id: String, speed: float) -> void:
	var p = game.player
	var w = game.flow.warden
	var driver = w.mount_driver
	var centre: Vector3 = driver.pressure.origin
	p.reset_to(centre + Vector3(-32, 1.05, 0), Vector3.BACK * speed)
	game.camera.snap(Vector3.RIGHT)
	await physics_frame
	t.eq("pilot equipped", p.class_def.id, id)
	p.grapple_to(driver.grip_point(), Vector3.LEFT, w)
	p.source.hold = {"harpoon_held": true}
	for tick in Engine.physics_ticks_per_second * 4:
		await physics_frame
		if driver.swing.ready():
			break
	t.check("%s tight turn at %.0f" % [id, speed], driver.swing.ready(), "%.3f" % driver.swing.lift)
	p.source.hold = {}
	p.source.press = {"harpoon_released": true}
	await _frames(3)
	t.check(id + " release opens the core", w.staggered() and p.planar_velocity().length() > 8.0)
	var full: float = w.hp
	for i in 8:
		game.ctx.spawner.strike(w, "bolt", 10000.0)
	t.check(id + " no volley takes a whole chunk", w.chunks_left() == 3 and w.chunk_cracked())
	t.near(id + " half a chunk comes off", w.hp, full * 5.0 / 6.0, 0.1)
	p.reset_to(centre + Vector3(-32, 1.05, 0))
	w.posture_model().step(8.1)
	await physics_frame
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	game.ctx.spawner.strike(w, "bolt", 110.0)
	t.eq(id + " second opening completes the chunk", w.chunks_left(), 2)
	t.near(id + " two halves total one chunk", w.hp, full * 2.0 / 3.0, 0.1)


func _bank(id: String) -> void:
	var w = game.flow.warden
	var centre: Vector3 = w.mount_driver.pressure.origin
	var p = game.player
	p.source.hold = {}
	writes = 0
	if not p.body().velocity_setting.is_connected(_write):
		p.body().velocity_setting.connect(_write)
	var course = game.world.activities.site("surge_run").course
	t.eq("reserved trestles", course.model.held_standing(), 3)
	for phase in 3:
		for pass_index in 3:
			p.reset_to(centre + Vector3(-27, 1.02, 0), Vector3.RIGHT * 22.0)
			await physics_frame
			writes = 0
			for tick in Engine.physics_ticks_per_second * 2:
				await physics_frame
				if not game.flow.sealed or p.shown_position().x >= centre.x + 3.0:
					break
			t.eq(id + " ram never sets velocity", writes, 0)
			if not game.flow.sealed:
				break
		await _frames(2)
		t.eq("%s lost span %d" % [id, phase + 1], course.model.held_standing(), 2 - phase)
		if game.flow.sealed:
			t.eq("%s bank pass %d" % [id, phase + 1], w.chunks_left(), 2 - phase)
		else:
			t.eq("last span on the last break", phase, 2)
			break
	t.check(id + " wins without a line", not game.flow.sealed and not p.kit.hooked)


func _write() -> void:
	writes += 1
