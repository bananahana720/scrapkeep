extends Node3D

# The pieces of a broken front. Each one falls from where it stood and lies flat on the ground, or
# fades there, and what stays standing rests on the piece below it. They are drawn only, so nothing
# here can touch the ball. Positions are those of the site, whose floor is at height 0.

const GRAVITY := 24.0
const SPREAD_M_S := 30.0 # how fast the break runs outward from where the ball hit
const LAYER_M := 0.012 # lying pieces are lifted by a few of these, so that their faces do not fight
const LAYERS := 5
const FADE_AFTER_S := 1.2
const FADE_S := 0.5
const STUB_M := 2.4 # brickwork left at the sides of the mouth, this high at the edge
const STUB_SLOPE := 1.8 # and this much lower for each metre inward
const FOOT_M := 0.05 # a brick whose top is lower than this lies in the ground and stays

static var _boxes := {}


static func reset_for_tests() -> void:
	_boxes.clear()

var _pieces: Array[Dictionary] = []
var _age := 0.0


func _lie_basis(size: Vector3) -> Basis:
	if size.x < size.y and size.x <= size.z:
		return Basis(Vector3.BACK, PI * 0.5)
	if size.z < size.y:
		return Basis(Vector3.RIGHT, PI * 0.5)
	return Basis.IDENTITY


# A piece that leaves from `from` (its centre). `draw` is called with its transform and its size, 1 to 0.
func add(size: Vector3, from: Vector3, velocity: Vector3, delay: float, yaw: float, turns: int, fades: bool,
		draw: Callable) -> void:
	var half := minf(size.x, minf(size.y, size.z)) * 0.5
	var rest_y := half + LAYER_M * float(_pieces.size() % LAYERS)
	var fall := maxf(from.y - rest_y, 0.0)
	var land := (velocity.y + sqrt(velocity.y * velocity.y + 2.0 * GRAVITY * fall)) / GRAVITY
	var piece := {"size": size, "from": from, "velocity": velocity, "delay": delay, "land": maxf(land, 0.001),
		"rest_y": rest_y, "lie": _lie_basis(size), "yaw": yaw, "turns": turns, "fades": fades, "draw": draw,
		"standing": false, "loose": false, "hidden": false}
	_pieces.append(piece)
	_draw(piece)


# Stores a piece during loading so the break tick only picks its velocity and starts it moving.
func prepare(size: Vector3, from: Vector3, yaw: float, turns: int, fades: bool, draw: Callable,
		is_loose := false) -> void:
	var half := minf(size.x, minf(size.y, size.z)) * 0.5
	var rest_y := half + LAYER_M * float(_pieces.size() % LAYERS)
	var piece := {"size": size, "from": from, "velocity": Vector3.ZERO, "delay": 0.0, "land": 0.001,
		"rest_y": rest_y, "lie": _lie_basis(size), "yaw": yaw, "turns": turns, "fades": fades, "draw": draw,
		"standing": false, "loose": is_loose, "hidden": false, "done": false}
	_pieces.append(piece)


# Starts every prepared piece from `hit` with `velocity`, or settles at once when `quiet`.
func launch(hit: Vector3, velocity: Vector3, rng: RandomNumberGenerator, quiet := false) -> void:
	_age = 1000.0 if quiet else 0.0
	for piece in _pieces:
		if piece["standing"]:
			_draw(piece)
			continue
		if quiet and bool(piece.get("loose", false)):
			piece["hidden"] = true
			piece["done"] = true
			_draw(piece)
			continue
		var push := throw(piece["from"], hit, velocity, rng)
		var vel: Vector3 = push["velocity"]
		var fall := maxf((piece["from"] as Vector3).y - float(piece["rest_y"]), 0.0)
		var land := (vel.y + sqrt(vel.y * vel.y + 2.0 * GRAVITY * fall)) / GRAVITY
		piece["velocity"] = vel
		piece["delay"] = float(push["delay"])
		piece["land"] = maxf(land, 0.001)
		piece["hidden"] = false
		piece["done"] = quiet
		_draw(piece)
	visible = true
	set_process(not quiet)


# A piece that stays where it was built.
func keep(box: AABB, draw: Callable) -> void:
	var piece := {"size": box.size, "from": box.get_center(), "draw": draw, "standing": true}
	_pieces.append(piece)
	_draw(piece)


# Every piece at rest at once: for a front that was already broken when the ball arrived.
func settle() -> void:
	_age = 1000.0
	for piece in _pieces:
		_draw(piece)
	set_process(false)


# The box of every piece that is drawn now.
func drawn() -> Array[AABB]:
	var out: Array[AABB] = []
	for piece in _pieces:
		var size: Vector3 = piece["size"]
		if _left(piece) > 0.0:
			out.append(_pose(piece) * AABB(-size * 0.5, size))
	return out


