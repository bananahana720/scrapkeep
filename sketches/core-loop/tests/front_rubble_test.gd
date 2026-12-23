extends SceneTree

# A broken front leaves nothing hanging: every piece comes down, what still stands rests on what is
# under it, the pieces are drawn only, and the wall's bricks keep the wall's paint.

const SecretFronts := preload("res://src/world/secret_fronts.gd")
const FrontRubble := preload("res://src/world/front_rubble.gd")
const T := preload("res://tests/support/t.gd")

const ON_GROUND_M := 0.1
const TOUCH_M := 0.06
const RAM := Vector3(0.0, 0.0, -20.0)

var _t := T.new("front_rubble_test")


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


func _initialize() -> void:
	await process_frame
	var fell := 0
	for id: String in SecretFronts.FRONTS:
		var row: Dictionary = SecretFronts.FRONTS[id]
		if String(row.get("loose", "")) != "" or bool(row.get("falls", false)):
			fell += 1
			await _check_front(id)
	_t.check("some fronts break into pieces", fell >= 5, str(fell))
	_check_broken_before_ready()
	_check_planted_faults()
	quit(_t.verdict())


func _broken(id: String, quiet: bool, wait_ready := false) -> Array:
	var site := Node3D.new()
	root.add_child(site)
	var state := SecretFronts.build(site, SecretFronts.from_spec({"front": id}), Callable(self, "_make_wall"))
	if wait_ready:
		for i in 300:
			if bool(state.get("prep_done", false)):
				break
			await process_frame
		_t.check("%s finishes background prep" % id, bool(state.get("prep_done", false)))
	# The game takes the solid wall away before it asks for the pieces.
	var wall: Node3D = state["wall"]
	wall.position += Vector3.DOWN * 400.0
	wall.visible = false
	if quiet:
		SecretFronts.stand_open(site, state)
	else:
		SecretFronts.break_open(site, state, site, Callable(), RAM, Vector3(0.0, 1.2, 0.0))
	return [site, state]


func _check_front(id: String) -> void:
	var made := await _broken(id, false, true)
	var site: Node3D = made[0]
	var state: Dictionary = made[1]
	_t.check("%s uses prepared rubble, not fallback" % id, not bool(state.get("used_fallback", false)))
	var rubble := site.get_node_or_null("FrontLoose")
	_t.check("%s breaks into pieces" % id, rubble != null)
	if rubble == null:
		site.free()
		return
	var at_break: Array[AABB] = rubble.drawn()
	var frames := 1 if bool(state.get("falls", false)) else 15
	for i in frames:
		rubble._process(1.0 / 60.0)
	var next: Array[AABB] = rubble.drawn()
	_t.check("%s pieces move right after breaking" % id, at_break != next,
		"within %d frames at 60 Hz" % frames)
	for i in 600:
		rubble._process(1.0 / 60.0)
	var rest: Array[AABB] = rubble.drawn()
	_t.check("%s leaves rubble" % id, not rest.is_empty())
	var hung := _hanging(rest)
	_t.check("%s leaves no piece hanging" % id, hung.is_empty(), "%d, first %s" % [hung.size(), str(hung.slice(0, 1))])
	var solid := site.get_node("FrontLoose").find_children("*", "CollisionObject3D", true, false)
	_t.check("%s pieces are drawn only" % id, solid.is_empty())
	var broken := site.get_node_or_null("FrontBroken")
	if broken != null:
		var torn := _torn(site, broken)
		_t.check("%s broken frame holds together" % id, torn == 0, "%d parts touch nothing that stands" % torn)
	if bool(state.get("falls", false)):
		_check_bricks(id, site, state, at_break, rest)
	site.free()

	made = await _broken(id, true, false)
	var stood: Node = (made[0] as Node3D).get_node_or_null("FrontLoose")
	if stood != null:
		_t.check("%s already open: nothing hanging at once" % id, _hanging(stood.drawn()).is_empty())
	(made[0] as Node3D).free()


func _check_bricks(id: String, site: Node3D, state: Dictionary, at_break: Array[AABB], rest: Array[AABB]) -> void:
	var sz: Vector3 = state["size"]
	var batch := site.get_node_or_null("FrontLoose/FrontBricks") as MultiMeshInstance3D
	_t.check("%s draws its bricks in one batch" % id, batch != null and batch.multimesh.instance_count > 100)
	if batch == null:
		return
	var view: MeshInstance3D = (state["whole"] as Node3D).find_children("*", "MeshInstance3D", true, false)[0]
	var wall_paint := view.get_active_material(0) as BaseMaterial3D
	var paint := batch.material_override as BaseMaterial3D
	_t.check("%s bricks keep the wall's paint" % id, paint != null and wall_paint != null
		and paint.albedo_texture == wall_paint.albedo_texture and paint.albedo_color == wall_paint.albedo_color
		and paint.roughness == wall_paint.roughness)
	_t.check("%s starts as the whole wall" % id, _height(at_break) > sz.y - 1.0, str(_height(at_break)))
	var slabs := at_break.filter(func(box: AABB) -> bool: return box.get_longest_axis_size() > 1.5)
	_t.check("%s falls as bricks, not a backing slab" % id, slabs.is_empty(), "%d slabs, first %s" % [slabs.size(), str(slabs.slice(0, 1))])
	var in_the_way := rest.filter(func(box: AABB) -> bool:
		return box.end.y > 0.6 and absf(box.get_center().x) < sz.x * 0.5 - 1.6 and absf(box.get_center().z) < 0.5)
	_t.check("%s leaves the mouth open in the middle" % id, in_the_way.is_empty(), str(in_the_way.slice(0, 2)))


