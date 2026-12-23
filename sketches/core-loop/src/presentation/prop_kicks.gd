extends RefCounted

const KICK_SPEED := 4.0
const FLY_HEIGHT_M := 1.8
const GRAVITY := 26.0
const CELL_M := 6.0
const LIVE_CAP := 24
const FLY_CARRY := 0.75
const FLY_LIFT := 3.0
const FLY_LIFT_PER_SPEED := 0.22
const FLY_BOUNCE := 0.3
const FLY_SKID := 0.55
const FLY_REST_SPEED := 1.2
const FLY_MAX_S := 3.0
const SHOVE_PER_SPEED := 0.07
const SHOVE_MAX_M := 1.4
const SHOVE_S := 1.1
const BEND_S := 0.9
const WAKE_SPEED := 9.0
const WAKE_RADIUS_M := 3.6
const WAKE_S := 0.55
const HOP_GRAVITY := 13.0
const HOP_BOUNCE := 0.3
const HOP_ROCK := 0.32
const HOP_FAVOURED := "lunch_pail"
const HOP_FAVOUR_M := 25.0
# A thrown-up thing falls gentler than a kicked one, so it is in the air long enough to be seen.
const TOSS_GRAVITY := 12.0

var _props: Array = []
var _grid := {}
var _live := {}
var _wakes := {}
var _rng := RandomNumberGenerator.new()
var indexed := false
var kicks := 0
var wakes := 0
var reduced_motion := false


func clear() -> void:
	_props.clear()
	_grid.clear()
	_live.clear()
	_wakes.clear()
	indexed = false
	wakes = 0


func live_count() -> int:
	return _live.size()


func wake_count() -> int:
	return _wakes.size()


static func mode_of(inst: Dictionary) -> String:
	var tags: Array = inst.get("tags", [])
	if "plant" in tags or "soft" in tags:
		return "bend"
	return "fly" if float(inst["height"]) <= FLY_HEIGHT_M else "shove"


static func place_of(inst: Dictionary) -> Transform3D:
	return Transform3D((inst["basis"] as Basis).scaled_local(Vector3.ONE * float(inst["scale"])), inst["pos"])


static func _key(at: Vector3) -> Vector3i:
	return Vector3i(roundi(at.x * 100.0), roundi(at.y * 100.0), roundi(at.z * 100.0))


static func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL_M), floori(z / CELL_M))


func index(instances: Array, eligible: Callable, views: Array) -> void:
	clear()
	var by_key := {}
	for inst: Dictionary in instances:
		if not eligible.call(inst):
			continue
		var id := _props.size()
		_props.append({"inst": inst, "slots": [], "base": place_of(inst), "mode": mode_of(inst), "kind": String(inst.get("kind", "")), "tags": inst.get("tags", []),
			"height": float(inst["height"]), "reach": clampf(float(inst["height"]) * 0.4, 0.35, 1.0)})
		by_key[_key(inst["pos"])] = id
	for view in views:
		if not view is MultiMeshInstance3D or not view.has_meta("dress_members") or view.multimesh == null:
			continue
		var members: Array = view.get_meta("dress_members")
		for i in members.size():
			var id = by_key.get(_key(members[i]["pos"]))
			if id != null:
				_props[id]["slots"].append([view.multimesh, i])
	for id in _props.size():
		if _props[id]["slots"].is_empty():
			continue
		var at: Vector3 = _props[id]["base"].origin
		var cell := _cell(at.x, at.z)
		if not _grid.has(cell):
			_grid[cell] = []
		_grid[cell].append(id)
	_rng.seed = hash(instances.size())
	indexed = true