func _process(delta: float) -> void:
	_age += delta
	var busy := false
	for piece in _pieces:
		if piece["standing"] or piece.get("done", false):
			continue
		_draw(piece)
		var end: float = piece["delay"] + piece["land"] + (FADE_AFTER_S + FADE_S if piece["fades"] else 0.0)
		if _age >= end:
			piece["done"] = true
		else:
			busy = true
	set_process(busy)


func _left(piece: Dictionary) -> float:
	if bool(piece.get("hidden", false)):
		return 0.0
	if piece["standing"] or not piece["fades"]:
		return 1.0
	return 1.0 - clampf((_age - piece["delay"] - piece["land"] - FADE_AFTER_S) / FADE_S, 0.0, 1.0)


func _pose(piece: Dictionary) -> Transform3D:
	var from: Vector3 = piece["from"]
	if piece["standing"]:
		return Transform3D(Basis.IDENTITY, from)
	var land: float = piece["land"]
	var u := clampf(_age - piece["delay"], 0.0, land)
	var v: Vector3 = piece["velocity"]
	var at := from + v * u + Vector3.DOWN * (GRAVITY * u * u * 0.5)
	var w := u / land
	if w >= 1.0:
		at.y = piece["rest_y"]
	var lie: Basis = piece["lie"]
	var turned := Basis(Vector3.UP, piece["yaw"] * w) * Basis(Vector3.RIGHT, TAU * float(piece["turns"]) * w)
	return Transform3D(turned * Basis.IDENTITY.slerp(lie, w), at)


func _draw(piece: Dictionary) -> void:
	(piece["draw"] as Callable).call(_pose(piece), _left(piece))


# The velocity of a piece at `from` when the ball comes through at `hit`, and how long it holds first.
static func throw(from: Vector3, hit: Vector3, ball_velocity: Vector3, rng: RandomNumberGenerator) -> Dictionary:
	var push := Vector3(ball_velocity.x, 0.0, ball_velocity.z)
	var speed := clampf(push.length(), 8.0, 26.0)
	push = Vector3.FORWARD if push.length() < 0.5 else push.normalized()
	var away := Vector3(from.x - hit.x, from.y - hit.y, 0.0)
	var reach := away.length()
	var near := clampf(1.0 - reach / 6.0, 0.0, 1.0)
	var velocity := push.rotated(Vector3.UP, rng.randf_range(-0.45, 0.45)) * speed * (0.08 + 0.3 * near) * rng.randf_range(0.6, 1.2)
	velocity += away.normalized() * 3.0 * near
	velocity.y += rng.randf_range(0.0, 2.5) * near
	return {"velocity": velocity, "delay": reach / SPREAD_M_S}


# Starts an incremental scan of a mesh's unconnected boxes, sharing the cache with `boxes()`.
static func start_boxes(mesh: Mesh) -> Dictionary:
	var key := mesh.resource_path if mesh.resource_path != "" else str(mesh.get_instance_id())
	if _boxes.has(key):
		return {"done": true, "key": key, "boxes": _boxes[key]}
	return {"done": false, "key": key, "mesh": mesh, "surface": 0, "phase": 0, "cursor": 0,
		"points": PackedVector3Array(), "index": PackedInt32Array(), "parent": PackedInt32Array(),
		"seen": {}, "found": {}, "boxes": [] as Array[AABB]}


