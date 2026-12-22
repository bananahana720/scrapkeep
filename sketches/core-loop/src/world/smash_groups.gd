extends Node3D

# Things that stand in groups to be smashed (a park's smash_rows), and what a group changes for good: a nest stops,
# a floor opens, a deck turns slick in your colour. It lives under the stage's destructible host and goes with it,
# so a retry finds everything whole again. It never touches the ball: a piece is out of the way before it is reached.

const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const SmashShow := preload("res://src/world/smash_show.gd")

const PIECES := {
	"warp_frame": {"size": Vector3(6.2, 9.0, 1.6), "tier": 1, "family": "wood"},
	"dye_vat": {"size": Vector3(3.4, 2.5, 3.4), "tier": 1, "family": "wood"},
}
# Each piece of a group sounds one step higher than the one before it: semitones of a five-note scale.
const STEPS := [0, 2, 4, 7, 9, 12, 14, 16, 19, 21]
const SNAP := "warp_snapped"
const SPILL := "dye_spilled"
const STOP := "works_stopped"
# The lid over a floor that can open lies this far over the edge all round. At the edge itself it is a little higher,
# so a ball never touches the rim of the hole, and further out it dips under the deck
# so slightly that a fast ball does not hop as it crosses from one to the other.
const LID_LAP_M := [[8.0, -0.06], [2.0, 0.03]]


class Group extends RefCounted:
	var row: Dictionary
	var spots: Array[Vector3] = []
	var yaws: Array[float] = []
	var left := 0


class Lid extends RefCounted:
	var body: StaticBody3D
	var shape: CollisionShape3D
	var open := false


var _world
var _pieces
var _groups := {}
var _lids := {}
var _show: SmashShow


static func rows_of(map) -> Array:
	return map.park.get("smash_rows", []) if map != null and "park" in map else []


static func install(map, pieces: Node, world, draw: bool) -> Node3D:
	if rows_of(map).is_empty():
		return null
	var works: Node3D = load("res://src/world/smash_groups.gd").new()
	works.name = "SmashGroups"
	pieces.add_child(works)
	works._build(map, pieces, world, draw)
	return works


static func piece_id(group_id: String, index: int) -> String:
	return "%s_%d" % [group_id, index + 1]


func left_in(group_id: String) -> int:
	return (_groups[group_id] as Group).left if _groups.has(group_id) else 0


func is_open(floor_id: String) -> bool:
	return _lids.has(floor_id) and (_lids[floor_id] as Lid).open


# A nest can go before the group that feeds it. Whatever the group would have opened opens then too.
func nest_broken(home_id: String) -> void:
	for group: Group in _groups.values():
		if group.row.get("stops_nest", "") == home_id:
			_open(String(group.row.get("opens", "")))


func step(delta: float) -> void:
	if _show != null:
		_show.step(delta)


func _build(map, pieces: Node, world, draw: bool) -> void:
	_world = world
	_pieces = pieces
	if draw:
		_show = SmashShow.new()
		_show.name = "Show"
		add_child(_show)
		_show.setup(world.ctx.player.class_color(), Callable(world.terrain, "height"))
	for row: Dictionary in rows_of(map):
		if row.has("opens"):
			_cover(map, String(row["opens"]))
		_stand(row)


func _stand(row: Dictionary) -> void:
	var group := Group.new()
	group.row = row
	group.left = (row["at"] as Array).size()
	_groups[String(row["id"])] = group
	var kind := String(row["piece"])
	var size: Vector3 = PIECES[kind]["size"]
	for i in group.left:
		var spot: Array = row["at"][i]
		var foot := Vector3(float(spot[0]), _world.terrain.height(float(spot[0]), float(spot[1])), float(spot[1]))
		group.spots.append(foot)
		group.yaws.append(deg_to_rad(float(spot[2])))
		var piece := {
			"id": piece_id(String(row["id"]), i), "tier": PIECES[kind]["tier"], "family": PIECES[kind]["family"],
			"at": foot + Vector3.UP * size.y * 0.5, "size": size, "yaw_deg": float(spot[2]),
			"on_break": func(id: String, at: Vector3) -> void: _broke(id, at, group, i),
		}
		if _show != null:
			piece.merge(_show.dress(kind, size.y * 0.5, piece["id"]))
		_pieces.add_piece(piece)
	if _show != null and row.has("yarn_to"):
		_show.string_yarn(String(row["id"]), group.spots, Vector3(float(row["yarn_to"][0]), 0.0, float(row["yarn_to"][1])))


