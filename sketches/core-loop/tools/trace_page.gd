extends RefCounted

# Every kind of ground trace on its ground, seen from 5, 15 and 40 metres, on one page:
#   node scripts/look-walk.mjs DIR --stage=1 --turns=0 --at="18,-60,0" --tour="run res://tools/trace_page.gd"
# Writes DIR/traces.jpg, and DIR/knocks-*.jpg from a lens that rolls past the wall at 24 m/s. The marks are laid for the
# page alone, on the Dam's dust, on its concrete, and on a grey wall that is put up for them.

const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")

const DISTANCES := [5.0, 15.0, 40.0]
const CELL := Vector2i(960, 540)
const HIGH_M := 2.2
const DUST := Vector2(18, -40)
const CANAL := Vector2(131, -155)
# The wall stands beside a lane, as a ball would pass it.
const WALL := Vector2(9, -40)
const WALL_SIZE := Vector3(1.0, 5.0, 26.0)
const LANE_M := 7.0

const ON_DUST := [
	{"id": "track", "kind": "track", "points": [[0, -2], [1.5, 24], [-3, 52]]},
	{"id": "skid", "kind": "skid", "at": [0, 14], "yaw_deg": 0, "beside": "grease", "beside_at": [2.2, 6]},
	{"id": "stop", "kind": "stop", "at": [0, 0], "yaw_deg": 0, "beside": "glove", "beside_at": [3, 1]},
	{"id": "circle", "kind": "circle", "points": [[7, -8], [7.0, 12.0], [4.9, 16.9], [0.0, 19.0], [-4.9, 16.9], [-7.0, 12.0], [-4.9, 7.1], [-0.0, 5.0], [4.9, 7.1], [7.0, 12.0], [7, 30]]},
	{"id": "scratches", "kind": "scratches", "at": [0, 2], "yaw_deg": 0},
	{"id": "dent", "kind": "dent", "at": [0, 0], "yaw_deg": 0, "beside": "boot_print", "beside_at": [2.6, -1]},
]
const ON_CONCRETE := [
	{"id": "track", "kind": "track", "points": [[0, -2], [0, 40]]},
	{"id": "skid", "kind": "skid", "at": [0, 14], "yaw_deg": 0},
	{"id": "stop", "kind": "stop", "at": [0, 0], "yaw_deg": 0, "beside": "crumbs", "beside_at": [3, 1]},
	{"id": "scratches", "kind": "scratches", "at": [0, 2], "yaw_deg": 0},
]


static func run(game, terrain, _words: PackedStringArray) -> String:
	var tree: SceneTree = game.get_tree()
	var home: Node3D = terrain.geometry_root(terrain.stage)
	var own: Node3D = home.get_node("GroundTraces")
	own.visible = false
	var stand := Node3D.new()
	home.add_child(stand)
	var lens: Camera3D = game.camera.cam
	var eye := Camera3D.new()
	for key in ["environment", "attributes", "cull_mask", "near", "far"]:
		eye.set(key, lens.get(key))
	eye.fov = 75.0
	tree.root.add_child(eye)
	eye.current = true
	var rows: Array[Array] = []
	for row in ON_DUST:
		rows.append(await _row(tree, eye, terrain, stand, _moved(row, DUST, 0.0), DUST, Vector2(0, 1)))
	for row in ON_CONCRETE:
		rows.append(await _row(tree, eye, terrain, stand, _moved(row, CANAL, 0.0), CANAL, Vector2(0, 1)))
	var wall := _wall(terrain, stand)
	var beside := Vector2(WALL.x + WALL_SIZE.x * 0.5, WALL.y)
	var lane := Vector2(beside.x + LANE_M, WALL.y)
	var knocks := {"id": "knocks", "kind": "knocks", "at": [beside.x, beside.y], "yaw_deg": -90}
	var arrow := {"id": "arrow", "kind": "arrow", "at": [beside.x, beside.y], "yaw_deg": 0, "beside": "hello", "beside_at": [beside.x, beside.y - 3.0]}
	rows.append(await _row(tree, eye, terrain, stand, knocks, lane, Vector2(0, 1), beside))
	rows.append(await _row(tree, eye, terrain, stand, arrow, lane, Vector2(0, 1), beside))
	var day := _daylight(terrain, stand)
	rows.append(await _row(tree, eye, terrain, stand, knocks, lane, Vector2(0, 1), beside))
	var laid := _lay(terrain, stand, knocks)
	for k in 12:
		_look(eye, terrain, lane + Vector2(0, -44.0 + k * 4.0), lane + Vector2(0, 20.0))
		(await _shot(tree, 4)).save_jpg("%s/knocks-%02d.jpg" % [tree.out, k], 0.92)
	for node in [laid, day, wall, stand, eye]:
		node.queue_free()
	own.visible = true
	lens.current = true
	var page := Image.create(CELL.x * DISTANCES.size(), CELL.y * rows.size(), false, Image.FORMAT_RGB8)
	for r in rows.size():
		for c in DISTANCES.size():
			page.blit_rect(rows[r][c], Rect2i(Vector2i.ZERO, CELL), Vector2i(c * CELL.x, r * CELL.y))
	page.save_jpg("%s/traces.jpg" % tree.out, 0.92)
	return "%d rows" % rows.size()


