extends SceneTree

# Verifies that every leg of the Crown lightning keeper's hut reaches the real
# park_crown ground surface (no leg ending more than 0.15 m above the ground),
# that the longest leg stays <= 3.0 m, and that both storm ropes tie uphill.
# Planted faults: old hardcoded pad heights (pad_y = -0.56 at y_offset = 0.36)
# and a floating synthetic leg (+0.30 m above ground) must fail the guard.

const T := preload("res://tests/support/t.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const WorldThreeScenes := preload("res://src/presentation/world3_scenes.gd")

const MAX_GAP_M := 0.15
const MAX_LEG_LEN_M := 3.0
const HEIGHTS_PATH := "res://assets/park/park_crown/ground.bin"


static func _max_gap(records: Array[Dictionary], heights: PackedFloat32Array) -> float:
	var worst := -999.0
	for r: Dictionary in records:
		var wp: Vector3 = r["pos"]
		var gy := Terrain.grid_height(heights, wp.x, wp.z)
		worst = maxf(worst, wp.y - gy)
	return worst


func _initialize() -> void:
	call_deferred("_run")


static func _read_heights() -> PackedFloat32Array:
	var file := FileAccess.open_compressed(HEIGHTS_PATH, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return PackedFloat32Array()
	var bytes := file.get_buffer(ParkTerrain.SIDE * ParkTerrain.SIDE * 4)
	file.close()
	return bytes.to_float32_array()


func _run() -> void:
	var t := T.new("world3_hut_grounding_test")
	# A part that wears its own material must still carry its name after the import. The importer eats endings such as "_wheel".
	for spec: Dictionary in WorldThreeScenes.SCENES:
		var model := (load(WorldThreeScenes.MODEL_DIR + String(spec["model"]) + ".glb") as PackedScene).instantiate()
		for part: String in spec.get("node_materials", {}):
			t.check("%s has its part %s" % [spec["id"], part], model.find_child(part, true, false) is MeshInstance3D)
		model.free()
	var heights := _read_heights()
	t.check("park_crown heights loaded", heights.size() == ParkTerrain.SIDE * ParkTerrain.SIDE)

	var ground := func(x: float, z: float, _c: float = 0.0) -> Vector3:
		return Vector3(x, Terrain.grid_height(heights, x, z), z)
	var fake_map := {"park": {"park_rows": [{"id": "yard"}]}}
	var holder := Node3D.new()
	root.add_child(holder)
	# Wrap Dictionary in a lightweight Object with a .park property as WorldThreeScenes expects.
	var map_obj := _FakeMap.new(fake_map["park"])
	var placed := WorldThreeScenes.place(holder, map_obj, ground)
	t.check("WorldThreeScenes placed lightning_hut", placed != null)
	if placed == null:
		quit(t.verdict())
		return
	var hut := placed.get_node_or_null("Scene_lightning_hut") as Node3D
	t.check("Scene_lightning_hut exists", hut != null)
	if hut == null:
		quit(t.verdict())
		return

	var legs_root := hut.get_node_or_null("GroundLegs") as Node3D
	t.check("GroundLegs node exists", legs_root != null)
	var leg_records: Array[Dictionary] = []
	var max_len := 0.0
	for child in legs_root.get_children():
		if not (child is MeshInstance3D):
			continue
		var mi := child as MeshInstance3D
		if not (mi.name.begins_with("HutLeg_") or mi.name.begins_with("HutStepLeg_")):
			continue
		var box := mi.mesh.get_aabb()
		var bot_world := mi.global_transform * Vector3(box.get_center().x, box.position.y, box.get_center().z)
		leg_records.append({"name": mi.name, "pos": bot_world})
		max_len = maxf(max_len, box.size.y)

	t.eq("all 10 legs built (6 main + 4 step)", leg_records.size(), 10)
	var worst_gap := _max_gap(leg_records, heights)
	t.check("no leg ends more than 0.15 m above ground", worst_gap <= MAX_GAP_M, "worst=%.3f m" % worst_gap)
	t.check("longest leg stays within 3.0 m", max_len <= MAX_LEG_LEN_M, "max=%.2f m" % max_len)

	# Both storm ropes exist and tie into ground strictly uphill of the hut center.
	var hut_gy := Terrain.grid_height(heights, hut.global_position.x, hut.global_position.z)
	var peg_count := 0
	for child in legs_root.get_children():
		if child is MeshInstance3D and child.name.begins_with("HutStormPeg_"):
			peg_count += 1
			var mi := child as MeshInstance3D
			var peg_gy := Terrain.grid_height(heights, mi.global_position.x, mi.global_position.z)
			t.check("%s sits uphill of hut" % mi.name, peg_gy > hut_gy + 0.35, "peg=%.2f > hut=%.2f" % [peg_gy, hut_gy])
	t.eq("both uphill storm pegs placed", peg_count, 2)

	# Planted fault 1: old downhill foot pad at y_offset = 0.36, pad_y = -0.56 (hovered over slope).
	var old_yaw := deg_to_rad(-150.3)
	var old_origin := Vector3(24.0, Terrain.grid_height(heights, 24.0, -258.0) + 0.36, -258.0)
	var old_xf := Transform3D(Basis(Vector3.UP, old_yaw), old_origin)
	var old_pads: Array[Dictionary] = [
		{"name": "old_pad_FR", "pos": old_xf * Vector3(1.64, -0.56, 1.96)},
	]
	var old_gap := _max_gap(old_pads, heights)
	t.check("planted fault old downhill pad exceeds 0.15 m gap", old_gap > MAX_GAP_M, "gap=%.3f m" % old_gap)

	# Planted fault 2: synthetic leg raised +0.30 m above ground.
	var lifted: Array[Dictionary] = [
		{"name": "lifted_leg", "pos": Vector3(24.0, hut_gy + 0.30, -258.0)},
	]
	t.check("planted fault lifted leg exceeds 0.15 m gap", _max_gap(lifted, heights) > MAX_GAP_M)

	quit(t.verdict())


class _FakeMap extends RefCounted:
	var park: Dictionary
	func _init(p: Dictionary) -> void:
		park = p
