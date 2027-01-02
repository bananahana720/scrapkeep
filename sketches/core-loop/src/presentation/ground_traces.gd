extends RefCounted

# Marks in the ground and on the walls of a park, from the rows "trace_rows". They are projected onto whatever is drawn
# there, so they lie in the ground or the wall, take its light, and stop no ball. tools/trace_marks.py draws the tiles.
#   track    a smooth band with a thin wheel line on either side, along "points"
#   circle   the same, where the points go round
#   skid     the band smeared where it braked. It ends at "at"
#   stop     a deeper oval where it waited
#   scratches  nine short starts side by side, "at" in their middle
#   dent     where it came down hard on open ground
#   knocks   a row of dents low on a wall. "at" is on the wall, "yaw_deg" the way the ball went into it
#   chalk    a line somebody drew by hand along "points", worn by what rolled over it
#   arrow    chalk, low on a wall or a post. "at" is on it, "yaw_deg" the way the arrow points
# "beside" may name a small mark or a thing that stands at "beside_at", turned the way the ball rolled. trace_things.gd
# lets a thing fly off when the ball touches it. The kinds that lie on cloth are in highdraft_cloth.gd.

const ParkDefs := preload("res://src/core/park_defs.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")
const Trough := preload("res://src/world/trough.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")

const PICTURES := "res://assets/textures/traces/%s_%s_%s.png"
# The size of a tile in metres, and how far two neighbours lie over each other, as in tools/trace_marks.py.
const WIDE_M := 2.4
const LAP_M := 0.3
const TILE_M := 4.0
# A ring bends too much for long tiles.
const RING_TILE_M := 2.5
const SKID_TILE_M := 8.3
const RUNS := ["run_a", "run_b"]
const SKID := ["skid_a", "skid_b"]
# Every fourth piece of a chalk line is worn away.
const CHALK_LINES := ["line_a", "line_b", "line_a", ""]
const CHALK_LINE_WIDE_M := 0.8
# Metres across and along of the tiles that stand alone.
const SINGLES := {
	"scratch": Vector2(2.4, 5.0), "dent": Vector2(4.0, 4.0), "boot_print": Vector2(1.0, 1.6), "grease": Vector2(2.4, 2.4),
	"knock_a": Vector2(2.2, 2.2), "knock_b": Vector2(2.2, 2.2), "knock_c": Vector2(2.2, 2.2),
	"arrow": Vector2(1.0, 2.0), "hello": Vector2(1.0, 1.0),
	"crack_a": Vector2(2.4, 2.4), "crack_b": Vector2(2.4, 2.4), "split": Vector2(4.2, 4.2),
}
const SCRATCHES := 9
const SCRATCH_APART_M := 1.9
const KNOCKS := ["knock_a", "knock_b", "knock_c", "knock_b", "knock_a", "knock_c", "knock_b"]
const KNOCK_APART_M := 1.85
# How high over the ground the dents and the chalk sit on a wall.
const KNOCK_HIGH_M := 0.85
const CHALK_HIGH_M := 1.0
# How far a track runs into a stop and out of it again.
const STOP_WAY_M := 24.0
# Reaches the drawn ground where it lies off the solid one, and leaves the glass of a ball rolling over it alone.
const DEEP_M := 1.0
# Small things that stand high enough to be found from a rolling ball.
const THINGS := {
	"glove": "res://assets/models/camp/story/trace_glove_post.glb",
	"crumbs": "res://assets/models/camp/story/trace_lunch_crate.glb",
	"punched_board": "res://assets/models/camp/story/trace_board.glb",
}
const THING_HIGH_M := {"glove": 1.41, "crumbs": 0.82, "punched_board": 0.1}
# Drawn this many times its size: the hole in the board has to be seen from a rolling ball.
const THING_SCALE := {"punched_board": 2.5}
const THING_VIEW_END_M := 160.0
const FADE_FROM_M := 150.0
const FADE_OVER_M := 50.0
# A track gets darker, wider lines the farther it lies from the lens, so that it looks as strong at 45 m as close by.
# It begins to at the first of these and has it all at the second. The lens is about 7 m behind the ball.
const FAR_FROM_M := 15.0
const FAR_ALL_M := 45.0
const FAR_WIDER := 0.35
const FAR_SHARE := 0.9
# Seen at so flat an angle, a light edge in the ground's own colour is lost in it.
const FAR_PALER := 0.5
# Over the near one, so that the two are always drawn in this order.
const FAR_LIFT_M := 0.05
const FAR := "far"
const DUST := "dust"
const HARD := "hard"
const WALL := "wall"
# By what the baked surface says is there. A net takes no mark.
const PLANKS := "planks"
const GROUNDS := {"sand": DUST, "sandstone": DUST, "tailings": DUST, "concrete": HARD, "basalt": HARD, PLANKS: HARD}
# How much of a mark's own colour covers the ground's, and that colour, by world.
const COLOUR_SHARE := {DUST: 0.5, HARD: 0.8, WALL: 0.95}
const COLOURS := {
	DUST: {1: Color(1.0, 0.62, 0.40), 2: Color(0.62, 0.44, 0.34), 3: Color(0.86, 0.80, 0.70), 4: Color(0.84, 0.82, 0.78)},
	HARD: {1: Color(0.95, 0.90, 0.82), 2: Color(0.72, 0.70, 0.70), 3: Color(0.86, 0.86, 0.86), 4: Color(0.80, 0.82, 0.86)},
	WALL: {1: Color(0.98, 0.94, 0.88), 2: Color(0.96, 0.95, 0.93), 3: Color(0.96, 0.96, 0.96), 4: Color(0.94, 0.94, 0.92)},
}



