extends SceneTree

const T := preload("res://tests/support/t.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const EventView := preload("res://src/world/event_view.gd")
const TerrainEventView := preload("res://src/world/terrain_event_view.gd")
const TerrainEvent := preload("res://src/world/terrain_event.gd")
const CaveIns := preload("res://src/world/events/cave_ins.gd")
const PocketFog := preload("res://src/world/events/pocket_fog.gd")
const Fleet := preload("res://src/world/events/fleet.gd")
const Flood := preload("res://src/world/flood.gd")
const FloodCycle := preload("res://src/world/flood_cycle.gd")

var _t := T.new("tom4_world_events_craft_test")


class MockTerrain extends RefCounted:
	var environment: Environment = null

	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, lift: float) -> Vector3:
		return Vector3(x, lift, z)

	func map() -> RefCounted:
		var holder := RefCounted.new()
		return holder


class MockDirector extends RefCounted:
	var terrain: Array = []


func _initialize() -> void:
	_reset_all()
	_check_event_view()
	_check_terrain_event_view()
	_check_cave_ins()
	_check_pocket_fog()
	_check_fleet()
	_check_flood()
	_check_planted_greybox_traps()
	_reset_all()
	quit(_t.verdict())


func _reset_all() -> void:
	FlashGuard.on = false
	MotionPrefs.reset_for_tests()
	CraftPropMeshes.reset_for_tests()
	EventView.reset_for_tests()
	TerrainEventView.reset_for_tests()
	CaveIns.reset_for_tests()
	PocketFog.reset_for_tests()
	Fleet.reset_for_tests()
	Flood.reset_for_tests()


static func _collect_meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		out.append_array(_collect_meshes(child))
	return out


static func _raw_greybox_meshes(node: Node) -> Array[String]:
	var bad: Array[String] = []
	for mi in _collect_meshes(node):
		var m := mi.mesh
		if m is BoxMesh or m is SphereMesh or m is CylinderMesh or m is QuadMesh:
			bad.append("%s:%s" % [mi.name, m.get_class()])
	return bad


static func _has_greybox_checker(node: Node) -> bool:
	for mi in _collect_meshes(node):
		if mi.material_override != null and mi.material_override.has_meta("greybox_checker"):
			return true
	return false


static func _has_binary_fog_step(shader_code: String) -> bool:
	return shader_code.contains("> safe_radius ?")


func _check_event_view() -> void:
	var hauler := EventView.build_hauler_rig()
	var hauler_meshes := _collect_meshes(hauler)
	_t.check("hauler rig is multi-part (>= 5 crafted meshes)", hauler_meshes.size() >= 5, str(hauler_meshes.size()))
	_t.eq("hauler rig has zero raw greybox primitives", _raw_greybox_meshes(hauler), [])
	_t.check("hauler rig has no greybox_checker material", not _has_greybox_checker(hauler))
	hauler.free()

	var relay := EventView.build_relay_tower(Palette.solid(Palette.ARC, 0.3))
	_t.check("relay tower has CoilGlow and >= 3 parts", relay.find_child("CoilGlow", true, false) != null and _collect_meshes(relay).size() >= 3)
	_t.eq("relay tower has zero raw greybox primitives", _raw_greybox_meshes(relay), [])
	relay.free()

	var ev := EventView.new()
	root.add_child(ev)
	ev.setup(MockTerrain.new())
	var dust_wall: Node3D = ev._dust_wall
	var dust_meshes := _collect_meshes(dust_wall)
	_t.check("dust wall uses 3 layered scrolling ribbons", dust_meshes.size() == 3, str(dust_meshes.size()))
	_t.eq("dust wall has zero raw QuadMesh/BoxMesh primitives", _raw_greybox_meshes(dust_wall), [])
	_t.check("dust ribbons use ShaderMaterial", dust_meshes.all(func(m): return m.material_override is ShaderMaterial))

	var storm_front := ev._build_storm_front()
	var front_meshes := _collect_meshes(storm_front)
	_t.check("storm front uses 3 layered surge ribbons", front_meshes.size() == 3, str(front_meshes.size()))
	_t.eq("storm front has zero raw BoxMesh primitives", _raw_greybox_meshes(storm_front), [])
	_t.check("storm front ribbons use ShaderMaterial", front_meshes.all(func(m): return m.material_override is ShaderMaterial))

	var pillar := EventView._pillar(Palette.AMBER)
	_t.eq("sky pillar has zero raw CylinderMesh", _raw_greybox_meshes(pillar), [])
	pillar.free()

	MotionPrefs.reduced_motion = true
	ev._process(0.016)
	_t.check("dust & surge ribbons freeze shader motion under reduced_motion",
		ev._dust_materials.all(func(m): return is_equal_approx(float(m.get_shader_parameter("motion")), 0.0))
		and ev._surge_materials.all(func(m): return is_equal_approx(float(m.get_shader_parameter("motion")), 0.0)))
	MotionPrefs.reduced_motion = false
	ev._process(0.016)
	_t.check("dust & surge ribbons resume shader motion when reduced_motion is off",
		ev._dust_materials.all(func(m): return is_equal_approx(float(m.get_shader_parameter("motion")), 1.0))
		and ev._surge_materials.all(func(m): return is_equal_approx(float(m.get_shader_parameter("motion")), 1.0)))
	storm_front.free()
	ev.free()