func _broke(id: String, at: Vector3, group: Group, index: int) -> void:
	group.left -= 1
	var ball: Vector3 = _world.ctx.player.shown_position()
	var going: Vector3 = _world.ctx.player.state.velocity
	var step_up: int = STEPS[mini((group.row["at"] as Array).size() - group.left - 1, STEPS.size() - 1)]
	if group.row.has("spill"):
		_spill(group, index)
	if _show != null:
		_show.broke(id, String(group.row["id"]), index, ball, going)
		_sound(SPILL if group.row.has("spill") else SNAP, at, pow(2.0, step_up / 12.0))
	if group.left > 0:
		return
	if group.row.has("stops_nest"):
		_world.stop_nest(String(group.row["stops_nest"]))
		_world.ctx.events.world_fact.emit(STOP, at)
	_open(String(group.row.get("opens", "")))


func _spill(group: Group, index: int) -> void:
	var spill: Dictionary = group.row["spill"]
	var at := group.spots[index]
	var yaw := group.yaws[index]
	var length := float(spill["length_m"])
	var middle := Vector2(at.x, at.z) + Vector2(sin(yaw), cos(yaw)) * length * 0.5
	_world.spill_slick([middle.x, middle.y, rad_to_deg(yaw), length, 0.0, float(spill["width_m"]) * 0.5], float(spill["push"]), float(spill["cap"]))
	if _show != null:
		_show.stain(at, yaw, length, float(spill["width_m"]))


func _sound(kind: String, at: Vector3, pitch: float) -> void:
	var game = _world.ctx.root
	var audio = game.audio() if game != null and game.has_method("audio") else null
	if is_instance_valid(audio):
		audio.play_at(kind, at, 0.0, pitch)


# ---- a floor that can open ----

func _cover(map, floor_id: String) -> void:
	for row: Dictionary in map.park["park_rows"]:
		if String(row["id"]) == floor_id:
			var frame := ParkStamps.frame(row)
			var faces := lid_faces(frame, Callable(_world.terrain, "height"))
			var lid := Lid.new()
			lid.body = StaticBody3D.new()
			lid.body.name = "Lid_" + floor_id
			lid.shape = CollisionShape3D.new()
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			lid.shape.shape = shape
			lid.body.add_child(lid.shape)
			add_child(lid.body)
			_lids[floor_id] = lid
			if _show != null:
				_show.lay_lid(floor_id, lid_faces(frame, Callable(_world.terrain, "height"), [[0.6, 0.09]]), frame)


# Triangles of the lid: level with the deck it lies in, from the heights just outside the hole's corners.
static func lid_faces(frame: Dictionary, height: Callable, laps := LID_LAP_M) -> PackedVector3Array:
	var at: Vector2 = frame["at"]
	var along: Vector2 = frame["along"]
	var across: Vector2 = frame["across"]
	var half := Vector2(float(frame["width"]), float(frame["length"])) * 0.5
	var out := float(LID_LAP_M[0][0])
	var corner := {}
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p := at + across * sx * (half.x + out) + along * sz * (half.y + out)
			corner[Vector2(sx, sz)] = float(height.call(p.x, p.y))
	var spots := func(reach: float) -> Array:
		var line := []
		for lap: Array in laps:
			line.append([-reach - float(lap[0]), float(lap[1])])
		for i in range(laps.size() - 1, -1, -1):
			line.append([reach + float(laps[i][0]), float(laps[i][1])])
		return line
	var xs: Array = spots.call(half.x)
	var zs: Array = spots.call(half.y)
	var point := func(i: int, j: int) -> Vector3:
		var p := at + across * float(xs[i][0]) + along * float(zs[j][0])
		var s := Vector2(float(xs[i][0]) / (half.x + out), float(zs[j][0]) / (half.y + out)) * 0.5 + Vector2.ONE * 0.5
		var y := lerpf(lerpf(corner[Vector2(-1, -1)], corner[Vector2(1, -1)], s.x), lerpf(corner[Vector2(-1, 1)], corner[Vector2(1, 1)], s.x), s.y)
		return Vector3(p.x, y + minf(float(xs[i][1]), float(zs[j][1])), p.y)
	var faces := PackedVector3Array()
	for j in zs.size() - 1:
		for i in xs.size() - 1:
			var a: Vector3 = point.call(i, j)
			var b: Vector3 = point.call(i + 1, j)
			var c: Vector3 = point.call(i, j + 1)
			var d: Vector3 = point.call(i + 1, j + 1)
			var tris := [a, b, c, b, d, c]
			if (b - a).cross(c - a).y > 0.0:
				tris = [a, c, b, b, c, d]
			faces.append_array(PackedVector3Array(tris))
	return faces


func _open(floor_id: String) -> void:
	if not _lids.has(floor_id) or (_lids[floor_id] as Lid).open:
		return
	var lid: Lid = _lids[floor_id]
	lid.open = true
	lid.body.collision_layer = 0
	lid.shape.set_deferred("disabled", true)
	if _show != null:
		_show.drop_lid(floor_id)
