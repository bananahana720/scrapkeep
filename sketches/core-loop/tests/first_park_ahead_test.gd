extends SceneTree

# The first park's pipe works and their plates are made while the scene in Camp plays (world.raise_pipes_ahead,
# presentation.raise_pipe_works):
#   - the ground the threads read is the ground of the park once it runs;
#   - a park dressed with them looks like one dressed without, and is dressed once;
#   - another pilot takes them just the same, and a second scene makes no second set;
#   - whoever goes back to Camp and then starts leaves nothing behind;
#   - a park with other rows does not get them, and a game that ends frees them;
#   - the walls a ball meets are the same ones in the same places, and nobody meets them before the park opens;
#   - the old turbine gives under a blow either way.
#
# PLANT --plant-awake -> [asleep and unseen until the park opens]
# PLANT --plant-unhung -> [dressed at once: the old turbine gives under a blow], [with plates made ahead: the old turbine gives under a blow]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Heavy := preload("res://src/core/heavy.gd")
const PipeLook := preload("res://src/presentation/pipe_look.gd")

var _t := T.new("first_park_ahead_test")
var _game


@warning_ignore_start("unsafe_method_access", "return_value_discarded", "untyped_declaration", "unsafe_property_access", "unsafe_call_argument")
func _initialize() -> void:
	if T.plant_active("--plant-unhung"):
		var code := PipeLook as GDScript
		assert(code.source_code.contains("			Heavy.draw("))
		code.source_code = code.source_code.replace("			Heavy.draw(", "			str(")
		code.reload()
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# Every part with how many points its plates have and where they lie.
func _read(look: Node) -> Dictionary:
	var out := {}
	for view: MeshInstance3D in look.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		var points := 0
		for k in view.mesh.get_surface_count():
			points += view.mesh.surface_get_array_len(k) if view.mesh is ArrayMesh else 0
		var part := String(look.get_path_to(view)).get_slice("/", 0)
		# A part without a name of its own gets another one in every game.
		var key := "%s %s" % ["" if part.begins_with("@") else part, view.mesh.get_aabb()]
		out[key] = out.get(key, 0) + points
	return out


# Every wall of the pipe works: what it is and where it stands.
func _walls(works: Node) -> Array:
	var out := []
	for wall: CollisionShape3D in works.find_children("*", "CollisionShape3D", true, false):
		var points := (wall.shape as ConcavePolygonShape3D).get_faces().size() if wall.shape is ConcavePolygonShape3D else 0
		out.append("%s %d %s %s" % [wall.shape.get_class(), points, wall.global_transform, wall.disabled])
	out.sort()
	return out


func _look() -> Node:
	return _game.world.pipe_works.get_node("PipeLook")


# Dark in Camp with the given pilot, as the scene does it, and whether anything waits afterwards.
func _dark() -> bool:
	_game.camp_morning.readied.emit()
	return _game.presentation.raised_pipe_works != null


# Runs into the face of the first park's old turbine: its iron moves within a tenth of a second and comes back.
func _turbine(told: String) -> void:
	var row: Dictionary = _game.ctx.terrain.map().park.pipe_rows.filter(
		func(one: Dictionary) -> bool: return one["kind"] == "runner" and one.has("solid"))[0]
	var body := _game.world.pipe_works.get_node(String(row["id"])).get_child(-1) as Node3D
	var iron := _look().get_node(String(row["id"]) + "/Iron") as Node3D
	_t.check("%s: its heavy body knows its iron" % told, iron.get_child_count() > 0 and (Heavy.of(body)["drawn"] as Array).has(iron))
	var home := iron.global_transform
	# Measured on the iron: the node's own origin is the park's, half a kilometre from what it draws.
	var spots: Array[Vector3] = [body.global_position, body.global_position + Vector3.UP * float(row["solid"][1]) * 0.5]
	var out := body.global_basis.z.normalized()
	await physics_frame
	_game.ctx.events.bumped.emit(body.global_position + out * float(row["solid"][2]) * 0.5, out, 20.0)
	var most := [0.0, 0.0]
	for i in 9:
		await physics_frame
		for k in 2:
			most[k] = maxf(most[k], (iron.global_transform * home.affine_inverse() * spots[k]).distance_to(spots[k]))
	_t.check("%s: the old turbine gives under a blow" % told, minf(most[0], most[1]) > 0.05 and maxf(most[0], most[1]) < 0.35,
		"%.3f m at its middle, %.3f m at its top" % most)
	for i in 360:
		await physics_frame
	_t.check("%s: and stands where it stood" % told, iron.global_transform.is_equal_approx(home))


