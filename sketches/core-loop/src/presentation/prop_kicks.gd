extends RefCounted

const PropGoods := preload("res://src/core/prop_goods.gd")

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
const SWING_S := 0.9
# A fall is over sooner the harder the hit. It lies the way it was pushed, a little aside, and claps up once.
const TIP_S := 0.5
const TIP_FAST_S := 0.2
const TIP_ASIDE := 0.45
const TIP_CLAP := 0.14
# Wider than this over its thin side it does not tip: what stands round its foot would hang in the air.
const TIP_THIN_M := 1.45
# So much longer than thin, and it can only fall over the thin side.
const TIP_FLAT := 1.3
const TIP_CLAP_S := 0.22
const LEAN_MAX := 0.7
# How far a heavy thing gives, and how far it may ever be from its place.
const KNOCK_PER_SPEED := 0.012
const KNOCK_MAX_M := 0.3
const KNOCK_FAR_M := 0.9
const KNOCK_S := 0.6
const WAKE_SPEED := 9.0
const WAKE_RADIUS_M := 3.6
const WAKE_S := 0.55
# How far a passing ball's wind may rock a thing, in degrees. What is not named here stands still in it.
const WAKE_DEG := {"swing": 22.0, "fly": 11.0, "tip": 9.0, "shove": 5.0}
const HOPPERS := ["fly", "tip", "shove"]
const HOP_GRAVITY := 13.0
const HOP_BOUNCE := 0.3
const HOP_ROCK := 0.32
const HOP_FAVOURED := "lunch_pail"
const HOP_FAVOUR_M := 25.0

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
	var move := PropGoods.move_of(String(inst.get("kind", "")))
	if move != "":
		return move
	if "plant" in inst.get("tags", []):
		return "swing"
	return "fly" if float(inst["height"]) <= FLY_HEIGHT_M else "shove"


static func place_of(inst: Dictionary) -> Transform3D:
	return Transform3D((inst["basis"] as Basis).scaled_local(Vector3.ONE * float(inst["scale"])), inst["pos"])


static func key_of(at: Vector3) -> Vector3i:
	return Vector3i(roundi(at.x * 100.0), roundi(at.y * 100.0), roundi(at.z * 100.0))


static func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL_M), floori(z / CELL_M))


func index(instances: Array, eligible: Callable, views: Array) -> void:
	clear()
	var by_key := {}
	for inst: Dictionary in instances:
		var fits: bool = eligible.call(inst)
		if not fits:
			continue
		var id := _props.size()
		_props.append({"inst": inst, "slots": [], "base": place_of(inst), "mode": mode_of(inst), "kind": String(inst["kind"]),
			"stuff": PropGoods.stuff_of(String(inst["kind"]), inst.get("tags", [])), "home": inst["pos"], "box": AABB(),
			"height": float(inst["height"]), "reach": clampf(float(inst["height"]) * 0.4, 0.35, 1.0)})
		by_key[key_of(inst["pos"])] = id
	for view in views:
		var dressed: bool = view is MultiMeshInstance3D and view.has_meta("dress_members") and is_instance_valid(view.multimesh)
		if not dressed:
			continue
		var members: Array = view.get_meta("dress_members")
		for i in members.size():
			var id = by_key.get(key_of(members[i]["pos"]))
			if typeof(id) != TYPE_NIL:
				if _props[id]["slots"].is_empty() and view.multimesh.mesh:
					_props[id]["box"] = view.multimesh.mesh.get_aabb()
				_props[id]["slots"].append([view.multimesh, i])
	for id in _props.size():
		if _props[id]["slots"].is_empty():
			continue
		var mode: String = _props[id]["mode"]
		if mode == "tip" and not _can_tip(_props[id]):
			_props[id]["mode"] = "shove"
		var at: Vector3 = _props[id]["base"].origin
		var cell := _cell(at.x, at.z)
		if not _grid.has(cell):
			_grid[cell] = []
		_grid[cell].append(id)
	_rng.seed = hash(instances.size())
	indexed = true