func step(delta: float, ball_at: Vector3, velocity: Vector3, radius: float, height: Callable) -> Array:
	var out := []
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	if speed >= KICK_SPEED and _live.size() < LIVE_CAP:
		var home := _cell(ball_at.x, ball_at.z)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for id: int in _grid.get(home + Vector2i(dx, dz), []):
					if (_live.has(id) and not _live[id].has("toss")) or _live.size() >= LIVE_CAP:
						continue
					var prop: Dictionary = _props[id]
					var at: Vector3 = prop["base"].origin
					var gap := Vector2(ball_at.x - at.x, ball_at.z - at.z).length()
					if ball_at.y - radius > at.y + float(prop["height"]):
						continue
					var hit_reach := radius + float(prop["reach"])
					if gap <= hit_reach:
						_wakes.erase(id)
						_start(id, flat, speed, ball_at)
						kicks += 1
						out.append({"at": at + Vector3.UP * minf(float(prop["height"]) * 0.5, 1.0), "mode": prop["mode"], "speed": speed, "tags": prop["tags"]})
					elif not reduced_motion and speed >= WAKE_SPEED and gap <= hit_reach + WAKE_RADIUS_M and not _wakes.has(id) and _live.size() + _wakes.size() < LIVE_CAP:
						_start_wake(id, flat, speed, gap - hit_reach)
						wakes += 1
	for id in _live.keys():
		if _run_hop(id, delta) if _live[id].get("move", "") == "hop" else _run(id, delta, height):
			_live.erase(id)
	for id in _wakes.keys():
		if _run_wake(id, delta):
			_wakes.erase(id)
	return out


# The nearest `cap` small things leave the ground together, `height_m` high, and land where they stood.
# A lunch pail counts as nearer than it is: it is the one thing that hops in every world.
func hop(at: Vector3, reach_m: float, cap: int, height_m: float) -> Array:
	var near := []
	var cells := ceili(reach_m / CELL_M)
	var home := _cell(at.x, at.z)
	for dx in range(-cells, cells + 1):
		for dz in range(-cells, cells + 1):
			for id: int in _grid.get(home + Vector2i(dx, dz), []):
				var prop: Dictionary = _props[id]
				if prop["mode"] != "fly" or (_live.has(id) and _live[id].get("move", "") != "hop"):
					continue
				var gap: float = (prop["base"] as Transform3D).origin.distance_to(at)
				if gap <= reach_m:
					near.append([gap - (HOP_FAVOUR_M if prop["kind"] == HOP_FAVOURED else 0.0), id])
	near.sort()
	var out := []
	for row: Array in near.slice(0, cap):
		var id: int = row[1]
		_wakes.erase(id)
		var turn := _rng.randf_range(0.0, TAU)
		_live[id] = {"move": "hop", "t": 0.0, "up": sqrt(2.0 * HOP_GRAVITY * height_m * _rng.randf_range(0.7, 1.0)),
			"axis": Vector3(cos(turn), 0.0, sin(turn)), "from": _props[id]["base"]}
		out.append((_props[id]["base"] as Transform3D).origin)
	return out


func _run_hop(id: int, delta: float) -> bool:
	var move: Dictionary = _live[id]
	move["t"] = float(move["t"]) + delta
	var from: Transform3D = move["from"]
	var up: float = move["up"]
	var air := 2.0 * up / HOP_GRAVITY
	var t: float = move["t"]
	var side := 1.0
	if t > air:
		t -= air
		up *= HOP_BOUNCE
		air *= HOP_BOUNCE
		side = -HOP_BOUNCE
	if t >= air:
		_place(id, from)
		return true
	var rise := up * t - 0.5 * HOP_GRAVITY * t * t
	_place(id, Transform3D(Basis(move["axis"] as Vector3, side * HOP_ROCK * sin(PI * t / air)) * from.basis, from.origin + Vector3.UP * rise))
	return false


# A jolt from below: up `height` and down onto exactly where it stood, turned and tipped by `tip`
# (yaw, lean, lean bearing in radians) at the top. A prop the ball has thrown is left to fly.
func toss(id: int, height: float, tip: Vector3) -> void:
	if _live.has(id) and not _live[id].has("toss"):
		return
	_wakes.erase(id)
	_live[id] = {"t": 0.0, "toss": height, "tip": tip, "from": _props[id]["base"]}


