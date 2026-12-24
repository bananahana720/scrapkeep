extends SceneTree

# The sailcloth on the landing curves of the high decks lies on its ground: no stone comes through it anywhere, and
# nowhere does it hang so high that a ball seems to sink into it. Cloth that hangs lower at its foot must be caught.
# A terrace that stands on the edge of a cloth has walls, and there the cloth climbs up its side.

const T := preload("res://tests/support/t.gd")
const Cloth := preload("res://src/presentation/highdraft_cloth.gd")
const Parks := preload("res://src/core/park_defs.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const Terrain := preload("res://src/world/terrain.gd")

const STAGE := 5
const BOWL := "Sheet_net_bowl_deck_"
const SHEETS := 12
const SINKS_M := 0.4
# Nearer to the foot than this the ground ends in steps, and the cloth reaches out over them.
const STEPS_M := 3.0
const SHARES := [Vector3(1, 0, 0), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5), Vector3.ONE / 3.0]

# The cloth's cells are this long, so a wall lifts it from so far away.
const CELL_M := Cloth.CELL_M
const WALL_M := 1.0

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
	for row: Dictionary in terrain.maps[STAGE - 1].park["park_rows"]:
		if row["stamp"] == "plateau" and float(row["size"][1]) > WALL_M:
			var wide := row.duplicate(true)
			wide["size"][0] += 2.0 * CELL_M
			wide["size"][2] += 2.0 * CELL_M
			_terraces.append(ParkStamps.frame(wide))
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
	world.free()
	quit(_t.verdict())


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
			if in_m < 0.0 or _terraces.any(func(f: Dictionary) -> bool: return ParkStamps.inside(f, at.x, at.z)):
				continue
			if in_m < Cloth.FOOT_M:
				at.y -= sunk
			var gap: float = at.y - (ground.call(at.x, at.z, 0.0) as Vector3).y
			least = minf(least, gap)
			if in_m > STEPS_M:
				most = maxf(most, gap)
	return [least, most]
