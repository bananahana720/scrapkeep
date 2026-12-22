extends RefCounted

# Replaces the generic cracked_cache plank box on tagged secret rows with
# world-specific destructible fronts (or "own" when a park builds the place itself).
# Rows without "front" keep the ordinary box and diamond unchanged.

const OWN := "own"
const DEFAULT_SINK := 0.25
const DEFAULT_BOARD_Y := 2.6
const DEFAULT_BOARD_BACK := 3.2
const BACK_WALL_THICK := 0.8
const BACK_WALL_COLOUR := Color(0.14, 0.14, 0.15)
const LOOSE_OFFSETS := [
	Vector3(-1.8, 0.0, 1.1),
	Vector3(-0.6, 0.0, 1.7),
	Vector3(0.7, 0.0, 1.3),
	Vector3(1.9, 0.0, 0.9),
	Vector3(-1.1, 0.0, -0.8),
	Vector3(1.2, 0.0, -1.0),
]

const FRONTS := {
	"brick_infill": {
		"whole": "res://assets/models/world_one/ph_brick_infill_whole.glb",
		"broken": "res://assets/models/world_one/ph_brick_infill_loose.glb",
		"loose": "res://assets/models/world_one/ph_brick_chunks.glb",
		"size": Vector3(8.0, 6.2, 0.65),
		"sound": "destructible_brick",
		"board_y": 2.8,
		"board_z": -3.2,
		"sink": 0.3,
		"back_wall": true,
	},
	"steel_window": {
		"whole": "res://assets/models/world_one/ph_steel_window.glb",
		"broken": "res://assets/models/world_one/ph_steel_window_broken.glb",
		"loose": "res://assets/models/world_one/ph_steel_window_panes.glb",
		"size": Vector3(6.0, 6.0, 0.55),
		"sound": "destructible_glass",
		"board_y": 2.8,
		"board_z": -3.2,
		"sink": 0.25,
		"back_wall": true,
	},
	"steel_shutter": {
		"whole": "res://assets/models/world_one/ph_steel_shutter.glb",
		"broken": "res://assets/models/world_one/ph_steel_shutter_folded.glb",
		"loose": "",
		"size": Vector3(5.6, 6.4, 0.6),
		"sound": "destructible_scrap",
		"board_y": 2.8,
		"board_z": -3.2,
		"sink": 0.25,
		"back_wall": true,
	},
	"valve_door": {
		"whole": "res://assets/models/world_one/valve_door.glb",
		"broken": "",
		"loose": "",
		"size": Vector3(12.0, 6.5, 1.1),
		"sound": "destructible_scrap",
		"board_y": 3.0,
		"board_z": -3.4,
		"sink": 0.3,
		"back_wall": true,
	},
	"gate_boards": {
		"whole": "res://assets/models/world_one/head_gate_board.glb",
		"broken": "",
		"loose": "",
		"repeat_x": 2,
		"size": Vector3(5.96, 4.96, 0.45),
		"sound": "destructible_wood",
		"board_y": 2.4,
		"board_z": -3.0,
		"sink": 0.2,
		"back_wall": true,
	},
	"crust_wall": {
		"whole": "res://assets/models/world_two/sink_crust_wall.glb",
		"broken": "",
		"loose": "res://assets/models/world_two/sink_crust_wall_plates.glb",
		"ring": "res://assets/models/world_two/sink_crust_wall_ring.glb",
		"size": Vector3(10.0, 7.97, 2.6),
		"sound": "destructible_rock",
		"board_y": 3.0,
		"board_z": -3.6,
		"sink": 0.35,
		"back_wall": true,
	},
	"caisson_plate": {
		"whole": "res://assets/models/world_two/sink_caisson_plate.glb",
		"broken": "res://assets/models/world_two/sink_caisson_plate_torn.glb",
		"loose": "",
		"size": Vector3(6.1, 5.0, 0.8),
		"sound": "destructible_scrap",
		"board_y": 2.5,
		"board_z": -3.2,
		"sink": 0.25,
		"back_wall": true,
	},
	"plank_dam": {
		"whole": "res://assets/models/world_two/sink_plank_dam.glb",
		"broken": "",
		"loose": "",
		"size": Vector3(12.6, 4.6, 2.75),
		"sound": "destructible_wood",
		"board_y": 2.4,
		"board_z": -3.8,
		"sink": 0.3,
		"back_wall": true,
	},
}


