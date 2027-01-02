# 2026-10-12, W13 smoke triage: class c re-pin for 5b903a3, bbe53ec, 17429d6.
# counter.gd SHA256 56b1e9fd180b0c5c06ba67013011c12a26d6f6f1989cb6c140620334b06f0cca -> 5e3d17ed123286ed2c22808f3051a76d450e56697828d7277cef3b8f0af7c554; merged pack stagger, rename and shared-recovery changes.
# PLANT --plant-shield-stays -> [the shield comes off the machine]
extends SceneTree

const Game := preload("res://src/game.gd")
const Drill := preload("res://src/combat/drill_crew.gd")
const Motion := preload("res://src/presentation/enemy_motion.gd")
const Prefs := preload("res://src/core/motion_prefs.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const T := preload("res://tests/support/t.gd")
const GLB := "res://assets/models/world_two/enemy_drill_crew.glb"
const BASE_CONSTANTS := {"PLATING": 22.0, "HP": 90.0, "LEAD": 0.8, "BORE_RADIUS": 3.0,
	"BORE_DAMAGE": 11.0, "BORE_SHOVE": 7.0}
var t := T.new("enemy_drill_crew_asset_test")
var game
var fixture: Node3D


class RigClock extends Drill:
	func sample(stage: Phase, seconds: float) -> void:
		phase = stage
		_t = seconds
		recover_left = maxf(0.0, recovery_seconds - seconds) if stage == Phase.ROAM else 0.0
		_pose()


func _initialize() -> void:
	if "--asset-fixture" in OS.get_cmdline_user_args():
		fixture = Node3D.new()
		root.add_child(fixture)
	else:
		game = Game.new()
		game.table = "park"
		game.test_mode = true
		root.add_child(game)
	_run.call_deferred()


func _spawn(at: Vector3):
	if game != null:
		return game.combat.spawn_enemy("drill_crew", at)
	var rig := Drill.new()
	fixture.add_child(rig)
	rig.position = at
	rig.setup(null, null, fixture, Callable(), 1.0, {"kind": "drill_crew"})
	return rig


func _measure(node: Node, vertex_paint := false) -> Dictionary:
	var out := {"tris": 0, "verts": 0, "draws": 0}
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			out.draws += 1
			var arrays := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ix = arrays[Mesh.ARRAY_INDEX]
			out.verts += vs.size()
			out.tris += (ix.size() if ix != null else vs.size()) / 3
			var mat := mi.get_active_material(s) as BaseMaterial3D
			t.check("opaque surface " + str(mi.name), mat != null
				and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a == 1.0
				and (not vertex_paint or mat.vertex_color_use_as_albedo) and not mat.emission_enabled)
			var colors = arrays[Mesh.ARRAY_COLOR]
			t.eq("surface carries vertex colours", colors.size() if colors != null else 0, vs.size())
			for c in (colors if colors != null else []):
				if c.a < 0.999:
					t.check("all vertex colours opaque", false)
					break
	print("asset geometry: %d T / %d V / %d D" % [out.tris, out.verts, out.draws])
	t.check("classes.enemy budget", out.tris > 0 and out.tris <= 10000
		and out.verts <= 19100 and out.draws == 3)
	return out


func _points(mi: MeshInstance3D) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for s in mi.mesh.get_surface_count():
		for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			points.append(mi.transform * v)
	return points


func _bounds(points: Array[Vector3]) -> AABB:
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	return bounds


# Weld normal/colour seams, then measure actual connected shells of the merged body.
func _shells(mesh: Mesh) -> Array:
	var points: Array[Vector3] = []
	var by_pos := {}
	var edges: Array = []
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var ids := PackedInt32Array()
		for v in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			var key := Vector3i(roundi(v.x * 100000), roundi(v.y * 100000), roundi(v.z * 100000))
			if not by_pos.has(key):
				by_pos[key] = points.size()
				points.append(v)
				edges.append({})
			ids.append(by_pos[key])
		var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3):
			for j in 3:
				var a := ids[ix[i + j]]
				var b := ids[ix[i + (j + 1) % 3]]
				edges[a][b] = true
				edges[b][a] = true
	var seen := {}
	var shells := []
	for start in points.size():
		if seen.has(start):
			continue
		var shell: Array[Vector3] = []
		var pending := [start]
		seen[start] = true
		while not pending.is_empty():
			var at: int = pending.pop_back()
			shell.append(points[at])
			for next in edges[at]:
				if not seen.has(next):
					seen[next] = true
					pending.append(next)
		shells.append(shell)
	return shells