# One kind from every distance. "at" is where the lens rolls to, "mark" what it looks at if that lies beside its way.
static func _row(tree: SceneTree, eye: Camera3D, terrain, stand: Node3D, row: Dictionary, at: Vector2, ahead: Vector2, mark := Vector2.INF) -> Array:
	var laid := _lay(terrain, stand, row)
	var out := []
	for far: float in DISTANCES:
		_look(eye, terrain, at - ahead * far, mark if mark.is_finite() else at + ahead * 4.0)
		var picture := await _shot(tree, 12)
		picture.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		out.append(picture)
	laid.free()
	return out


static func _lay(terrain, stand: Node3D, row: Dictionary) -> Node3D:
	return GroundTraces.build(stand, [row], terrain.ground_callable(terrain.stage), terrain.park_ground(terrain.stage).finish_at.bind("sand"), terrain.world())


static func _look(eye: Camera3D, terrain, from: Vector2, to: Vector2) -> void:
	var stand := Vector3(from.x, terrain.height(from.x, from.y) + HIGH_M, from.y)
	eye.look_at_from_position(stand, Vector3(to.x, terrain.height(to.x, to.y) + 0.6, to.y))


static func _shot(tree: SceneTree, frames: int) -> Image:
	for frame in frames:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var picture := tree.root.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	return picture


static func _moved(row: Dictionary, to: Vector2, yaw_deg: float) -> Dictionary:
	var out := row.duplicate(true)
	var place := func(pair: Array) -> Array:
		var at := Vector2(pair[0], pair[1]).rotated(-deg_to_rad(yaw_deg)) + to
		return [at.x, at.y]
	for key in ["at", "beside_at"]:
		if out.has(key):
			out[key] = place.call(out[key])
	if out.has("points"):
		out["points"] = out["points"].map(place)
	else:
		out["yaw_deg"] = float(out["yaw_deg"]) + yaw_deg
	return out


static func _wall(terrain, stand: Node3D) -> MeshInstance3D:
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = WALL_SIZE
	wall.mesh = box
	wall.material_override = SpillwayScenery.w1_pbr_material("dam_concrete")
	stand.add_child(wall)
	wall.global_position = Vector3(WALL.x, terrain.height(WALL.x + 1.0, WALL.y) + WALL_SIZE.y * 0.5 - 0.6, WALL.y)
	return wall


# Daylight that falls on the wall from above, as through a hole in a roof.
static func _daylight(terrain, stand: Node3D) -> SpotLight3D:
	var day := SpotLight3D.new()
	day.light_color = Color(1.0, 0.95, 0.86)
	day.light_energy = 40.0
	day.spot_range = 60.0
	day.spot_angle = 30.0
	day.shadow_enabled = true
	stand.add_child(day)
	var foot := Vector3(WALL.x, terrain.height(WALL.x + 1.0, WALL.y), WALL.y)
	day.look_at_from_position(foot + Vector3(9.0, 26.0, 8.0), foot)
	return day