static func known(id: String) -> bool:
	return id == OWN or FRONTS.has(id)


static func from_spec(spec: Dictionary) -> Dictionary:
	var id := String(spec.get("front", ""))
	if id.is_empty():
		return {}
	if not known(id):
		push_warning("secret_fronts: unknown front '%s'" % id)
		return {}
	var out := {"front": id}
	if id == OWN:
		var raw: Variant = spec.get("size", [6.0, 5.0, 1.0])
		if raw is Vector3:
			out["size"] = raw
		elif raw is Array and (raw as Array).size() >= 3:
			out["size"] = Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
		else:
			out["size"] = Vector3(6.0, 5.0, 1.0)
	else:
		var row: Dictionary = FRONTS[id]
		out["size"] = row["size"]
	return out


static func size_of(info: Dictionary) -> Vector3:
	if info.has("size") and info["size"] is Vector3:
		return info["size"]
	var id := String(info.get("front", ""))
	if FRONTS.has(id):
		return FRONTS[id]["size"]
	return Vector3(6.0, 5.0, 1.0)


static func board_at(info: Dictionary) -> Vector3:
	var id := String(info.get("front", ""))
	var sz := size_of(info)
	if id == OWN:
		return Vector3(0.0, minf(sz.y * 0.5, 3.2), -(sz.z * 0.5 + 0.35))
	var row: Dictionary = FRONTS.get(id, {})
	return Vector3(0.0, float(row.get("board_y", DEFAULT_BOARD_Y)), float(row.get("board_z", -DEFAULT_BOARD_BACK)))


static func copy_row_fields(dst: Dictionary, spot: Dictionary, parent: Dictionary = {}) -> void:
	var front := String(spot.get("front", parent.get("front", "")))
	if front.is_empty():
		return
	dst["front"] = front
	if spot.has("size"):
		dst["size"] = spot["size"]
	elif parent.has("size"):
		dst["size"] = parent["size"]


static func build(site: Node3D, info: Dictionary, make_wall: Callable) -> Dictionary:
	var id := String(info.get("front", ""))
	var sz := size_of(info)
	var row: Dictionary = FRONTS.get(id, {})
	var sink := float(row.get("sink", DEFAULT_SINK))
	var mid_y := sz.y * 0.5 - sink
	var wall: Node3D = make_wall.call(site, sz, Vector3(0.0, mid_y, 0.0))
	wall.name = "FrontWall"
	var whole_root: Node3D = null
	var broken_path := String(row.get("broken", ""))
	var loose_path := String(row.get("loose", ""))
	var ring_path := String(row.get("ring", ""))
	var repeat_x := maxi(1, int(row.get("repeat_x", 1)))
	var back_pos := board_at(info)

	if id != OWN:
		var whole_path := String(row.get("whole", ""))
		if whole_path != "" and ResourceLoader.exists(whole_path):
			whole_root = _fit_piece(whole_path, sz, repeat_x)
			whole_root.name = "FrontWhole"
			# Seated relative to wall center (mid_y), bottom sits flush at local y = -sink.
			whole_root.position = Vector3(0.0, -sz.y * 0.5, 0.0)
			wall.add_child(whole_root)
		if ring_path != "" and ResourceLoader.exists(ring_path):
			var ring_node := _make_instance(ring_path)
			if ring_node != null:
				ring_node.name = "FrontRing"
				ring_node.position = Vector3(0.0, -sink, 0.0)
				site.add_child(ring_node)
		if bool(row.get("back_wall", true)):
			var back := MeshInstance3D.new()
			back.name = "FrontBackWall"
			var bm := BoxMesh.new()
			bm.size = Vector3(maxf(sz.x * 0.72, 6.2), maxf(sz.y * 0.85, 5.2), BACK_WALL_THICK)
			back.mesh = bm
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = BACK_WALL_COLOUR
			bmat.roughness = 0.94
			back.material_override = bmat
			back.position = Vector3(0.0, bm.size.y * 0.5 - sink, back_pos.z - BACK_WALL_THICK * 0.5 - 0.08)
			site.add_child(back)

	var board_node := Node3D.new()
	board_node.name = "FrontBoardMount"
	board_node.position = back_pos
	board_node.visible = false
	site.add_child(board_node)

	return {
		"front": id,
		"size": sz,
		"sink": sink,
		"wall": wall,
		"whole": whole_root,
		"broken_path": broken_path,
		"loose_path": loose_path,
		"repeat_x": repeat_x,
		"sound": String(row.get("sound", "destructible_rock")),
		"board_node": board_node,
		"opened": false,
	}


