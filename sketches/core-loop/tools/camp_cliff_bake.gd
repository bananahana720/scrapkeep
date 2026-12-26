extends SceneTree

# Cuts Camp's canyon walls from its ground (tools/camp_land.py) the way tools/park_cliff_bake.gd
# does for a park, and lays the stones at their feet. Writes into assets/park/camp/:
# cliffs.res, cliff_mask.bin, rubble.bin, brush.json and cliffs.json, and cuts the walls in solid.bin and
# rim.bin out of the same rock.
#
#   godot --headless --path sketches/core-loop --script res://tools/camp_cliff_bake.gd

const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CliffMesher := preload("res://tools/cliff_mesher.gd")
const ParkBake := preload("res://tools/park_cliff_bake.gd")
const ParkRubble := preload("res://tools/park_rubble.gd")
const Layout := preload("res://src/world/camp_layout.gd")
const Scrap := preload("res://src/world/camp_scrap.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")

const DIR := "res://assets/park/camp"
const SALT := 0xca47
# Nobody sees the back of the rock, so it stays plain ground.
const DRAWN_M := 430.0
const NEAR_M := [150.0, 260.0]
# Along the top edge of the canyon the drawn rock keeps to the plain ground: the hollows of the face came
# out behind the edge there, with sky under what was left of it. So far down the wall this holds, and from
# so far down the wall is broken as deep as everywhere.
const RIM_CALM_M := 1.5
const RIM_LOOSE_M := 5.0
const RIM_CALM := 0.98
# Not on a ledge further down: within this many metres of the top edge the ground rises no more than this.
const RIM_ROUND_M := 16.0
const RIM_RISE_M := 5.0
const PULLED_M := 12.0
# As FLOOR in camp_land.py: so far the ground is drawn in half metres.
const FLOOR_M := 128.0
const THREADS := 7
const SOLID_M := 192.0
const SOLID_SIDE := 385
const STREWN := 60000
# Tries for the small stones the ball pushed aside, all within this far of the middle.
const PUSHED := 170000
const PUSHED_M := 92.0
const BRUSH := 760
# Up on the plateau sand and the bare foot of the walls round it meet in a hard line. This far out and this high, broken stone lies on it.
const SEAM_M := 146.0
const SEAM_UP_M := 20.0
const SEAM_CELL_M := 0.5
const SEAM_CELLS := 760
const SEAM_FLAT := 0.5
# How far sand has blown up onto the rock from there.
const DRIFT_M := 5.0


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	var ground := read_ground()
	if ground == null:
		printerr("camp_cliff_bake: no ground in %s, run tools/camp_land.py first" % DIR)
		quit(1)
		return
	_keep_rim(ground)
	var tiles: Array[Vector3i] = []
	for z in ParkBake.TILES:
		for x in ParkBake.TILES:
			var away := _away(x, z)
			if away < DRAWN_M:
				tiles.append(Vector3i(x, z, _fineness(away)))
	var built: Array = []
	built.resize(tiles.size())
	# Wider blocks than a park's: narrow ones stand along Camp's rim like the teeth of a castle.
	var kind: Dictionary = CliffShape.ROCKS.sandstone.duplicate()
	kind.joints_m = [3.6, 9.5]
	var job := WorkerThreadPool.add_group_task(func(at: int) -> void:
		var tile := tiles[at]
		var mixed := false
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			mixed = mixed or _fineness(_away(tile.x + side.x, tile.y + side.y)) != tile.z
		var mesher := CliffMesher.new(CliffShape.new(ground, kind, SALT))
		if mesher.build(tile.x, tile.y, tile.z, mixed):
			built[at] = mesher
	, built.size(), THREADS, false, "camp cliffs")
	WorkerThreadPool.wait_for_group_task_completion(job)
	var drawn := {}
	for tile in tiles:
		drawn[Vector2i(tile.x, tile.y)] = true
	var mask := ground.mask()
	for k in mask.size():
		var spot := Vector2i(k % CliffShape.SIDE, k / CliffShape.SIDE) * int(CliffShape.STEP) / int(CliffMesher.TILE_M)
		if not drawn.has(spot):
			mask[k] = 0
	var plain := CliffShape.new(ground, kind, SALT)
	var where := _cut_where(ground)
	var fine := _uncut(plain, where)
	var rocks := built.filter(func(tile) -> bool: return tile != null)
	var soil := _soil(mask)
	var seen := rocks.map(func(tile) -> Array: return [tile.points, tile.faces]) + soil
	var solid := _cut(fine, SOLID_SIDE, 1.0, seen, where)
	var rim := _cut(_floats("rim.bin", CliffShape.SIDE), CliffShape.SIDE, CliffShape.STEP, seen, where)
	var seam := _seam(rocks, soil)
	var drift := _drift(seam)
	var meshes: Array[ArrayMesh] = []
	var places := PackedVector3Array()
	var triangles := 0
	var blocks := {}
	for at in built.size():
		if built[at] != null:
			triangles += built[at].faces.size() / 3
			# Camp's rock has no use for how bare a wall is. That place tells camp_rock.gdshader where sand has blown over it.
			# The strips that close a tile's border come after the rock's own points and have no such place.
			for p in built[at].bare.size():
				built[at].bare[p] = _drift_at(drift, built[at].points[p])
			blocks.get_or_add(Vector2i(tiles[at].x, tiles[at].y) / ParkBake.JOINED, []).append(built[at])
	for block: Vector2i in blocks:
		var from := Vector3(block.x, 0.0, block.y) * ParkBake.JOINED * CliffMesher.TILE_M - Vector3(CliffShape.HALF, 0.0, CliffShape.HALF)
		meshes.append(CliffMesher.mesh_of(blocks[block], from))
		places.append(from)
	var pack := Resource.new()
	pack.set_meta(&"tiles", meshes)
	pack.set_meta(&"places", places)
	# The stones ask for a park's graph to keep off its lines. Camp has none.
	var none := ParkGraph.new()
	none.off = PackedInt32Array([0])
	_store("graph.bin", none.to_bytes())
	var stones: Array[PackedFloat32Array] = ParkRubble.new(ground, _nothing_built(), "camp").lay([]).filter(
		func(stone: PackedFloat32Array) -> bool: return Vector2(stone[0], stone[2]).length() < 230.0)
	_strew(ground, stones, fine)
	_push_aside(stones, fine)
	stones = _resting(stones, seam)
	_break_seam(stones, seam)
	var brush := _sow(fine)
	DirAccess.remove_absolute(DIR + "/graph.bin")
	var wrong := ResourceSaver.save(pack, DIR + "/cliffs.res", ResourceSaver.FLAG_COMPRESS)
	if wrong != OK or not _store("solid.bin", solid.to_byte_array()) or not _store("rim.bin", rim.to_byte_array()) or not _store("cliff_mask.bin", mask) or not _store("rubble.bin", ParkRubble.pack(stones)):
		printerr("camp_cliff_bake: cannot write into %s" % DIR)
		quit(1)
		return
	var list := FileAccess.open(DIR + "/brush.json", FileAccess.WRITE)
	list.store_string("[\n" + ",\n".join(brush.map(func(row: Array) -> String: return JSON.stringify(row))) + "\n]\n")
	list.close()
	var note := FileAccess.open(DIR + "/cliffs.json", FileAccess.WRITE)
	note.store_string(JSON.stringify({"ground_sha256": FileAccess.get_sha256(DIR + "/ground.bin"), "tiles": meshes.size(),
		"triangles": triangles, "stones": stones.size()}, "  ", true) + "\n")
	note.close()
	print("camp_cliff_bake: %d tiles, %d triangles, %d stones, %.1f MB in %.1f s" % [meshes.size(), triangles, stones.size(),
		FileAccess.get_file_as_bytes(DIR + "/cliffs.res").size() / 1048576.0, (Time.get_ticks_msec() - started) / 1000.0])
	quit(0)