static func hook(terrain) -> void:
	terrain.stage_built.connect(_on_stage_built.bind(weakref(terrain)))
	# The first park can stand behind the title before anybody listens.
	for stage in range(1, terrain.maps.size() + 1):
		if terrain.is_ready(stage):
			_on_stage_built(stage, weakref(terrain))


static func _on_stage_built(stage: int, terrain_ref: WeakRef) -> void:
	var terrain = terrain_ref.get_ref()
	if terrain == null:
		return
	var map = terrain.map_for(stage)
	if "park" in map and map.park.has("trace_rows") and not terrain.geometry_root(stage).has_node("GroundTraces"):
		var surface: Callable = terrain.park_ground(stage).finish_at.bind("sand")
		# On cloth a dent is a mat, and highdraft_cloth.gd draws it.
		var rows: Array = map.park["trace_rows"].filter(func(row: Dictionary) -> bool: return row["kind"] != "dent" or not map.park.has("air"))
		var troughs: Array = map.park.get("chute_rows", []).map(FlumeChute.trough_of)
		var world := ParkDefs.world_of(stage)
		var light: Vector3 = WorldLook.stage_look(stage, world, map.park["map"], map.park)["sun_rotation"]
		var home: Node3D = terrain.geometry_root(stage)
		var draw := _draw.bind(_root(home), terrain.ground_callable(stage), surface, world, troughs, deg_to_rad(light.y))
		if home.is_visible_in_tree():
			rows.map(draw)
		else:
			var steps := Steps.new()
			steps.name = "Steps"
			steps.left = rows
			steps.draw = draw
			# A park can be entered while a card holds the game. Its marks must not appear only when that closes.
			steps.process_mode = Node.PROCESS_MODE_ALWAYS
			home.get_node("GroundTraces").add_child(steps)


# `ground` gives the solid ground's point at x, z, `surface` names what a point lies on. A line that begins and ends in
# one of the `troughs` lies in there and not on the ground below. The sun stands at `sun_yaw`.
static func build(parent: Node3D, rows: Array, ground: Callable, surface: Callable, world: int, troughs := [], sun_yaw := 0.0) -> Node3D:
	var root := _root(parent)
	rows.map(_draw.bind(root, ground, surface, world, troughs, sun_yaw))
	return root