func _near_vec(got: Vector3, want: Vector3) -> bool:
	return got.distance_to(want) < 0.0001


func _geometry(scene: Node3D) -> void:
	var body := scene.find_child("DrillCrewBody", true, false) as MeshInstance3D
	var bit := scene.find_child("DrillBit", true, false) as MeshInstance3D
	var plate := scene.find_child("DrillPlate", true, false) as MeshInstance3D
	if not t.check("three named meshes", body != null and bit != null and plate != null):
		return
	for pair in [[body, "fleet_paint"], [bit, "working_tool"], [plate, "part_state"]]:
		t.eq("exported slot " + str(pair[0].name), pair[0].mesh.surface_get_material(0).resource_name, pair[1])
	var sockets := {"DrillHead": Vector3(0, 1.3, 0), "DrillCarriage": Vector3(0, 0.5, 1.3),
		"DrillRails": Vector3(0, 0.3, 1.3), "DrillFeet": Vector3(0, -1.025, 0),
		"bit_axis": Vector3(0, 0.5, 2.4), "bit_tip": Vector3(0, 0.5, 3.6),
		"rail_slide": Vector3(0, 0.5, 1.3), "plate_attach": Vector3(0, 0.6, -1.0)}
	for name in sockets:
		var node := scene.find_child(name, true, false) as Node3D
		t.check("named assembly/socket " + name, node != null and node.position.is_equal_approx(sockets[name]))
	var found_core := false
	var found_head := false
	var found_carriage := false
	var feet := 0
	var rails := 0
	for shell: Array[Vector3] in _shells(body.mesh):
		var bounds := _bounds(shell)
		if _near_vec(bounds.size, Vector3(1.6, 2.2, 1.6)):
			found_core = true
			for point in shell:
				t.check("core inside unchanged collider", Vector2(point.x, point.z).length() <= 0.8001
					and point.y >= -1.1001 and point.y <= 1.1001)
		elif _near_vec(bounds.size, Vector3(0.76, 0.76, 0.76)):
			found_head = _near_vec(bounds.get_center(), Vector3(0, 1.3, 0))
		elif _near_vec(bounds.size, Vector3(1.6, 0.9, 1.6)):
			found_carriage = _near_vec(bounds.get_center(), Vector3(0, 0.5, 1.3))
		elif _near_vec(bounds.size, Vector3(0.25, 0.15, 0.35)):
			feet += 1
			t.near("foot floor height", bounds.position.y, -1.1)
			for point in shell:
				t.check("foot stays inside radial core", Vector2(point.x, point.z).length() <= 0.8001)
		elif _near_vec(bounds.size, Vector3(0.1, 0.1, 1.6)):
			rails += 1
	t.check("measured rounded core, head and carriage", found_core and found_head and found_carriage)
	t.eq("four measured feet", feet, 4)
	t.eq("two measured rails", rails, 2)
	var bit_points := _points(bit)
	var bit_bounds := _bounds(bit_points)
	var radial := 0.0
	for point in bit_points:
		radial = maxf(radial, Vector2(point.x, point.y - 0.5).length())
	t.near("screw radius", radial, 0.45)
	t.near("screw axis length", bit_bounds.size.z, 2.4)
	t.near("screw tip", bit_bounds.end.z, 3.6)
	t.check("screw has helical flight geometry", bit.mesh.get_faces().size() > 600)
	var plate_bounds := _bounds(_points(plate))
	t.check("plate measured envelope and rear position", _near_vec(plate_bounds.size, Vector3(2.2, 1.8, 0.25))
		and _near_vec(plate_bounds.get_center(), Vector3(0, 0.6, -1.0)))


func _baseline() -> void:
	var consts: Dictionary = (Drill as Script).get_script_constant_map()
	for name in BASE_CONSTANTS:
		t.check("base constant " + name, consts.has(name) and is_equal_approx(float(consts[name]), BASE_CONSTANTS[name]))


