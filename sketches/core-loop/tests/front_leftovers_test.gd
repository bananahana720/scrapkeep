extends SceneTree

# A hidden room's front copies its loose parts outside the tree and uses the copies a slice later.
#   - a room cleared away between the two leaves no copy behind;
#   - a front that loses only its ticket there still finishes, with every piece;
#   - a room opened in the ordinary way throws every loose piece.
# A brick front, the Sinkhole's crust wall and the barred window.

const T := preload("res://tests/support/t.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")

const FRONTS := ["brick_infill", "crust_wall", "barred_window"]
const FRAMES_MAX := 600

var _t := T.new("front_leftovers_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id: String in FRONTS:
		# Once unmeasured, so that whatever a first load leaves standing is in the count.
		await _cleared_between(id, false)
		await _cleared_between(id, true)
		await _ticket_alone(id)
		await _opened(id)
	quit(_t.verdict())


func _make_wall(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _frames(count: int) -> void:
	for n in count:
		await process_frame


# A room built and sliced by hand up to the slice that has copied the parts and not yet used them.
func _copied(id: String) -> Array:
	var room := Node3D.new()
	root.add_child(room)
	var site := Node3D.new()
	room.add_child(site)
	var state := SecretFronts.build(site, SecretFronts.from_spec({"front": id}), Callable(self, "_make_wall"))
	# The room's own queue stands still, so that only the slices below move the job.
	var queue = room.get_meta("secret_front_prep")
	queue.step_fn = func(_site: Node3D, _state: Dictionary, _deadline: int) -> bool: return false
	var slice: Callable = site.get_node("FrontPrepTicket").step_fn
	await process_frame
	for n in FRAMES_MAX:
		slice.call(site, state, 0)
		if String((state["prep_job"] as Dictionary).get("parts_phase", "")) == "nodes":
			break
		await process_frame
	return [room, site, state, slice]


func _copies(state: Dictionary) -> int:
	var count := 0
	for part: Dictionary in (state["prep_job"] as Dictionary).get("parts", []):
		count += (part["views"] as Array).size()
	return count


func _cleared_between(id: String, measured: bool) -> void:
	await _frames(5)
	var before := _orphans()
	var made := await _copied(id)
	var room: Node3D = made[0]
	var copies := _copies(made[2])
	var held := _orphans() - before
	room.free()
	await _frames(5)
	if not measured:
		return
	_t.check("%s: stopped with copies made and not used" % id, copies > 0 and held >= copies, "%d copies, %d nodes outside the tree" % [copies, held])
	_t.eq("%s: a room cleared there leaves nothing behind" % id, _orphans() - before, 0)


func _ticket_alone(id: String) -> void:
	await _frames(5)
	var before := _orphans()
	var made := await _copied(id)
	var room: Node3D = made[0]
	var site: Node3D = made[1]
	var state: Dictionary = made[2]
	var slice: Callable = made[3]
	# One more slice places the first piece, so the job is left in the middle of its copies.
	slice.call(site, state, 0)
	_t.check("%s: a piece is placed before the ticket goes" % id, int((state["prep_job"] as Dictionary).get("part_i", 0)) >= 1)
	site.get_node("FrontPrepTicket").free()
	for n in FRAMES_MAX:
		if bool(state.get("prep_done", false)):
			break
		slice.call(site, state, 0)
		await process_frame
	_t.check("%s: a job whose ticket went still finishes" % id, bool(state.get("prep_done", false)))
	_t.eq("%s: and has every loose piece" % id, _loose(site).size(), int(state["loose_count"]))
	await _frames(5)
	# Counted with the room still standing: no later clearing could free a copy without its ticket.
	_t.eq("%s: the finished job holds no copy" % id, _orphans() - before, 0)
	room.free()
	await _frames(5)
	_t.eq("%s: and leaves nothing behind" % id, _orphans() - before, 0)


func _loose(site: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var rubble := site.get_node_or_null("FrontLoose")
	if rubble != null:
		for child in rubble.get_children():
			if not child is MultiMeshInstance3D:
				out.append(child)
	return out


func _opened(id: String) -> void:
	await _frames(5)
	var before := _orphans()
	var room := Node3D.new()
	root.add_child(room)
	var site := Node3D.new()
	room.add_child(site)
	var state := SecretFronts.build(site, SecretFronts.from_spec({"front": id}), Callable(self, "_make_wall"))
	for n in FRAMES_MAX:
		if bool(state.get("prep_done", false)):
			break
		await process_frame
	_t.check("%s: prepared by the room's own queue" % id, bool(state.get("prep_done", false)))
	SecretFronts.break_open(site, state, site, Callable(), Vector3(0.0, 0.0, -20.0), Vector3(0.0, 1.2, 0.0))
	var pieces := _loose(site)
	_t.eq("%s: every loose piece is there" % id, pieces.size(), int(state["loose_count"]))
	var from: Array[Vector3] = []
	for piece in pieces:
		from.append(piece.position)
	await _frames(30)
	var moving := 0
	for i in pieces.size():
		moving += 1 if pieces[i].position.distance_to(from[i]) > 0.05 else 0
	_t.eq("%s: every loose piece flies" % id, moving, pieces.size())
	room.free()
	await _frames(5)
	_t.eq("%s: the opened room leaves nothing behind" % id, _orphans() - before, 0)
