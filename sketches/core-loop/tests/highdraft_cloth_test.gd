extends SceneTree

# The sailcloth on the landing curves of the high decks lies on its ground: no stone comes through it anywhere, and
# nowhere does it hang so high that a ball seems to sink into it. Cloth that hangs lower at its foot must be caught.
# A terrace that stands on a deck has walls. Cloth, planks and the canvas of a fast lane end at their foot.

const T := preload("res://tests/support/t.gd")
const Cloth := preload("res://src/presentation/highdraft_cloth.gd")
const Parks := preload("res://src/core/park_defs.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const DeckGround := preload("res://src/world/park/deck_ground.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Terrain := preload("res://src/world/terrain.gd")

const STAGE := 5
const BOWL := "Sheet_net_bowl_deck_"
const SHEETS := 12
const SINKS_M := 0.4
const SHARES := [Vector3(1, 0, 0), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5), Vector3.ONE / 3.0]

const DECK := "loom_deck"
const CANVAS := "loom_kite_canvas"
# A deck rises at most this much along each metre. A wall is steeper.
const STEEP := 0.7
# A pair of planks leans no more than this along the edge it lies on.
const LEANS := 0.15

var _terraces: Array[Dictionary] = []
var _t := T.new("highdraft_cloth_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var terrain := Terrain.new(Parks)
	terrain.build(world)
	var ground: Callable = terrain.ground_callable(STAGE)
	var park: Dictionary = terrain.maps[STAGE - 1].park
	for terrace: Dictionary in DeckGround.terraces(park["park_rows"]):
		terrace["length"] += 2.0 * DeckGround.WALL_FOOT_M
		terrace["width"] += 2.0 * DeckGround.WALL_FOOT_M
		_terraces.append(terrace)
	_t.eq("the loom's rim and the tram's head are the terraces", _terraces.size(), 2)
	var cloth := Cloth.build(world, terrain.maps[STAGE - 1], ground)
	var sheets := cloth.find_children("Sheet_*", "MeshInstance3D", true, false)
	_t.eq("a sheet for each landing curve and eight round the bowl", sheets.size(), SHEETS)
	var low := []
	var high := []
	for sheet: MeshInstance3D in sheets:
		var gaps := _gaps(sheet, ground, 0.0)
		if gaps[0] < 0.0:
			low.append("%s %.2f m" % [sheet.name, gaps[0]])
		if gaps[1] > SINKS_M:
			high.append("%s %.2f m" % [sheet.name, gaps[1]])
	_t.check("no ground stands above the cloth", low.is_empty(), str(low))
	_t.check("the cloth lies close on the ground", high.is_empty(), str(high))
	var bowl := sheets.filter(func(sheet: Node) -> bool: return String(sheet.name).begins_with(BOWL))
	_t.check("planted: a foot that hangs half a metre lower is caught",
		bowl.size() == 8 and bowl.all(func(sheet: MeshInstance3D) -> bool: return _gaps(sheet, ground, 0.5)[0] < 0.0))
	_walls(sheets, cloth, park["park_rows"].filter(func(row: Dictionary) -> bool: return row["id"] == DECK)[0], ground)
	_canvas(world, terrain.maps[STAGE - 1], ground)
	world.free()
	quit(_t.verdict())


func _walls(sheets: Array, cloth: Node3D, loom: Dictionary, ground: Callable) -> void:
	var at_wall := sheets.filter(func(sheet: MeshInstance3D) -> bool: return _pieces_at_walls(sheet.mesh) > 0)
	_t.eq("one sheet reaches a terrace", at_wall.map(func(sheet: Node) -> String: return sheet.name), ["Sheet_loom_apron"])
	_t.eq("no cloth climbs a wall", at_wall.filter(func(sheet: MeshInstance3D) -> bool: return _steepest(sheet.mesh, Callable()) > STEEP).size(), 0)
	_t.check("planted: cloth laid on the ground of the terrace is caught",
		at_wall.all(func(sheet: MeshInstance3D) -> bool: return _steepest(sheet.mesh, ground) > STEEP))
	var seats: Array[Transform3D] = []
	for view: MultiMeshInstance3D in cloth.find_children("hd_deck_edge_*", "MultiMeshInstance3D", true, false):
		seats.append_array(view.get_meta("seats").filter(func(seat: Transform3D) -> bool: return _beside_terrace(seat.origin)))
	_t.check("the planks of an edge pass a terrace level", not seats.is_empty() and _leaning(seats) == 0, "%d of %d lean" % [_leaning(seats), seats.size()])
	_t.check("planted: planks laid on the ground of the terrace are caught", _leaning(Cloth.edge_pieces(loom, ground)["hd_deck_edge"]) > 0)


# A plank this near reaches the terrace, or the next one does.
func _beside_terrace(at: Vector3) -> bool:
	return _terraces.any(func(f: Dictionary) -> bool: return f["at"].distance_to(Vector2(at.x, at.z)) < f["length"] * 0.5 + Cloth.TILE_M)


func _leaning(seats: Array[Transform3D]) -> int:
	return seats.filter(func(seat: Transform3D) -> bool: return absf(seat.basis.x.normalized().y) > LEANS).size()


# The canvas over a fast lane that a terrace stands on. The top of the terrace is fast too, so canvas lies there as well.
func _canvas(world: Node3D, map, ground: Callable) -> void:
	var row: Dictionary = map.contraptions.filter(func(r: Dictionary) -> bool: return r["id"] == CANVAS)[0]
	for ends: bool in [true, false]:
		var lane := row.duplicate(true)
		lane["ends_at_walls"] = ends
		map.contraptions = [lane]
		var works := Contraptions.new()
		world.add_child(works)
		works.setup(map, ground, 14.0, 26.0)
		var canvas := (works.get_node("GlazeSheen") as MeshInstance3D).mesh
		var steep := _steepest(canvas, Callable())
		_t.check("the canvas %s" % ("ends at the terrace's walls" if ends else "without the field climbs them (planted)"),
			_pieces_at_walls(canvas) > 0 and (steep < STEEP) == ends, "steepest %.2f" % steep)
		works.free()


# Pieces with a corner on a terrace or at its foot.
func _pieces_at_walls(mesh: Mesh) -> int:
	var count := 0
	for piece: Array in _pieces(mesh):
		count += int(_on_terrace(piece))
	return count


# The steepest piece near a terrace: metres up for each metre along. With a `ground` the mesh is laid on that first.
func _steepest(mesh: Mesh, ground: Callable) -> float:
	var most := 0.0
	for piece: Array in _pieces(mesh):
		if not _on_terrace(piece):
			continue
		if ground.is_valid():
			piece = piece.map(func(p: Vector3) -> Vector3: return ground.call(p.x, p.z, Cloth.LIFT_M))
		var up: Vector3 = (piece[1] - piece[0]).cross(piece[2] - piece[0])
		if up.length() > 0.001:
			most = maxf(most, Vector2(up.x, up.z).length() / maxf(absf(up.y), 0.001))
	return most


func _pieces(mesh: Mesh) -> Array:
	var rows: Array = mesh.surface_get_arrays(0)
	var points: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
	var out := []
	for i in range(0, order.size(), 3):
		out.append([points[order[i]], points[order[i + 1]], points[order[i + 2]]])
	return out


func _on_terrace(piece: Array) -> bool:
	return _terraces.any(func(f: Dictionary) -> bool: return piece.any(func(p: Vector3) -> bool: return ParkStamps.inside(f, p.x, p.z)))


# How far the sheet lies over the ground under it, at the least and at the most. `sunk` lowers its last metres.
func _gaps(sheet: MeshInstance3D, ground: Callable, sunk: float) -> Array:
	var rows: Array = sheet.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var ways: PackedVector2Array = rows[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
	var least := INF
	var most := -INF
	for i in range(0, order.size(), 3):
		for share: Vector3 in SHARES:
			var in_m := 0.0
			var at := Vector3.ZERO
			for k in 3:
				in_m += ways[order[i + k]].y * share[k]
				at += points[order[i + k]] * share[k]
			if _terraces.any(func(f: Dictionary) -> bool: return ParkStamps.inside(f, at.x, at.z)):
				continue
			if in_m < Cloth.FOOT_M:
				at.y -= sunk
			var gap: float = at.y - (ground.call(at.x, at.z, 0.0) as Vector3).y
			least = minf(least, gap)
			most = maxf(most, gap)
	return [least, most]
