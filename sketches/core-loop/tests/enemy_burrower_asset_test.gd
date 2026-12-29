# PLANT --plant-old-body -> [the machine is the body]
# PLANT --plant-fir -> [its outline is no fir: broad at the top, open in the middle]
# PLANT --plant-stands -> [something on it goes round while it stands]
# PLANT --plant-no-cream -> [a cream part shows where to hit]
# PLANT --plant-air -> [what is seen of it can be touched]
extends SceneTree

const Burrower := preload("res://src/combat/burrower.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const T := preload("res://tests/support/t.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const GLB := "res://assets/models/world_two/enemy_burrower.glb"
const NAMED := ["BurrowBody", "BurrowHull", "ShovelNose", "SidePaddles", "CrewVisor", "Exhaust",
	"BurrowMarker", "MarkerWorkingLip", "burrow_root", "nose_forward", "marker_center", "lane_origin"]
const CONSTANTS := {"HP": 45.0, "BURST_RADIUS": 2.6, "MARKER_RADIUS": 1.6, "BURST_DAMAGE": 10.0,
	"POP": 9.0, "SHOVE": 3.0, "SINK": 3.0, "TUNNEL_SPEED": 4.5, "WARN": 1.0, "BURST_REACH": 18.0}
# Rows of the machines' paint table, see tools/blender/machines/kit.py.
const PAINTED := 0
const CREAM := 3
const CREAM_FROM_M := 2.0
const EARTH_M := 0.7
const SOLID_WITHIN_M := 0.4
var t := T.new("enemy_burrower_asset_test")
var fixture: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _measure(node: Node) -> Dictionary:
	var counts := {"triangles": 0, "vertices": 0, "draws": 0}
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		t.check("no capsule fallback mesh", not mi.mesh is CapsuleMesh)
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ix = arrays[Mesh.ARRAY_INDEX]
			counts.vertices += vs.size()
			counts.triangles += (ix.size() if ix != null else vs.size()) / 3
			counts.draws += 1
			var mat := mi.get_active_material(s) as BaseMaterial3D
			t.check("opaque surface", mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
			t.check("no persistent emission", mat != null and not mat.emission_enabled)
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			t.check("vertex paint", colors.size() == vs.size())
			for color in colors:
				if color.a < 0.999:
					t.check("opaque vertex paint", false)
	print("measured: %d T / %d V / %d D" % [counts.triangles, counts.vertices, counts.draws])
	t.check("triangle budget", counts.triangles > 0 and counts.triangles <= 10000)
	t.check("vertex budget", counts.vertices > 0 and counts.vertices <= 19100)
	t.check("draw budget", counts.draws > 0 and counts.draws <= 3)
	return counts


func _points(mi: MeshInstance3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		points.append_array(mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	return points


func _spawn():
	var unit := Burrower.new()
	fixture.add_child(unit)
	unit.setup(null, null, fixture, Callable(), 1.0, {"kind": "burrower"})
	unit.set_physics_process(false)
	return unit


# What stands in the parks: the crew machine, with the same collider, the same numbers and the same warning.
func _met_by_the_player() -> void:
	MachineBody.enabled = not T.plant_active("--plant-old-body")
	fixture = Node3D.new()
	root.add_child(fixture)
	var unit = _spawn()
	if not t.check("the machine is the body", unit.machine != null and unit.machine.skin != null):
		fixture.free()
		return
	_check_contract(unit)
	var earth := unit.find_child("BurrowMarker", true, false) as Node3D
	t.check("only the earth shows until it strikes", earth.is_visible_in_tree() and not unit.machine.skin.is_visible_in_tree())
	unit._set_hidden(false)
	t.check("the machine is up in the blow and the earth is gone", unit.machine.skin.is_visible_in_tree() and not earth.is_visible_in_tree())
	t.eq("it can be hit when it is up", unit.collision_layer, 4)
	unit._on_end()
	t.check("it sinks again after the blow", unit.hidden and earth.is_visible_in_tree() and not unit.machine.skin.is_visible_in_tree())
	await _look(unit)
	fixture.free()


# A viewer took it for a tree: it was a dark cone with its point up. Now it is as broad at the top as at the foot, daylight
# shows between its posts, its fly bar turns, and its gearbox is cream.
func _look(unit) -> void:
	unit._set_hidden(false)
	var machine = unit.machine
	var points := PackedVector3Array()
	var cream := 0.0
	for s in machine.skin.mesh.get_surface_count():
		var arrays: Array = machine.skin.mesh.surface_get_arrays(s)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var kind: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3):
			var a := at[ix[i]]
			var b := at[ix[i + 1]]
			var c := at[ix[i + 2]]
			for k in 6:
				points.append(a.lerp(b, k / 6.0))
				points.append(b.lerp(c, k / 6.0))
			var row := kind[ix[i]] * 16.0
			if int(row.x) == PAINTED and int(row.y) == CREAM and (a.y + b.y + c.y) / 3.0 > CREAM_FROM_M:
				cream += (b - a).cross(c - a).length() * 0.5
	if T.plant_active("--plant-fir"):
		for i in points.size():
			var thin := 1.0 - points[i].y / 3.5
			points[i] = Vector3(points[i].x * thin, points[i].y, points[i].z * thin)
	var top := 0.0
	var foot := 0.0
	var gaps := {}
	for at in points:
		if at.y > 2.3:
			top = maxf(top, absf(at.x))
		elif at.y < 0.5:
			foot = maxf(foot, absf(at.x))
		if at.y > 0.95 and at.y < 1.45:
			gaps[int((at.x + 1.2) / 0.04)] = true
	var open := range(int(0.3 / 0.04), int(2.1 / 0.04)).filter(func(slot: int) -> bool: return not gaps.has(slot)).size() * 0.04
	t.check("its outline is no fir: broad at the top, open in the middle", top > foot * 0.8 and open > 0.25, "%.2f m at the top, %.2f m at the foot, %.2f m open" % [top, foot, open])
	if T.plant_active("--plant-no-cream"):
		cream = 0.0
	t.check("a cream part shows where to hit", cream > 2.0, "%.1f square metres" % cream)
	if T.plant_active("--plant-air"):
		unit.part_boxes.clear()
	var off := 0.0
	var worst := Vector3.ZERO
	var capsule: CapsuleShape3D = unit.find_children("*", "CollisionShape3D", true, false)[0].shape
	for at in points:
		# What is lower stands in the earth it threw up.
		if at.y < EARTH_M:
			continue
		var here: Vector3 = at - Vector3.UP * unit.half_height
		var spine: Vector3 = Vector3.UP * clampf(here.y, capsule.radius - capsule.height * 0.5, capsule.height * 0.5 - capsule.radius)
		var away: float = minf(here.distance_to(spine) - capsule.radius, Footprint.gap(unit, unit.to_global(here)))
		if away > off:
			off = away
			worst = at
	t.check("what is seen of it can be touched", off <= SOLID_WITHIN_M, "%.2f m off at %s" % [off, worst])
	var was_motion_scale := EnemyMotion.motion_scale
	EnemyMotion.motion_scale = 1.0
	machine.seat(unit)
	var spindle: int = machine.skeleton.find_bone("BurrowSpindle")
	var was: Quaternion = machine.skeleton.get_bone_global_pose(spindle).basis.get_rotation_quaternion()
	if T.plant_active("--plant-stands"):
		machine.set_physics_process(false)
	var ticks := ceili(0.2 * Engine.physics_ticks_per_second)
	for i in ticks:
		await physics_frame
	var turned: float = was.angle_to(machine.skeleton.get_bone_global_pose(spindle).basis.get_rotation_quaternion())
	EnemyMotion.motion_scale = was_motion_scale
	t.check("something on it goes round while it stands", turned > 0.5, "%.2f rad in %d ticks" % [turned, ticks])


# The collider and the numbers do not depend on the body.
func _check_contract(unit) -> void:
	t.check("marker outside hidden body", unit.find_child("BurrowMarker", true, false).get_parent() == unit)
	t.eq("hidden collision layer", unit.collision_layer, 0)
	var shapes: Array = unit.find_children("*", "CollisionShape3D", true, false)
	t.eq("one existing collider", shapes.size(), 1)
	if shapes.size() == 1:
		var cap := shapes[0].shape as CapsuleShape3D
		t.check("existing capsule dimensions", cap != null and is_equal_approx(cap.radius, 0.8) and is_equal_approx(cap.height, 2.2))
	t.check("base runtime tuning and hidden start", unit.hidden and is_equal_approx(unit.hp, 45.0) and unit.scrap_value == 4
		and is_equal_approx(unit.weight, 1.4) and is_equal_approx(unit.walk_speed, 4.5) and is_equal_approx(unit.warn_seconds, 1.0)
		and is_equal_approx(unit.live_seconds, 1.2) and is_equal_approx(unit.rest_seconds, 3.0) and is_equal_approx(unit.attack_range, 18.0))
	var consts: Dictionary = unit.get_script().get_script_constant_map()
	for key in CONSTANTS:
		t.near("unchanged constant " + key, consts[key], CONSTANTS[key])


func _run() -> void:
	await _met_by_the_player()
	# The hull from the GLB still stands behind the "machines off" switch. The rest is about that one.
	MachineBody.enabled = false
	var packed := load(GLB) as PackedScene
	if not t.check("GLB loads", packed != null):
		MachineBody.enabled = true
		quit(t.verdict())
		return
	var asset := packed.instantiate()
	for part in NAMED:
		t.check("named part " + part, asset.find_child(part, true, false) != null)
	var body := asset.find_child("BurrowHull", true, false) as MeshInstance3D
	var marker := asset.find_child("BurrowMarker", true, false) as MeshInstance3D
	_measure(asset)
	if body == null or marker == null:
		asset.free()
		MachineBody.enabled = true
		quit(t.verdict())
		return
	var slots := []
	for s in body.mesh.get_surface_count():
		slots.append(body.mesh.surface_get_material(s).resource_name)
	t.check("body and tool slots", slots == ["fleet_paint", "working_tool"])
	t.eq("marker state slot", marker.mesh.surface_get_material(0).resource_name, "part_state")
	var reach := 0.0
	var bottom := INF
	var top := -INF
	for p in _points(body):
		reach = maxf(reach, Vector2(p.x, p.z).length())
		bottom = minf(bottom, p.y)
		top = maxf(top, p.y)
	print("body bounds: radial %.4f, Y %.4f..%.4f" % [reach, bottom, top])
	t.check("complete exposed body fits core", reach <= 0.801 and bottom >= -1.101 and top <= 1.101)
	t.near("exposed body height", top - bottom, 2.2, 0.002)
	t.check("marker flat envelope", marker.mesh.get_aabb().size.y <= 0.101)
	t.near("marker radius", marker.mesh.get_aabb().size.x / 2.0, 1.6, 0.001)
	var morph := marker.find_blend_shape_by_name("MarkerWorkingLip")
	t.check("named inset motion", morph >= 0)
	if morph >= 0:
		var moved := 0
		for s in marker.mesh.get_surface_count():
			var base: PackedVector3Array = marker.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var delta: PackedVector3Array = marker.mesh.surface_get_blend_shape_arrays(s)[morph][Mesh.ARRAY_VERTEX]
			for i in delta.size():
				var d := delta[i] if marker.mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE else delta[i] - base[i]
				if d.length() > 0.001:
					moved += 1
					t.check("inset raises flat by 0.07 m", d.is_equal_approx(Vector3(0, 0.07, 0)))
					t.check("inset rest dimensions", absf(base[i].x) <= 0.501 and base[i].z >= 0.899 and base[i].z <= 1.101)
			t.check("real inset geometry moves", moved >= 20)
	asset.free()
	fixture = Node3D.new()
	root.add_child(fixture)
	var unit = _spawn()
	var crew: MeshInstance3D = unit._crew
	if not t.check("runtime loads body and named inset", crew != null and crew.mesh is ArrayMesh and unit._marker_lip >= 0):
		fixture.free()
		MachineBody.enabled = true
		quit(t.verdict())
		return
	_measure(unit)
	t.check("GLB replaces complete primitive crew", crew != null and crew.mesh is ArrayMesh and crew.name == "BurrowBody")
	t.check("body keeps reaction parenting", crew.get_parent() == unit.reaction_pivot)
	_check_contract(unit)
	for clock in [0.0, 0.25, 0.5, 1.0]:
		unit.phase = unit.Phase.WARN
		unit._t = clock
		unit._pose()
		t.near("WARN uses existing clock", unit._marker.get_blend_shape_value(unit._marker_lip), clock)
		t.near("pose does not advance clock", unit._t, clock)
		t.near("all body stays sunk in WARN", crew.position.y, -3.0)
		t.check("no body leaks above nominal floor", top + crew.position.y < -1.1)
		t.check("marker visible in WARN", unit._marker.visible)
	unit.phase = unit.Phase.LIVE
	unit._set_hidden(false)
	unit._pose()
	t.near("LIVE reveals body", crew.position.y, 0.0)
	t.check("LIVE hides marker", not unit._marker.visible)
	t.near("LIVE resets inset", unit._marker.get_blend_shape_value(unit._marker_lip), 0.0)
	t.eq("existing exposed collision layer", unit.collision_layer, 4)
	unit.phase = unit.Phase.ROAM
	unit._on_end()
	unit._pose()
	t.check("sink restores hidden marker", unit.hidden and unit._marker.visible and crew.position.y == -3.0)
	var other = _spawn()
	t.check("cached body and marker meshes", crew.mesh == other._crew.mesh and unit._marker.mesh == other._marker.mesh)
	t.check("independent flash materials", unit._material != other._material)
	unit.phase = unit.Phase.WARN
	unit._t = 1.0
	unit._pose()
	t.near("independent marker pose", other._marker.get_blend_shape_value(other._marker_lip), 0.0)
	t.check("body flash slot registered", crew.get_surface_override_material(0) == unit._material)
	unit.flash()
	unit._update_flash(0.0)
	t.check("existing hit flash works", unit._material.emission_enabled)
	unit._update_flash(2.0)
	t.check("hit flash settles", not unit._material.emission_enabled and unit._material.albedo_color == Color.WHITE)
	fixture.free()
	MachineBody.enabled = true
	quit(t.verdict())
