extends SceneTree

# The still lake tells its shaders where the ball has been, where a ring began and when. It is only
# a picture: nothing in it can touch the ball, and no light in it dies with the stage.
const T := preload("res://tests/support/t.gd")
const StillLake := preload("res://src/presentation/still_lake.gd")
const LakeRows := preload("res://src/core/lake_rows.gd")
const BeatRows := preload("res://src/world/beat_rows.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")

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
		_blows(hz)
	_far_away()
	_shore()
	quit(t.verdict())


func _ground(at: Vector2) -> float:
	return level - 0.1 if SHORE.has_point(at) else level + 3.0


func _lake(ball: Ball, beat = null) -> StillLake:
	var lake := StillLake.new()
	root.add_child(ball)
	root.add_child(lake)
	lake.setup(row, _ground, func(_x, _z): return level + 17.0)
	lake.bind(ball, beat)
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
	way = _told(lake, "way")
	t.check("a ball that stops lets its wave run on at %d Hz" % hz, absf(float(_told(lake, "clock")) - way[0].z - 1.0) < 0.05)
	_roll(lake, ball, Vector3.ZERO, 4.0, hz)
	t.check("the wake is gone after four seconds at %d Hz" % hz, _told(lake, "way_count") == 0)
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


func _blows(hz: int) -> void:
	var ball := Ball.new()
	ball.shown = Vector3(-30, level + 0.9, 160)
	var beat := DeepBeat.new()
	var lake := _lake(ball, beat)
	_roll(lake, ball, Vector3.ZERO, 0.1, hz)
	beat.fall("black_lake", ball.shown)
	for i in 3 * hz:
		beat.step(1.0 / hz, 1.0)
		lake._process(1.0 / hz)
		if _told(lake, "ring_count") == 2:
			break
	var rings: PackedVector4Array = _told(lake, "rings")
	var kinds: PackedVector4Array = _told(lake, "ring_kind")
	t.check("each blow starts one ring at %d Hz" % hz, _told(lake, "ring_count") == 2)
	t.check("they begin as far apart as the blows at %d Hz" % hz, absf(rings[1].z - rings[0].z - DeepBeat.GAP_S) < 2.0 / hz)
	t.check("the first is long, the second short and faster", kinds[0].y > kinds[1].y and kinds[1].x > kinds[0].x and kinds[0].x > 30.0)
	var off := Vector2(rings[0].x, rings[0].y).distance_to(Vector2(-30, 160))
	t.check("a ring begins near the ball, not at it", off > 5.0 and off < 20.0)
	_drop(lake, ball)


func _far_away() -> void:
	var ball := Ball.new()
	ball.shown = Vector3(0, level + 0.9, 165)
	var lake := _lake(ball)
	var mirror: SubViewport = lake.get_node("Mirror")
	lake._process(0.02)
	t.check("the mirror is drawn at the lake", mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	ball.shown = Vector3(0, level + 0.9, -200)
	lake._process(0.02)
	t.check("and costs nothing far from it", mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	t.check("nothing in the lake can touch the ball", lake.find_children("*", "CollisionObject3D", true, false).is_empty())
	t.check("no light dies with the stage", lake.find_children("*", "Light3D", true, false).is_empty())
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
	var places: Array = BeatRows.of("park_sinkhole").filter(func(place: Dictionary) -> bool: return place["id"] == "black_lake")
	t.check("the double beat always comes to the lake", places.size() == 1 and places[0]["always"] and SHORE.has_point(places[0]["at"]))
	_drop(lake, ball)
