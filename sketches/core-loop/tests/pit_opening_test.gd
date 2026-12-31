extends SceneTree
# guards: src/world/smash_kits.gd _filled
# guards: src/world/scene_set.gd setup
# guards: src/world/kit_dressing.gd place

# What a ball meets in the Pit's first seconds, held against the baked ground.
# 1. The rim gateway leaves the road free, with room to both sides and overhead, and every leg reaches into the ground.
# 2. The windrow lies on the bank the ball rolls on: nowhere more than a hand above it, its edges under it.
# 3. Light things to smash stand near the start, off the main line and off the carts' tracks, on the ground, and a ball at
#    a rolling pace goes through each.
# PLANT --plant-low-gate -> [the road under the gateway is free]
# PLANT --plant-deep-bank -> [lies on its bank]
# PLANT --plant-on-line -> [stands off the main line]

const T := preload("res://tests/support/t.gd")
const GraphTool := preload("res://tools/park_graph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const SceneSet := preload("res://src/world/scene_set.gd")
const KitDressing := preload("res://src/world/kit_dressing.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const MineTrack := preload("res://src/world/mine_track.gd")

const MAP := "park_pit"
const ROAD_HALF_M := 4.0
const ROAD_HIGH_M := 7.0
const BANK_PROUD_M := 0.4
const NEAR_START_M := 300.0
const LIGHT_LEAST := 8
const LINE_CLEAR_M := 6.0
const CART_CLEAR_M := 1.6
const SEAT_M := 0.3
const ROLL_MPS := 12.0

var t := T.new("pit_opening_test")
var _grid: PackedFloat32Array
var _park: Dictionary
var _start: Vector2


func _check(label: String, ok: bool, detail := "") -> void:
	var _ok := t.check(label, ok, detail)


func height(x: float, z: float) -> float:
	return Terrain.grid_height(_grid, x, z)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_grid = GraphTool.load_bake("res://assets/park/" + MAP)["ground"]
	_park = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % MAP))
	_start = Vector2(_park.spawn.at[0], _park.spawn.at[1])
	_gateway()
	_windrow()
	_smashables()
	quit(t.verdict())


func _points(view: MeshInstance3D, to: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in view.mesh.get_surface_count():
		var points: PackedVector3Array = view.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		out.append_array(to * points)
	return out


func _gateway() -> void:
	var rows := SceneSet.rows_of(MAP).filter(func(r: Dictionary) -> bool: return r.id == "rim_gate")
	if not t.eq("one gateway stands on the rim", rows.size(), 1):
		return
	var place := SceneSet.new()
	root.add_child(place)
	place.setup(rows[0], {"ground": height, "gravity": 20.0})
	_check("it stands ahead of the start, near enough to be the first thing seen",
		place.position.z - _start.y > 10.0 and place.position.z - _start.y < 60.0, str(place.position))
	var sunk := 3.0 if T.plant_active("--plant-low-gate") else 0.0
	var inside := {}
	for view: MeshInstance3D in place.find_children("*", "MeshInstance3D", true, false):
		var lowest := Vector3.INF
		for p in _points(view, view.global_transform):
			lowest = p if p.y < lowest.y else lowest
			if view.visible and absf(p.x - _start.x) < ROAD_HALF_M and p.y - sunk - height(p.x, p.z) < ROAD_HIGH_M:
				inside[view.name] = int(inside.get(view.name, 0)) + 1
		if String(view.name).begins_with("post"):
			_check("%s reaches into the ground" % view.name, lowest.y < height(lowest.x, lowest.z) - 0.3, "%.1f m over it" % (lowest.y - height(lowest.x, lowest.z)))
	_check("the road under the gateway is free", inside.is_empty(), str(inside))
	place.free()


func _windrow() -> void:
	var rows := KitDressing.rows_in(_park).filter(func(r: Dictionary) -> bool: return String(r.model).ends_with("pit_windrow"))
	_check("the road has its windrow", rows.size() >= 3, str(rows.size()))
	for row: Dictionary in rows:
		var at := KitDressing.place(row, self)
		if T.plant_active("--plant-deep-bank"):
			at.origin.y += 0.5
		var scene: PackedScene = load("res://assets/models/%s.glb" % row.model)
		var model: Node3D = scene.instantiate()
		var most := -INF
		for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for p in _points(view, at * view.transform):
				most = maxf(most, p.y - height(p.x, p.z))
		model.free()
		_check("%s lies on its bank" % row.id, most > 0.1 and most <= BANK_PROUD_M, "%.2f m above it" % most)


func _smashables() -> void:
	# Without it nothing is dressed here, and nothing could be missing.
	EnemyCampBodies.set_surface_applier(CampSurfaces.apply_to_node)
	CampSurfaces.clear_errors()
	var rows := SmashKits.rows(_park.destructible_rows, height, true)
	_check("every breakable has its finish", CampSurfaces.last_errors().is_empty(), str(CampSurfaces.last_errors()))
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build(rows, {"cruise": 14.0})
	var light := 0
	for row: Dictionary in rows:
		if not (row.at is Vector3) or Vector2(row.at.x, row.at.z).distance_to(_start) > NEAR_START_M:
			continue
		light += 1
		var half := Vector2(row.size.x, row.size.z).length() * 0.5
		var line := 9.0 if T.plant_active("--plant-on-line") else 0.0
		_check("%s stands off the main line" % row.id, absf(row.at.x - line) - half >= LINE_CLEAR_M, "%.1f m" % (absf(row.at.x) - half))
		_check("%s stands off the carts' tracks" % row.id, _cart_gap(Vector2(row.at.x, row.at.z)) - half >= CART_CLEAR_M,
			"%.1f m" % (_cart_gap(Vector2(row.at.x, row.at.z)) - half))
		_check("%s has a whole and a broken model" % row.id, row.get("visual") != null and row.get("remains") != null)
		var lean := Basis(Vector3.UP, deg_to_rad(row.yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(row.get("pitch_deg", 0.0)))
		var off := 0.0
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				var foot: Vector3 = row.at + lean * (row.size * Vector3(x, -0.5, z))
				off = maxf(off, absf(foot.y - height(foot.x, foot.z)))
		_check("%s stands on the ground" % row.id, off < SEAT_M, "%.2f m off" % off)
		_check("a light ball at %d m/s goes through %s" % [int(ROLL_MPS), row.id], pieces.gives_way(row.id, ROLL_MPS, 1))
	_check("there is something to smash near the start", light >= LIGHT_LEAST, "%d things" % light)
	pieces.free()


func _cart_gap(at: Vector2) -> float:
	var best := INF
	var falls: Array = _park.fall_rows
	for row: Dictionary in falls:
		if row.kind != "rail_cart":
			continue
		var bends := PackedVector2Array()
		for key: String in ["via", "switch"]:
			if row.has(key):
				var _more := bends.append(Vector2(row[key][0], row[key][1]))
		var yaw := deg_to_rad(row.yaw_deg)
		for along in int(row.roll_m):
			best = minf(best, MineTrack.way(Vector2(row.at[0], row.at[1]), bends, Vector2(sin(yaw), cos(yaw)), along).distance_to(at))
	return best