# Tells the rock where the top edge is, see RIM_CALM_M.
static func _keep_rim(ground: CliffShape.Ground) -> void:
	var around := ceili(RIM_LOOSE_M / CliffShape.STEP)
	for k in ground.hem.size():
		if ground.hem[k] == 0 or ground.hem[k] == CliffShape.ON_WALL or ground.heights[k] < ground.foot[k] + 3.0 or not is_top(ground, k):
			continue
		ground.calm[k] = RIM_CALM
		if ground.hem[k] != CliffShape.ON_WALL - 1:
			continue
		for j in range(-around, around + 1):
			for i in range(-around, around + 1):
				var to := k + j * CliffShape.SIDE + i
				if to >= 0 and to < ground.hem.size() and ground.hem[to] == CliffShape.ON_WALL:
					ground.calm[to] = maxf(ground.calm[to], RIM_CALM * smoothstep(RIM_LOOSE_M, RIM_CALM_M, ground.heights[k] - ground.heights[to]))


static func is_top(ground: CliffShape.Ground, k: int) -> bool:
	var around := int(RIM_ROUND_M / CliffShape.STEP)
	for j in range(-around, around + 1, 2):
		for i in range(-around, around + 1, 2):
			var to := k + j * CliffShape.SIDE + i
			if to >= 0 and to < ground.heights.size() and ground.heights[to] > ground.heights[k] + RIM_RISE_M:
				return false
	return true


