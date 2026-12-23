extends SceneTree

# The still lake tells its shaders where the ball has been, where a ring began and when. It is only
# a picture: nothing in it can touch the ball, and no light in it dies with the stage.
const T := preload("res://tests/support/t.gd")
const StillLake := preload("res://src/presentation/still_lake.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const LakeRows := preload("res://src/core/lake_rows.gd")

const SHORE := Rect2(-82, 134, 176, 68)

var t := T.new("still_lake_test")
var row: Dictionary = LakeRows.of("park_sinkhole")
var level: float = row["level"]


class Ball extends Node3D:
	var shown := Vector3.ZERO

	func shown_position() -> Vector3:
		return shown


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_wake(hz)
		_landing(hz)
	await _far_away()
	_shore()
	await _edge()
	await _cave()
	_floor()
	quit(t.verdict())


func _ground(at: Vector2) -> float:
	return level - 0.1 if SHORE.has_point(at) else level + 3.0


func _lake(ball: Ball) -> StillLake:
	var lake := StillLake.new()
	root.add_child(ball)
	root.add_child(lake)
	lake.setup(row, _ground, func(_x, _z): return level + 17.0)
	lake.bind(ball)
	lake.set_process(false)
	return lake


func _drop(lake: StillLake, ball: Ball) -> void:
	lake.free()
	ball.free()


func _told(lake: StillLake, word: String) -> Variant:
	return (lake.get_node("Water") as MeshInstance3D).material_override.get_shader_parameter(word)


func _roll(lake: StillLake, ball: Ball, velocity: Vector3, seconds: float, hz: int) -> void:
	for i in roundi(seconds * hz):
		ball.shown += velocity / hz
		lake._process(1.0 / hz)


func _wake(hz: int) -> void:
	var ball := Ball.new()
	ball.shown = Vector3(-60, level + 0.9, 165)
	var lake := _lake(ball)
	_roll(lake, ball, Vector3(30, 0, 0), 3.0, hz)
	var way: PackedVector4Array = _told(lake, "way")
	var many: int = _told(lake, "way_count")
	var clock: float = _told(lake, "clock")
	t.check("the wake at %d Hz begins at the ball" % hz, Vector2(way[0].x, way[0].y).distance_to(Vector2(ball.shown.x, 165)) < 0.01)
	t.check("the wake at %d Hz reaches back to where the ball came in" % hz, many <= way.size() and clock - way[many - 1].z > 2.8 and way[many - 1].x < -58.0)
	var in_order := true
	for i in range(1, many):
		in_order = in_order and way[i].z <= way[i - 1].z and way[i].x <= way[i - 1].x
	t.check("the wake at %d Hz runs from new to old" % hz, in_order)
	_roll(lake, ball, Vector3.ZERO, 1.0, hz)
	var early: Vector4 = _told(lake, "stirred")
	_roll(lake, ball, Vector3.ZERO, 1.0, hz)
	var later: Vector4 = _told(lake, "stirred")
	t.check("the water heals from the ball outwards at %d Hz" % hz, absf(early.w - StillLake.CALM_STEP) < 0.2 and absf(later.w - 2.0 * StillLake.CALM_STEP) < 0.2 and later.z > 0.5 and Vector2(later.x, later.y).distance_to(Vector2(ball.shown.x, 165)) < 0.01, "%s then %s" % [early, later])
	way = _told(lake, "way")
	t.check("a ball that stops lets its wave run on at %d Hz" % hz, absf(float(_told(lake, "clock")) - way[0].z - 2.0) < 0.05)
	_roll(lake, ball, Vector3.ZERO, 4.0, hz)
	t.check("the wake is gone and all is calm after six seconds at %d Hz" % hz, _told(lake, "way_count") == 0 and _told(lake, "stirred").z == 0.0)
	_roll(lake, ball, Vector3(30, 0, 0), 0.5, hz)
	ball.shown = Vector3(40, level + 0.9, 150)
	_roll(lake, ball, Vector3(30, 0, 0), 0.5, hz)
	way = _told(lake, "way")
	t.check("a ball that is put elsewhere draws no line there at %d Hz" % hz, way.slice(0, _told(lake, "way_count")).size() > 2 and Array(way.slice(0, _told(lake, "way_count"))).all(func(point: Vector4) -> bool: return point.x > 39.0))
	_drop(lake, ball)


func _landing(hz: int) -> void:
	for fall: Array in [[2.0, 0], [14.0, 1]]:
		var ball := Ball.new()
		ball.shown = Vector3(0, level + 0.9 + fall[0], 165)
		var lake := _lake(ball)
		_roll(lake, ball, Vector3(0, -fall[0], 0), 1.0, hz)
		t.check("landing at %d m/s makes %d rings at %d Hz" % [fall[0], fall[1], hz], _told(lake, "ring_count") == fall[1])
		_drop(lake, ball)


func _far_away() -> void:
	var ball := Ball.new()
	ball.shown = Vector3(0, level + 0.9, 165)
	var lake := _lake(ball)
	var mirror: SubViewport = lake.get_node("Mirror")
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	part.mesh.size = Vector3.ONE * 1.8
	part.material_override = StandardMaterial3D.new()
	part.material_override.next_pass = InkOutline.ink("pilot")
	ball.add_child(part)
	part.position = Vector3(2, 0, 0)
	var eye := Camera3D.new()
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(eye)
	eye.position = Vector3(0, level + 5.0, 172)
	eye.current = true
	lake._process(0.02)
	t.check("the mirror is drawn at the lake", mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	var twins := lake.get_node("Mirror/Ball").get_children()
	t.check("the ball stands in it once more, without its outline", twins.size() == 1 and twins[0].visible
			and twins[0].get_active_material(0) != null and twins[0].get_active_material(0).next_pass == null and part.material_override.next_pass != null)
	t.check("where the ball is", twins.size() == 1 and twins[0].global_position.is_equal_approx(Vector3(2, 0, 0)))
	t.check("the mirror's eye has a small world of its own to search", mirror.find_world_3d() != lake.get_world_3d() and twins[0].get_world_3d() == mirror.find_world_3d())
	# With a still ball the mirror is drawn for every second picture, so two steps bring a new one.
	var step := func(seconds: float) -> void:
		for i in 2:
			lake._process(seconds)
	ball.position.x = 6.0
	step.call(0.02)
	t.check("the ball rolls there as it does here", twins[0].global_position.is_equal_approx(Vector3(8, 0, 0)))
	part.free()
	step.call(0.02)
	t.check("a part that has come off is gone there too", not twins[0].visible)
	step.call(2.0)
	await process_frame
	t.check("and is cleared away", lake.get_node("Mirror/Ball").get_child_count() == 0)
	# On the shore with the lake at one's back.
	eye.position.z = 100.0
	await process_frame
	await process_frame
	lake._process(0.02)
	t.check("and costs nothing while none of the water is in the picture", mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	eye.rotation.y = PI
	await process_frame
	await process_frame
	lake._process(0.02)
	t.check("it is drawn again as soon as the water is", mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	var drawn := func(speed: float, hz: int) -> int:
		var count := 0
		for i in hz:
			ball.shown.x += speed / hz
			lake._process(1.0 / hz)
			count += int(mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
		return count
	eye.position.z = 110.0
	for hz: int in [60, 90, 120]:
		t.check("a rolling ball has its mirror in every picture at %d Hz" % hz, drawn.call(10.0, hz) >= hz - 1)
		t.check("a still one in every second at %d Hz" % hz, absi(drawn.call(0.0, hz) * 2 - hz) <= 2)
	eye.position.z = 60.0
	t.check("and so has an eye far from the water", absi(drawn.call(10.0, 60) * 2 - 60) <= 2)
	# The picture is one frame old and the eye has turned: the water must look each lamp up where it was then.
	ball.shown = Vector3(0, level + 0.9, 165)
	step.call(0.02)
	if mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		lake._process(0.02)
	var then := eye.global_transform
	eye.rotation.y += 0.05
	eye.position.x += 0.4
	lake._process(0.02)
	var turn: Projection = _told(lake, "mirror_turn")
	var lamp := Vector3(12, level + 8.0, 170)
	var here := eye.global_transform.affine_inverse() * lamp
	var turned := turn * Vector4(here.x, here.y, here.z, 1.0)
	var old := Vector3(turned.x, turned.y, turned.z)
	t.check("a picture one frame old is looked up from where it was seen", mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED and old.distance_to(then.affine_inverse() * lamp) < 0.001, "%s" % old)
	lake._process(0.02)
	t.check("and a new one as it is", _told(lake, "mirror_turn") == Projection())
	ball.shown = Vector3(0, level + 0.9, -200)
	lake._process(0.02)
	t.check("it costs nothing far from it", mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	t.check("nothing in the lake can touch the ball", lake.find_children("*", "CollisionObject3D", true, false).is_empty())
	t.check("no light dies with the stage", lake.find_children("*", "Light3D", true, false).is_empty())
	eye.free()
	_drop(lake, ball)


func _shore() -> void:
	var ball := Ball.new()
	var lake := _lake(ball)
	t.check("every post has its lamp", lake.shore_lamps.size() == row["posts"].size() and not lake.shore_lamps.is_empty())
	# Kest's short way starts on this shore, see lake_rows.gd.
	var quiet := Rect2(-35, 190, 30, 40)
	for lamp in lake.shore_lamps:
		var at := Vector2(lamp.x, lamp.z)
		t.check("the lamp at %s hangs low over the waterline" % at, lamp.y > level + 0.3 and lamp.y < level + 2.0 and SHORE.grow(1.5).has_point(at) and not SHORE.grow(-2.5).has_point(at))
		t.check("the lamp at %s leaves the quiet shore alone" % at, not quiet.has_point(at))
	_drop(lake, ball)


# The strip along the shore follows the line where the ground comes up through the water.
func _edge() -> void:
	var ball := Ball.new()
	ball.shown = Vector3(0, level + 0.9, 165)
	var lake := _lake(ball)
	for i in 500:
		lake._process(0.01)
		if lake.has_node("Edge"):
			break
		await process_frame
	t.check("the shore has its strip", lake.has_node("Edge"))
	if lake.has_node("Edge"):
		var points: PackedVector3Array = lake.get_node("Edge").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var off := 0
		var shut := SHORE.grow(3.0)
		var middle := SHORE.grow(-3.0)
		for point in points:
			var at := Vector2(point.x, point.z)
			off += int(not shut.has_point(at) or middle.has_point(at) or point.y < level)
		t.check("it runs along the shore and nowhere else", points.size() > 1000 and off == 0, "%d of %d off" % [off, points.size()])
		var banks := lake.get_node("Mirror/Roof/Banks") as MeshInstance3D
		t.check("the mirror has the banks, and no other eye", banks != null and banks.get_world_3d() != lake.get_world_3d())
		t.check("they reach far behind the lake all round", banks != null and banks.get_aabb().encloses(AABB(Vector3(-160, level + 3.0, 50), Vector3(330, 0, 230))))
	_drop(lake, ball)


# The mirror's eye sees the shafts of light themselves and a plain twin of the roof, and no other eye sees the twin.
func _cave() -> void:
	var ball := Ball.new()
	ball.shown = Vector3(0, level + 0.9, 165)
	var lake := _lake(ball)
	var cave := Node3D.new()
	root.add_child(cave)
	for label: String in ["SkylightShaft_3", "Vault0_40", "Vault9_9", "Land0_40", "Throat3", "Throat4"]:
		var part := MeshInstance3D.new()
		part.name = label
		part.mesh = BoxMesh.new()
		part.position = Vector3(3, 20, 4 if label != "Vault9_9" else -500)
		cave.add_child(part)
	# A machine with small parts, wading close to the eye, and one far away.
	for at: Vector3 in [Vector3(0, 0, 150), Vector3(60, 0, 150)]:
		for i in 30:
			var part := MeshInstance3D.new()
			part.name = "%s%d" % ["Close" if at.x < 1.0 else "Far", i]
			part.mesh = BoxMesh.new()
			part.scale = Vector3.ONE * (1.0 + i * 0.1)
			part.position = at + Vector3(0, level + 0.9, 0)
			cave.add_child(part)
	# A mark on the ground beside it, and the sky's dome, which the engine names wherever it is.
	for sort: Array in [["Paint", Vector3(0, level + 0.8, 152), Vector3(9, 1, 9)], ["Dome", Vector3(0, level + 90.0, 150), Vector3(2, 2, 2)]]:
		var part := MeshInstance3D.new()
		part.name = sort[0]
		part.mesh = BoxMesh.new()
		part.position = sort[1]
		part.scale = sort[2]
		cave.add_child(part)
	var eye := Camera3D.new()
	cave.add_child(eye)
	eye.position = Vector3(0, level + 5.0, 156)
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	eye.current = true
	lake.mirror_cave(cave)
	await process_frame
	for i in 500:
		lake._process(0.01)
		if lake.has_node("Mirror/Roof/Cave"):
			break
		await process_frame
	var twins := lake.get_node("Mirror/Roof").get_children().filter(func(rock: Node) -> bool: return rock.name != "Banks")
	t.check("a shaft of light stands in the mirror", lake.get_node("Mirror/Still").has(cave.get_node("SkylightShaft_3").get_instance_id()))
	t.check("the cave stands in it as one plain piece that no other eye sees", twins.size() == 1 and twins[0].get_world_3d() != lake.get_world_3d())
	if twins.size() == 1:
		var arrays: Array = twins[0].mesh.surface_get_arrays(0)
		var space: AABB = twins[0].get_aabb()
		t.check("near rock is in it, holes, far rock and the land above are not", arrays[Mesh.ARRAY_INDEX].size() == 36 and space.position.is_equal_approx(Vector3(2.5, 19.5, 3.5)) and space.size.is_equal_approx(Vector3.ONE), "%d corners in %s" % [arrays[Mesh.ARRAY_INDEX].size(), space])
	# Without a screen the engine keeps no list of what stands where, so the lake is told.
	var ids := PackedInt64Array(cave.find_children("*", "MeshInstance3D", true, false).map(func(part: Node) -> int: return part.get_instance_id()))
	var ask := func() -> void:
		for i in 5:
			lake.mirror_standing(ids)
	ask.call()
	var stand := func(label: String) -> Array: return cave.find_children(label + "*", "MeshInstance3D", true, false).filter(func(part: MeshInstance3D) -> bool: return lake.get_node("Mirror/Standing").has(part.get_instance_id()))
	var close: Array = stand.call("Close")
	t.check("of what stands in the water the largest parts stand in the mirror, no more than it has room for", close.size() > 10 and close.size() + stand.call("Far").size() <= StillLake.STANDING_ROOM and close.has(cave.get_node("Close29")) and not close.has(cave.get_node("Close0")), "%d close, %d far" % [close.size(), stand.call("Far").size()])
	eye.position.x = 60
	await process_frame
	await process_frame
	for i in 2:
		lake._process(0.01)
	ask.call()
	t.check("and the room goes to the others when the eye goes there", stand.call("Far").has(cave.get_node("Far29")) and stand.call("Close").size() < close.size(), "%d close, %d far" % [stand.call("Close").size(), stand.call("Far").size()])
	for label: String in ["Dome", "Paint"]:
		t.check("%s is no part that stands in the water" % label.to_lower(), stand.call(label).is_empty())
	for label: String in ["Vault0_40", "Land0_40"]:
		var id: int = cave.get_node(label).get_instance_id()
		t.check("%s itself stays out of it" % label, not lake.get_node("Mirror/Still").has(id) and not lake.get_node("Mirror/Standing").has(id))
	cave.free()
	_drop(lake, ball)


func _floor() -> void:
	t.check("ground under the lake is wet", LakeRows.wet("park_sinkhole", Vector2(5, 165), level - 0.1))
	t.check("a bank inside its box is dry", not LakeRows.wet("park_sinkhole", Vector2(5, 165), level + 0.1))
	t.check("low ground elsewhere is dry", not LakeRows.wet("park_sinkhole", Vector2(5, 300), level - 0.1) and not LakeRows.wet("park_dam", Vector2(5, 165), level - 0.1))
