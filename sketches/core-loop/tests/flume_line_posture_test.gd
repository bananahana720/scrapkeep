# smoke: solo timeout=300s
# PLANT --plant-stiff-flap -> [the flap at -30 lies down under a ball at 30 m/s]
# PLANT --plant-hiding-stays -> [straight after the pump, a park whose Warden hides nothing shows its beacon]
# guards: src/presentation/flume_pump.gd _detail
extends SceneTree

# The pump's line, horns and outlet, played by every pilot. The outlet turns a slow ball back, and a fast one knocks the
# flap flat and rolls on over it with nearly all its speed. `--plant-stiff-flap` puts in leaves that stay up.
# `--plant-hiding-stays` leaves the pump's hiding of the beacon on for the Warden of a later park.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Pump := preload("res://src/combat/warden_flume.gd")
const CaissonFight := preload("res://src/combat/caisson_fight.gd")
const Warden := preload("res://src/combat/warden.gd")
const LOD_DISTANCE_M := 60.0
const View := preload("res://src/presentation/flume_pump.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("flume_line_posture_test")
var game
var writes := 0


class StiffGate extends "res://src/combat/flume_gate.gd":
	func _press(_index: int, _ball: Vector3, _motion: Vector3, _dt: float) -> void:
		pass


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
	var readiness: MeshInstance3D = game.flow.beacon.ring_line()
	game.flow.beacon.show_progress(0.5)
	await _beside_the_ring()
	t.check("the drum owns the floor even after a charge update", game.flow.engaged() and not readiness.is_visible_in_tree())
	await _enter()
	w = game.flow.warden
	prior = w.mount_driver
	t.check("no second ring round the eye", not w.has_node("WardenRing"))
	t.eq("three tracks", w.chunk_count(), 3)
	t.eq("one hook", prior.plate_targets(w), [{"at": w.global_position, "what": "latch"}])
	t.check("the handle is there to hook", w.harpoon_anchor)
	t.check("the pump stands in the beacon's place", not game.flow.beacon.visible)
	for i in 60:
		game.ctx.spawner.strike(w, "bolt", 100.0)
	t.check("shooting a closed lid cannot pay", w.posture() == 0.0 and w.chunks_left() == 3)
	await _level_look(w)
	await _framing(w)
	await _pump_view(w)
	await _slow_pass(w)
	await _outlet(prior)
	prior.swing.lift = 0.5
	game.run.damage(1000000.0, "warden")
	await physics_frame
	game.flow.retry_stage()
	await _frames(4)
	w = game.flow.warden
	t.check("death opens the outlet", not is_instance_valid(prior.gate))
	t.check("death resets the line", w.mount_driver != prior and w.mount_driver.swing.lift == 0.0 and not w.mount_driver.swing.hooked)
	w.mount_driver.swing.lift = 0.6
	game.flow.enter_stage(3, Vector3.ZERO, false)
	await _frames(3)
	t.eq("its beacon shows exactly when its own Warden does not hide it", game.flow.beacon.visible, not game.flow.warden.has_meta("hides_beacon"))
	game.flow.enter_stage(4, Vector3.ZERO, false)
	await _beside_the_ring()
	t.check("a later park has its readiness ring", readiness.is_visible_in_tree())
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(3)
	t.check("no pump on the Dam", not game.flow.warden.mount_driver is Pump)
	await _enter()
	t.check("back at the pump the beacon is hidden again", not game.flow.beacon.visible)
	if T.plant_active("--plant-hiding-stays"):
		node_added.connect(_keep_hiding)
	# Every park's Warden hides the beacon by itself, so the Sinkhole's is told not to.
	CaissonFight.hides_beacon = false
	game.flow.enter_stage(4, Vector3.ZERO, false)
	await _frames(3)
	CaissonFight.reset_for_tests()
	t.check("straight after the pump, a park whose Warden hides nothing shows its beacon", is_instance_valid(game.flow.warden) and game.flow.beacon.visible)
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


func _keep_hiding(node: Node) -> void:
	if node is Warden:
		node.set_meta("hides_beacon", true)
		node_added.disconnect(_keep_hiding)


func _framing(w) -> void:
	var rig = game.camera
	var eye: Vector3 = w.mount_driver.pressure.origin + Vector3.UP * 3.6
	game.player.reset_to(eye + Vector3(-27, -2.55, 0))
	rig.snap(Vector3.RIGHT, 0.0)
	await _frames(roundi(0.65 * Engine.physics_ticks_per_second))
	var cam: Camera3D = rig.cam
	var ball: Vector3 = game.player.shown_position()
	var pod := cam.unproject_position(ball)
	var radius := pod.distance_to(cam.unproject_position(ball + cam.global_basis.x))
	t.check("the eye clears the shell at bank range", pod.y - cam.unproject_position(eye).y > radius * 1.5)
	t.check("the lift leaves the shot level", rig.aim_forward().dot(Vector3.RIGHT) > 0.9999)
	game.player.reset_to(eye + Vector3(-15, -2.55, 0))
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
	t.near("the vent starts above the column", cap.global_position.y - origin.y, 21.85 * Pump.SIZE, 0.01)
	t.near("west pipe breaks at its flange", pipe.global_position.distance_to(origin + Vector3(-3, 5, 0) * Pump.SIZE), 0.0)
	t.eq("four banks of ten lamps", view.find_children("Lens", "MeshInstance3D", true, false).size(), 40)
	t.check("shut pump has a bright pressure band", heat.is_visible_in_tree() and heat.material_override.emission_enabled)
	t.near("pin meets the rope", ring.global_position.distance_to(w.anchor_point(w.global_position)), 0.0)
	t.check("the machine stands where the floor's middle is", Vector2(origin.x, origin.z) == Vector2(230, 480))
	t.near("ring starts five metres up", ring.global_position.y - origin.y, 5.0)
	var radial := ring.global_position - origin
	radial.y = 0.0
	t.near("ring clears the bell", radial.length(), 9.2)
	t.near("open face points out", radial.normalized().dot(ring.global_basis.z.normalized()), 1.0)
	driver.swing.help_left = 1.0
	view.pose(w, driver)
	t.near("offer puts the ring on the pin", ring.global_position.distance_to(driver.grip_point()), 0.0)
	t.near("offer reaches out", ring.global_position.distance_to(origin + Vector3.UP * 3.5), 11.5)
	var glass := view.find_child("CoreGlass", true, false) as MeshInstance3D
	t.check("no dark core behind a bell the camera looks through", not glass.is_visible_in_tree())
	var camera: Camera3D = game.camera.cam
	var bell := view.find_child("Bell", true, false) as MeshInstance3D
	var metal := bell.get_active_material(0) as BaseMaterial3D
	t.check("bell has no specular flare", metal.specular_mode == BaseMaterial3D.SPECULAR_DISABLED)
	var before := camera.global_position
	var detail := ring.mesh
	# The arrows are built on the first turn, and have to be there before the camera leaves.
	var turn: float = driver.swing.turn
	driver.swing.turn = 1.0
	view.pose(w, driver)
	var way := view.find_child("WayRound", true, false) as MeshInstance3D
	camera.global_position = origin + Vector3.LEFT * 70.0
	view.pose(w, driver)
	var low := ring.mesh
	var rim := way.get_active_material(0) as BaseMaterial3D
	var cream := way.get_active_material(1) as BaseMaterial3D
	var _arrows := t.check("far arrows keep their dark rim and glowing cream", way.is_visible_in_tree() and rim != cream and rim.albedo_texture == null and cream.albedo_texture == null and cream.emission_enabled)
	var _far := t.check("far bell keeps its sheet of plates", (bell.get_active_material(0) as BaseMaterial3D).albedo_texture != null)
	t.check("far ring has fewer triangles", low.get_faces().size() < detail.get_faces().size())
	t.near("offer survives the swap", ring.global_position.distance_to(driver.grip_point()), 0.0)
	camera.global_position = origin + Vector3.LEFT * LOD_DISTANCE_M
	view.pose(w, driver)
	t.eq("far ring stays put on the boundary", ring.mesh, low)
	camera.global_position = origin + Vector3.LEFT * 55.0
	view.pose(w, driver)
	t.eq("near ring comes back", ring.mesh, detail)
	var _near := t.check("near bell keeps its sheet of plates", (bell.get_active_material(0) as BaseMaterial3D).albedo_texture != null)
	camera.global_position = before
	driver.swing.turn = turn
	driver.swing.help_left = 0.0


# Nobody has to tilt the view: from the drum's floor the hook means the handle at any distance a throw starts from.
func _level_look(w) -> void:
	var p = game.player
	var origin: Vector3 = w.mount_driver.pressure.origin
	var out := Vector3.FORWARD.rotated(Vector3.UP, 0.6)
	p.reset_to(origin + out * 30.0 + Vector3.UP * 1.05)
	# The arm turns to the ball first.
	await _frames(Engine.physics_ticks_per_second)
	for far: float in [11.0, 12.0, 17.0, 23.0, 30.0]:
		for aside: float in [-10.0, 0.0, 10.0]:
			p.reset_to(origin + out * far + Vector3.UP * 1.05)
			game.camera.snap((-out).rotated(Vector3.UP, deg_to_rad(aside)))
			await _frames(12)
			t.check("%d m out, looking %d deg aside, the hook takes the handle" % [far, aside], p.kit.aim.get("body") == w)
			var foot: Vector3 = w.get_meta("hook_body_from", Vector3.ZERO) - origin
			t.near("the floor below the handle, on the ball's side", foot.distance_to(out * 9.2 + Vector3.UP * 0.2), 0.0, 0.3)


func _pump_view(w) -> void:
	var view := View.new()
	w.add_child(view)
	view.build(w)
	_machine(view, w)
	var heat := view.find_child("HeatRing", true, false) as MeshInstance3D
	var driver = w.mount_driver
	var booms = driver.booms
	var caps := view.find_children("Cap", "MeshInstance3D", true, false)
	var throats := view.find_children("Throat", "MeshInstance3D", true, false)
	t.check("three horns with their caps shut", caps.size() == 3 and throats.size() == 3 and caps.all(func(c: Node3D) -> bool: return is_zero_approx(c.rotation.z)))
	driver.swing.lift = 0.99
	driver.clock += 0.5
	view.pose(w, driver)
	var wound: float = caps[booms.live].rotation.z
	t.check("winding lifts one cap part of the way", wound < -1.0 and wound > -1.4)
	t.eq("only that one", caps.filter(func(c: Node3D) -> bool: return not is_zero_approx(c.rotation.z)).size(), 1)
	t.near("the horn stands where the ball is judged", throats[booms.live].global_position.distance_to(driver.core_point()), 0.0, 0.01)
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	driver.clock += 0.4
	view.pose(w, driver)
	t.check("the open cap stands clear of the mouth", caps[booms.live].rotation.z < -PI * 0.6)
	var mouth: Vector3 = -throats[booms.live].global_basis.x.normalized()
	t.check("the mouth looks into the drum", mouth.dot(driver.pressure.origin - driver.core_point()) > 0.0)
	w.posture_model().step(9.0)
	driver.swing.lift = 0.0
	driver.clock += 1.0
	view.pose(w, driver)
	t.check("the cap falls shut when time runs out", is_zero_approx(caps[booms.live].rotation.z))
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
	view.break_span(3, w.world_root, booms.live)
	await _frames(roundi(Engine.physics_ticks_per_second * 0.45))
	t.check("spent column stays dark", not heat.visible)
	t.check("the spent core shows under the flying bell", (view.find_child("CoreGlass", true, false) as Node3D).get_parent_node_3d().is_visible_in_tree())
	var cut := AudioServer.get_bus_effect_count(0) == mix + 1
	if cut:
		var effect := AudioServer.get_bus_effect(0, mix) as AudioEffectAmplify
		cut = effect != null and effect.volume_db <= -60.0
	t.check("the bell falls in silence", cut)
	await _frames(roundi(Engine.physics_ticks_per_second * 0.5))
	t.eq("mix restored for the river", AudioServer.get_bus_effect_count(0), mix)
	view.free()


# The flaps in the outlet hold a ball that runs at them, wherever it strikes. A fast one that comes straight at them knocks
# them flat and rolls out with nearly all its speed.
func _outlet(driver) -> void:
	var p = game.player
	var centre: Vector3 = driver.pressure.origin
	if T.plant_active("--plant-stiff-flap"):
		var stiff := StiffGate.new()
		driver.gate.get_parent().add_child(stiff)
		stiff.global_position = driver.gate.global_position
		driver.gate.tear()
		driver.gate = stiff
	for speed: float in [15.0, 30.0]:
		for z: float in [-30.0, -13.75, 3.25]:
			p.reset_to(centre + Vector3(-20, 1.05, 12))
			for tick in Engine.physics_ticks_per_second * 5:
				await physics_frame
				if driver.gate.shut():
					break
			t.check("the outlet shuts behind the ball", driver.gate.shut())
			p.reset_to(centre + Vector3(14, 1.05, z), Vector3.RIGHT * speed)
			var out := -INF
			var came := 0.0
			var least := INF
			for tick in Engine.physics_ticks_per_second * 2:
				await physics_frame
				out = maxf(out, p.shown_position().x - centre.x)
				var pace: float = p.planar_velocity().length()
				if out < driver.Gate.HINGE - 3.0:
					came = pace
				elif out < driver.Gate.HINGE + driver.Gate.LENGTH + 1.0:
					least = minf(least, pace)
			if speed < driver.Gate.KNOCK + 2.0:
				t.check("the flap at %.0f holds a ball at %.0f m/s" % [z, speed], out < driver.Gate.HINGE + driver.Gate.LENGTH and out > 30.0, "%.1f m" % out)
			else:
				t.check("the flap at %.0f lies down under a ball at %.0f m/s" % [z, speed], out > driver.Gate.HINGE + driver.Gate.LENGTH and least >= came * 0.85, "%.1f m, came with %.1f m/s, least %.1f" % [out, came, least])
	p.reset_to(centre + Vector3(-20, 1.05, 12))


# The slowest ball that can wind a cap open still goes in when it rolls through the mouth.
func _slow_pass(w) -> void:
	var driver = w.mount_driver
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	var out: Vector3 = (driver.booms.mouth() * Vector3(1, 0, 1)).normalized()
	game.player.reset_to(driver.pressure.origin + out * 16.0 + Vector3.UP * 1.05, out * 9.5)
	var slowest := INF
	for tick in Engine.physics_ticks_per_second * 2:
		await physics_frame
		if w.chunks_left() < 3:
			break
		slowest = minf(slowest, game.player.planar_velocity().length())
	t.eq("a slow ball through the open mouth takes a chunk", w.chunks_left(), 2)
	t.check("and it was slow", slowest < 10.0, "%.1f m/s" % slowest)


func _swing(id: String, speed: float) -> void:
	var p = game.player
	var w = game.flow.warden
	var driver = w.mount_driver
	var centre: Vector3 = driver.pressure.origin
	p.reset_to(centre + Vector3(-27, 1.05, 0), Vector3.BACK * speed)
	game.camera.snap(Vector3.RIGHT)
	await physics_frame
	t.eq("pilot equipped", p.class_def.id, id)
	p.grapple_to(driver.grip_point(), Vector3.LEFT, w)
	p.source.hold = {"harpoon_held": true}
	for tick in Engine.physics_ticks_per_second * 7:
		await physics_frame
		if driver.swing.ready() and driver.booms.nearness() > 0.6:
			break
	t.check("%s the horn comes onto the line" % id, driver.booms.nearness() > 0.6, "%.2f rad ahead" % driver.booms.ahead())
	t.check("%s tight turn at %.0f" % [id, speed], driver.swing.ready(), "%.3f" % driver.swing.lift)
	p.source.hold = {}
	p.source.press = {"harpoon_released": true}
	await _frames(3)
	t.check(id + " release opens the core", w.staggered() and p.planar_velocity().length() > 8.0)
	# Hands off the wheel: the ball's own way leads into the mouth.
	var full: float = w.hp
	for tick in roundi(Engine.physics_ticks_per_second * 1.6):
		await physics_frame
		if w.chunks_left() < 3:
			break
	t.eq(id + " letting go carries the ball into the mouth", w.chunks_left(), 2)
	t.near(id + " it takes a whole chunk", w.hp, full * 2.0 / 3.0, 0.1)
	t.check(id + " no handle to hook while it swings away", not w.harpoon_anchor and not w.has_meta("hook_body_from"))
	t.eq(id + " one horn is gone", driver.booms.standing.count(true), 2)
	p.reset_to(centre + Vector3(-27, 1.05, 0))
	w.posture_model().step(9.0)
	await physics_frame
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	for i in 8:
		game.ctx.spawner.strike(w, "bolt", 10000.0)
	t.check(id + " no volley takes a whole chunk", w.chunks_left() == 2 and w.chunk_cracked())
	t.near(id + " half a chunk comes off", w.hp, full * 0.5, 0.1)
	w.posture_model().step(9.0)
	await physics_frame
	w.apply_posture_hit({"gain": 100.0, "lift": true})
	game.ctx.spawner.strike(w, "bolt", 110.0)
	t.eq(id + " second opening completes the chunk", w.chunks_left(), 1)
	t.near(id + " two halves total one chunk", w.hp, full / 3.0, 0.1)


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
		# The fifth blow opens the cap and tears the horn off.
		for pass_index in 5:
			var booms = w.mount_driver.booms
			var out: Vector3 = (booms.mouth() * Vector3(1, 0, 1)).normalized()
			var from: Vector3 = centre + out * 35.0
			p.reset_to(Vector3(from.x, game.ctx.terrain.height(from.x, from.z) + 1.02, from.z), -out * 22.0)
			await physics_frame
			writes = 0
			for tick in Engine.physics_ticks_per_second * 2:
				await physics_frame
				if not game.flow.sealed or (p.shown_position() - centre).dot(out) < 12.0:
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