static func _root(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "GroundTraces"
	parent.add_child(root)
	var far := FarLines.new()
	far.name = "Far"
	root.add_child(far)
	return root


static func _draw(row: Dictionary, root: Node3D, ground: Callable, surface: Callable, world: int, troughs: Array, sun_yaw: float) -> void:
	var far: FarLines = root.get_node("Far")
	var tiles: Array[Dictionary] = []
	match String(row["kind"]):
		"track":
			tiles = _run(way(row["points"]))
		"circle":
			tiles = _run(way(row["points"]), false, false, RING_TILE_M)
		"chalk":
			tiles = _chalk_line(way(row["points"]))
		"skid":
			tiles = _skid(row)
		"stop":
			tiles = _stop(row)
		"scratches":
			tiles = _scratches(row)
		"dent":
			tiles = [_single("dent", _point(row["at"]), _ahead(row))]
		"knocks":
			_knocks(root, row, ground, world)
		"arrow":
			_chalk(root, "arrow", _point(row["at"]), _ahead(row), ground, world)
	match String(row.get("beside", "")):
		"boot_print", "grease":
			tiles.append(_single(row["beside"], _point(row["beside_at"]), _ahead(row)))
		"hello":
			_chalk(root, "hello", _point(row["beside_at"]), _ahead(row), ground, world)
		"glove", "crumbs", "punched_board":
			_stand(root, row["beside"], _point(row["beside_at"]), _ahead(row), ground)
	var inside: Array = troughs.filter(_holds.bind(row.get("points", [])))
	for tile in tiles:
		var mark: Decal
		if inside.is_empty():
			mark = _lay(root, tile, ground, surface, world)
		else:
			mark = _lay(root, tile, _in_trough.bind(inside[0]), func(_at: Vector3) -> String: return PLANKS, world)
		if mark != null and row["kind"] == "track":
			far.add(mark, "start" if tile["tile"] == "start" else "run", Vector3(sin(sun_yaw), 0.0, cos(sun_yaw)))


# The next park stands ready while the ball still rolls in this one, so its marks come one row a frame.
class Steps extends Node:
	var left: Array
	var draw: Callable

	func _process(_delta: float) -> void:
		while not left.is_empty():
			draw.call(left.pop_front())
			if not (get_parent() as Node3D).is_visible_in_tree():
				return
		queue_free()


class FarLines extends Node3D:
	# The lens may go this much further before a line can change, from where it last looked.
	var _still_m := 0.0
	var _looked_from := Vector3.INF

	func add(near: Decal, tile: String, to_sun: Vector3) -> void:
		var line := Decal.new()
		# A groove has its light on the side away from the sun.
		var side := "left" if near.basis.x.dot(to_sun) > 0.0 else "right"
		line.texture_albedo = load(PICTURES % [FAR, tile + "_" + side, "colour"])
		line.modulate = near.modulate.lerp(Color.WHITE, FAR_PALER)
		line.albedo_mix = FAR_SHARE
		line.size = near.size
		line.upper_fade = near.upper_fade
		line.lower_fade = near.lower_fade
		line.distance_fade_enabled = true
		line.distance_fade_begin = FADE_FROM_M
		line.distance_fade_length = FADE_OVER_M
		line.transform = near.transform.translated_local(Vector3.UP * FAR_LIFT_M)
		line.visible = false
		add_child(line)
		_looked_from = Vector3.INF

	func _process(_delta: float) -> void:
		var lens := get_viewport().get_camera_3d()
		if lens == null or not is_visible_in_tree():
			return
		var eye := lens.global_position
		if not _looked_from.is_finite() or eye.distance_to(_looked_from) >= _still_m:
			show_from(eye)

	# Nearer than FAR_FROM_M and further than FAR_ALL_M a line stays as it is, however the lens moves there.
	func show_from(lens: Vector3) -> void:
		_looked_from = lens
		_still_m = INF
		for line: Decal in get_children():
			var away := lens.distance_to(line.global_position)
			_still_m = minf(_still_m, maxf(maxf(FAR_FROM_M - away, away - FAR_ALL_M), 0.0))
			var share := smoothstep(FAR_FROM_M, FAR_ALL_M, away)
			line.visible = share > 0.0
			if line.visible:
				line.modulate.a = share
				line.size.x = WIDE_M * (1.0 + FAR_WIDER * share)


static func _holds(trough: Trough, points: Array) -> bool:
	return not points.is_empty() and [points[0], points[-1]].all(func(pair: Array) -> bool:
		var at := trough.line.locate(Vector3(pair[0], 0.0, pair[1]))
		return at.x > 0.0 and at.x < trough.line.total and absf(at.y) < trough.inside_half(at.x))


# What a line of `points` lies on in this park: `floor` gives its point at x, z and lift, `surface` its name there.
static func bed_of(points: Array, park: Dictionary, ground: Callable, surface: Callable) -> Dictionary:
	var chutes: Array = park.get("chute_rows", [])
	var inside := chutes.map(FlumeChute.trough_of).filter(_holds.bind(points))
	if inside.is_empty():
		return {"floor": ground, "surface": surface}
	return {"floor": _in_trough.bind(inside[0]), "surface": func(_at: Vector3) -> String: return PLANKS}


# The trough's floor or wall over x, z.
static func _in_trough(x: float, z: float, lift: float, trough: Trough) -> Vector3:
	var at := trough.line.locate(Vector3(x, 0.0, z))
	var up_wall := asin(clampf((absf(at.y) - trough.flat * 0.5) / trough.radius, 0.0, 1.0))
	return Vector3(x, trough.line.at(at.x).y + trough.radius * (1.0 - cos(up_wall)) + lift, z)


# A smooth line through the points of a row.
static func way(points: Array) -> Curve2D:
	var curve := Curve2D.new()
	for i in points.size():
		var at := _point(points[i])
		var before := _point(points[maxi(i - 1, 0)])
		var after := _point(points[mini(i + 1, points.size() - 1)])
		var bend := (after - before).normalized() * minf(at.distance_to(before), at.distance_to(after)) * 0.33
		curve.add_point(at, -bend, bend)
	return curve


static func _point(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))