static func break_open(site: Node3D, state: Dictionary, sfx_parent: Node = null, stream_lookup: Callable = Callable()) -> void:
	if bool(state.get("opened", false)):
		return
	state["opened"] = true
	var sz: Vector3 = state.get("size", Vector3(6.0, 5.0, 1.0))
	var sink := float(state.get("sink", DEFAULT_SINK))
	var repeat_x := maxi(1, int(state.get("repeat_x", 1)))
	var broken_path := String(state.get("broken_path", ""))
	if broken_path != "" and ResourceLoader.exists(broken_path):
		var broken := _fit_piece(broken_path, sz, repeat_x)
		broken.name = "FrontBroken"
		broken.position = Vector3(0.0, -sink, 0.0)
		site.add_child(broken)
	var loose_path := String(state.get("loose_path", ""))
	if loose_path != "" and ResourceLoader.exists(loose_path):
		var holder := Node3D.new()
		holder.name = "FrontLoose"
		holder.position = Vector3(0.0, -sink, 0.0)
		site.add_child(holder)
		for i in LOOSE_OFFSETS.size():
			var piece := _make_instance(loose_path)
			if piece == null:
				break
			piece.position = LOOSE_OFFSETS[i]
			piece.rotation.y = float(i) * 1.13
			holder.add_child(piece)
	var board_node: Node3D = state.get("board_node")
	if board_node != null and is_instance_valid(board_node):
		board_node.visible = true
	var sound_id := String(state.get("sound", ""))
	if sound_id != "" and sfx_parent != null and is_instance_valid(sfx_parent) and stream_lookup.is_valid():
		var stream: AudioStreamWAV = stream_lookup.call(sound_id)
		if stream != null:
			var p := AudioStreamPlayer3D.new()
			p.name = "FrontBreakSfx"
			p.stream = stream
			p.bus = "SFX"
			p.volume_db = -4.0
			p.unit_size = 18.0
			p.max_distance = 80.0
			sfx_parent.add_child(p)
			p.play()
			p.finished.connect(p.queue_free)


# Compute the union AABB of all MeshInstance3D descendants in root-local space.
static func local_aabb(root_node: Node3D) -> AABB:
	var out := AABB()
	var found := false
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := _rel_xf(root_node, mi)
		var box := xf * mi.mesh.get_aabb()
		out = box if not found else out.merge(box)
		found = true
	return out


static func _fit_piece(path: String, target: Vector3, repeat_x: int) -> Node3D:
	var holder := Node3D.new()
	var cell_w := target.x / float(maxi(1, repeat_x))
	for i in maxi(1, repeat_x):
		var inst := _make_instance(path)
		if inst == null:
			continue
		var aabb := local_aabb(inst)
		if aabb.size.x > 0.001 and aabb.size.y > 0.001 and aabb.size.z > 0.001:
			var sx := cell_w / aabb.size.x
			var sy := target.y / aabb.size.y
			var sz := target.z / aabb.size.z
			var center_x := aabb.position.x + aabb.size.x * 0.5
			var center_z := aabb.position.z + aabb.size.z * 0.5
			var min_y := aabb.position.y
			var slot := Node3D.new()
			slot.scale = Vector3(sx, sy, sz)
			inst.position = Vector3(-center_x, -min_y, -center_z)
			slot.add_child(inst)
			slot.position = Vector3(-target.x * 0.5 + (float(i) + 0.5) * cell_w, 0.0, 0.0)
			holder.add_child(slot)
		else:
			holder.add_child(inst)
	return holder


static func _make_instance(path: String) -> Node3D:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as Node3D


static func _rel_xf(root_node: Node, target: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != root_node:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