# Advances an incremental box scan until `deadline_usec`; returns true when `job["boxes"]` is complete.
static func step_boxes(job: Dictionary, deadline_usec: int) -> bool:
	if bool(job["done"]):
		return true
	var mesh: Mesh = job["mesh"]
	while int(job["surface"]) < mesh.get_surface_count():
		var phase := int(job["phase"])
		if phase == 0:
			var arrays := mesh.surface_get_arrays(int(job["surface"]))
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if index.is_empty():
				index = PackedInt32Array(range(points.size()))
			job["points"] = points
			job["index"] = index
			job["parent"] = PackedInt32Array(range(points.size()))
			job["seen"] = {}
			job["found"] = {}
			job["cursor"] = 0
			job["phase"] = 1
		elif phase == 1:
			var points: PackedVector3Array = job["points"]
			var parent: PackedInt32Array = job["parent"]
			var seen: Dictionary = job["seen"]
			var cursor := int(job["cursor"])
			var end_i := mini(cursor + 256, points.size())
			for i in range(cursor, end_i):
				var corner := Vector3i((points[i] * 1000.0).round())
				if seen.has(corner):
					parent[_find(parent, i)] = _find(parent, seen[corner])
				else:
					seen[corner] = i
			job["cursor"] = end_i
			if end_i >= points.size():
				job["cursor"] = 0
				job["phase"] = 2
		elif phase == 2:
			var index: PackedInt32Array = job["index"]
			var parent: PackedInt32Array = job["parent"]
			var cursor := int(job["cursor"])
			var end_t := mini(cursor + 768, index.size())
			for t in range(cursor, end_t, 3):
				var a := _find(parent, index[t])
				parent[_find(parent, index[t + 1])] = a
				parent[_find(parent, index[t + 2])] = a
			job["cursor"] = end_t
			if end_t >= index.size():
				job["cursor"] = 0
				job["phase"] = 3
		else:
			var points: PackedVector3Array = job["points"]
			var parent: PackedInt32Array = job["parent"]
			var found: Dictionary = job["found"]
			var cursor := int(job["cursor"])
			var end_i := mini(cursor + 256, points.size())
			for i in range(cursor, end_i):
				var r := _find(parent, i)
				if found.has(r):
					found[r] = (found[r] as AABB).expand(points[i])
				else:
					found[r] = AABB(points[i], Vector3.ZERO)
			job["cursor"] = end_i
			if end_i >= points.size():
				var out: Array[AABB] = job["boxes"]
				for box: AABB in found.values():
					out.append(box)
				job["surface"] = int(job["surface"]) + 1
				job["phase"] = 0
		if Time.get_ticks_usec() >= deadline_usec:
			return false
	var final_boxes: Array[AABB] = job["boxes"]
	_boxes[String(job["key"])] = final_boxes
	job["done"] = true
	job["points"] = PackedVector3Array()
	job["index"] = PackedInt32Array()
	job["parent"] = PackedInt32Array()
	job["seen"] = {}
	job["found"] = {}
	return true


# The bricks of a wall that is one mesh: the box of each part that shares no corner with another.
static func boxes(mesh: Mesh) -> Array[AABB]:
	var job := start_boxes(mesh)
	while not step_boxes(job, 9223372036854775807):
		pass
	return job["boxes"]


static func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


# Starts an incremental scan of which bricks stay as side stubs or ground footing.
static func start_stubs(bricks: Array[AABB]) -> Dictionary:
	var out: Array[bool] = []
	out.resize(bricks.size())
	if bricks.is_empty():
		return {"done": true, "stays": out}
	var left := INF
	var right := -INF
	for box in bricks:
		left = minf(left, box.position.x)
		right = maxf(right, box.end.x)
	var order := range(bricks.size())
	order.sort_custom(func(a: int, b: int) -> bool: return bricks[a].position.y < bricks[b].position.y)
	return {"done": false, "bricks": bricks, "order": order, "left": left, "right": right,
		"cursor": 0, "kept": [] as Array[AABB], "stays": out}


# Advances an incremental stub scan until `deadline_usec`; returns true when `job["stays"]` is complete.
static func step_stubs(job: Dictionary, deadline_usec: int) -> bool:
	if bool(job["done"]):
		return true
	var bricks: Array[AABB] = job["bricks"]
	var order: Array = job["order"]
	var kept: Array[AABB] = job["kept"]
	var out: Array[bool] = job["stays"]
	var left := float(job["left"])
	var right := float(job["right"])
	var cursor := int(job["cursor"])
	while cursor < order.size():
		var end_i := mini(cursor + 32, order.size())
		for k in range(cursor, end_i):
			var i: int = order[k]
			var box := bricks[i]
			var inward := minf(box.get_center().x - left, right - box.get_center().x)
			var stays := box.end.y <= FOOT_M
			if not stays and box.end.y <= STUB_M - inward * STUB_SLOPE:
				if box.position.y <= FOOT_M:
					stays = true
				else:
					for under: AABB in kept:
						if rests_on(box, under):
							stays = true
							break
			if stays:
				out[i] = true
				kept.append(box)
		cursor = end_i
		job["cursor"] = cursor
		if cursor < order.size() and Time.get_ticks_usec() >= deadline_usec:
			return false
	job["done"] = true
	return true


# Which bricks stay when the wall breaks: the footing in the ground, and a stepped stub at each side
# in which every brick rests on a brick that stays.
static func stubs(bricks: Array[AABB]) -> Array[bool]:
	var job := start_stubs(bricks)
	while not step_stubs(job, 9223372036854775807):
		pass
	return job["stays"]


static func rests_on(upper: AABB, under: AABB) -> bool:
	var along := minf(upper.end.x, under.end.x) - maxf(upper.position.x, under.position.x)
	var deep := minf(upper.end.z, under.end.z) - maxf(upper.position.z, under.position.z)
	return absf(upper.position.y - under.end.y) <= 0.1 and along >= upper.size.x * 0.25 and deep > 0.0
