extends SceneTree

const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

# The goal lamp's first place lies on a way one can roll: between the start of a park and that place no wall of rock
# stands across the straight line. The first place is the layout's first goal stop, or the Warden where it has none.
# It sees walls, not drops: a place hidden behind an edge counts as free.
# It finds walls, not drops: a place hidden behind an edge the ball rolls over counts as free, and so it does not say
# that the lamp is in sight from the start.
#
# PLANT --plant-no-first-stop -> [park_sinkhole: nothing stands between the start and the first lamp]

const STEP_M := 1.0
# Ground that climbs this much over FACE_M is a face the ball does not roll up.
const FACE_RISE := 3.0
const FACE_M := 3
# A face counts as a wall only if its top stands above the ground the ball has come over: the far edge of a gap one
# flies across is as low as the edge one left.
const BEHIND_M := 120
const TOP_M := 12

var _t := preload("res://tests/support/t.gd").new("goal_line_test")


func _initialize() -> void:
	_rule()
	for row: Dictionary in ParkDefs.PARKS:
		var id: String = row["map"]
		var layout := "res://src/world/park/%s.json" % id
		if not FileAccess.file_exists(ParkTerrain.bake_dir(id) + "/ground.bin") or not FileAccess.file_exists(layout):
			_t.skip("%s: nothing stands between the start and the first lamp" % id, "no baked ground")
			continue
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(layout))
		var stops: Array = park["landmark"].get("goal_stops", []).duplicate()
		if "--plant-no-first-stop" in OS.get_cmdline_user_args():
			stops.pop_front()
		var to: Array = park["landmark"]["at"] if stops.is_empty() else stops[0]["at"]
		var from: Array = park["spawn"]["at"]
		var wall := _wall(_heights(id, Vector2(from[0], from[1]), Vector2(to[0], to[1])))
		_t.check("%s: nothing stands between the start and the first lamp" % id, wall < 0, "lamp at %s, rock after %d m" % [str(to), wall])
	quit(_t.verdict())


func _rule() -> void:
	var flat := PackedFloat32Array()
	flat.resize(200)
	_t.eq("flat ground has no wall", _wall(flat), -1)
	var wall := flat.duplicate()
	var gap := flat.duplicate()
	for i in range(100, 200):
		wall[i] = 20.0
	for i in range(80, 120):
		gap[i] = -60.0
	_t.check("a rock face is a wall", _wall(wall) in range(95, 101), str(_wall(wall)))
	_t.eq("the far edge of a gap is none", _wall(gap), -1)


func _heights(id: String, from: Vector2, to: Vector2) -> PackedFloat32Array:
	var side := ParkTerrain.SIDE
	var file := FileAccess.open_compressed(ParkTerrain.bake_dir(id) + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var ground := file.get_buffer(side * side * 4).to_float32_array()
	var out := PackedFloat32Array()
	for k in int(from.distance_to(to) / STEP_M) + 1:
		var cell := (from.move_toward(to, k * STEP_M) + Vector2.ONE * ParkTerrain.HALF) / ParkTerrain.STEP
		var x := clampi(floori(cell.x), 0, side - 2)
		var z := clampi(floori(cell.y), 0, side - 2)
		var near := lerpf(ground[z * side + x], ground[z * side + x + 1], cell.x - x)
		var far := lerpf(ground[(z + 1) * side + x], ground[(z + 1) * side + x + 1], cell.x - x)
		out.append(lerpf(near, far, cell.y - z))
	return out


# Metres from the start to the first wall, -1 where there is none.
func _wall(line: PackedFloat32Array) -> int:
	for i in line.size() - FACE_M:
		if line[i + FACE_M] - line[i] <= FACE_RISE:
			continue
		var behind := -INF
		for k in range(maxi(0, i - BEHIND_M), i + 1):
			behind = maxf(behind, line[k])
		var top := -INF
		for k in range(i, mini(line.size(), i + TOP_M)):
			top = maxf(top, line[k])
		if top > behind + FACE_RISE:
			return i
	return -1
