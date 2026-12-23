extends RefCounted

# The room a park's big trees leave: no crown within CLEAR_M of a trough's wall or of anything a ball
# rides on, and none in front of a start.

const ParkMap := preload("res://src/world/park/park_map.gd")
const Trough := preload("res://src/world/trough.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")

const CLEAR_M := 3.0
const AHEAD_M := 60.0			# nothing at all stands this far in front of a start
const AHEAD_HALF_M := 8.0
const CROWN_MAX_M := 8.0		# no tree is rounder
const CELL_M := 32.0


# What the trees of the park `layout` keep away from. `height` is func(x: float, z: float) -> float.
static func of(layout: Dictionary, height: Callable) -> Dictionary:
	var walls := []			# [a point on a trough's floor line, how far its walls stand out from it]
	for row: Dictionary in layout.get("trough_rows", []):
		var trough := Trough.from_row(row)
		trough.ground_line.lie_on(height, 0.0)
		for line in [trough.line, trough.ground_line]:
			for i in line.points.size():
				var half := trough.radius
				if line == trough.line:
					var d: float = line.runs[i]
					half = maxf(half, trough.half_width(d))
					if d < trough.mouth_m:
						half = maxf(half, lerpf(trough.mouth_m * 0.5, trough.radius, d / trough.mouth_m))
				walls.append([line.points[i], half])
	for row: Dictionary in layout.get("chute_rows", []):
		var chute := FlumeChute.trough_of(row)
		for p: Vector3 in chute.line.points:
			walls.append([p, chute.radius])
	var spawn := Vector2(layout.spawn.at[0], layout.spawn.at[1])
	var facing := ParkMap.facing(layout.spawn.heading_deg)
	var room := {
		"walls": walls,
		# The ground is ridden everywhere and a tree stands on it; a swing post is not ridden.
		"rides": layout.park_rows.filter(func(row: Dictionary) -> bool:
			return not String(row.get("ride_fact", "")).is_empty() and row.element not in ["ground", "anchor_field"]),
		"spawn": spawn,
		"ahead": spawn + Vector2(facing.x, facing.z) * AHEAD_M,
		"cells": {},			# cell -> {"walls": [], "rides": []}: what a tree standing there could crowd
	}
	for wall: Array in walls:
		var at := Vector2(wall[0].x, wall[0].z)
		_file(room.cells, at, float(wall[1]) + CLEAR_M + CROWN_MAX_M, "walls", wall)
	for row: Dictionary in room.rides:
		var half := ParkMap.footprint_half_extents(row)
		_file(room.cells, Vector2(row.at[0], row.at[1]), (half + Vector2.ONE * (CLEAR_M + CROWN_MAX_M)).length(), "rides", row)
	return room


static func _file(cells: Dictionary, at: Vector2, reach: float, kind: String, what: Variant) -> void:
	var low := Vector2i(((at - Vector2.ONE * reach) / CELL_M).floor())
	var high := Vector2i(((at + Vector2.ONE * reach) / CELL_M).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var key := Vector2i(x, y)
			if not cells.has(key):
				cells[key] = {"walls": [], "rides": []}
			cells[key][kind].append(what)


# Whether a tree on `foot`, `crown` metres round and `tall` metres high, stands closer than it may.
static func crowds(room: Dictionary, foot: Vector3, crown: float, tall: float) -> bool:
	assert(crown <= CROWN_MAX_M)
	var at := Vector2(foot.x, foot.z)
	if at.distance_to(Geometry2D.get_closest_point_to_segment(at, room.spawn, room.ahead)) < AHEAD_HALF_M + crown:
		return true
	var cell: Variant = room.cells.get(Vector2i((at / CELL_M).floor()))
	if cell == null:
		return false
	# What passes this far over the tree's top does not count.
	var over := foot.y + tall + CLEAR_M
	for wall: Array in cell.walls:
		var p: Vector3 = wall[0]
		if p.y - float(wall[1]) < over and at.distance_to(Vector2(p.x, p.z)) < float(wall[1]) + CLEAR_M + crown:
			return true
	for row: Dictionary in cell.rides:
		if row.get("y") != null and float(row.y) > over:
			continue
		if ParkMap.footprint_contains(row, at, CLEAR_M + crown):
			return true
	return false
