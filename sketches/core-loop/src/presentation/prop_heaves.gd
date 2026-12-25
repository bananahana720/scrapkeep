extends RefCounted

# The big things beside the road: trucks, huts, pump engines. They have no body, so the ball never stops at one. It bowls
# in under the side it comes to, that side goes up, and the whole thing slams down again behind the ball and stays where
# it was shoved to. Nothing here touches the ball.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const PropGoods := preload("res://src/core/prop_goods.gd")
const PropKicks := preload("res://src/presentation/prop_kicks.gd")

# Below this the ball stands. One that still rolls has to get it off the ground too, or it would roll through it.
const HEAVE_SPEED := 1.5
const FULL_SPEED := 24.0
# How far the near side comes up at full speed, and how far anything may turn.
const LIFT_M := 2.6
const TURN_MAX := 0.33
const UP_S := 0.14
const UP_SLOW_S := 0.35
# The air between the ball and the underside. Over a ball near the far edge the whole thing comes up.
const GAP_M := 0.15
const RISE_SPEED := 20.0
const FALL := 30.0
const BOUNCE := 0.28
const REST_SPEED := 1.2
const SHOVED_M := 0.35
const SHOVED_MAX_M := 1.0
# This much of the ball has to be in it before it goes up.
const BITE := 0.35
const CALM_SHARE := 0.3

var indexed := false
# How far a thing is shoved each time it goes up.
var shoved_m := SHOVED_M
var _props: Array = []
var _live := {}
# Those the ball is still in: each answers once per visit.
var _inside := {}


func clear() -> void:
	_props.clear()
	_live.clear()
	_inside.clear()
	indexed = false


func count() -> int:
	return _props.size()


func live_count() -> int:
	return _live.size()


func place_of(id: int) -> Transform3D:
	return _props[id]["now"]


func box_of(id: int) -> AABB:
	return _props[id]["box"]


func start_of(id: int) -> Transform3D:
	return _props[id]["base"]


# `views` are the drawn copies: a big thing has one node for each distance, or a place in a batch.
func index(instances: Array, eligible: Callable, views: Array) -> void:
	clear()
	var by_key := {}
	for inst: Dictionary in instances:
		if not eligible.call(inst):
			continue
		var base := PropKicks.place_of(inst)
		by_key[PropKicks.key_of(inst["pos"])] = _props.size()
		_props.append({"base": base, "now": base, "first": base.origin, "box": AABB(), "slots": [],
			"stuff": PropGoods.stuff_of(String(inst["kind"]), inst.get("tags", []))})
	for view: GeometryInstance3D in views:
		if view is MultiMeshInstance3D:
			var members: Array = view.get_meta("dress_members", [])
			for i in members.size():
				_own(by_key.get(PropKicks.key_of(members[i]["pos"]), -1), [view.multimesh, i], view.multimesh.mesh)
		elif view is MeshInstance3D and not view.has_meta("dress_member_pos"):
			_own(by_key.get(PropKicks.key_of(view.position), -1), [view], (view as MeshInstance3D).mesh)
	indexed = true


# One thing drawn as a node of its own, in the metres it stands in.
func adopt(node: Node3D, box: AABB) -> void:
	_props.append({"base": node.transform, "now": node.transform, "first": node.position, "box": box, "slots": [[node]], "stuff": "wood"})
	indexed = true


func _own(id: int, slot: Array, mesh: Mesh) -> void:
	if id < 0 or not is_instance_valid(mesh):
		return
	var prop: Dictionary = _props[id]
	# The first copy is the nearest and the most exact one.
	if (prop["slots"] as Array).is_empty():
		prop["box"] = mesh.get_aabb()
	prop["slots"].append(slot)


# What went up and what came down in this step.
func step(delta: float, ball: Vector3, velocity: Vector3, radius: float) -> Array:
	var out := []
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	for id in _props.size():
		var prop: Dictionary = _props[id]
		var base: Transform3D = prop["base"]
		var within := not (prop["slots"] as Array).is_empty() and _holds(base, prop["box"], ball, radius)
		if not within:
			_inside.erase(id)
		elif not _inside.has(id) and speed >= HEAVE_SPEED:
			_inside[id] = true
			if not _live.has(id):
				_live[id] = _heave(prop, flat / speed, speed)
				out.append({"what": "up", "at": ball, "speed": speed, "stuff": prop["stuff"]})
	for id: int in _live.keys():
		var hit := _run(id, delta, ball, radius)
		if hit > 0.0:
			out.append({"what": "down", "at": _live[id]["edge"], "speed": hit, "stuff": _props[id]["stuff"]})
		if _live[id].get("done", false):
			_live.erase(id)
	return out