func _height(boxes: Array[AABB]) -> float:
	var top := 0.0
	for box in boxes:
		top = maxf(top, box.end.y)
	return top


# The boxes that neither lie on the ground nor rest on one that does, however many steps down.
func _hanging(boxes: Array[AABB]) -> Array[AABB]:
	var low := boxes.duplicate()
	low.sort_custom(func(a: AABB, b: AABB) -> bool: return a.position.y < b.position.y)
	var held: Array[AABB] = []
	var out: Array[AABB] = []
	for box: AABB in low:
		if box.position.y <= ON_GROUND_M or _lies_on_one(box, held):
			held.append(box)
		else:
			out.append(box)
	return out


func _lies_on_one(box: AABB, held: Array[AABB]) -> bool:
	for under in held:
		if box.position.y - under.end.y <= ON_GROUND_M and under.position.x < box.end.x \
				and box.position.x < under.end.x and under.position.z < box.end.z and box.position.z < under.end.z:
			return true
	return false


func _touches_one(box: AABB, held: Array[AABB]) -> bool:
	for other in held:
		if other.grow(TOUCH_M).intersects(box):
			return true
	return false


# A torn frame is held from its sides, so its parts count as held when they touch a part that reaches the ground.
func _torn(site: Node3D, broken: Node) -> int:
	var boxes: Array[AABB] = []
	for view: MeshInstance3D in broken.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var at: Node = view
		while at != site:
			xf = (at as Node3D).transform * xf
			at = at.get_parent()
		for box in FrontRubble.boxes(view.mesh):
			boxes.append(xf * box)
	var held: Array[AABB] = []
	var rest := boxes.duplicate()
	var grew := true
	while grew:
		grew = false
		for i in range(rest.size() - 1, -1, -1):
			var box: AABB = rest[i]
			if box.position.y <= ON_GROUND_M or _touches_one(box, held):
				held.append(box)
				rest.remove_at(i)
				grew = true
	return rest.size()


func _check_broken_before_ready() -> void:
	var site := Node3D.new()
	root.add_child(site)
	var state := SecretFronts.build(site, SecretFronts.from_spec({"front": "brick_infill"}), Callable(self, "_make_wall"))
	_t.check("brick front is not prepared inside build()", not bool(state.get("prep_done", true)))
	var wall: Node3D = state["wall"]
	wall.position += Vector3.DOWN * 400.0
	wall.visible = false
	SecretFronts.break_open(site, state, site, Callable(), RAM, Vector3(0.0, 1.2, 0.0))
	_t.check("breaking before ready uses the fallback", bool(state.get("used_fallback", false)))
	var rubble := site.get_node_or_null("FrontLoose")
	_t.check("fallback still creates rubble", rubble != null)
	if rubble != null:
		for i in 600:
			rubble._process(1.0 / 60.0)
		_t.check("fallback leaves no piece hanging", _hanging(rubble.drawn()).is_empty())
	site.free()


func _check_planted_faults() -> void:
	var rubble := FrontRubble.new()
	root.add_child(rubble)
	var draw := func(_pose: Transform3D, _left: float) -> void: pass
	rubble.keep(AABB(Vector3(0.0, 0.0, 0.0), Vector3(0.5, 0.25, 0.5)), draw)
	rubble.keep(AABB(Vector3(0.0, 0.25, 0.0), Vector3(0.5, 0.25, 0.5)), draw)
	_t.check("a stack that rests on itself passes", _hanging(rubble.drawn()).is_empty())
	rubble.keep(AABB(Vector3(2.0, 0.25, 0.0), Vector3(0.5, 0.25, 0.5)), draw)
	_t.eq("planted: a standing brick with nothing under it is found", _hanging(rubble.drawn()).size(), 1)
	# A piece that never lets go stays where it was built.
	rubble.add(Vector3(0.5, 0.25, 0.5), Vector3(-2.0, 4.0, 0.0), Vector3.ZERO, 1.0e9, 0.0, 0, false, draw)
	rubble.settle()
	_t.eq("planted: a piece left in the air is found", _hanging(rubble.drawn()).size(), 2)
	rubble.free()