static func _can_tip(prop: Dictionary) -> bool:
	var size: Vector3 = (prop["base"] as Transform3D).basis.get_scale() * (prop["box"] as AABB).size
	var thin := minf(size.x, size.z)
	return thin <= TIP_THIN_M and size.y > thin * 0.8


# Where it falls when it is pushed along `push`: a board over its thin side, a post the way it is pushed.
static func _fall_way(prop: Dictionary, push: Vector3) -> Vector3:
	var base: Transform3D = prop["base"]
	var size: Vector3 = base.basis.get_scale() * (prop["box"] as AABB).size
	if maxf(size.x, size.z) < TIP_FLAT * minf(size.x, size.z):
		return push.normalized()
	var side := base.basis.x if size.x < size.z else base.basis.z
	side = Vector3(side.x, 0.0, side.z).normalized()
	return side if side.dot(push) >= 0.0 else -side


func step(delta: float, ball_at: Vector3, velocity: Vector3, radius: float, height: Callable) -> Array:
	var out := []
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	if speed >= KICK_SPEED and _live.size() < LIVE_CAP:
		var home := _cell(ball_at.x, ball_at.z)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for id: int in _grid.get(home + Vector2i(dx, dz), []):
					if _live.has(id) or _live.size() >= LIVE_CAP:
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
						out.append({"at": at + Vector3.UP * minf(float(prop["height"]) * 0.5, 1.0), "mode": prop["mode"], "speed": speed, "stuff": prop["stuff"]})
					elif not reduced_motion and speed >= WAKE_SPEED and WAKE_DEG.has(prop["mode"]) and gap <= hit_reach + WAKE_RADIUS_M and not _wakes.has(id) and _live.size() + _wakes.size() < LIVE_CAP:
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
				if not prop["mode"] in HOPPERS or float(prop["height"]) > FLY_HEIGHT_M or (_live.has(id) and _live[id].get("move", "") != "hop"):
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


func _start_wake(id: int, flat: Vector3, speed: float, excess_gap: float) -> void:
	var prop: Dictionary = _props[id]
	var push := flat / maxf(speed, 0.001)
	var axis := Vector3.UP.cross(push).normalized()
	var falloff := clampf(1.0 - excess_gap / WAKE_RADIUS_M, 0.15, 1.0)
	var max_deg: float = WAKE_DEG[prop["mode"]]
	var rock := deg_to_rad(clampf(speed * 0.65 * falloff, 2.0, max_deg))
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
		"tip":
			# It falls ahead of the ball and to the side it was struck on, down to the slope it stands on.
			var beside := ((prop["base"] as Transform3D).origin - ball_at).dot(axis)
			var aside := axis * (TIP_ASIDE if beside > 0.0 else -TIP_ASIDE)
			move["push"] = _fall_way(prop, push + aside)
			move["axis"] = Vector3.UP.cross(move["push"]).normalized()
			move["fall_s"] = lerpf(TIP_S, TIP_FAST_S, clampf(speed / 24.0, 0.0, 1.0))
		"knock":
			move["slide"] = minf(speed * KNOCK_PER_SPEED, KNOCK_MAX_M)
			move["rock"] = deg_to_rad(clampf(speed * 0.2, 1.0, 4.0))
		"swing":
			move["rock"] = deg_to_rad(clampf(speed * 2.5, 15.0, 55.0))
	_live[id] = move