# Stones that rolled off the wall, thick on the slopes under it, cobbles in the wash, and a few
# small ones on the open floor where no rut runs.
static func _strew(ground: CliffShape.Ground, stones: Array[PackedFloat32Array], fine: PackedFloat32Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SALT
	var lumps := FastNoiseLite.new()
	lumps.seed = SALT
	lumps.frequency = 0.045
	var marks := Image.load_from_file(ProjectSettings.globalize_path(DIR + "/marks.png"))
	var mask := ground.mask()
	for k in STREWN:
		var x := rng.randf_range(-SOLID_M, SOLID_M - 2.0)
		var z := rng.randf_range(-SOLID_M, SOLID_M - 2.0)
		var i := int(x + SOLID_M)
		var j := int(z + SOLID_M)
		var at := j * SOLID_SIDE + i
		if mask[int((z + CliffShape.HALF) / CliffShape.STEP) * CliffShape.SIDE + int((x + CliffShape.HALF) / CliffShape.STEP)] > 120:
			continue
		var u := x + SOLID_M - i
		var v := z + SOLID_M - j
		var y := lerpf(lerpf(fine[at], fine[at + 1], u), lerpf(fine[at + SOLID_SIDE], fine[at + SOLID_SIDE + 1], u), v)
		var lean := Vector2(fine[at + 1] - fine[at], fine[at + SOLID_SIDE] - fine[at]).length()
		var mark := Color(0, 0, 0)
		if maxf(absf(x), absf(z)) < 127.0:
			mark = marks.get_pixel(int((x + 128.0) * 8.0), int((z + 128.0) * 8.0))
		var slope := smoothstep(0.10, 0.30, lean)
		var lump := 0.5 + 0.9 * lumps.get_noise_2d(x, z)
		var wash := mark.b * (1.0 - slope)
		var chance := maxf(slope * (0.25 + lump), maxf(wash * 0.7, 0.10 * smoothstep(0.55, 0.9, lump)))
		if rng.randf() > chance * (1.0 - smoothstep(0.12, 0.35, mark.r)):
			continue
		# Few big ones, many small ones.
		var most := lerpf(0.22, 2.9, slope * clampf(lump, 0.0, 1.0)) if wash < 0.3 else 0.5
		var size := clampf(lerpf(0.12, 0.27, slope) / pow(rng.randf_range(0.004, 1.0), 0.6), 0.12, most)
		var kind := rng.randi_range(0, 3) if size > 0.9 and rng.randf() < 0.6 else rng.randi_range(4, 7)
		stones.append(PackedFloat32Array([x, y - size * rng.randf_range(0.10, 0.22), z, size, kind, rng.randf()]))


# Along every rut and wheel mark lie the small stones that rolling squeezed out of it.
static func _push_aside(stones: Array[PackedFloat32Array], fine: PackedFloat32Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SALT + 7
	var lumps := FastNoiseLite.new()
	lumps.seed = SALT + 7
	lumps.frequency = 0.09
	var marks := Image.load_from_file(ProjectSettings.globalize_path(DIR + "/marks.png"))
	for k in PUSHED:
		var x := rng.randf_range(-PUSHED_M, PUSHED_M)
		var z := rng.randf_range(-PUSHED_M, PUSHED_M)
		var mark := marks.get_pixel(int((x + 128.0) * 8.0), int((z + 128.0) * 8.0))
		if mark.r < 0.015 or mark.r > 0.30 or mark.b > 0.6 or rng.randf() > 0.42 * smoothstep(-0.35, 0.5, lumps.get_noise_2d(x, z)):
			continue
		var i := int(x + SOLID_M)
		var j := int(z + SOLID_M)
		var at := j * SOLID_SIDE + i
		var y := lerpf(lerpf(fine[at], fine[at + 1], x + SOLID_M - i), lerpf(fine[at + SOLID_SIDE], fine[at + SOLID_SIDE + 1], x + SOLID_M - i), z + SOLID_M - j)
		var size := clampf(0.055 / pow(rng.randf_range(0.02, 1.0), 0.45), 0.055, 0.26)
		stones.append(PackedFloat32Array([x, y - size * 0.2, z, size, rng.randi_range(4, 7), rng.randf()]))


# 1 where the solid is cut: on every wall, over its rim as far as the drawn ground is pulled down with it, and
# beyond the floor, where the ground is drawn with wide faces.
static func _cut_where(ground: CliffShape.Ground) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(ground.hem.size())
	var around := int(PULLED_M / CliffShape.STEP)
	for k in out.size():
		if maxi(absi(k % CliffShape.SIDE - CliffShape.SIDE / 2), absi(k / CliffShape.SIDE - CliffShape.SIDE / 2)) * CliffShape.STEP > FLOOR_M:
			out[k] = 1
		if ground.hem[k] == 0:
			continue
		out[k] = 1
		if ground.hem[k] != CliffShape.ON_WALL - 1 or k < around * CliffShape.SIDE or k >= out.size() - around * CliffShape.SIDE:
			continue
		for j in range(-around, around + 1):
			for i in range(-around, around + 1):
				var to := k + j * CliffShape.SIDE + i
				if ground.heights[to] > ground.foot[k] + 3.0:
					out[to] = 1
	return out


# The solid ground a ball lies on, with the walls cut out of the rock as it is drawn: every point of the grid
# as high as the highest thing seen there, the rock or the ground drawn back behind it. Elsewhere it stays as camp_land.py laid it.
static func _cut(heights: PackedFloat32Array, side: int, step: float, seen: Array, where: PackedByteArray) -> PackedFloat32Array:
	var half := (side - 1) / 2
	var top := PackedFloat32Array()
	top.resize(heights.size())
	top.fill(-1000.0)
	for piece: Array in seen:
		var points: PackedVector3Array = piece[0]
		var faces: PackedInt32Array = piece[1]
		for f in range(0, faces.size(), 3):
			var a := points[faces[f]]
			var b := points[faces[f + 1]]
			var c := points[faces[f + 2]]
			var least := (a.min(b).min(c) - Vector3.ONE * 0.02) / step
			var most := a.max(b).max(c) / step
			var up := (c - a).cross(b - a)
			if absf(up.y) < 0.0001:
				continue
			for j in range(maxi(ceili(least.z), -half), mini(floori(most.z), half) + 1):
				for i in range(maxi(ceili(least.x), -half), mini(floori(most.x), half) + 1):
					var x := i * step
					var z := j * step
					# A little beside the point, where no edge of the ground's net runs: on an edge both faces would miss it.
					if Geometry2D.point_is_inside_triangle(Vector2(x + 0.007, z + 0.011), Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
						var k := (j + half) * side + i + half
						top[k] = maxf(top[k], a.y - ((x - a.x) * up.x + (z - a.z) * up.z) / up.y)
	var out := heights.duplicate()
	for k in out.size():
		if top[k] > -1000.0 and _mask_at(where, (k % side - half) * step, (k / side - half) * step) > 0.0:
			out[k] = top[k]
	return out


# Where the drawn ground gives way to the drawn rock, both lying flat enough to roll on: the middle of
# each such half metre ("at"), and what is seen from above everywhere ("top", with how flat it lies).
static func _seam(rocks: Array, ground: Array) -> Dictionary:
	var rock := _seen_from_above()
	for tile in rocks:
		_drop(rock, tile.points, tile.faces)
	var soil := _seen_from_above()
	for piece: Array in ground:
		_drop(soil, piece[0], piece[1])
	var out := PackedVector3Array()
	for j in SEAM_CELLS - 1:
		for i in SEAM_CELLS - 1:
			var k := j * SEAM_CELLS + i
			var spot := (Vector2(i, j) + Vector2.ONE) * SEAM_CELL_M - Vector2.ONE * SEAM_CELLS * SEAM_CELL_M * 0.5
			if maxf(absf(spot.x), absf(spot.y)) < SEAM_M or soil.top[k] < SEAM_UP_M or rock.lie[k] < SEAM_FLAT or soil.lie[k] < SEAM_FLAT:
				continue
			var mine: bool = rock.top[k] > soil.top[k]
			if mine != (rock.top[k + 1] > soil.top[k + 1]) or mine != (rock.top[k + SEAM_CELLS] > soil.top[k + SEAM_CELLS]):
				out.append(Vector3(spot.x, maxf(rock.top[k], soil.top[k]), spot.y))
	for k in soil.top.size():
		if rock.top[k] > soil.top[k]:
			soil.top[k] = rock.top[k]
			soil.lie[k] = rock.lie[k]
	return {"at": out, "top": soil.top, "lie": soil.lie}


static func _seen_from_above() -> Dictionary:
	var top := PackedFloat32Array()
	top.resize(SEAM_CELLS * SEAM_CELLS)
	top.fill(-1000.0)
	var lie := PackedFloat32Array()
	lie.resize(top.size())
	return {"top": top, "lie": lie}


# The drawn ground's points and faces, as its shader puts them.
static func _soil(mask: PackedByteArray) -> Array:
	var out := []
	var land: Node3D = (load("res://assets/models/camp/camp_ground.glb") as PackedScene).instantiate()
	for view: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		for surface in view.mesh.get_surface_count():
			var arrays: Array = view.mesh.surface_get_arrays(surface)
			out.append([_drawn_back(view.transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array), arrays[Mesh.ARRAY_NORMAL], mask), arrays[Mesh.ARRAY_INDEX]])
	land.free()
	return out


# The ground as camp_ground.gdshader draws it: back behind the wall.
static func _drawn_back(points: PackedVector3Array, normals: PackedVector3Array, mask: PackedByteArray) -> PackedVector3Array:
	for p in points.size():
		var on := _mask_at(mask, points[p].x, points[p].z)
		points[p] -= normals[p] * lerpf(1.8, 2.7, smoothstep(0.8, 0.45, normals[p].y)) * smoothstep(225.0, 252.0, on)
	return points


# Writes the highest of these faces into the grid.
static func _drop(grid: Dictionary, points: PackedVector3Array, faces: PackedInt32Array) -> void:
	var half := SEAM_CELLS * SEAM_CELL_M * 0.5
	var top: PackedFloat32Array = grid.top
	var lie: PackedFloat32Array = grid.lie
	for f in range(0, faces.size(), 3):
		var a := points[faces[f]]
		var b := points[faces[f + 1]]
		var c := points[faces[f + 2]]
		var least := a.min(b).min(c)
		var most := a.max(b).max(c)
		if most.x < -half or most.z < -half or least.x >= half or least.z >= half:
			continue
		var up := (c - a).cross(b - a).normalized()
		if absf(up.y) < 0.02:
			continue
		for j in range(maxi(0, ceili((least.z + half) / SEAM_CELL_M - 0.5)), mini(SEAM_CELLS - 1, floori((most.z + half) / SEAM_CELL_M - 0.5)) + 1):
			for i in range(maxi(0, ceili((least.x + half) / SEAM_CELL_M - 0.5)), mini(SEAM_CELLS - 1, floori((most.x + half) / SEAM_CELL_M - 0.5)) + 1):
				# A little beside the middle, where no edge of the ground's net runs.
				var x := (i + 0.513) * SEAM_CELL_M - half
				var z := (j + 0.507) * SEAM_CELL_M - half
				if not Geometry2D.point_is_inside_triangle(Vector2(x, z), Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
					continue
				var y := a.y - ((x - a.x) * up.x + (z - a.z) * up.z) / up.y
				var k := j * SEAM_CELLS + i
				if y > top[k]:
					top[k] = y
					lie[k] = absf(up.y)
	grid.top = top
	grid.lie = lie


# From 1 on the seam down to 0 where no more sand lies on the rock.
static func _drift(seam: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SEAM_CELLS * SEAM_CELLS)
	var reach := ceili(DRIFT_M / SEAM_CELL_M)
	for at: Vector3 in seam.at:
		var middle := _cell(at.x, at.z)
		for j in range(-reach, reach + 1):
			for i in range(-reach, reach + 1):
				var x := middle % SEAM_CELLS + i
				var z := middle / SEAM_CELLS + j
				if x >= 0 and z >= 0 and x < SEAM_CELLS and z < SEAM_CELLS:
					var k := z * SEAM_CELLS + x
					out[k] = maxf(out[k], 1.0 - Vector2(i, j).length() * SEAM_CELL_M / DRIFT_M)
	return out


static func _drift_at(drift: PackedFloat32Array, at: Vector3) -> float:
	var half := SEAM_CELLS * SEAM_CELL_M * 0.5
	return drift[_cell(at.x, at.z)] if maxf(absf(at.x), absf(at.z)) < half else 0.0


static func _mask_at(mask: PackedByteArray, x: float, z: float) -> float:
	var u := clampf((x + CliffShape.HALF) / CliffShape.STEP, 0.0, CliffShape.SIDE - 1.001)
	var v := clampf((z + CliffShape.HALF) / CliffShape.STEP, 0.0, CliffShape.SIDE - 1.001)
	var k := int(v) * CliffShape.SIDE + int(u)
	u -= int(u)
	v -= int(v)
	return lerpf(lerpf(mask[k], mask[k + 1], u), lerpf(mask[k + CliffShape.SIDE], mask[k + CliffShape.SIDE + 1], u), v)


# Without the stones that hang in the air: they were laid on the plain ground, and the drawn wall steps back from it in places.
static func _resting(stones: Array[PackedFloat32Array], seam: Dictionary) -> Array[PackedFloat32Array]:
	var reach := SEAM_CELLS * SEAM_CELL_M * 0.5
	var out := stones.filter(func(stone: PackedFloat32Array) -> bool:
		return maxf(absf(stone[0]), absf(stone[2])) >= reach or stone[1] - stone[3] * 0.3 < seam.top[_cell(stone[0], stone[2])] + 0.4)
	print("camp_cliff_bake: %d stones hung in the air and are left out" % (stones.size() - out.size()))
	return out


# Heaps of broken stone on the line itself where it lies flat, and loose ones thinning out over the sand and the rock beside it.
static func _break_seam(stones: Array[PackedFloat32Array], seam: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SALT + 11
	var lumps := FastNoiseLite.new()
	lumps.seed = SALT + 11
	lumps.frequency = 0.07
	var heaps := 0
	var before := stones.size()
	for at: Vector3 in seam.at:
		var lump := smoothstep(-0.45, 0.45, lumps.get_noise_2d(at.x, at.z))
		if seam.lie[_cell(at.x, at.z)] > 0.90 and rng.randf() < 0.30 + 0.25 * lump:
			var wide := rng.randf_range(1.1, 1.8 + 1.4 * lump)
			stones.append(PackedFloat32Array([at.x, at.y - wide * 0.05, at.z, wide, rng.randi_range(8, 10), rng.randf()]))
			heaps += 1
		for k in roundi(1.0 + 4.0 * lump):
			var x := at.x + rng.randfn(0.0, 0.8)
			var z := at.z + rng.randfn(0.0, 0.8)
			var y: float = seam.top[_cell(x, z)]
			# Not over an edge, where a stone would hang in the air.
			if absf(y - at.y) > 1.6 or seam.lie[_cell(x, z)] < SEAM_FLAT:
				continue
			var size := clampf(0.17 / pow(rng.randf_range(0.004, 1.0), 0.5), 0.17, 0.5 + 1.1 * lump)
			var kind := rng.randi_range(0, 3) if size > 0.8 else rng.randi_range(4, 7)
			stones.append(PackedFloat32Array([x, y - size * 0.25, z, size, kind, rng.randf()]))
	print("camp_cliff_bake: %d half metres of seam on the plateau, %d heaps and %d stones on it" % [seam.at.size(), heaps, stones.size() - before - heaps])


static func _cell(x: float, z: float) -> int:
	return clampi(floori(z / SEAM_CELL_M) + SEAM_CELLS / 2, 0, SEAM_CELLS - 1) * SEAM_CELLS + clampi(floori(x / SEAM_CELL_M) + SEAM_CELLS / 2, 0, SEAM_CELLS - 1)


# Sagebrush, rabbitbrush and bunchgrass in loose patches, thickest at the bank and by the wash, none where the ball rolls.
static func _sow(fine: PackedFloat32Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = SALT + 1
	var marks := Image.load_from_file(ProjectSettings.globalize_path(DIR + "/marks.png"))
	var out := []
	var tries := 0
	while out.size() < BRUSH and tries < 40000:
		tries += 1
		var mid := Vector2.from_angle(rng.randf() * TAU) * 118.0 * sqrt(rng.randf())
		var many := rng.randi_range(2, 7)
		var sage := rng.randf() < 0.45
		for k in many:
			var at := mid + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 3.6)
			var spot := Vector2i(int((at.x + 128.0) * 8.0), int((at.y + 128.0) * 8.0))
			if spot.x < 8 or spot.y < 8 or spot.x > 2039 or spot.y > 2039:
				continue
			var mark := marks.get_pixelv(spot)
			var cell := int(at.y + SOLID_M) * SOLID_SIDE + int(at.x + SOLID_M)
			var lean := Vector2(fine[cell + 1] - fine[cell], fine[cell + SOLID_SIDE] - fine[cell]).length()
			var clear := true
			for id: String in Layout.PLACES:
				clear = clear and at.distance_to(Layout.PLACES[id].at) > 9.0
			clear = clear and at.distance_to(Vector2(Layout.OLD_TREE[1], Layout.OLD_TREE[2])) > 3.0
			for row: Array in Scrap.LIES:
				clear = clear and at.distance_to(Vector2(row[1], row[2])) > 3.4 * float(row[4])
			if not clear or mark.r > 0.10 or lean > 0.5 or mark.b > 0.5:
				continue
			if rng.randf() > 0.42 + 0.58 * smoothstep(38.0, 80.0, at.length()):
				continue
			var bush := "rabbitbrush" if many % 3 == 0 else "sagebrush"
			var kind := bush if sage and k % 3 != 1 else "bunchgrass"
			out.append([kind, snappedf(at.x, 0.01), snappedf(at.y, 0.01), rng.randi_range(0, 359), snappedf(rng.randf_range(0.7, 1.35), 0.01)])
	return out


# The solid as camp_land.py lays it. Where it is cut that is the plain ground, so what an earlier cut took off comes back.
static func _uncut(plain: CliffShape, where: PackedByteArray) -> PackedFloat32Array:
	var out := _floats("solid.bin", SOLID_SIDE)
	for k in out.size():
		var x := k % SOLID_SIDE - SOLID_M
		var z := k / SOLID_SIDE - SOLID_M
		if _mask_at(where, x, z) > 0.0:
			plain.stand_at(x, z)
			out[k] = plain.h
	return out


static func _floats(file_name: String, side: int) -> PackedFloat32Array:
	return FileAccess.open_compressed("%s/%s" % [DIR, file_name], FileAccess.READ, FileAccess.COMPRESSION_ZSTD).get_buffer(side * side * 4).to_float32_array()


static func _away(x: int, z: int) -> float:
	return (Vector2(x + 0.5, z + 0.5) * CliffMesher.TILE_M - Vector2.ONE * CliffShape.HALF).length()


static func _fineness(away: float) -> int:
	return 0 if away < NEAR_M[0] else 1 if away < NEAR_M[1] else 2


static func read_ground() -> CliffShape.Ground:
	var file := FileAccess.open_compressed(DIR + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return null
	return CliffShape.Ground.make(file.get_buffer(CliffShape.SIDE * CliffShape.SIDE * 4).to_float32_array(), _nothing_built())


static func _nothing_built() -> PackedByteArray:
	var none := PackedByteArray()
	none.resize((CliffShape.SIDE - 1) * (CliffShape.SIDE - 1))
	return none


static func _store(file_name: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open_compressed("%s/%s" % [DIR, file_name], FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return true