func _run_toss(id: int, delta: float) -> bool:
	var move: Dictionary = _live[id]
	move["t"] = float(move["t"]) + delta
	var height: float = move["toss"]
	var air := 2.0 * sqrt(2.0 * height / TOSS_GRAVITY)
	var from: Transform3D = move["from"]
	var share := float(move["t"]) / air
	if share >= 1.0:
		_place(id, from)
		return true
	var arc := 4.0 * share * (1.0 - share)
	var tip: Vector3 = move["tip"]
	var turn := Basis(Vector3(cos(tip.z), 0.0, sin(tip.z)), tip.y * arc) * Basis(Vector3.UP, tip.x * arc)
	_place(id, Transform3D(turn * from.basis, from.origin + Vector3.UP * height * arc))
	return false


func _start_wake(id: int, flat: Vector3, speed: float, excess_gap: float) -> void:
	var prop: Dictionary = _props[id]
	var push := flat / maxf(speed, 0.001)
	var axis := Vector3.UP.cross(push).normalized()
	var falloff := clampf(1.0 - excess_gap / WAKE_RADIUS_M, 0.15, 1.0)
	var max_deg := 22.0 if String(prop["mode"]) == "bend" else 11.0
	var rock := deg_to_rad(clampf(speed * 0.65 * falloff, 3.0, max_deg))
	_wakes[id] = {"t": 0.0, "axis": axis, "rock": rock, "from": prop["base"]}


func _run_wake(id: int, delta: float) -> bool:
	var wake: Dictionary = _wakes[id]
	wake["t"] = float(wake["t"]) + delta
	var t: float = wake["t"]
	var from: Transform3D = wake["from"]
	if reduced_motion or t >= WAKE_S:
		_place(id, from)
		return true
	var sway := float(wake["rock"]) * exp(-t * 6.5) * sin(t * 17.0)
	var xf := Transform3D(Basis(wake["axis"] as Vector3, sway) * from.basis, from.origin)
	_place(id, xf)
	return false


func _start(id: int, flat: Vector3, speed: float, ball_at: Vector3) -> void:
	var prop: Dictionary = _props[id]
	var push := flat / speed
	var axis := Vector3.UP.cross(push).normalized()
	var move := {"t": 0.0, "push": push, "axis": axis, "speed": speed, "from": prop["base"]}
	match String(prop["mode"]):
		"fly":
			# Throw light scenery clear of the rolling shell. Only a centred hit
			# needs a random choice of side.
			var offset := ((prop["base"] as Transform3D).origin - ball_at).dot(axis)
			var scatter := _rng.randf_range(-1.0, 1.0)
			var side := offset if absf(offset) > 0.05 else scatter
			var outward := axis * (-1.0 if side < 0.0 else 1.0)
			var carry := push * FLY_CARRY + outward * lerpf(0.5, 0.65, absf(scatter))
			move["v"] = carry * speed + Vector3.UP * (FLY_LIFT + FLY_LIFT_PER_SPEED * speed)
			move["p"] = prop["base"].origin
			move["angle"] = 0.0
			move["spin"] = _rng.randf_range(7.0, 13.0) * (1.0 if _rng.randf() < 0.75 else -1.0)
		"shove":
			move["slide"] = minf(speed * SHOVE_PER_SPEED, SHOVE_MAX_M)
			move["rock"] = deg_to_rad(clampf(speed * 1.2, 6.0, 20.0))
		"bend":
			move["rock"] = deg_to_rad(clampf(speed * 2.5, 15.0, 55.0))
	_live[id] = move


