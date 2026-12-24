extends SceneTree

# The mark on the boss never covers the ball: the guard ring waits while the boss stands behind
# it and does not flicker at the edge, the open mark moves clear and stays on the screen.
const T := preload("res://tests/support/t.gd")
const BossSpot := preload("res://src/ui/boss_spot.gd")
const HALF := 90.0

var _t := T.new("boss_spot_test")
var _spot := BossSpot.new()
var _cam := Camera3D.new()
var _boss := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for node in [_cam, _boss, _spot]:
		root.add_child(node)
	_cam.make_current()
	_boss.position = Vector3(0.0, -BossSpot.LIFT_M, -20.0)
	await process_frame
	var boss_at := _cam.unproject_position(BossSpot.spot_of(_boss))
	var away := boss_at + Vector2(400.0, 0.0)
	_hold(away, 0.5, 0.0)
	_t.check("beside the ball the guard ring shows", _spot.shown())
	_hold(boss_at, 0.5, 0.0)
	_t.check("behind the ball it waits", not _spot.shown())
	var turns := 0
	var was := _spot.shown()
	var room := HALF + _spot.spot().z
	for i in 60:
		_hold(boss_at + Vector2(room + 4.0 * sin(i), 0.0), 0.5, 0.0)
		turns += int(_spot.shown() != was)
		was = _spot.shown()
	_t.check("at the edge it does not flicker", turns <= 1, "%d changes" % turns)
	var covered := []
	for x in range(-200, 201, 10):
		for y in range(-120, 121, 20):
			var ball := boss_at + Vector2(x, y)
			_hold(ball, 0.0, 0.6)
			var at: Vector3 = _spot.spot()
			if not _spot.shown() or Vector2(at.x, at.y).distance_to(ball) < HALF + at.z - 0.5:
				covered.append(Vector2(x, y))
	_t.eq("open, it always shows and never covers the ball", covered, [])
	var place := BossSpot.spot_of(_boss)
	var rings := []
	for metres: float in [9.0, 7.0, 9.0, 11.0]:
		_spot.step(1.0, _boss, _cam, 0.0, 0.6, Rect2(), place + Vector3(metres, 0.0, 0.0))
		rings.append(_spot.ringed())
	_t.eq("near the boss the arrowheads stand alone, and the ring comes back with room to spare", rings, [true, false, false, true])
	_hold(away, 0.0, 0.6)
	var mark: Rect2 = _spot.mark_box()
	var plate := Rect2(mark.get_center() - Vector2(60.0, 10.0), Vector2(120.0, 30.0))
	_t.check("a key plate stands on top of the mark, not across it", mark.has_area() and not BossSpot.over_mark(plate, mark).intersects(mark))
	var clear := Rect2(mark.end + Vector2(5.0, 5.0), Vector2(20.0, 20.0))
	_t.eq("one beside it stays where it is", BossSpot.over_mark(clear, mark), clear)
	_hold(away, 0.5, 0.0)
	_t.check("the open mark gives way to a find's words", BossSpot.over_words(mark, [mark.grow(-4.0)] as Array[Rect2], false))
	var beside: Array[Rect2] = [Rect2(mark.end.x + 6.0, mark.position.y, 200.0, 60.0)]
	_t.check("and comes back only well clear of them", not BossSpot.over_words(mark, beside, false) and BossSpot.over_words(mark, beside, true))
	_t.check("a guard ring takes no room from a plate", not _spot.mark_box().has_area())
	for node in [_cam, _boss, _spot]:
		node.free()
	quit(_t.verdict())


func _hold(ball: Vector2, guard: float, left: float) -> void:
	_spot.step(1.0, _boss, _cam, guard, left, Rect2(ball - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0))
