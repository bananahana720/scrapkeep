extends SceneTree

const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Scenery := preload("res://src/presentation/highdraft_scenery.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

var t := T.new("highdraft_skyline_test")


class Rider extends Node3D:
	var state := {"velocity": Vector3(0, 4, 21), "grounded": false}

	func planar_velocity() -> Vector3:
		return Vector3(state.velocity.x, 0, state.velocity.z)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_landing_clearance()
	_render_slot()
	var rope := HighdraftFx.HaulRope.new([Vector3.ZERO, Vector3(3, -4, 0), Vector3(3, -4, 0), Vector3(3, -4, 15)])
	t.near("haul rope includes the sloped span", rope.length, 20.0)
	t.eq("a bucket reaches the joint at a quarter turn", rope.along(0.25), Vector3(3, -4, 0))
	t.eq("bucket spacing follows the cable through a repeated point", rope.along(0.5), Vector3(3, -4, 5))
	t.eq("the last bucket reaches the far tower", rope.along(1.0), Vector3(3, -4, 15))
	for park in ["park_islands", "park_crown"]:
		var map := ParkMap.new("res://src/world/park/%s.json" % park)
		var stage := Node3D.new()
		root.add_child(stage)
		var rider := Rider.new()
		stage.add_child(rider)
		var flat := func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z)
		var scenery := Scenery.build_park(stage, map, null, flat, rider)
		var valley := scenery.get_node("ValleyDress")
		if map.sky_below() > -INF:
			var riding := scenery.get_node("Sky").get_children().map(func(piece: Node) -> String: return piece.name)
			t.eq("%s has one sea of cloud, and it is far_land.gd's" % park, riding, [])
		# Far scenery is never solid. Only the pieces built beside the road are, and those stand where the ball can roll.
		var built := valley.get_node_or_null("World3BuiltExamples")
		var area: Array = map.park.play_rect
		var ground := Rect2(area[0], area[1], area[2], area[3])
		var stray := valley.find_children("*", "CollisionObject3D", true, false).filter(func(body: Node3D) -> bool:
			var at := body.global_position
			return built == null or not built.is_ancestor_of(body) or not ground.has_point(Vector2(at.x, at.z)))
		t.eq("%s has nothing solid in its far scenery" % park, stray.map(func(body: Node3D) -> String: return str(valley.get_path_to(body))), [])
		# Stone stands with its feet in the cloud (far_land.gd). None hangs in the sky, and no dead wheel either.
		for label in ["HangingMesas", "WindNeedles"]:
			t.check("%s has no %s" % [park, label], valley.find_child(label, true, false) == null)
		t.eq(park + " holds up no wind wheel by nothing", valley.get_node("WindCollectors").get_child_count(), 0)
		var kites := valley.get_node_or_null("SalvageFlight") as MultiMeshInstance3D
		t.check("%s carries a fleet beyond both sides of the first crossing" % park, kites != null
			and kites.multimesh.instance_count >= 6 and kites.multimesh.use_custom_data
			and kites.material_override.get_shader_parameter("flying"))
		var banks := valley.get_node_or_null("WindBanks") as MultiMeshInstance3D
		if t.check("%s uses a cloud atlas" % park, banks != null and banks.material_override.get_shader_parameter("billows") is Texture2D):
			if park == "park_islands":
				_crossings(Scenery.VALLEY.sky_island.skyline, banks.multimesh)
			var light: Dictionary = Scenery.VALLEY[Scenery.landmark_kind(map)].skyline
			_shelves(park, light, banks.multimesh)
			_wind(scenery.get_node("WindEffects"), banks.material_override, kites.material_override)
		_flight(scenery.get_node("WindEffects"), rider)
		stage.free()
	quit(t.verdict())


func _landing_clearance() -> void:
	var island := preload("res://assets/models/park/leeward_mesa.glb").instantiate()
	var deck := island.find_child("leeward_mesa", true, false) as MeshInstance3D
	# The broken collector sits outboard of the landing. Keep its garden
	# below one ball diameter above the 14% approach grade.
	var highest := -INF
	for point: Vector3 in deck.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if point.x > -9.0 and point.x < -4.0 and point.z > -6.0 and point.z < 10.0:
			highest = maxf(highest, point.y + 0.14 * point.z)
	t.check("hoop-side garden clears the swept landing", is_finite(highest) and highest < 2.0, str(highest))
	island.free()


func _render_slot() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(Camera3D.new())
	var render := ParkTerrain.make_render(stage, "SkyGround")
	var full := int(render.mesh_size)
	var spacing := float(render.vertex_spacing)
	for park in ["park_islands", "park_crown"]:
		ParkTerrain.dress_floor(render, park)
		t.check(park + " reduces distant terrain while retaining the local grid",
			render.mesh_size < full and is_equal_approx(render.vertex_spacing, spacing))
		ParkTerrain.dress_floor(render, "park_pit")
		t.eq("a reused render slot restores the quarry grid", render.mesh_size, full)
	stage.free()


