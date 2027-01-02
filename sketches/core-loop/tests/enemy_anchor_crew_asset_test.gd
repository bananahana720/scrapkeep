# 2026-10-12, W13 smoke triage: class c re-pin for 5b903a3, bbe53ec, 17429d6.
# counter.gd SHA256 56b1e9fd180b0c5c06ba67013011c12a26d6f6f1989cb6c140620334b06f0cca -> 5e3d17ed123286ed2c22808f3051a76d450e56697828d7277cef3b8f0af7c554; merged pack stagger, rename and shared-recovery changes.
# PLANT --plant-old-body -> [the machine is the body]
extends SceneTree

const Anchor := preload("res://src/combat/anchor_crew.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const T := preload("res://tests/support/t.gd")
const GLB := "res://assets/models/world_three/enemy_anchor_crew.glb"
const BASE_CONSTANTS := {"LANE_LENGTH": 18.0, "LANE_WIDTH": 2.4, "POST_HEIGHT": 1.2, "HP": 60.0}
const SOCKETS := {
	"reel_axis": Vector3(0, 0.9, -1.3), "post_base": Vector3(0, 0, -1.3),
	"post_top": Vector3(0, 2.4, -1.3), "catch_endpoint": Vector3(0, 1.2, 0),
	"AnchorHead": Vector3(0, 1.3, 0), "WinchPost": Vector3(0, 1.2, -1.3),
	"WinchClutch": Vector3(0.45, 0.9, -1.3), "HostileHook": Vector3(0, 1.2, 0.6),
}

var t := T.new("enemy_anchor_crew_asset_test")
var fixture: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _spawn():
	var actor := Anchor.new()
	fixture.add_child(actor)
	actor.setup(null, null, fixture, Callable(), 1.0, {"kind": "anchor_crew"})
	actor.set_physics_process(false)
	return actor


func _material(mi: MeshInstance3D, surface: int) -> Material:
	var mat: Material = mi.get_surface_override_material(surface)
	if mat == null:
		mat = mi.material_override
	return mat if mat != null else mi.mesh.surface_get_material(surface)


func _measure(node: Node) -> Dictionary:
	var tris := 0
	var verts := 0
	var draws := 0
	var opaque := true
	var emission := false
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			draws += 1
			var arrays := mi.mesh.surface_get_arrays(surface)
			var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices = arrays[Mesh.ARRAY_INDEX]
			verts += positions.size()
			tris += (indices.size() if indices != null else positions.size()) / 3
			var mat := _material(mi, surface)
			if mat is BaseMaterial3D:
				var bmat := mat as BaseMaterial3D
				opaque = opaque and bmat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and bmat.albedo_color.a == 1.0
				emission = emission or bmat.emission_enabled
			elif mat is ShaderMaterial:
				var smat := mat as ShaderMaterial
				var albedo_p = smat.get_shader_parameter("base_albedo")
				var albedo_a := float(albedo_p.a) if albedo_p is Color else 1.0
				var shader_code := smat.shader.code if smat.shader != null else ""
				opaque = opaque and smat.shader != null and not ("ALPHA =" in shader_code) and albedo_a == 1.0
				var emit_e = mi.get_instance_shader_parameter("inst_emit_energy")
				emission = emission or (emit_e != null and float(emit_e) > 0.001)
			else:
				opaque = false
			if arrays[Mesh.ARRAY_COLOR] != null:
				for color in arrays[Mesh.ARRAY_COLOR] as PackedColorArray:
					opaque = opaque and color.a == 1.0
	print("%s: %d T / %d V / %d surfaces" % [node.name, tris, verts, draws])
	t.check("budget " + str(node.name), tris > 0 and tris <= 10000 and verts > 0 and verts <= 19100 and draws == 3)
	t.check("opaque and unlit " + str(node.name), opaque and not emission)
	return {"tris": tris, "verts": verts, "draws": draws}


func _bone_points(mi: MeshInstance3D, rig: Skeleton3D, names: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var wanted := []
	for name in names:
		wanted.append(rig.find_bone(name))
	for surface in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(surface)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		for i in vs.size():
			for j in 4:
				if weights[i * 4 + j] > 0.99:
					var bind := bones[i * 4 + j]
					var bone := mi.skin.get_bind_bone(bind)
					if bone < 0:
						bone = rig.find_bone(mi.skin.get_bind_name(bind))
					if bone in wanted:
						out.append(rig.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bind) * vs[i])
	return out


func _bounds(points: PackedVector3Array) -> AABB:
	var bounds := AABB(points[0], Vector3.ZERO) if not points.is_empty() else AABB()
	for p in points:
		bounds = bounds.expand(p)
	return bounds


func _geometry(actor) -> void:
	var rig: Skeleton3D = actor._windup_rig
	var body := actor.find_child("AnchorCrewBody", true, false) as MeshInstance3D
	var reel := actor.find_child("DeckReel", true, false) as MeshInstance3D
	var tools := actor.find_child("AnchorWorkingTools", true, false) as MeshInstance3D
	for name in SOCKETS:
		var bone := rig.find_bone(name)
		t.check("named part/socket " + name, bone >= 0)
		if bone >= 0:
			t.check("rest socket " + name, rig.get_bone_global_rest(bone).origin.distance_to(SOCKETS[name]) < 0.001)
	var core := _bone_points(body, rig, ["CrewBrace", "AnchorFeet"])
	var radius := 0.0
	var bottom := INF
	var top := -INF
	for p in core:
		radius = maxf(radius, Vector2(p.x, p.z).length())
		bottom = minf(bottom, p.y)
		top = maxf(top, p.y)
	t.check("measured rounded core", radius <= 0.8001 and absf(radius - 0.8) < 0.001 and absf(bottom + 1.1) < 0.001 and absf(top - 1.1) < 0.001,
		"radius %.4f, y %.4f..%.4f" % [radius, bottom, top])
	var reel_points := PackedVector3Array()
	for p in reel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
		reel_points.append(reel.transform * p)
	var bounds := _bounds(reel_points)
	t.check("side-facing reel diameter/depth", bounds.size.distance_to(Vector3(0.9, 1.1, 1.1)) < 0.001 and reel.position.is_equal_approx(SOCKETS.reel_axis), str(bounds))
	var post := _bounds(_bone_points(body, rig, ["WinchPost"]))
	t.check("post measured 0.3 x 2.4 x 0.3", post.size.distance_to(Vector3(0.3, 2.4, 0.3)) < 0.001 and absf(post.position.y) < 0.001, str(post))
	var hook := _bounds(_bone_points(tools, rig, ["HostileHook"]))
	t.check("short hook measured", hook.size.distance_to(Vector3(0.20, 0.30, 0.12)) < 0.001, str(hook))
	var clutch := _bone_points(tools, rig, ["WinchClutch"])
	var clutch_radius := 0.0
	for p in clutch:
		clutch_radius = maxf(clutch_radius, Vector2(p.y - 0.9, p.z + 1.3).length())
	t.check("clutch diameter 0.3 and axial depth 0.1", absf(clutch_radius - 0.15) < 0.001 and absf(_bounds(clutch).size.x - 0.1) < 0.001)
	for mi in [body, tools]:
		t.check("skinned mesh registered " + str(mi.name), mi.skin != null and mi.get_node(mi.skeleton) == rig)
	for mi in [body, reel, tools, rig]:
		t.check("reaction parent " + str(mi.name), mi.get_parent() == actor.reaction_pivot)


func _pose(actor) -> void:
	var rig: Skeleton3D = actor._windup_rig
	var tools := actor.find_child("AnchorWorkingTools", true, false) as MeshInstance3D
	var body := actor.find_child("AnchorCrewBody", true, false) as MeshInstance3D
	var hook := rig.find_bone("HostileHook")
	var brace := rig.find_bone("CrewBrace")
	var feet_before := _bone_points(body, rig, ["AnchorFeet"])
	var hook_before := _bounds(_bone_points(tools, rig, ["HostileHook"]))
	actor.phase = actor.Phase.WARN
	actor._t = actor.warn_seconds * 0.5
	actor._pose()
	t.check("WARN reads existing clock", is_equal_approx(actor._t, 0.5) and is_equal_approx(rig.get_bone_pose_position(hook).z - rig.get_bone_rest(hook).origin.z, -0.10))
	actor._t = actor.warn_seconds
	actor._pose()
	var hook_warn := _bounds(_bone_points(tools, rig, ["HostileHook"]))
	t.check("WARN retracts actual hook vertices", hook_warn.position.distance_to(hook_before.position + Vector3(0, 0, -0.2)) < 0.001)
	t.check("WARN braces crew", rig.get_bone_pose_rotation(brace).angle_to(rig.get_bone_rest(brace).basis.get_rotation_quaternion()) > 0.13)
	t.check("feet remain planted", _bone_points(body, rig, ["AnchorFeet"]) == feet_before)
	for i in 3:
		var tab := rig.find_bone("ClutchTab" + str(i))
		t.check("clutch opens radially " + str(i), absf(rig.get_bone_pose_position(tab).distance_to(rig.get_bone_rest(tab).origin) - 0.09) < 0.001)
	t.check("WARN has no reel-in", is_zero_approx(actor._reel.rotation.x) and not actor.towing())
	actor.phase = actor.Phase.LIVE
	actor._pose()
	t.check("missed LIVE resets pose", rig.get_bone_pose_position(hook).is_equal_approx(rig.get_bone_rest(hook).origin) and is_zero_approx(actor._reel.rotation.x))
	actor.phase = actor.Phase.ROAM
	actor._pose()
	t.check("ROAM neutral", rig.get_bone_pose_rotation(brace).is_equal_approx(rig.get_bone_rest(brace).basis.get_rotation_quaternion()))


class AnchorProbe extends Anchor:
	func cycle(checks) -> void:
		var old_idle: bool = EnemyMotion.headless_idle
		var old_reduced: bool = CreaturePrefs.reduced_motion
		EnemyMotion.headless_idle = true
		CreaturePrefs.reduced_motion = false
		var mount := find_child("FlukeMount", true, false) as Node3D
		var boots = find_child("Treads", true, false)
		var contact = get_node("DeckContact")
		var sole: Transform3D = boots.pose(0)
		checks.check("wide cleats seated on contact plane", sole.origin.x > 0.55 and is_equal_approx(sole.origin.y, -half_height) and contact.pose(0).origin.y == sole.origin.y)
		for hz in [60, 90, 120]:
			phase = Phase.WARN
			_t = 0.0
			for tick in hz:
				_t += 1.0 / hz
				_pose()
			var raised := mount.position.y
			phase = Phase.LIVE
			_t = 0.0
			_pose()
			if T.plant_active("--plant-no-drop"):
				mount.position.y = raised
			checks.check("%d Hz heave then drop over planted soles" % hz, raised > 0.4 and mount.position.y < -0.45 and boots.pose(0) == sole)
			_end()
			_pose()
			var recoil := mount.position.y
			for tick in int(hz * 0.5):
				_t += 1.0 / hz
				_pose()
			checks.check("%d Hz release settles" % hz, recoil < -0.2 and mount.position.is_zero_approx())
		_tow_left = 1.0
		_tow_clock = 0.125
		var step := TAU * 0.125 * (1.35 if _creature_motion() > 0.0 else 1.0)
		_pose()
		checks.check("in tow the reel spins on the clock", absf(_reel.rotation.x - step) < 0.001)
		_tow_left = 0.0
		_t = 1.0
		_pose()
		checks.check("let go it stops", absf(_reel.rotation.x) < 0.07)
		phase = Phase.LIVE
		_go_live()
		_end()
		checks.check("a line that meets nothing is a miss", towed == 0 and jerked == 0 and broken_by == "missed")
		EnemyMotion.headless_idle = old_idle
		CreaturePrefs.reduced_motion = old_reduced


func _deck_cycle() -> void:
	var probe := AnchorProbe.new()
	fixture.add_child(probe)
	probe.setup(null, null, fixture, Callable(), 1.0, {"kind": "anchor_crew"})
	probe.set_physics_process(false)
	probe.cycle(t)
	probe.free()


# What stands in the parks: the crew machine, with the same collider as the body it replaced.
func _met_by_the_player() -> void:
	MachineBody.enabled = not T.plant_active("--plant-old-body")
	var world := Node3D.new()
	root.add_child(world)
	var unit := Anchor.new()
	world.add_child(unit)
	unit.setup(null, null, world, Callable(), 1.0, {"kind": "anchor_crew"})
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
	fixture = Node3D.new()
	root.add_child(fixture)
	var asset := packed.instantiate()
	fixture.add_child(asset)
	var raw := _measure(asset)
	var actor = _spawn()
	var constants: Dictionary = actor.get_script().get_script_constant_map()
	for name in BASE_CONSTANTS:
		t.check("base constant " + name, constants.get(name) == BASE_CONSTANTS[name])
	t.check("base runtime health and timing", actor.hp == 60.0 and actor.warn_seconds == 1.0 and actor.live_seconds == 0.4 and actor.rest_seconds == 3.5
		and actor.scrap_value == 5 and is_equal_approx(actor.weight, 2.0) and is_equal_approx(actor.walk_speed, 2.6)
		and is_equal_approx(actor.keep_near, 6.0) and is_equal_approx(actor.attack_range, 20.0))
	var live := _measure(actor)
	var body := actor.find_child("AnchorCrewBody", true, false) as MeshInstance3D
	var reel := actor.find_child("DeckReel", true, false) as MeshInstance3D
	var tools := actor.find_child("AnchorWorkingTools", true, false) as MeshInstance3D
	t.check("loader replaces capsule fallback", actor._crew == null and body != null and reel != null and tools != null and actor._windup_rig != null)
	for mi in actor.find_children("*", "MeshInstance3D", true, false):
		t.check("no primitive fallback " + str(mi.name), mi.mesh is ArrayMesh)
	t.check("live geometry equals GLB", raw == live)
	var shapes := actor.find_children("*", "CollisionShape3D", true, false)
	var capsule := (shapes[0] as CollisionShape3D).shape as CapsuleShape3D if shapes.size() == 1 else null
	t.check("original capsule collider", capsule != null and is_equal_approx(capsule.radius, 0.8) and is_equal_approx(capsule.height, 2.2) and (shapes[0] as Node3D).transform == Transform3D.IDENTITY)
	t.check("original catch endpoint", actor.anchor().is_equal_approx(actor.global_position + Vector3(0, 1.2, 0)))
	t.check("no new collision or lights", actor.find_children("*", "CollisionObject3D", true, false).is_empty() and actor.find_children("*", "Light3D", true, false).is_empty())
	if body != null and reel != null and tools != null and actor._windup_rig != null:
		_geometry(actor)
		_pose(actor)
		_deck_cycle()
		var other = _spawn()
		t.check("meshes cached", body.mesh == other.find_child("AnchorCrewBody", true, false).mesh and reel.mesh == other.find_child("DeckReel", true, false).mesh)
		t.check("pose and flash isolated", actor._windup_rig != other._windup_rig and actor._material != other._material)
		t.check("body and reel flash, hook stays separate", _material(body, 0) == actor._material and _material(reel, 0) == actor._material and _material(tools, 0) != actor._material)
		actor.flash()
		actor._update_flash(0.0)
		t.check("body hit flash", actor._material.emission_enabled and not other._material.emission_enabled)
		actor._update_flash(1.0)
		t.check("paint restores after flash", not actor._material.emission_enabled and actor._material.albedo_color == Color.WHITE and actor._material.vertex_color_use_as_albedo)
	fixture.free()
	quit(t.verdict())