func _pose(rig, bit: MeshInstance3D) -> void:
	var rest := bit.transform
	var actor: Transform3D = rig.transform
	var clock := 0.6
	rig.phase = rig.Phase.WARN
	rig._t = clock
	rig._pose()
	t.near("half WARN withdrawal", bit.position.z, 2.275)
	t.near("pose leaves WARN clock untouched", rig._t, clock)
	rig._t = rig.warn_seconds
	rig._pose()
	t.near("full WARN withdrawal", bit.position.z, 2.15)
	rig.phase = rig.Phase.LIVE
	rig._t = 0.0
	rig._pose()
	t.near("release frame retains brace", bit.position.z, 2.15)
	rig._t = rig.live_seconds
	rig._pose()
	t.check("resolution returns screw", bit.transform.is_equal_approx(rest))
	rig.phase = rig.Phase.WARN
	rig._t = rig.warn_seconds
	rig._pose()
	rig.on_struck("slam", "", {})
	t.check("slam immediately resets visual", bit.transform.is_equal_approx(rest))
	t.eq("slam retains existing interruption", rig.stopped, 1)
	t.check("pose leaves actor transform untouched", rig.transform.is_equal_approx(actor))


func _stroke() -> void:
	var idle := Motion.headless_idle
	var amount := Motion.motion_scale
	var reduced := Prefs.reduced_motion
	Motion.headless_idle = true
	Motion.motion_scale = 1.0
	Prefs.reduced_motion = false
	var rig := RigClock.new()
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(rig)
	rig.setup(null, null, stage, Callable(), 1.0, {"kind": "drill_crew"})
	var bit := rig.find_child("DrillBit", true, false) as Node3D
	var body := rig.find_child("DrillCrewBody", true, false) as Node3D
	var yokes = rig.find_child("DrillYokes", true, false)
	var feet = rig.find_child("DrillContacts", true, false)
	var foot: Transform3D = feet.pose(0)
	var rest := body.transform
	var first := Basis.IDENTITY
	for rate in [60, 90, 120]:
		var slow := 0.0
		var fast := 0.0
		for tick in range(roundi(rate * rig.warn_seconds) + 1):
			var before := bit.basis
			rig.sample(rig.Phase.WARN, float(tick) / rate)
			var speed := before.get_rotation_quaternion().angle_to(bit.basis.get_rotation_quaternion()) * float(rate)
			if tick == roundi(0.4 * rate):
				slow = speed
			if tick == rate:
				fast = speed
		t.check("two gears at %d Hz" % rate, slow > 5.0 and slow < 8.0 and fast > 23.0)
		t.check("braced before release", body.rotation.x < -0.13 and bit.position.y > 0.75)
		if rate == 60:
			first = bit.basis
		t.check("same loaded screw angle", first.is_equal_approx(bit.basis))
		var loaded := bit.transform
		rig.sample(rig.Phase.LIVE, 0.0)
		t.check("no release pop", bit.transform.is_equal_approx(loaded))
		rig.sample(rig.Phase.LIVE, roundi(0.1 * rate) / float(rate))
		t.check("bit plunges forward", bit.position.z > 2.8 and bit.position.y < 0.0)
		t.check("shoulder kicks back", yokes.pose(0).origin.z < 0.5)
		t.check("treads stay planted", feet.pose(0).is_equal_approx(foot) and foot.origin.y < -1.05)
		rig.sample(rig.Phase.ROAM, 0.1)
		t.check("weight lingers after live", body.rotation.x > 0.12)
		rig.sample(rig.Phase.ROAM, rig.recovery_seconds)
		t.check("chassis settles", body.transform.is_equal_approx(rest))
	Prefs.reduced_motion = true
	rig.sample(rig.Phase.LIVE, 0.1)
	t.check("reduced motion holds chassis", body.transform.is_equal_approx(rest) and yokes.pose(0).origin.z > 0.8)
	stage.free()
	Motion.headless_idle = idle
	Motion.motion_scale = amount
	Prefs.reduced_motion = reduced


