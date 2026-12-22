extends RefCounted

const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")

const MODEL_DIR := "res://assets/models/world_three/"
const LOD_RANGES := [
	[0.0, 62.0],
	[56.0, 185.0],
	[175.0, 460.0],
]

# Data rows for World 3 work scenes (zero colliders; final placement owned by each park).
const SCENES := [
	{
		"id": "rope_walk",
		"marker_row": "tram_halt",
		"model": "w3_rope_walk",
		"at": Vector2(24.0, -438.0),
		"yaw_deg": 0.0,
		"slope_span_z": 24.0,
	},
]


static func place(parent: Node3D, map, ground: Callable) -> Node3D:
	if not ("park" in map) or not (map.park is Dictionary):
		return null
	var row_ids := {}
	for row: Dictionary in (map.park as Dictionary).get("park_rows", []):
		row_ids[String(row.get("id", ""))] = true
	var holder: Node3D = null
	for spec: Dictionary in SCENES:
		if not row_ids.has(String(spec["marker_row"])):
			continue
		var built := _build_scene(spec, map, ground)
		if built == null:
			continue
		if holder == null:
			holder = Node3D.new()
			holder.name = "WorldThreeScenes"
			parent.add_child(holder)
		holder.add_child(built)
	return holder


static func _build_scene(spec: Dictionary, map, ground: Callable) -> Node3D:
	var model := String(spec["model"])
	var near_path := MODEL_DIR + model + ".glb"
	if not ResourceLoader.exists(near_path):
		return null
	var at: Vector2 = spec["at"]
	var yaw := deg_to_rad(float(spec.get("yaw_deg", 0.0)))
	var by := _ground_y(ground, map, at.x, at.y)
	var pitch := 0.0
	var span := float(spec.get("slope_span_z", 0.0))
	if span > 0.0:
		var fwd := Vector2(sin(yaw), cos(yaw)) * (span * 0.5)
		var y_back := _ground_y(ground, map, at.x - fwd.x, at.y - fwd.y)
		var y_front := _ground_y(ground, map, at.x + fwd.x, at.y + fwd.y)
		pitch = atan2(y_back - y_front, span)

	var node := Node3D.new()
	node.name = "Scene_" + String(spec["id"])
	node.position = Vector3(at.x, by, at.y)
	node.rotation = Vector3(pitch, yaw, 0.0)

	var suffixes := PackedStringArray(["", "_lod1", "_lod2"])
	for lvl in suffixes.size():
		var path: String = MODEL_DIR + model + suffixes[lvl] + ".glb"
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			continue
		var inst := packed.instantiate() as Node3D
		inst.name = "Lod%d" % lvl
		CampSurfaces.apply_to_node(inst, 3, false)
		var bounds: Array = LOD_RANGES[lvl]
		for child in inst.find_children("*", "GeometryInstance3D", true, false):
			var gi := child as GeometryInstance3D
			gi.visibility_range_begin = float(bounds[0])
			gi.visibility_range_end = float(bounds[1])
			gi.visibility_range_begin_margin = 4.0 if lvl > 0 else 0.0
			gi.visibility_range_end_margin = 4.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lvl == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(inst)
	return node


static func _ground_y(ground: Callable, map, x: float, z: float) -> float:
	if ground.is_valid():
		return (ground.call(x, z, 0.0) as Vector3).y
	if map != null and map.has_method("sample"):
		return float(map.sample(x, z)[0])
	return 0.0