# Whatever is in the air comes down now, where it went up. For when nobody will be there to step it.
func settle() -> void:
	for id: int in _live:
		_place(_props[id], _props[id]["base"])
	_live.clear()
	_inside.clear()


static func _holds(base: Transform3D, box: AABB, ball: Vector3, radius: float) -> bool:
	var local := base.affine_inverse() * ball
	var reach := radius * (1.0 - BITE) / maxf(base.basis.get_scale().x, 0.01)
	return box.grow(reach).has_point(local)


func _heave(prop: Dictionary, push: Vector3, speed: float) -> Dictionary:
	var base: Transform3D = prop["base"]
	var box: AABB = prop["box"]
	var far := -INF
	var near := INF
	for i in 8:
		var along := (base * box.get_endpoint(i) - base.origin).dot(push)
		far = maxf(far, along)
		near = minf(near, along)
	# It turns over its far edge. A tall one turns less, so that its top does not swing out.
	var length := maxf(far - near, box.size.y * base.basis.get_scale().y)
	var calm: bool = MotionPrefs.reduced_motion
	return {"t": 0.0, "axis": Vector3.UP.cross(push).normalized(), "pivot": base.origin + push * far, "edge": base.origin + push * near,
		"length": length, "top": minf(LIFT_M / length, TURN_MAX) * (CALM_SHARE if calm else 1.0), "calm": calm,
		"up_s": lerpf(UP_SLOW_S, UP_S, clampf(speed / FULL_SPEED, 0.0, 1.0)), "rise": 0.0, "sinking": 0.0, "angle": 0.0, "turning": 0.0, "falls": false, "push": push, "from": base}


# Returns how fast the edge came down, on the tick it lands.
func _run(id: int, delta: float, ball: Vector3, radius: float) -> float:
	var move: Dictionary = _live[id]
	var prop: Dictionary = _props[id]
	move["t"] += delta
	var t: float = move["t"]
	var hit := 0.0
	if not move["falls"]:
		move["angle"] = float(move["top"]) * (1.0 - pow(1.0 - minf(t / float(move["up_s"]), 1.0), 3.0))
		if _inside.has(id):
			move["rise"] = move_toward(float(move["rise"]), _rise_for(move, ball, radius), RISE_SPEED * delta)
		else:
			move["falls"] = t >= float(move["up_s"])
	else:
		move["sinking"] += FALL * delta
		move["rise"] = maxf(float(move["rise"]) - float(move["sinking"]) * delta, 0.0)
		move["turning"] -= FALL / float(move["length"]) * delta
		move["angle"] = maxf(float(move["angle"]) + float(move["turning"]) * delta, 0.0)
		if move["angle"] <= 0.0 and move["rise"] <= 0.0:
			hit = -float(move["turning"]) * float(move["length"])
			move["turning"] = hit * BOUNCE / float(move["length"])
			if hit * BOUNCE < REST_SPEED:
				move["done"] = true
	var from: Transform3D = move["from"]
	var pivot: Vector3 = move["pivot"]
	var turn := Basis(move["axis"] as Vector3, float(move["angle"]))
	var going := shoved_m * minf(t / float(move["up_s"]), 1.0)
	var first: Vector3 = prop["first"]
	var shoved := (from.origin + (move["push"] as Vector3) * going - first).limit_length(SHOVED_MAX_M)
	var slid := first + shoved - from.origin
	_place(prop, Transform3D(turn * from.basis, pivot + turn * (from.origin - pivot) + slid + Vector3.UP * float(move["rise"])))
	if move.get("done", false):
		prop["base"] = Transform3D(from.basis, from.origin + slid)
		_place(prop, prop["base"])
	return hit


# How far the whole thing has to come up so that its underside clears the ball, over what its turning gives there.
func _rise_for(move: Dictionary, ball: Vector3, radius: float) -> float:
	if move["calm"]:
		return 0.0
	var pivot: Vector3 = move["pivot"]
	var back := maxf((pivot - ball).dot(move["push"] as Vector3) - radius, 0.0)
	var top := minf(ball.y - pivot.y, radius) + radius + GAP_M
	return maxf(top - back * sin(float(move["top"])), 0.0)


func _place(prop: Dictionary, xf: Transform3D) -> void:
	prop["now"] = xf
	for slot: Array in prop["slots"]:
		if slot.size() == 1:
			(slot[0] as Node3D).transform = xf
			continue
		var batch: MultiMesh = slot[0]
		batch.set_instance_transform(int(slot[1]), xf)
		var bounds := batch.custom_aabb
		var moved := xf * batch.mesh.get_aabb()
		if bounds.has_volume() and not bounds.encloses(moved):
			batch.custom_aabb = PropKicks.centred_bounds(bounds.merge(moved), bounds.get_center())
