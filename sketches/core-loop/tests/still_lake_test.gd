extends SceneTree

# The still lake tells its shaders where the ball has been, where a ring began and when. It is only
# a picture: nothing in it can touch the ball, and no light in it dies with the stage.
# PLANT --plant=ruler-edge -> [a straight bank gets bays of two metres and more], [the corner is round] (the drawn edge is the bare waterline).
const T := preload("res://tests/support/t.gd")
const StillLake := preload("res://src/presentation/still_lake.gd")
const Shoreline := preload("res://src/presentation/still_lake_edge.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const LakeRows := preload("res://src/core/lake_rows.gd")

const GENTLE := 0.077
const WAIT_MS := 20000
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
		_rings_sent(hz)
	_first_picture()
	await _far_away()
	_shore()
	await _edge()
	await _cave()
	_floor()
	quit(t.verdict())


func _ground(at: Vector2) -> float:
	return level - 0.1 if SHORE.has_point(at) else level + 3.0


func _lake(ball: Ball, lake := StillLake.new()) -> StillLake:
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


# The water can be seen from farther off than its mirror is kept up. A picture never drawn shows whatever the graphics
# card's memory held.
func _first_picture() -> void:
	var ball := Ball.new()
	ball.shown = Vector3(0, level + 0.9, -200)
	var lake := _lake(ball)
	var mirror: SubViewport = lake.get_node("Mirror")
	for i in 3:
		lake._process(0.02)
	t.check("a mirror nobody has come near is still drawn once", mirror.render_target_update_mode == SubViewport.UPDATE_ONCE)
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
	ball.position.x = 6.0
	lake._process(0.02)
	t.check("the ball rolls there as it does here", twins[0].global_position.is_equal_approx(Vector3(8, 0, 0)))
	part.free()
	lake._process(0.02)
	t.check("a part that has come off is gone there too", not twins[0].visible)
	lake._process(2.0)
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
	await _sweep(lake, eye)
	ball.shown = Vector3(0, level + 0.9, -200)
	lake._process(0.02)
	t.check("it costs nothing far from it", mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	t.check("nothing in the lake can touch the ball", lake.find_children("*", "CollisionObject3D", true, false).is_empty())
	t.check("no light dies with the stage", lake.find_children("*", "Light3D", true, false).is_empty())
	eye.free()
	_drop(lake, ball)


# The fault the next test must catch: a lake that sends its rings on every frame.
class Chatty extends StillLake:
	func _tell() -> void:
		_rings_changed = true
		super._tell()


# A ring is sent when it begins and when it is gone, not in the frames between: a mark put in its place stays.
func _rings_sent(hz: int) -> void:
	var right := _sends(StillLake.new(), hz)
	t.check("a ring is told to the water and to the lamps at %d Hz" % hz, right["told"])
	t.check("one ring, many frames, one send at %d Hz" % hz, right["again"] == 0, "%d more" % right["again"])
	t.check("and one when it is gone at %d Hz" % hz, right["gone"])
	t.check("a lake that sends it on every frame is caught at %d Hz" % hz, _sends(Chatty.new(), hz)["again"] > hz)


func _sends(lake: StillLake, hz: int) -> Dictionary:
	const MARK := 77
	var ball := Ball.new()
	ball.shown = Vector3(0, level + 0.9 + 14.0, 165)
	_lake(ball, lake)
	var skins: Array[ShaderMaterial] = [lake.get_node("Water").material_override, lake.get_node("Lamps").material_override]
	var all := func(count: int) -> bool: return skins.all(func(skin: ShaderMaterial) -> bool: return skin.get_shader_parameter("ring_count") == count)
	_roll(lake, ball, Vector3(0, -14.0, 0), 1.0, hz)
	var told: bool = all.call(1)
	var again := 0
	for i in hz + 1:
		for skin in skins:
			again += int(i > 0 and skin.get_shader_parameter("ring_count") != MARK)
			skin.set_shader_parameter("ring_count", MARK)
		lake._process(1.0 / hz)
	for i in 40 * hz:
		if skins[0].get_shader_parameter("ring_count") != MARK:
			break
		lake._process(1.0 / hz)
	var gone: bool = all.call(0)
	_drop(lake, ball)
	return {"told": told, "again": again, "gone": gone}


# The rough check may draw the mirror for nothing, but it must never rest while any water is in sight.
func _sweep(lake: StillLake, eye: Camera3D) -> void:
	var box: Rect2 = row["box"]
	var middle := Vector3(box.get_center().x, level, box.get_center().y)
	var water: Array[Vector3] = []
	for i in 12:
		for k in 8:
			var at := box.position + box.size * Vector2(i / 11.0, k / 7.0)
			water.append(Vector3(at.x, level + 0.05, at.y))
	var size := root.get_visible_rect().size
	var in_sight := 0
	var rested := 0
	var missed := 0
	var middle_missed := 0
	for place: Vector3 in [Vector3(0, 5, 172), Vector3(-90, 3, 100), Vector3(130, 9, 220), Vector3(20, 14, 60)]:
		for turn in 16:
			for pitch: float in [-0.9, -0.2, 0.5]:
				eye.transform = Transform3D(Basis.from_euler(Vector3(pitch, turn * TAU / 16.0, 0)), place + Vector3.UP * level)
				await process_frame
				lake._process(0.02)
				var awake: bool = lake.get_node("Mirror").render_target_update_mode == SubViewport.UPDATE_ALWAYS
				var sees := water.any(func(point: Vector3) -> bool: return not eye.is_position_behind(point) and Rect2(Vector2.ZERO, size).has_point(eye.unproject_position(point)))
				in_sight += int(sees)
				rested += int(not awake)
				missed += int(sees and not awake)
				middle_missed += int(sees and not eye.is_position_in_frustum(middle))
	t.check("the mirror never rests while any of the water is in the picture", in_sight > 40 and missed == 0, "%d of %d" % [missed, in_sight])
	t.check("yet it rests often", rested > 40, str(rested))
	t.check("a check that looks at the middle of the water alone is caught", middle_missed > 5, str(middle_missed))


func _shore() -> void:
	var ball := Ball.new()
	var lake := _lake(ball)
	t.check("every post has its lamp", lake.shore_lamps.size() == row["posts"].size() and not lake.shore_lamps.is_empty())
	# Kest's short way starts on this shore, see lake_rows.gd.
	var quiet := Rect2(-35, 190, 30, 40)
	for lamp in lake.shore_lamps:
		var at := Vector2(lamp.x, lamp.z)
		t.check("the lamp at %s hangs over the waterline, just above a rolling ball" % at, lamp.y > level + 2.0 and lamp.y < level + 2.4 and SHORE.grow(1.5).has_point(at) and not SHORE.grow(-2.5).has_point(at))
		t.check("the lamp at %s leaves the quiet shore alone" % at, not quiet.has_point(at))
	_drop(lake, ball)


# The strip along the shore follows the line where the ground comes up through the water.
func _edge() -> void:
	var ball := Ball.new()
	ball.shown = Vector3(0, level + 0.9, 165)
	var lake := _lake(ball)
	# A worker draws the line in real time, so the wait is in seconds: a fast computer draws thousands of frames meanwhile.
	var until := Time.get_ticks_msec() + WAIT_MS
	while not lake.has_node("Edge") and Time.get_ticks_msec() < until:
		lake._process(0.01)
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
		_drawn_edge(lake)
		_laps(lake)
		var banks := lake.get_node("Mirror/Roof/Banks") as MeshInstance3D
		t.check("the mirror has the banks, and no other eye", banks != null and banks.get_world_3d() != lake.get_world_3d())
		t.check("they reach far behind the lake all round", banks != null and banks.get_aabb().encloses(AABB(Vector3(-160, level + 3.0, 50), Vector3(330, 0, 230))))
	_drop(lake, ball)


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")
# The water is heard at the shore nearest to the ear, not out on the lake.
func _laps(lake: StillLake) -> void:
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.current = true
	var off := 0
	for from: Vector2 in [Vector2(0, 165), Vector2(-60, 150), Vector2(60, 190), Vector2(0, 100)]:
		eye.position = Vector3(from.x, level + 4.0, from.y)
		lake._process(0.02)
		var at := (lake.get_node("WorldFx_still_lake") as Node3D).global_position
		var flat := Vector2(at.x, at.z)
		var least := INF
		for lap: Vector3 in lake._laps:
			least = minf(least, eye.position.distance_to(lap))
		off += int(not SHORE.grow(3.0).has_point(flat) or SHORE.grow(-3.0).has_point(flat) or eye.position.distance_to(at) > least + 0.01)
	t.check("the water laps at its nearest shore", off == 0 and lake._laps.size() > 20, "%d off, %d places" % [off, lake._laps.size()])
	eye.free()
@warning_ignore_restore("return_value_discarded", "unsafe_method_access", "unsafe_property_access")


# The water is drawn with bays and round corners, never out over the bank, and a hollow in the bed is never drawn bare.
func _drawn_edge(lake: StillLake) -> void:
	var map: Texture2D = lake.get_node("Water").material_override.get_shader_parameter("shore_map")
	var strip: MeshInstance3D = lake.get_node("Edge")
	t.check("the water and its strip know the drawn edge", map != null and strip.material_override.get_shader_parameter("shore_map") == map)
	if map == null:
		return
	var box: Rect2 = row["box"]
	var picture := map.get_image()
	if T.plant_active("--plant=ruler-edge"):
		for y in picture.get_height():
			for x in picture.get_width():
				var at := box.position + Vector2(x, y) * Shoreline.CELL
				var in_shore := (at - SHORE.position).min(SHORE.end - at)
				picture.set_pixel(x, y, Color(minf(in_shore.x, in_shore.y), 0, 0))
	var inside := func(at: Vector2) -> float: return picture.get_pixelv(Vector2i((at - box.position) / Shoreline.CELL)).r
	var dry := 0
	for y in picture.get_height():
		for x in picture.get_width():
			var at := box.position + Vector2(x, y) * Shoreline.CELL
			dry += int(_ground(at) >= level and picture.get_pixel(x, y).r > 0.0)
	t.check("no water is drawn on the bank", dry == 0, "%d places" % dry)
	var least := INF
	var most := -INF
	for x in range(-60, 72, 2):
		var back: float = 6.0 - inside.call(Vector2(x, SHORE.position.y + 6.0))
		least = minf(least, back)
		most = maxf(most, back)
	t.check("a straight bank gets bays of two metres and more", most - least > 2.0, "%.2f to %.2f m" % [least, most])
	t.check("the corner is round", inside.call(Vector2(90, 198)) < inside.call(Vector2(90, 168)) - 1.0)
	t.check("the middle stays open water", inside.call(Vector2(0, 168)) > 20.0)
	var hollow := func(at: Vector2) -> float: return _ground(at) - (0.2 if Rect2(80, 194, 12, 8).has_point(at) else 0.0)
	var out := {}
	Shoreline.read(hollow, box, level, out)
	var low: float = (out["shore"] as Image).get_pixelv(Vector2i((Vector2(90, 200) - box.position) / Shoreline.CELL)).r
	t.check("low ground in a corner stays under water", low > 0.0, "%.2f m" % low)
	_wet_ground(box)


# On a gentle bank the wet ground ends in bays as well. A wall stays dry.
# Planted by hand: WASH_M 0.0 in still_lake_edge.gd -> [the wet ground on a gentle bank has bays of two metres and more].
func _wet_ground(box: Rect2) -> void:
	var gentle := func(at: Vector2) -> float: return level + clampf((SHORE.position.y - at.y) * GENTLE, -0.1, 3.0) if SHORE.grow(60.0).has_point(at) else level + 3.0
	var out := {}
	Shoreline.read(gentle, box, level, out)
	var ends := PackedFloat32Array()
	var last: float = Shoreline.ROWS[-1]
	for k in out["marks"].size():
		var at := Vector2(out["verts"][k].x, out["verts"][k].z)
		if is_equal_approx(out["marks"][k].x, last + out["marks"][k].y) and absf(at.x) < 60.0 and at.y < SHORE.position.y:
			ends.append(SHORE.position.y - at.y)
	var spread := Array(ends)
	spread.sort()
	t.check("the wet ground on a gentle bank has bays of two metres and more", spread.size() > 50 and spread[-1] - spread[0] > 2.0, "%d ends" % spread.size())
	t.check("it climbs no more than a third of a metre on the way", spread.size() > 50 and (spread[-1] - last) * GENTLE < Shoreline.WASH_RISE + 0.05)
	var steep := {}
	Shoreline.read(_ground, box, level, steep)
	t.check("a wall stays dry above its foot", Array(steep["marks"]).all(func(mark: Vector2) -> bool: return mark.y < 0.4))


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
	var until := Time.get_ticks_msec() + WAIT_MS
	while not lake.has_node("Mirror/Roof/Cave") and Time.get_ticks_msec() < until:
		lake._process(0.01)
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