# Tiles along a line. It comes out of nothing at one end and goes back into nothing at the other, unless it is `held`.
static func _run(curve: Curve2D, held_from := false, held_to := false, tile_m := TILE_M) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var long := curve.get_baked_length()
	var count := maxi(2, roundi(long / tile_m))
	for k in count:
		var from := curve.sample_baked(long * k / count)
		var to := curve.sample_baked(long * (k + 1) / count)
		if k == 0 and not held_from:
			out.append({"tile": "start", "from": from, "to": to})
		elif k == count - 1 and not held_to:
			out.append({"tile": "start", "from": to, "to": from})
		elif k % 4 < 2:
			out.append({"tile": RUNS[k % 2], "from": from, "to": to})
		else:
			# The same two the other way round look like two more.
			out.append({"tile": RUNS[k % 2], "from": to, "to": from})
	return out


static func _chalk_line(curve: Curve2D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var long := curve.get_baked_length()
	var count := maxi(1, roundi(long / TILE_M))
	for k in count:
		var tile: String = CHALK_LINES[k % CHALK_LINES.size()]
		if tile != "":
			out.append({"tile": tile, "from": curve.sample_baked(long * k / count), "to": curve.sample_baked(long * (k + 1) / count)})
	return out


static func _skid(row: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ahead := _ahead(row)
	for k in SKID.size():
		var to := _point(row["at"]) - ahead * SKID_TILE_M * (SKID.size() - 1 - k)
		out.append({"tile": SKID[k], "from": to - ahead * SKID_TILE_M, "to": to})
	return out


static func _stop(row: Dictionary) -> Array[Dictionary]:
	var at := _point(row["at"])
	var ahead := _ahead(row)
	var from := at - ahead * TILE_M * 0.5
	var to := at + ahead * TILE_M * 0.5
	var out := _run(_straight(from - ahead * STOP_WAY_M, from), false, true)
	out.append({"tile": "stop", "from": from, "to": to})
	out.append_array(_run(_straight(to, to + ahead * STOP_WAY_M), true, false))
	return out


static func _scratches(row: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ahead := _ahead(row)
	for k in SCRATCHES:
		# No two begin at the same place or go quite the same way.
		var way := ahead.rotated(0.05 * sin(k * 2.7))
		out.append(_single("scratch", _point(row["at"]) + ahead.orthogonal() * SCRATCH_APART_M * (k - (SCRATCHES - 1) * 0.5) + ahead * 0.9 * sin(k * 4.1), way))
	return out


static func _single(tile: String, at: Vector2, ahead: Vector2) -> Dictionary:
	var half: Vector2 = ahead * SINGLES[tile].y * 0.5
	return {"tile": tile, "from": at - half, "to": at + half}


static func _knocks(root: Node3D, row: Dictionary, ground: Callable, world: int) -> void:
	var into := _ahead(row)
	for k in KNOCKS.size():
		var at := _point(row["at"]) + into.orthogonal() * (KNOCK_APART_M * (k - (KNOCKS.size() - 1) * 0.5) + 0.22 * sin(k * 5.3))
		var foot: Vector3 = ground.call(at.x - into.x, at.y - into.y, 0.0)
		var spot := Vector3(at.x, foot.y + KNOCK_HIGH_M + 0.10 * sin(k * 3.7), at.y)
		# Each one turned, so the same dent is not seen twice.
		var out := Vector3(-into.x, 0.0, -into.y)
		var along := Vector3.UP.rotated(out, k * 2.1)
		_project(root, WALL, KNOCKS[k], world, Transform3D(Basis(out.cross(along), out, along), spot), SINGLES[KNOCKS[k]])


# Drawn on whatever stands there, seen from both sides of the way it points.
static func _chalk(root: Node3D, tile: String, at: Vector2, ahead: Vector2, ground: Callable, world: int) -> void:
	var foot: Vector3 = ground.call(at.x, at.y, 0.0)
	var out := Vector3(ahead.y, 0.0, -ahead.x)
	var along := Vector3(ahead.x, 0.0, ahead.y) if tile == "arrow" else Vector3.DOWN
	_project(root, WALL, tile, world, Transform3D(Basis(out.cross(along), out, along), foot + Vector3.UP * CHALK_HIGH_M), SINGLES[tile])


static func _stand(root: Node3D, kind: String, at: Vector2, ahead: Vector2, ground: Callable) -> void:
	var thing: Node3D = load(THINGS[kind]).instantiate()
	var turned := Basis(Vector3.UP, ahead.angle_to(Vector2.DOWN)).scaled(Vector3.ONE * THING_SCALE.get(kind, 1.0))
	thing.transform = Transform3D(turned, ground.call(at.x, at.y, 0.0))
	for part: GeometryInstance3D in thing.find_children("*", "GeometryInstance3D", true, false):
		part.visibility_range_end = THING_VIEW_END_M
	thing.set_meta("home", thing.transform)
	thing.set_meta("high_m", THING_HIGH_M[kind])
	root.add_child(thing)


static func _ahead(row: Dictionary) -> Vector2:
	if row.has("points"):
		var points: Array = row["points"]
		return (_point(points[-1]) - _point(points[0])).normalized()
	var yaw := deg_to_rad(float(row["yaw_deg"]))
	return Vector2(sin(yaw), cos(yaw))


static func _straight(from: Vector2, to: Vector2) -> Curve2D:
	var curve := Curve2D.new()
	curve.add_point(from)
	curve.add_point(to)
	return curve


static func _lay(root: Node3D, tile: Dictionary, ground: Callable, surface: Callable, world: int) -> Decal:
	var from: Vector2 = tile["from"]
	var to: Vector2 = tile["to"]
	var middle := (from + to) * 0.5
	var centre: Vector3 = ground.call(middle.x, middle.y, 0.0)
	var kind: String = GROUNDS.get(surface.call(centre), "")
	if kind.is_empty():
		return null
	var back: Vector3 = ground.call(from.x, from.y, 0.0)
	var front: Vector3 = ground.call(to.x, to.y, 0.0)
	var aside := (to - from).orthogonal().normalized() * WIDE_M * 0.25
	var along := (front - back).normalized()
	var across: Vector3 = ground.call(middle.x + aside.x, middle.y + aside.y, 0.0) - ground.call(middle.x - aside.x, middle.y - aside.y, 0.0)
	var up := along.cross(across).normalized()
	if up.y < 0.0:
		up = -up
	var size := Vector2(WIDE_M, back.distance_to(front) + LAP_M)
	if tile["tile"] in SINGLES:
		size = SINGLES[tile["tile"]]
	if tile["tile"] in CHALK_LINES:
		kind = WALL
		size = Vector2(CHALK_LINE_WIDE_M, back.distance_to(front))
	# Halfway between the chord and the ground under it, so a hump or a dip stays inside the box.
	return _project(root, kind, tile["tile"], world, Transform3D(Basis(up.cross(along), up, along), (centre + (back + front) * 0.5) * 0.5), size)


# The player's own track, `aside` metres beside the line through `points` and in one glowing colour. Tile by tile from its
# start, null where the ground takes no mark.
static func own_track(root: Node3D, points: Array, aside: float, ink: Color, ground: Callable, surface: Callable, world: int) -> Array[Decal]:
	var out: Array[Decal] = []
	var line := way(points)
	var count := maxi(2, roundi(line.get_baked_length() / TILE_M))
	var glows: Dictionary[String, Texture2D] = {}
	# The marks for hard ground are too dark to glow.
	var pale := func(at: Vector3) -> String: return "sand" if GROUNDS.has(surface.call(at)) else ""
	for k in count:
		var from := line.sample_baked(line.get_baked_length() * k / count)
		var to := line.sample_baked(line.get_baked_length() * (k + 1) / count)
		var over := (to - from).normalized().orthogonal() * aside
		var mark := _lay(root, {"tile": RUNS[k % 2], "from": from + over, "to": to + over}, ground, pale, world)
		if mark != null:
			mark.modulate = ink
			mark.albedo_mix = 1.0
			mark.texture_emission = _glow_of(mark.texture_albedo, glows)
		out.append(mark)
	return out


# A glow does not heed how thin its picture is at a place, so the thin places are made dark.
static func _glow_of(picture: Texture2D, glows: Dictionary[String, Texture2D]) -> Texture2D:
	if not glows.has(picture.resource_path):
		var drawn := picture.get_image()
		if drawn == null or drawn.is_empty():
			return null
		if drawn.is_compressed() and drawn.decompress() != OK:
			return null
		drawn.clear_mipmaps()
		drawn.convert(Image.FORMAT_RGBA8)
		drawn.premultiply_alpha()
		var _made := drawn.generate_mipmaps()
		glows[picture.resource_path] = ImageTexture.create_from_image(drawn)
	return glows[picture.resource_path]


# One mark for a wall that comes only while the game runs (stone_marks.gd). Whoever asks for it places it.
static func wall_mark(root: Node3D, tile: String) -> Decal:
	return _project(root, WALL, tile, 1, Transform3D.IDENTITY, SINGLES[tile])


static func _project(root: Node3D, kind: String, tile: String, world: int, place: Transform3D, size: Vector2) -> Decal:
	var mark := Decal.new()
	mark.texture_albedo = load(PICTURES % [kind, tile, "colour"])
	mark.texture_orm = load(PICTURES % [kind, tile, "surface"])
	var relief := PICTURES % [kind, tile, "normal"]
	if ResourceLoader.exists(relief):
		mark.texture_normal = load(relief)
	mark.modulate = COLOURS[kind][world]
	mark.albedo_mix = 0.95 if tile == "grease" else COLOUR_SHARE[kind]
	mark.size = Vector3(size.x, DEEP_M, size.y)
	mark.upper_fade = 0.1
	mark.lower_fade = 0.1
	mark.distance_fade_enabled = true
	mark.distance_fade_begin = FADE_FROM_M
	mark.distance_fade_length = FADE_OVER_M
	mark.transform = place
	root.add_child(mark)
	return mark