func _start(pilot: int) -> void:
	if _game.flow.state_name() != "title":
		_game.flow.show_title()
		await _frames(2)
	_game.flow.press_start()
	await _frames(1)
	_game.flow.choose_class(pilot)
	await _frames(3)


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null or not _game.gameplay_ready():
		await process_frame
	await _frames(2)
	_game.menu_modules()
	for def in _game.flow.classes:
		_game.ctx.profile.unlock_pilot(def.id)
	var terrain = _game.ctx.terrain
	var still: Callable = terrain.still_height(1)
	_t.check("the first park's ground can be read ahead", still.is_valid())

	await _start(0)
	var plain := _read(_look())
	_t.check("the first park has pipe works to dress", plain.size() > 20, "%d" % plain.size())
	var walls := _walls(_game.world.pipe_works)
	_t.check("and walls to roll on", walls.size() > 20, "%d" % walls.size())
	var far := 0.0
	var rows: Array = terrain.map().park.pipe_rows
	for row: Dictionary in rows:
		var at: Array = row.get("at", row.get("from", []))
		if at.is_empty():
			continue
		for k in 49:
			var x := float(at[0]) + (k % 7 - 3) * 7.0
			var z := float(at[2]) + (k / 7 - 3) * 7.0
			far = maxf(far, absf(float(still.call(x, z)) - terrain.height(x, z)))
	_t.check("what the threads read is what the ball rolls on", far < 0.001, "%.4f m" % far)
	_t.check("nothing waits after a start without them", _game.presentation.raised_pipe_works == null)

	await _turbine("dressed at once")

	_t.check("the dark makes them", _dark())
	var made = _game.presentation.raised_pipe_works
	_dark()
	_t.check("a second dark makes no second set", _game.presentation.raised_pipe_works == made)
	var early: Node3D = _game.get_node("PipeWorksAhead")
	var half := 0
	while half < 5 and _game.world.raise_a_pipe_row():
		half += 1
	if T.plant_active("--plant-awake"):
		early.process_mode = Node.PROCESS_MODE_INHERIT
	await physics_frame
	await physics_frame
	var asleep := early.find_children("*", "CollisionObject3D", true, false)
	_t.check("asleep and unseen until the park opens", half == 5 and not asleep.is_empty() and not early.is_visible_in_tree()
			and asleep.all(func(body): return not body.can_process()), "%d rows, %d bodies" % [half, asleep.size()])
	await _start(2)
	_t.check("the park opens with those very pipe works", _game.world.pipe_works == early and early.can_process() and early.is_visible_in_tree())
	_t.check("the rest of them was made then, and every wall stands where it always did", _walls(early) == walls,
			"%d and %d walls" % [_walls(early).size(), walls.size()])
	_t.check("another pilot takes them", _game.presentation.raised_pipe_works == null and _look().get_child_count() > 0)
	_t.check("each part is one of them", made.parts.all(func(part): return part.get_parent() == _look()))
	var ahead := _read(_look())
	_t.check("the park looks the same", ahead == plain, "%d and %d parts" % [ahead.size(), plain.size()])
	_t.eq("and is dressed once", _game.world.pipe_works.find_children("PipeLook*", "", false, false).size(), 1)
	await _turbine("with plates made ahead")

	_dark()
	_game.flow.show_title()
	await _frames(2)
	_game.screens.toggle_camp()
	await _frames(3)
	_t.check("in Camp none of them is in the picture", made != _game.presentation.raised_pipe_works \
			and _game.presentation.raised_pipe_works.parts.all(func(part): return not part.is_inside_tree()))
	_game.screens.toggle_camp()
	made = _game.presentation.raised_pipe_works
	await _start(1)
	_t.check("and the start after Camp takes them", _game.presentation.raised_pipe_works == null and _read(_look()) == plain)
	_t.check("with nothing left over", made.parts.all(func(part): return part.get_parent() == _look()))

	_game.presentation.raise_pipe_works(rows.slice(0, 3), still)
	var other: Array = _game.presentation.raised_pipe_works.parts.duplicate()
	_game.world.rebuild_pipe_works()
	_t.check("a park with other rows does not take them", _read(_look()) == plain)
	await _start(0)
	_t.check("and they are gone once it stands", _game.presentation.raised_pipe_works == null)
	_t.check("freed", other.size() == 3 and other.all(func(part): return not is_instance_valid(part)), "%d" % other.size())

	_dark()
	var last: Array = _game.presentation.raised_pipe_works.parts.duplicate()
	_game.queue_free()
	await _frames(3)
	_t.check("a game that ends frees them", last.all(func(part): return not is_instance_valid(part)))
	quit(_t.verdict())
