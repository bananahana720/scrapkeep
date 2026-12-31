extends SceneTree
# No park ground holds a slit: a gap one or two grid points wide and deeper than SLIT_M. Two stamps laid edge to edge
# leave one at the seam, and a ball of 1 m radius falls in. The bake fills them (close_slits in
# tools/park_bake.gd, and in tools/camp_land.py for Camp).

const T := preload("res://tests/support/t.gd")
const Bake := preload("res://tools/park_bake.gd")
const Gate := preload("res://src/world/camp_gate.gd")
const PARK_ASSETS := "res://assets/park"

var _t


func _initialize() -> void:
	_t = T.new("park_slits_test")
	var maps := 0
	for map_id in DirAccess.get_directories_at(PARK_ASSETS):
		var path := "%s/%s/ground.bin" % [PARK_ASSETS, map_id]
		if not FileAccess.file_exists(path):
			continue
		maps += 1
		var slits := _slits(_ground(path))
		var rim := "%s/%s/rim.bin" % [PARK_ASSETS, map_id]
		if FileAccess.file_exists(rim):
			# Camp's solid beyond the rim is a file of its own. North of this line a ball has left and the run has begun.
			slits.append_array(_slits(_ground(rim), Gate.FAR_GONE_Z))
		_t.eq("%s has no slit" % map_id, slits, [])
	_t.check("found the park bakes", maps >= 7, str(maps))
	_planted()
	quit(_t.verdict())


func _planted() -> void:
	var cut := PackedFloat32Array()
	cut.resize(Bake.SIDE * Bake.SIDE)
	for j in range(300, 340):
		cut[_at(200, j)] = -9.0
		cut[_at(201, j)] = -6.0
		cut[_at(j, j)] = -9.0
		cut[_at(j, j + 1)] = -9.0
		for i in range(400, 403):
			cut[_at(i, j)] = -9.0
	_t.check("PLANTED: slits along the grid and across it are caught", _slits(cut).size() > 0)
	Bake.close_slits(cut)
	_t.eq("the bake closes them", _slits(cut), [])
	var open_points := 0
	var gully := 0
	for j in range(300, 340):
		for i in [200, 201, j]:
			open_points += int(not is_zero_approx(cut[_at(i, j)]))
		for i in range(400, 403):
			gully += int(is_equal_approx(cut[_at(i, j)], -9.0))
	_t.eq("level with their rims", open_points, 0)
	_t.check("a gully 8 m from rim to rim stays as laid out", gully >= 3 * 40 - 4, str(gully))


func _at(i: int, j: int) -> int:
	return j * Bake.SIDE + i


func _slits(ground: PackedFloat32Array, from_z := -INF) -> Array:
	var out := []
	var depths := Bake.slit_depths(ground)
	for k in depths.size():
		if depths[k] > Bake.SLIT_M and out.size() < 5 and float(k) / Bake.SIDE * 2.0 - 800.0 >= from_z:
			out.append("%.1f m at (%d, %d)" % [depths[k], (k % Bake.SIDE) * 2 - 800, (k / Bake.SIDE) * 2 - 800])
	return out


func _ground(path: String) -> PackedFloat32Array:
	var raw := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	return raw.get_buffer(Bake.SIDE * Bake.SIDE * 4).to_float32_array()
