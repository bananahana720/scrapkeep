# 2026-10-12, W13 smoke triage: class c re-pin for 5b903a3, bbe53ec, 17429d6.
# counter.gd SHA256 56b1e9fd180b0c5c06ba67013011c12a26d6f6f1989cb6c140620334b06f0cca -> 5e3d17ed123286ed2c22808f3051a76d450e56697828d7277cef3b8f0af7c554; merged pack stagger, rename and shared-recovery changes.
# PLANT --plant-old-body -> [the machine is the body]
extends SceneTree

const Game := preload("res://src/game.gd")
const Cutter := preload("res://src/combat/line_cutter.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const T := preload("res://tests/support/t.gd")
const GLB := "res://assets/models/world_three/enemy_line_cutter.glb"
const BASE_CONSTS := {"FLIGHT": 1.1, "HP": 38.0, "STING": 4.0, "HEIGHT": 2.2, "SPIN_RATE": 0.9, "RING_RADIUS": 2.6, "RING_REACH": 40.0}

var t := T.new("enemy_line_cutter_asset_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _measure(node: Node) -> Dictionary:
	var totals := {"vertices": 0, "triangles": 0, "draws": 0}
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			totals.vertices += vs.size()
			totals.triangles += ids.size() / 3 if not ids.is_empty() else vs.size() / 3
			totals.draws += 1
			var mat := mi.get_active_material(s) as BaseMaterial3D
			t.check("opaque surface", mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a == 1.0)
			t.check("no persistent glow", mat != null and not mat.emission_enabled)
			t.check("vertex colours", arrays[Mesh.ARRAY_COLOR] != null)
			if arrays[Mesh.ARRAY_COLOR] != null:
				var opaque := true
				for c: Color in arrays[Mesh.ARRAY_COLOR]:
					opaque = opaque and c.a > 0.999
				t.check("opaque vertex colours", opaque)
	print("assembly: %d V / %d T / %d D" % [totals.vertices, totals.triangles, totals.draws])
	t.check("enemy budget", totals.vertices > 0 and totals.vertices <= 19100 and totals.triangles > 0 and totals.triangles <= 10000 and totals.draws == 3)
	return totals


func _source_function(source: String, name: String) -> String:
	var start := source.find("func " + name + "(")
	if start < 0:
		return ""
	var end := source.find("\nfunc ", start + 1)
	return source.substr(start, end - start if end >= 0 else -1).strip_edges()


func _geometry(scene: Node3D) -> void:
	for name in ["CutterCrewBody", "CutterHead", "ThrowArm", "CutterDisc", "DiscRack", "throw_shoulder", "disc_rest", "disc_launch"]:
		t.check("named part " + name, scene.find_child(name, true, false) != null)
	var disc := scene.find_child("CutterDisc", true, false) as MeshInstance3D
	var body := scene.find_child("CutterCrewBody", true, false) as MeshInstance3D
	var arm := scene.find_child("ThrowArm", true, false) as MeshInstance3D
	if disc == null or body == null or arm == null:
		return
	t.check("disc rest socket", disc.position.is_equal_approx(Vector3(0, 2.1, 0)))
	t.check("shoulder pivot", arm.position.is_equal_approx(Vector3(-0.48, 0.7, 0)))
	var radial := 0.0
	var lo := INF
	var hi := -INF
	for v: Vector3 in disc.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		radial = maxf(radial, Vector2(v.x, v.z).length())
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	t.near("disc radius", radial, 0.7)
	t.near("disc thickness", hi - lo, 0.08)
	t.check("horizontal disc axis", disc.basis.is_equal_approx(Basis.IDENTITY))
	var core_radius := 0.0
	lo = INF
	hi = -INF
	var head_top := -INF
	for v: Vector3 in body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		lo = minf(lo, v.y)
		head_top = maxf(head_top, v.y)
		if v.y <= 1.1001:
			core_radius = maxf(core_radius, Vector2(v.x, v.z).length())
			hi = maxf(hi, v.y)
	t.check("core radial bound", core_radius <= 0.8001)
	t.near("core measured diameter", core_radius * 2.0, 1.6)
	t.near("core floor", lo, -1.1)
	t.near("core top", hi, 1.1)
	t.near("crew ear top", head_top, 1.82)
	for node: Node3D in scene.find_children("*", "Node3D", true, false):
		t.check("unit scale " + node.name, node.scale.is_equal_approx(Vector3.ONE))
	for pair in [["CutterHead", Vector3(0, 1.3, 0)], ["DiscRack", Vector3(0, 1.9, 0)],
			["disc_launch", Vector3(0, 2.2, 0)]]:
		var marker := scene.find_child(pair[0], true, false) as Node3D
		t.check("measured socket " + pair[0], marker != null and marker.position.is_equal_approx(pair[1]))


# What stands in the parks: the crew machine, with the same collider as the body it replaced.
func _met_by_the_player() -> void:
	MachineBody.enabled = not T.plant_active("--plant-old-body")
	var world := Node3D.new()
	root.add_child(world)
	var unit := Cutter.new()
	world.add_child(unit)
	unit.setup(null, null, world, Callable(), 1.0, {"kind": "line_cutter"})
	unit.set_physics_process(false)
	var is_machine := t.check("the machine is the body", unit.machine != null)
	if is_machine:
		var hull := (unit.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D).shape as CapsuleShape3D
		@warning_ignore("return_value_discarded")
		t.check("it keeps its collider", hull != null and is_equal_approx(hull.radius, 0.8) and is_equal_approx(hull.height, 2.2))
	world.free()


func _run() -> void:
	_met_by_the_player()
	# The crew from the GLB still stands behind the "machines off" switch. The rest is about that one.
	MachineBody.enabled = false
	var packed := load(GLB) as PackedScene
	t.check("GLB loads", packed != null)
	if packed == null:
		quit(t.verdict())
		return
	var scene := packed.instantiate()
	_measure(scene)
	_geometry(scene)
	scene.free()
	var consts: Dictionary = (Cutter as Script).get_script_constant_map()
	for name in BASE_CONSTS:
		t.check("base constant " + name, consts.has(name) and is_equal_approx(float(consts[name]), BASE_CONSTS[name]))
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	var unit = game.ctx.spawner.spawn_enemy("line_cutter", Vector3(0, 30, 0))
	unit.set_physics_process(false)
	var live := _measure(unit)
	t.check("loaded assembly replaces capsule", unit._crew == null and unit._body != null and unit._throw_arm != null and unit._disc != null)
	var no_capsule := true
	for mi: MeshInstance3D in unit.find_children("*", "MeshInstance3D", true, false):
		no_capsule = no_capsule and not mi.mesh is CapsuleMesh
		t.check("reaction parent", mi.get_parent() == unit.reaction_pivot)
	t.check("no capsule fallback mesh", no_capsule)
	var shapes: Array[Node] = unit.find_children("*", "CollisionShape3D", true, false)
	var cap := (shapes[0] as CollisionShape3D).shape as CapsuleShape3D if shapes.size() == 1 else null
	t.check("original collider", cap != null and is_equal_approx(cap.radius, 0.8) and is_equal_approx(cap.height, 2.2) and (shapes[0] as Node3D).transform.is_equal_approx(Transform3D.IDENTITY))
	t.check("no added collision or lights", unit.find_children("*", "CollisionObject3D", true, false).is_empty() and unit.find_children("*", "Light3D", true, false).is_empty())
	if unit._body != null and unit._throw_arm != null:
		_pose_and_flight(unit)
		_shear_cycle()
		var other = game.ctx.spawner.spawn_enemy("line_cutter", Vector3(5, 30, 0))
		other.set_physics_process(false)
		t.check("cached meshes", other._body != null and other._body.mesh == unit._body.mesh and other._disc.mesh == unit._disc.mesh)
		t.check("independent body flash", other._material != unit._material)
		t.check("body and arm flash registration", unit._body.get_active_material(0) == unit._material and unit._throw_arm.get_active_material(0) == unit._material and unit._disc.get_active_material(0) != unit._material)
		unit.flash()
		unit._update_flash(0.01)
		t.check("body hit flash", unit._material.emission_enabled and not other._material.emission_enabled)
		unit._update_flash(1.0)
		t.check("flash settles", not unit._material.emission_enabled and unit._material.albedo_color.is_equal_approx(Color.WHITE))
		other.free()
	t.check("same imported/live budget", live.draws == 3)
	game.free()
	quit(t.verdict())


class CutterProbe extends Cutter:
	func cycle(checks) -> void:
		var jaws = find_child("Shears", true, false)
		var sparks = find_child("ShearSparks", true, false)
		var tip := Vector3(1.17, 0.96, 0.0)
		for hz in [60, 90, 120]:
			var delta: float = 1.0 / hz
			for duration in [Cutter.PRIMARY_WARN, Cutter.BOOMERANG_WARN]:
				warn_seconds = duration
				phase = Phase.WARN
				_t = 0.0
				_fittings.reset()
				var rest: float = (jaws.pose(0) * tip).x
				for tick in int(duration * hz):
					_t += delta
					_fittings.step(delta, Vector3.ZERO, _fitting_charge(), -1.0, 1.0)
				checks.check("%d Hz jaws spread before launch" % hz, (jaws.pose(0) * tip).x > rest + 0.55 and not sparks.visible)
				_fittings.step(delta, Vector3.ZERO, 0.0, 0.0, 1.0)
				if T.plant_active("--plant-no-snap"):
					_fittings.reset()
				checks.check("%d Hz edges meet in spark" % hz, (jaws.pose(0) * tip).distance_to(jaws.pose(1) * tip) < 0.1 and sparks.visible)
				for tick in range(1, int(hz * 0.2) + 1):
					_fittings.step(delta, Vector3.ZERO, 0.0, tick * delta, 1.0)
				checks.check("%d Hz recoil outlasts flash" % hz, (jaws.pose(0) * tip).x > rest + 0.1 and not sparks.visible)
				_fittings.step(delta, Vector3.ZERO, 0.0, 0.0, 0.0)
				checks.check("reduced motion skips burst", not sparks.visible)
		_fittings.reset()
		warn_seconds = Cutter.PRIMARY_WARN
		phase = Phase.ROAM
		_t = 0.0


func _shear_cycle() -> void:
	var probe := CutterProbe.new()
	var fixture := Node3D.new()
	root.add_child(fixture)
	fixture.add_child(probe)
	probe.setup(null, null, fixture, Callable(), 1.0, {"kind": "line_cutter"})
	probe.set_physics_process(false)
	probe.cycle(t)
	fixture.free()


func _pose_and_flight(unit) -> void:
	unit._warn(Vector3.FORWARD * 12.0)
	var ring = unit.telegraph()
	t.check("committed ring", ring != null)
	if ring == null:
		return
	var half_pose := Transform3D.IDENTITY
	for clock in [0.0, 0.3, 0.6]:
		unit._t = clock
		unit._pose()
		var cock: float = clock / unit.warn_seconds
		t.near("clock-driven arm", unit._throw_arm.rotation.x, -0.52 * cock)
		t.near("clock-driven lean", unit._body.rotation.x, 0.08 * cock)
		t.near("ring remains open", unit._warn_progress(), 0.0)
		t.near("pose does not advance clock", unit._t, clock)
		t.check("held disc follows rack", not unit._disc.top_level and unit._disc.position.is_equal_approx(unit._throw_arm.transform * Vector3(0.48, 1.4, 0)))
		if clock == 0.3:
			half_pose = unit._throw_arm.transform
	unit._t = 0.3
	unit._pose()
	t.check("pose is repeatable", half_pose.is_equal_approx(unit._throw_arm.transform))
	unit._end()
	unit._pose()
	t.check("interrupt restores disc and arm", not unit._disc.top_level and unit._disc.position.is_equal_approx(Vector3(0, 2.1, 0)) and unit._throw_arm.basis.is_equal_approx(Basis.IDENTITY))
	unit._warn(Vector3.FORWARD * 12.0)
	ring = unit.telegraph()
	unit.phase = unit.Phase.LIVE
	unit._go_live()
	unit._t = 0.55
	unit._live(0.0)
	var expected: Vector3 = unit.Threat.flight_point(unit._launch, unit._target, unit._bump, 0.5)
	t.check("script-owned flight", unit._disc.top_level and unit._disc.global_position.is_equal_approx(expected))
	var flight: Transform3D = unit._disc.global_transform
	unit._pose()
	t.check("pose leaves flying disc alone", unit._disc.global_transform.is_equal_approx(flight))
	unit._end()
	unit._pose()
	t.check("return restores rest", not unit._disc.top_level and unit._disc.position.is_equal_approx(Vector3(0, 2.1, 0)) and unit._disc.basis.is_equal_approx(Basis.IDENTITY))