func _crossings(sky: Dictionary, batch: MultiMesh) -> void:
	# Headless MultiMesh returns identity for every transform. Check the source
	# positions and the populated batch separately.
	t.check("the crossings share one populated wind batch", batch.use_custom_data
		and batch.instance_count > sky.wisps.size())
	# The first gap, where the ball crosses it: only wind, no pasted cloud. The one sea lies far below.
	for gap: Vector3 in [Vector3(0, 110, -594), Vector3(0, 104, -555), Vector3(0, 96, -520)]:
		var wisp := false
		for row in sky.wisps:
			var relative: Vector3 = row[0] - gap
			wisp = wisp or (absf(relative.z) < 24.0 and absf(relative.y) < 14.0 and absf(relative.x) < 40.0 and row[1] > 12.0 and row[2] < 2.5)
		t.check("wind at flight height over %s" % gap, wisp)


func _shelves(park: String, light: Dictionary, batch: MultiMesh) -> void:
	var coverage := {
		"park_islands": [
			Vector3(60, 98, -640), Vector3(-70, 78, -430), Vector3(-174, 80, 10), Vector3(140, 74, 110),
			Vector3(-346, 72, 30), Vector3(330, 68, -15), Vector3(-206, 48, 520), Vector3(206, 48, 520),
		],
		"park_crown": [
			Vector3(-75, 44, -710), Vector3(0, 24, -412), Vector3(0, 48, -342), Vector3(105, 66, -195),
			Vector3(0, 74, 18), Vector3(0, 92, 315), Vector3(0, 88, 635),
		],
	}
	for point: Vector3 in coverage[park]:
		var nearby: bool = light.shelves.any(func(row: Array) -> bool:
			return point.distance_to(row[0]) <= 22.0 and absf(row[1]) >= 30.0 and row[2] >= 10.0)
		t.check("%s has wind at %s" % [park, point], nearby)
	t.check("%s batches local shelves and crosswind" % park, batch.instance_count >= light.shelves.size() * 2 and not light.pools)


func _wind(fx: Node, material: ShaderMaterial, fleet: ShaderMaterial) -> void:
	var shear := fx.get_node("HighdraftWindShear").material_override as ShaderMaterial
	var was_guarded := FlashGuard.on
	FlashGuard.on = false
	fx.reduced_motion = false
	var seconds := 0.0
	for hz in [60, 90, 120]:
		for frame in hz:
			fx.step(1.0 / hz, Vector3.INF)
		seconds += 1.0
		t.near("wind at %d Hz" % hz, material.get_shader_parameter("wind_seconds"), seconds)
		t.near("low ribbons at %d Hz" % hz, shear.get_shader_parameter("wind_seconds"), seconds)
		t.near("gliders at %d Hz" % hz, fleet.get_shader_parameter("wind_seconds"), seconds)
	fx.frozen = true
	fx.step(2.0, Vector3.INF)
	t.near("capture freezes the cloud banks", material.get_shader_parameter("wind_seconds"), seconds)
	fx.frozen = false
	fx.reduced_motion = true
	fx.step(2.0, Vector3.INF)
	t.near("reduced motion holds the cloud banks", material.get_shader_parameter("wind_seconds"), seconds)
	t.near("freeze and reduced motion hold the fleet", fleet.get_shader_parameter("wind_seconds"), seconds)
	fx.reduced_motion = false
	fx.step(0.1, Vector3.INF)
	t.near("wind resumes without a jump", material.get_shader_parameter("wind_seconds"), seconds + 0.1)
	t.near("low ribbons resume in step", shear.get_shader_parameter("wind_seconds"), seconds + 0.1)
	FlashGuard.on = was_guarded


func _flight(fx: Node, rider: Rider) -> void:
	var wake := fx.get_node("FlightWake") as MultiMeshInstance3D
	var ball := Vector3(5, 230, -591)
	var distance := 0.0
	var was_guarded := FlashGuard.on
	FlashGuard.on = false
	for hz in [60, 90, 120]:
		for tick in hz:
			fx.step(1.0 / hz, ball)
		distance += rider.state.velocity.length()
		t.near("flight distance at %d Hz" % hz, wake.material_override.get_shader_parameter("distance_flown"), distance)
	t.check("wake follows the flying ball", wake.visible and wake.global_position == ball
		and wake.global_basis.z.is_equal_approx(rider.state.velocity.normalized()))
	fx.frozen = true
	fx.step(1.0, ball)
	t.near("frozen wake holds still", wake.material_override.get_shader_parameter("distance_flown"), distance)
	fx.frozen = false
	rider.state.velocity = Vector3(0, -16, 21)
	fx.step(0.1, ball)
	t.near("the wake stretches as the ball dives", wake.material_override.get_shader_parameter("airspeed"), rider.state.velocity.length())
	rider.state.grounded = true
	fx.step(0.2, ball)
	t.check("wake clears on landing", not wake.visible)
	rider.state.grounded = false
	fx.reduced_motion = true
	fx.step(0.2, ball)
	t.check("reduced motion leaves the rider clear", not wake.visible)
	fx.reduced_motion = false
	FlashGuard.on = true
	fx.step(0.2, ball)
	t.check("flash guard suppresses passing flecks", not wake.visible)
	FlashGuard.on = was_guarded