func _run(id: int, delta: float, height: Callable) -> bool:
	if _live[id].has("toss"):
		return _run_toss(id, delta)
	var prop: Dictionary = _props[id]
	var move: Dictionary = _live[id]
	move["t"] = float(move["t"]) + delta
	var t: float = move["t"]
	var from: Transform3D = move["from"]
	var axis: Vector3 = move["axis"]
	var xf := from
	var done := false
	match String(prop["mode"]):
		"fly":
			var v: Vector3 = move["v"]
			var p: Vector3 = move["p"]
			v.y -= GRAVITY * delta
			p += v * delta
			var ground: float = height.call(p.x, p.z)
			var lie := minf(float(prop["reach"]), float(prop["height"]) * 0.3)
			if p.y <= ground + lie * 0.5 and v.y < 0.0:
				p.y = ground + lie * 0.5
				v = Vector3(v.x * FLY_SKID, -v.y * FLY_BOUNCE, v.z * FLY_SKID)
				move["spin"] = float(move["spin"]) * FLY_SKID
				if v.length() < FLY_REST_SPEED:
					done = true
			move["angle"] = float(move["angle"]) + float(move["spin"]) * delta
			if done or t >= FLY_MAX_S:
				var side := PI * 0.5 * (1.0 if fposmod(float(move["angle"]), TAU) < PI else -1.0)
				xf = Transform3D(Basis(axis, side) * from.basis, Vector3(p.x, ground + lie, p.z))
				done = true
			else:
				xf = Transform3D(Basis(axis, float(move["angle"])) * from.basis, p)
			move["v"] = v
			move["p"] = p
		"shove":
			var ease := 1.0 - pow(1.0 - minf(t / 0.3, 1.0), 3.0)
			var at := from.origin + (move["push"] as Vector3) * float(move["slide"]) * ease
			at.y = height.call(at.x, at.z) + (from.origin.y - height.call(from.origin.x, from.origin.z))
			var rock := float(move["rock"]) * exp(-t * 4.0) * sin(t * 18.0)
			xf = Transform3D(Basis(axis, rock) * from.basis, at)
			done = t >= SHOVE_S
			if done:
				xf = Transform3D(from.basis, at)
		"bend":
			var bend := float(move["rock"]) * exp(-t * 5.0) * cos(t * 12.0)
			xf = Transform3D(Basis(axis, bend) * from.basis, from.origin)
			done = t >= BEND_S
			if done:
				xf = from
	_place(id, xf)
	if done:
		_settle(id, xf)
	return done


# Godot measures visibility ranges from the AABB centre. Moving one prop must
# expand the bounds without shifting the whole batch away from its far mesh.
static func centred_bounds(bounds: AABB, pivot: Vector3) -> AABB:
	var half := (bounds.end - pivot).abs().max((bounds.position - pivot).abs())
	return AABB(pivot - half, half * 2.0)


func _place(id: int, xf: Transform3D) -> void:
	_props[id]["current"] = xf
	for slot: Array in _props[id]["slots"]:
		var batch: MultiMesh = slot[0]
		batch.set_instance_transform(int(slot[1]), xf)
		var bounds := batch.custom_aabb
		if bounds.has_volume():
			var moved := xf * batch.mesh.get_aabb()
			if not bounds.encloses(moved):
				batch.custom_aabb = centred_bounds(bounds.merge(moved), bounds.get_center())


func current_of(id: int) -> Transform3D:
	return _props[id].get("current", _props[id]["base"])


func _settle(id: int, xf: Transform3D) -> void:
	var prop: Dictionary = _props[id]
	var old: Vector3 = prop["base"].origin
	prop["base"] = xf
	var was := _cell(old.x, old.z)
	var now := _cell(xf.origin.x, xf.origin.z)
	if was != now:
		(_grid[was] as Array).erase(id)
		if not _grid.has(now):
			_grid[now] = []
		_grid[now].append(id)


func base_of(id: int) -> Transform3D:
	return _props[id]["base"]


func count() -> int:
	return _props.size()
