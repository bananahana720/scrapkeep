extends SceneTree

const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Scenery := preload("res://src/presentation/highdraft_scenery.gd")

var t := T.new("highdraft_skyline_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for park in ["park_islands", "park_crown"]:
		var map := ParkMap.new("res://src/world/park/%s.json" % park)
		var stage := Node3D.new()
		root.add_child(stage)
		var flat := func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z)
		var scenery := Scenery.build_park(stage, map, null, flat)
		var valley := scenery.get_node("ValleyDress")
		t.check("%s skyline has no collision" % park, valley.find_children("*", "CollisionObject3D", true, false).is_empty())
		var obstructions := []
		for label in ["HangingMesas", "WindNeedles"]:
			var view := valley.get_node_or_null(label) as MultiMeshInstance3D
			if not t.check("%s %s stand in the valley, independent of the moving sky" % [park, label],
					view != null and view.multimesh.instance_count > 0):
				continue
			for placement: Transform3D in view.get_meta("placements"):
				var bounds: AABB = placement * view.multimesh.mesh.get_aabb()
				obstructions.append_array(_blocked(map, bounds))
		t.check("%s keeps the landmark, updrafts, lifts and cables clear" % park, obstructions.is_empty(), str(obstructions))
		var banks := valley.get_node_or_null("WindBanks") as MultiMeshInstance3D
		if t.check("%s uses a cloud atlas" % park, banks != null and banks.material_override.get_shader_parameter("billows") is Texture2D):
			_wind(scenery.get_node("WindEffects"), banks.material_override)
		stage.free()
	quit(t.verdict())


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