func _run(id: int, delta: float, height: Callable) -> bool:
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
		"tip":
			var fall_s: float = move["fall_s"]
			var share := minf(t / fall_s, 1.0)
			# The hit throws it over, so it is fast from the start.
			var down := pow(share, 1.3)
			var clap := TIP_CLAP * sin(PI * minf((t - fall_s) / TIP_CLAP_S, 1.0)) if t > fall_s else 0.0
			xf = _laid(prop, move, (down - clap) * _lying_angle(prop, move, height), down, height)
			done = t >= fall_s + TIP_CLAP_S
			if done:
				# From now on it lies, and the next hit pushes it along.
				prop["mode"] = "shove"
		"knock":
			var gone := 1.0 - pow(1.0 - minf(t / 0.12, 1.0), 2.0)
			var to := from.origin + (move["push"] as Vector3) * float(move["slide"]) * gone
			var home: Vector3 = prop["home"]
			var far := Vector2(to.x - home.x, to.z - home.z).limit_length(KNOCK_FAR_M)
			to = Vector3(home.x + far.x, 0.0, home.z + far.y)
			to.y = height.call(to.x, to.z) + (from.origin.y - height.call(from.origin.x, from.origin.z))
			var sway := float(move["rock"]) * exp(-t * 7.0) * sin(t * 26.0)
			done = t >= KNOCK_S
			xf = Transform3D(from.basis if done else Basis(axis, sway) * from.basis, to)
		"swing":
			var swing := float(move["rock"]) * exp(-t * 5.0) * cos(t * 12.0)
			xf = Transform3D(Basis(axis, swing) * from.basis, from.origin)
			done = t >= SWING_S
			if done:
				xf = from
		"still":
			done = t >= SWING_S
	_place(id, xf)
	if done:
		_settle(id, xf)
	return done


# How far it turns until it lies on the ground it falls on.
func _lying_angle(prop: Dictionary, move: Dictionary, height: Callable) -> float:
	var foot: Vector3 = (move["from"] as Transform3D).origin
	var tall := maxf(float(prop["height"]), 0.5)
	var head := foot + (move["push"] as Vector3) * tall
	var up := atan2(height.call(head.x, head.z) - height.call(foot.x, foot.z), tall)
	return clampf(PI * 0.5 - up, PI * 0.35, PI * 0.65)


# How far the ground rises along its long side. A wide board lies down on the slope and leaves no end in the air.
func _side_lean(prop: Dictionary, move: Dictionary, height: Callable) -> float:
	var foot: Vector3 = (move["from"] as Transform3D).origin
	var size: Vector3 = (move["from"] as Transform3D).basis.get_scale() * (prop["box"] as AABB).size
	var half := maxf(maxf(size.x, size.z) * 0.5, 0.5)
	var end := (move["axis"] as Vector3) * half
	var rise: float = height.call(foot.x + end.x, foot.z + end.z) - height.call(foot.x - end.x, foot.z - end.z)
	return clampf(atan2(rise, half * 2.0), -LEAN_MAX, LEAN_MAX)


# Turned by `angle` about its foot, by `share` onto the slope beside it, and lifted until its lowest point is on the ground.
func _laid(prop: Dictionary, move: Dictionary, angle: float, share: float, height: Callable) -> Transform3D:
	var from: Transform3D = move["from"]
	var turn := Basis(move["push"] as Vector3, _side_lean(prop, move, height) * share) * Basis(move["axis"] as Vector3, angle)
	var box: AABB = prop["box"]
	var least := 0.0
	for i in 8 if box.has_volume() else 0:
		var corner := from.basis * box.get_endpoint(i)
		var place := turn * corner
		var ground: float = height.call(from.origin.x + place.x, from.origin.z + place.z)
		# What stood in the ground before may stay in it.
		least = minf(least, from.origin.y + place.y - ground - minf(corner.y, 0.0))
	# On a slope it stood a little in the ground. That comes out as it turns, not at once.
	return Transform3D(turn * from.basis, from.origin - Vector3.UP * least * minf(angle / 0.5, 1.0))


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


func kind_at(id: int) -> String:
	return _props[id]["kind"]


func mode_at(id: int) -> String:
	return _props[id]["mode"]


# Its drawn copies: [batch, place in it].
func copies_of(id: int) -> Array:
	return _props[id]["slots"]