func _check_terrain_event_view() -> void:
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var impact_site := {"lead": 3.0, "footprint": [{"centre": Vector2(10.0, 0.0), "radius": 8.0}],
		"ride": {"centre": Vector2(10.0, 0.0), "radius": 10.0, "inner": 3.0}}
	var cave_site := {"lead": 3.0, "footprint": [{"centre": Vector2(-10.0, 0.0), "radius": 6.0}],
		"ride": {"centre": Vector2(-10.0, 0.0), "radius": 8.0, "inner": 2.0}}
	var dir := MockDirector.new()
	dir.terrain = [
		TerrainEvent.new("impact", impact_site, 0.5, 14.0, flat),
		TerrainEvent.new("cave_in", cave_site, 0.5, 14.0, flat),
	]
	var view := TerrainEventView.new()
	root.add_child(view)
	view.setup(flat)
	view.rebuild(dir)
	_t.eq("terrain event view has zero raw greybox primitives", _raw_greybox_meshes(view), [])
	_t.check("impact telegraph has multi-part meteor chunk", view.find_child("ImpactMeteorChunk", true, false) != null
		and _collect_meshes(view.find_child("ImpactMeteorChunk", true, false)).size() >= 2)
	_t.check("cave-in telegraph has faceted grit shards", view.find_child("CaveGrit_0", true, false) != null)
	view.free()


func _check_cave_ins() -> void:
	_t.near("cave_ins RADIUS_M invariant", CaveIns.RADIUS_M, 4.5, 0.0001)
	_t.near("cave_ins WARN_S invariant", CaveIns.WARN_S, 1.2, 0.0001)
	_t.eq("cave_ins DAMAGE invariant", CaveIns.DAMAGE, 6)
	_t.near("cave_ins GAP_S invariant", CaveIns.GAP_S, 4.0, 0.0001)
	_t.eq("cave_ins MAX_LIVE invariant", CaveIns.MAX_LIVE, 1)

	var caves := CaveIns.new()
	var debris := caves._debris(Vector3(0.0, 9.0, 0.0))
	_t.eq("cave-in debris root keeps CaveInDebris name", debris.name, "CaveInDebris")
	_t.eq("cave-in debris has zero raw BoxMesh primitives", _raw_greybox_meshes(debris), [])
	var chunks := debris.get_children().filter(func(c): return c.name.begins_with("RubbleChunk_"))
	_t.check("cave-in debris has >= 6 fractured rubble chunks", chunks.size() >= 6, str(chunks.size()))
	var plume := debris.get_node_or_null("WarningDustPlume") as MeshInstance3D
	_t.check("cave-in debris includes WarningDustPlume shader", plume != null and plume.material_override is ShaderMaterial)
	MotionPrefs.reduced_motion = true
	caves._physics_process(0.016)
	_t.near("cave-in dust plume freezes under reduced_motion", float((plume.material_override as ShaderMaterial).get_shader_parameter("motion")), 0.0, 0.001)
	MotionPrefs.reduced_motion = false
	debris.free()
	caves.free()


func _check_pocket_fog() -> void:
	var fog := PocketFog.new()
	root.add_child(fog)
	fog.setup(Vector3.ZERO, Vector3(30.0, 8.0, 30.0), 6.0, 12.0, 42)
	_t.eq("pocket fog has zero raw BoxMesh primitives", _raw_greybox_meshes(fog), [])
	_t.check("pocket fog uses ShaderMaterial with soft smoothstep rim",
		fog._material != null and fog._material.shader != null
		and fog._material.shader.code.contains("smoothstep")
		and not _has_binary_fog_step(fog._material.shader.code))
	fog.begin(2)
	MotionPrefs.reduced_motion = true
	fog.advance(0.016, Vector3.ZERO)
	_t.near("pocket fog freezes drift under reduced_motion", float(fog._material.get_shader_parameter("motion")), 0.0, 0.001)
	MotionPrefs.reduced_motion = false
	fog.advance(0.016, Vector3.ZERO)
	_t.near("pocket fog resumes drift when reduced_motion is off", float(fog._material.get_shader_parameter("motion")), 1.0, 0.001)
	fog.active = true
	_t.near("pocket fog safe zone deals 0 damage inside safe_radius", fog.damage_at(Vector3(3.0, 1.0, 0.0)), 0.0, 0.001)
	_t.near("pocket fog hazard zone deals exact damage outside safe_radius", fog.damage_at(Vector3(10.0, 1.0, 0.0)), 12.0, 0.001)
	fog.stop()
	fog.free()