# What stands in the parks: the crew machine, with the same collider, and a shield that comes off at the
# first hard blow and takes that blow whole.
func _met_by_the_player() -> void:
	var rig = _spawn(Vector3(0, 30, 0))
	rig.set_physics_process(false)
	if t.check("the machine is the body", rig.machine != null and rig.machine.skin != null):
		_check_collider(rig)
		var other = _spawn(Vector3(5, 30, 0))
		other.set_physics_process(false)
		if not T.plant_active("--plant-shield-stays"):
			rig.on_struck("shot", "", {"full": true})
		t.check("the shield comes off the machine", not _shielded(rig) and _shielded(other))
		_check_plate_hit(rig)
		other.free()
		rig.phase = rig.Phase.WARN
		rig.on_struck("slam", "", {})
		t.eq("a slam breaks the machine's wind-up", rig.stopped, 1)
	rig.free()


func _shielded(rig) -> bool:
	return rig.machine.parts().any(func(part): return part.name == "Part_Shield")


func _check_collider(rig) -> void:
	var shapes: Array = rig.find_children("*", "CollisionShape3D", true, false)
	var capsule := shapes[0].shape as CapsuleShape3D if shapes.size() == 1 else null
	t.check("one unchanged collider capsule", capsule != null and is_equal_approx(capsule.radius, 0.8)
		and is_equal_approx(capsule.height, 2.2) and shapes[0].transform.is_equal_approx(Transform3D.IDENTITY))


func _check_plate_hit(rig) -> void:
	var hp_before: float = rig.hp
	t.near("popped plate absorbs first hit after break", rig.take_damage(15.0), 0.0)
	t.near("hp holds on absorbed plate hit", rig.hp, hp_before)
	t.near("next unplated hit deals full damage", rig.take_damage(15.0), 15.0)
	t.near("take_damage reduces drill crew hp", rig.hp, hp_before - 15.0)


func _run() -> void:
	_baseline()
	if game != null:
		game.ctx.calm = true
	_met_by_the_player()
	# The rig from the GLB still stands behind the "machines off" switch. The rest is about that one.
	MachineBody.enabled = false
	_stroke()
	var packed := load(GLB) as PackedScene
	if not t.check("GLB loads", packed != null):
		quit(t.verdict())
		return
	var scene := packed.instantiate() as Node3D
	var asset := _measure(scene)
	_geometry(scene)
	scene.free()
	var rig = _spawn(Vector3(0, 30, 0))
	rig.set_physics_process(false)
	var body := rig.find_child("DrillCrewBody", true, false) as MeshInstance3D
	var bit := rig.find_child("DrillBit", true, false) as MeshInstance3D
	var plate := rig.find_child("DrillPlate", true, false) as MeshInstance3D
	t.check("GLB replaces capsule fallback", rig._crew == null and body != null and bit != null and plate != null)
	t.eq("runtime equals exported geometry", _measure(rig, true), asset)
	_check_collider(rig)
	if body != null and bit != null and plate != null:
		t.check("model follows reaction pivot", body.get_parent() == rig._visual_parent()
			and bit.get_parent() == body.get_parent() and plate.get_parent() == body.get_parent())
		t.check("named screw and plate drive script", rig._bit == bit and rig._plate == plate)
		_pose(rig, bit)
		var other = _spawn(Vector3(5, 30, 0))
		other.set_physics_process(false)
		t.check("instances share cached mesh", body.mesh == other.find_child("DrillCrewBody", true, false).mesh)
		t.check("instances own flash material", rig._material != other._material
			and body.get_surface_override_material(0) == rig._material)
		rig.flash()
		rig._update_flash(0.0)
		t.check("body flash still registered", rig._material.emission_enabled and not other._material.emission_enabled)
		rig._update_flash(1.0)
		t.check("flash resets vertex paint", not rig._material.emission_enabled and rig._material.albedo_color == Color.WHITE)
		rig.on_struck("shot", "", {"full": true})
		t.check("plate group hides alone", not plate.visible and body.visible and bit.visible)
		t.check("plate state isolated between instances", other._plate.visible)
		_check_plate_hit(rig)
		other.free()
	if game != null:
		game.free()
	else:
		fixture.free()
	quit(t.verdict())
