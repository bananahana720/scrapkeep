extends SceneTree

const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Scenery := preload("res://src/presentation/highdraft_scenery.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

var t := T.new("highdraft_skyline_test")


class Rider extends Node3D:
	var state := {"velocity": Vector3(0, 4, 21), "grounded": false}

	func planar_velocity() -> Vector3:
		return Vector3(state.velocity.x, 0, state.velocity.z)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_render_slot()
	for park in ["park_islands", "park_crown"]:
		var map := ParkMap.new("res://src/world/park/%s.json" % park)
		var stage := Node3D.new()
		root.add_child(stage)
		var rider := Rider.new()
		stage.add_child(rider)
		var flat := func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z)
		var scenery := Scenery.build_park(stage, map, null, flat, rider)
		var valley := scenery.get_node("ValleyDress")
		t.check("%s skyline has no collision" % park, valley.find_children("*", "CollisionObject3D", true, false).is_empty())
		var obstructions := []
		for label in ["HangingMesas", "WindNeedles"]:
			var view := valley.get_node_or_null(label) as Node3D
			if not t.check("%s %s stand in the valley, independent of the moving sky" % [park, label],
					view != null and view.get_child_count() > 0):
				continue
			for formation: MeshInstance3D in view.get_children():
				var bounds: AABB = formation.transform * formation.mesh.get_aabb()
				obstructions.append_array(_blocked(map, bounds))
		t.check("%s keeps the landmark, updrafts, lifts and cables clear" % park, obstructions.is_empty(), str(obstructions))
		var banks := valley.get_node_or_null("WindBanks") as MultiMeshInstance3D
		if t.check("%s uses a cloud atlas" % park, banks != null and banks.material_override.get_shader_parameter("billows") is Texture2D):
			_wind(scenery.get_node("WindEffects"), banks.material_override)
		_flight(scenery.get_node("WindEffects"), rider)
		stage.free()
	quit(t.verdict())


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


func _blocked(map, bounds: AABB) -> Array:
	var blocked := []
	var top: Array = map.park.landmark.sight_top
	var at := Vector3(map.spawn.x, bounds.get_center().y, map.spawn.y)
	if bounds.intersects_segment(at, Vector3(top[0], at.y, top[2])) != null:
		blocked.append("landmark")
	for row in map.park.contraption_rows:
		if row.kind in ["thermal", "lift"]:
			var center := Vector3(row.at[0], at.y, row.at[1])
			if bounds.grow(row.radius).has_point(center):
				blocked.append(row.id)
		elif row.kind == "cable":
			var start := Vector3(row.from[0], row.from[1], row.from[2])
			var end := Vector3(row.to[0], row.to[1], row.to[2])
			if bounds.grow(2.0).intersects_segment(start, end) != null:
				blocked.append(row.id)
	return blocked


func _wind(fx: Node, material: ShaderMaterial) -> void:
	fx.reduced_motion = false
	var seconds := 0.0
	for hz in [60, 90, 120]:
		for frame in hz:
			fx.step(1.0 / hz, Vector3.INF)
		seconds += 1.0
		t.near("wind at %d Hz" % hz, material.get_shader_parameter("wind_seconds"), seconds)
	fx.frozen = true
	fx.step(2.0, Vector3.INF)
	t.near("capture freezes the cloud banks", material.get_shader_parameter("wind_seconds"), seconds)
	fx.frozen = false
	fx.reduced_motion = true
	fx.step(2.0, Vector3.INF)
	t.near("reduced motion holds the cloud banks", material.get_shader_parameter("wind_seconds"), seconds)
	fx.reduced_motion = false
	fx.step(0.1, Vector3.INF)
	t.near("wind resumes without a jump", material.get_shader_parameter("wind_seconds"), seconds + 0.1)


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