func _check_fleet() -> void:
	var trolley := Fleet.build_trolley_rig()
	_t.eq("fleet trolley keeps Trolley name", trolley.name, "Trolley")
	_t.check("fleet trolley is multi-part (>= 4 meshes)", _collect_meshes(trolley).size() >= 4)
	_t.eq("fleet trolley has zero raw BoxMesh primitives", _raw_greybox_meshes(trolley), [])
	trolley.free()

	var fleet := Fleet.new()
	fleet._sites["test_site"] = {"id": "test_site", "at": [0.0, 0.0], "yaw_deg": 0.0}
	var row := {"id": "r1", "site": "test_site", "effect": {"footprint_m": [6.0, 6.0]}}
	var cage := fleet._cage(row, 0.0)
	_t.eq("fleet lift cage keeps Cage name", cage.name, "Cage")
	_t.eq("fleet lift cage has zero raw BoxMesh primitives", _raw_greybox_meshes(cage), [])
	cage.free()

	var zip := fleet._cable(Vector3(-40.0, 28.0, 0.0), Vector3(0.0, 2.5, 0.0))
	_t.check("zipline keeps Cable and Trolley child names", zip.get_node_or_null("Cable") != null and zip.get_node_or_null("Trolley") != null)
	_t.eq("zipline cable & trolley have zero raw BoxMesh primitives", _raw_greybox_meshes(zip), [])
	zip.free()
	fleet.free()


func _check_flood() -> void:
	_t.near("flood DRAG invariant", Flood.DRAG, 2.6, 0.0001)
	_t.near("flood CURRENT invariant", Flood.CURRENT, 6.0, 0.0001)
	_t.near("flood LIFT invariant", Flood.LIFT, 12.0, 0.0001)
	_t.near("flood WET_DEPTH invariant", Flood.WET_DEPTH, 2.5, 0.0001)

	var flood := Flood.new()
	root.add_child(flood)
	flood.setup()
	var cycle := FloodCycle.new()
	cycle.phase = FloodCycle.WARNING
	flood.cycle = cycle
	flood.configure({"plane_size": Vector2(40.0, 40.0), "plane_centre": Vector2.ZERO, "centre": Vector2.ZERO, "radius": 20.0, "depth": 4.0}, 0.0, Vector3.ZERO)
	var bulb := flood.get_node_or_null("KlaxonBulb") as MeshInstance3D
	_t.check("flood keeps KlaxonBulb with crafted ArrayMesh (not SphereMesh)", bulb != null and bulb.mesh is ArrayMesh)
	_t.check("flood KlaxonBulb has caged KlaxonHousing and KlaxonBeam",
		bulb.get_node_or_null("KlaxonHousing") != null and bulb.get_node_or_null("KlaxonBeam") != null)
	_t.eq("flood klaxon assembly has zero raw SphereMesh/CylinderMesh", _raw_greybox_meshes(bulb), [])

	MotionPrefs.reduced_motion = true
	flood.render()
	var beam := bulb.get_node("KlaxonBeam") as MeshInstance3D
	_t.check("flood klaxon beam is visible during WARNING", beam.visible)
	var rot_a := beam.rotation.y
	flood.render()
	_t.near("flood klaxon beam holds steady under reduced_motion", beam.rotation.y, rot_a, 0.0001)
	MotionPrefs.reduced_motion = false

	FlashGuard.on = false
	var peak_unfiltered := FlashGuard.spike(0.18, 0.62)
	FlashGuard.on = true
	var peak_guarded := FlashGuard.spike(0.18, 0.62)
	_t.check("flood warning beam FlashGuard dampens intensity", peak_guarded < peak_unfiltered)
	FlashGuard.on = false
	flood.free()


func _check_planted_greybox_traps() -> void:
	var planted_storm := MeshInstance3D.new()
	planted_storm.name = "PlantedStormBox"
	var box := BoxMesh.new()
	box.size = Vector3(34.0, 5.0, 3.0)
	planted_storm.mesh = box
	_t.check("planted trap: raw BoxMesh storm front is detected", not _raw_greybox_meshes(planted_storm).is_empty())
	planted_storm.free()

	var planted_bulb := MeshInstance3D.new()
	planted_bulb.name = "PlantedKlaxonSphere"
	planted_bulb.mesh = SphereMesh.new()
	_t.check("planted trap: raw SphereMesh klaxon bulb is detected", not _raw_greybox_meshes(planted_bulb).is_empty())
	planted_bulb.free()

	var planted_dust := MeshInstance3D.new()
	planted_dust.name = "PlantedDustQuad"
	planted_dust.mesh = QuadMesh.new()
	_t.check("planted trap: raw QuadMesh dust wall is detected", not _raw_greybox_meshes(planted_dust).is_empty())
	planted_dust.free()

	var legacy_fog := "ALPHA = length(world_at.xz - safe_at) > safe_radius ? tint.a : 0.0;"
	_t.check("planted trap: binary step fog shader is detected", _has_binary_fog_step(legacy_fog))
