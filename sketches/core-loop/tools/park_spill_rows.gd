extends SceneTree

# Proposes the spill_rows of a park (src/world/park/park_spill.gd) and writes them into its layout
# file: bends so that no wall runs straight, now and then a slump that half buries the next bench,
# a notch with a cone, and low aprons in between. None near a road, a line, a site or anything built, and
# none where no ball gets to from the start: a cone on the outer side of the map would be a way in.
# Works on the park's baked ground, so take the old rows out and bake before you ask again.
#
#   godot --headless --path sketches/core-loop --script res://tools/park_spill_rows.gd -- --map=park_pit [--picture=/tmp/a.png]

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const ParkSpill := preload("res://src/world/park/park_spill.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const CliffBake := preload("res://tools/park_cliff_bake.gd")
const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const Places := [
	preload("res://src/core/secrets.gd"),
	preload("res://src/core/shift_variants.gd"),
	preload("res://src/core/pilot_story.gd"),
	preload("res://src/world/breather_rows.gd"),
]
const SIDE := ParkSpill.SIDE
# How each rock gives way. every_m 0 leaves that kind of row out, cone and slump are shares of the wall's height.
const WAYS := {
	"bench": {
		"bends_every_m": 26.0, "bend_m": [4.0, 7.5], "slumps_every_m": 95.0, "every_m": 19.0,
		"notch_m": [3.5, 9.0], "wide_m": [8.0, 20.0], "cone": [0.2, 0.55], "cone_most_m": 13.0, "least_wall_m": 9.0,
	},
	# High walls of columns. Whole bundles of them are gone at the rim, which breaks its line against the sky.
	"basalt": {
		"bends_every_m": 26.0, "bend_m": [4.0, 11.0], "slumps_every_m": 0.0, "every_m": 11.0,
		"notch_m": [1.0, 14.0], "wide_m": [9.0, 34.0], "cone": [0.1, 0.35], "cone_most_m": 8.0, "least_wall_m": 6.0,
	},
	# Canyon walls go back and forth in bays and noses. Low aprons of what fell off them lie at the foot.
	"sandstone": {
		"bends_every_m": 24.0, "bend_m": [4.0, 11.0], "slumps_every_m": 0.0, "every_m": 9.0,
		"notch_m": [0.0, 5.0], "wide_m": [7.0, 22.0], "cone": [0.12, 0.4], "cone_most_m": 6.5, "least_wall_m": 6.0,
	},
}
const HIGHEST_WALL_M := 45.0
# How far a wall may be moved or cut back, as a share of its height.
const MOST_SHIFT := 0.35
# What crumbles off a wall between the bigger spills.
const APRONS_EVERY_M := 5.0
const APRON_MOST_M := 3.0
# Rows this long both ways are the lie of the land, all smaller ones are places.
const PLACE_M := 160.0
# The walls themselves, which may well give way.
const WALL_STAMPS := ["mesa", "talus_mesa", "talus_ramp"]

var _kept := PackedByteArray()
# Lattice nodes of the graph a ball reaches from the start.
var _reached := {}
var _spots := 0
var _way := {}


func _initialize() -> void:
	var map_id := ""
	var picture := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map_id = arg.trim_prefix("--map=")
		elif arg.begins_with("--picture="):
			picture = arg.trim_prefix("--picture=")
	var path := "res://src/world/park/%s.json" % map_id
	var text := FileAccess.get_file_as_string(path)
	var park: Dictionary = JSON.parse_string(text)
	if not ParkSpill.rows_of(park).is_empty():
		printerr("park_spill_rows: %s has rows already. Empty its spill_rows, bake it, and ask again." % map_id)
		quit(1)
		return
	var ground: PackedFloat32Array = CliffBake.read_ground("res://assets/park/" + map_id).heights
	_kept.resize(SIDE * SIDE)
	_way = WAYS.get(CliffShape.rock_of(map_id), WAYS.sandstone)
	_keep_places(map_id, park)
	var play := Rect2(park.play_rect[0], park.play_rect[1], park.play_rect[2], park.play_rect[3]).grow(24.0)
	var rows := _propose(ground, map_id, play)
	var lines := PackedStringArray()
	for row: Dictionary in rows:
		lines.append("  " + JSON.stringify(row, "", false).replace("\":", "\": ").replace(",\"", ", \"").replace(".0,", ",").replace(".0}", "}").replace(".0]", "]"))
	var block := " \"spill_rows\": [\n" + ",\n".join(lines) + "\n ],\n"
	var at := text.find(" \"spill_rows\":")
	if at >= 0:
		text = text.erase(at, text.find("],\n", at) + 3 - at)
	at = text.find(" \"wear_rows\":")
	if at < 0:
		at = text.find(" \"park_rows\":")
	FileAccess.open(path, FileAccess.WRITE).store_string(text.insert(at, block))
	print("park_spill_rows: %s has %d places kept clear, %d rows" % [map_id, _spots, rows.size()])
	if not picture.is_empty():
		_draw(ground, rows, picture)
	quit(0)


func _keep_places(map_id: String, park: Dictionary) -> void:
	for row: Dictionary in park.park_rows:
		if row.element == "ground" and row.stamp in WALL_STAMPS:
			continue
		if minf(row.size[0], row.size[2]) < PLACE_M and maxf(row.size[0], row.size[2]) < 480.0:
			_keep_box(Vector2(row.at[0], row.at[1]), ParkRecipes.floor_of(row) * 0.5 + Vector2.ONE * 4.0, row.yaw_deg)
	# The landmark's model brings its own walls and fits the ground as the park lays it.
	var mark: Dictionary = park.landmark
	_keep_box(Vector2(mark.at[0], mark.at[1]), ParkRecipes.floor_of(mark) * 0.5 + Vector2.ONE * 4.0, mark.yaw_deg)
	for lane: Dictionary in park.get("wear_rows", []):
		_keep_line(lane.points, lane.width_m * 0.5 + 7.0)
	for key: String in park:
		if key not in ["park_rows", "wear_rows", "district_rows", "play_rect"]:
			_keep_all(park[key], 14.0)
	for name_of: String in ["graph.json", "sites.json", "skill_line.json", "lines.json", "haul_wear.json"]:
		var file := "res://assets/park/%s/%s" % [map_id, name_of]
		if FileAccess.file_exists(file):
			_keep_all(JSON.parse_string(FileAccess.get_file_as_string(file)), 12.0)
	_keep_all(JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/props/%s.json" % map_id)).spots, 7.0)
	for place: GDScript in Places:
		for table: Variant in place.get_script_constant_map().values():
			_keep_named(table, map_id)
	var graph = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
	for node in graph.node_count():
		if graph.node_flags[node] & ParkGraph.OPEN != 0 and graph.d_from[node] < INF:
			_reached[Vector2i((Vector2(graph.px[node], graph.pz[node]) / ParkGraph.STEP_M).round())] = true
		if graph.node_flags[node] & ParkGraph.LINE != 0:
			_keep_box(Vector2(graph.px[node], graph.pz[node]), Vector2.ONE * 12.0, 0.0)


# Every table that belongs to this park, wherever its rows say so.
func _keep_named(table: Variant, map_id: String) -> void:
	if table is Dictionary:
		if table.has(map_id):
			_keep_all(table[map_id], 14.0)
		elif table.get("map") == map_id:
			_keep_all(table, 14.0)
		else:
			for inner: Variant in table.values():
				_keep_named(inner, map_id)
	elif table is Array:
		for inner: Variant in table:
			_keep_named(inner, map_id)


# Every pair or triple of numbers in there is a place on the map, a list of them is a way.
func _keep_all(from: Variant, metres: float) -> void:
	if from is Vector2:
		_keep_box(from, Vector2.ONE * metres, 0.0)
	elif from is Vector3:
		_keep_box(Vector2(from.x, from.z), Vector2.ONE * metres, 0.0)
	elif from is Dictionary:
		for key: Variant in from:
			if key not in ["size", "face", "rect", "local", "anchor", "airborne_share", "speed"]:
				_keep_all(from[key], metres)
	elif from is Array:
		if _is_place(from):
			_keep_box(_place(from), Vector2.ONE * metres, 0.0)
			return
		for i in from.size():
			_keep_all(from[i], metres)
			if i > 0 and from[i] is Array and from[i - 1] is Array and _is_place(from[i]) and _is_place(from[i - 1]):
				_keep_line([from[i - 1], from[i]], metres)


static func _is_place(from: Array) -> bool:
	return from.size() in [2, 3] and from.all(func(n: Variant) -> bool: return n is float or n is int)


static func _place(from: Array) -> Vector2:
	return Vector2(from[0], from[from.size() - 1])


func _keep_line(points: Array, metres: float) -> void:
	for i in range(1, points.size()):
		var from := _place(points[i - 1])
		var to := _place(points[i])
		for step in int(from.distance_to(to) / 4.0) + 1:
			_keep_box(from.move_toward(to, step * 4.0), Vector2.ONE * metres, 0.0)


func _keep_box(at: Vector2, half: Vector2, yaw_deg: float) -> void:
	_spots += 1
	var reach := half.length()
	var low := Vector2i(((at - Vector2.ONE * reach + Vector2.ONE * ParkSpill.HALF) / ParkSpill.STEP).floor()).clampi(0, SIDE - 1)
	var high := Vector2i(((at + Vector2.ONE * reach + Vector2.ONE * ParkSpill.HALF) / ParkSpill.STEP).ceil()).clampi(0, SIDE - 1)
	for j in range(low.y, high.y + 1):
		for i in range(low.x, high.x + 1):
			var off := (Vector2(i, j) * ParkSpill.STEP - Vector2.ONE * ParkSpill.HALF - at).rotated(deg_to_rad(yaw_deg))
			if absf(off.x) <= half.x and absf(off.y) <= half.y:
				_kept[j * SIDE + i] = 1


func _propose(ground: PackedFloat32Array, map_id: String, play: Rect2) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_id.hash()
	var out: Array[Dictionary] = []
	for foot in _feet(ground, play, rng) if _way.bends_every_m > 0.0 else []:
		var row := _row(foot, _between(rng, _way.bend_m) * (1.0 if rng.randf() < 0.5 else -1.0), rng.randf_range(24.0, 60.0), 0.0)
		row.wide_m = maxf(row.wide_m, absf(row.notch_m) * 4.5)
		row.bend = true
		if _has_room(out, foot.at, _way.bends_every_m, 0.0) and _is_free(ground, row):
			out.append(row)
	ParkSpill.lay(ground, out)
	var bends := out.size()
	for kind: String in ["slump", "spill", "apron"]:
		var slump := kind == "slump"
		var apron := kind == "apron"
		if slump and _way.slumps_every_m == 0.0:
			continue
		for foot in _feet(ground, play, rng):
			var high := minf(foot.wall_m, 24.0)
			var row := _row(foot, rng.randf_range(8.0, 13.0), rng.randf_range(24.0, 36.0), high * rng.randf_range(0.6, 0.8)) if slump \
					else _row(foot, _between(rng, _way.notch_m), _between(rng, _way.wide_m), minf(high * _between(rng, _way.cone), _way.cone_most_m))
			if apron:
				row = _row(foot, 0.0, rng.randf_range(6.0, 16.0), rng.randf_range(1.2, APRON_MOST_M))
			if slump and foot.wall_m < 14.0:
				continue
			var room: float = _way.slumps_every_m if slump else APRONS_EVERY_M if apron else _way.every_m * rng.randf_range(0.5, 1.5) + row.wide_m * 0.5
			if _has_room(out.slice(bends), foot.at, room, 0.3) and _is_free(ground, row):
				out.append(row)
	return out


static func _between(rng: RandomNumberGenerator, ends: Array) -> float:
	return rng.randf_range(ends[0], ends[1])


static func _row(foot: Dictionary, notch: float, wide: float, cone: float) -> Dictionary:
	notch = clampf(notch, -foot.wall_m * MOST_SHIFT, foot.wall_m * MOST_SHIFT)
	return {
		"at": [foot.at.x, foot.at.y], "up_deg": foot.up_deg, "wall_m": foot.wall_m,
		"notch_m": snappedf(notch, 0.1), "wide_m": snappedf(wide, 0.1), "cone_m": snappedf(cone, 0.1), "bend": false,
	}


static func _has_room(rows: Array, at: Vector2, metres: float, share: float) -> bool:
	return not rows.any(func(near: Dictionary) -> bool: return Vector2(near.at[0], near.at[1]).distance_to(at) < metres + near.wide_m * share)


# Every foot of a wall a ball gets to, in no order.
func _feet(ground: PackedFloat32Array, play: Rect2, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for j in range(20, SIDE - 20):
		for i in range(20, SIDE - 20):
			var at := Vector2(i, j) * ParkSpill.STEP - Vector2.ONE * ParkSpill.HALF
			if play.has_point(at):
				var foot := _foot(ground, Vector2i(i, j))
				if not foot.is_empty() and _reached.has(Vector2i(((at - ParkSpill.way_up(foot) * 8.0) / ParkGraph.STEP_M).round())):
					out.append(foot)
	for n in range(out.size() - 1, 0, -1):
		var other := rng.randi_range(0, n)
		var swap := out[n]
		out[n] = out[other]
		out[other] = swap
	return out


# The foot of a straight wall at this point of the ground, if there is one: level floor before it, a rise behind it.
func _foot(ground: PackedFloat32Array, cell: Vector2i) -> Dictionary:
	var k := cell.y * SIDE + cell.x
	var here := ground[k]
	var way := Vector2.ZERO
	for dj in range(-2, 3):
		for di in range(-2, 3):
			way += Vector2(di, dj) * (ground[k + dj * SIDE + di] - here)
	if way.length() < 20.0:
		return {}
	var up := way.normalized()
	var at := Vector2(cell) * ParkSpill.STEP - Vector2.ONE * ParkSpill.HALF
	if ParkSpill.height(ground, at + up * 3.0) - here < 3.0:
		return {}
	for metres: float in [2.0, 6.0, 12.0]:
		if absf(ParkSpill.height(ground, at - up * metres) - here) > 0.12 * metres + 0.3:
			return {}
	var top := ParkSpill.height(ground, at + up * 14.0) - here
	# A low wall has to end in level ground, a high one may go on up or be a ridge.
	if top < _way.least_wall_m or (top < 18.0 and absf(ParkSpill.height(ground, at + up * 20.0) - here - top) > 2.5):
		return {}
	return {"at": at, "up_deg": snappedf(rad_to_deg(atan2(up.x, up.y)), 0.1), "wall_m": snappedf(minf(top, HIGHEST_WALL_M), 0.1)}


# Whether nothing that has to stay is where the cone or the notch goes.
func _is_free(ground: PackedFloat32Array, row: Dictionary) -> bool:
	var at := Vector2(row.at[0], row.at[1])
	var up := Vector2(sin(deg_to_rad(row.up_deg)), cos(deg_to_rad(row.up_deg)))
	var floor_y := ParkSpill.height(ground, at)
	var toe: float = maxf(ParkSpill.run_out_of(row) - row.notch_m + (1.0 if row.cone_m <= APRON_MOST_M else 3.0), maxf(-row.notch_m, 0.0) + 3.0)
	var back: float = row.wall_m * ParkSpill.LEAN + absf(row.notch_m) + 5.0
	for step in range(-ceili(toe / 2.0), ceili(back / 2.0) + 1):
		var into := step * 2.0
		var half: float = row.wide_m * 0.5 + 3.0
		if into < 0.0 and not row.bend:
			half = maxf(half, (toe + into) * 1.2)
		for n in range(-ceili(half / 2.0), ceili(half / 2.0) + 1):
			var spot := at + up * into + Vector2(up.y, -up.x) * n * 2.0
			var cell := Vector2i(((spot + Vector2.ONE * ParkSpill.HALF) / ParkSpill.STEP).round())
			if _kept[cell.y * SIDE + cell.x] != 0:
				return false
			if into <= -2.0 and absf(ParkSpill.height(ground, spot) - floor_y) > 2.0:
				return false
	return true


func _draw(ground: PackedFloat32Array, rows: Array, path: String) -> void:
	var picture := Image.create(SIDE, SIDE, false, Image.FORMAT_RGB8)
	for j in range(1, SIDE - 1):
		for i in range(1, SIDE - 1):
			var k := j * SIDE + i
			var shade := clampf(0.5 + (ground[k + 1] - ground[k] + ground[k + SIDE] - ground[k]) * 0.06, 0.0, 1.0)
			picture.set_pixel(i, j, Color(shade, shade * (0.6 if _kept[k] else 1.0), shade * (0.6 if _kept[k] else 1.0)))
	for row: Dictionary in rows:
		var at := (Vector2(row.at[0], row.at[1]) + Vector2.ONE * ParkSpill.HALF) / ParkSpill.STEP
		var wide := int(row.wide_m / 4.0)
		picture.fill_rect(Rect2i(Vector2i(at) - Vector2i.ONE * wide / 2, Vector2i.ONE * wide), Color.GREEN if row.bend else Color.CYAN)
	picture.save_png(path)
