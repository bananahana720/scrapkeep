# PLANT --plant-stays-on -> [6 a lunge that can only miss]
extends SceneTree

# A warning has to say where the hit comes from and which way is clear. The dodge watch records
# the attack's source (a shell's launch point, a lane's start, a ring's middle), and the red wedge
# beside the ball points in from there. Two cream arrowheads stand on the clear side.

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const DangerMark := preload("res://src/ui/danger_mark.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("danger_mark_source_test")
var _world := Node3D.new()
var _cam := Camera3D.new()
var _ground := FlatGround.new()


class FlatGround:
	func height(_x: float, _z: float) -> float:
		return 0.0


class _Bus:
	signal player_hit(amount: float, source: String)
	signal near_miss(kind: String, at: Vector3)


func _initialize() -> void:
	root.add_child(_world)
	root.add_child(_cam)
	_cam.position = Vector3(0.0, 14.0, 16.0)
	_cam.look_at_from_position(_cam.position, Vector3(0.0, 1.0, 0.0))
	_run.call_deferred()


# The escape the dodge watch publishes for a ball at `at` standing in `mark`.
func _escape_for(mark: Node, at: Vector3) -> Dictionary:
	mark.add_to_group(Threat.GROUP)
	var holder := [at]
	var watch := NearMiss.new()
	watch.setup(_Bus.new(), func() -> Vector3: return holder[0])
	root.add_child(watch)
	watch.step(1.0 / 60.0)
	var escape: Dictionary = watch.escape().duplicate()
	watch.free()
	return escape


func _run() -> void:
	var ball := Vector3(0.0, 1.0, 0.0)
	# A lane committed the way chaser.gd does: from the chaser's body toward the ball, run_body on.
	var from := Vector3(-6.0, 0.0, -8.0)
	var to_ball := (ball - from)
	var lane: Node3D = Telegraph.lane(_world, _ground, Threat.Type.LANE, from, to_ball, Chaser.LUNGE_LENGTH, Chaser.LUNGE_WIDTH)
	lane.run_body(0.0, 2.0)
	lane.set_progress(0.5)
	var e := _escape_for(lane, ball)
	_t.check("1a lane: the watch raised the escape", e.has("dir") and e.has("run"), str(e))
	_t.check("1a lane: the source is the lane's start", e.has("source") and e["source"].is_equal_approx(lane.center), str(e.get("source")))
	lane.free()

	# A shell's ring with its flight, committed as projectile.gd does.
	var launch := Vector3(30.0, 3.0, -30.0)
	var shell: Node3D = Telegraph.ring(_world, _ground, Threat.Type.PROJECTILE, ball + Vector3(1.0, 0.0, 0.0), 3.6)
	shell.set_flight(launch, Threat.lob_bump(Projectile.GRAVITY, 1.9))
	shell.set_progress(0.4)
	var s := _escape_for(shell, ball)
	_t.check("1b shell: the source is the launch point", s.has("source") and s["source"].is_equal_approx(launch), str(s.get("source")))
	shell.free()

	var ring: Node3D = Telegraph.ring(_world, _ground, Threat.Type.INSTANT, Vector3(3.0, 0.0, -2.0), 6.0)
	ring.set_progress(0.4)
	var r := _escape_for(ring, ball)
	_t.check("1c ring: the source is its centre", r.has("source") and r["source"].is_equal_approx(ring.center), str(r.get("source")))
	ring.free()

	_directions(ball)
	_geometry(ball)
	_held()
	_called_off(ball)
	quit(_t.verdict())


func _angle(a: Vector2, b: Vector2) -> float:
	return rad_to_deg(absf(a.angle_to(b)))


# A real mark over a real camera: the escape goes in through aim(), the HUD's own call.
func _mark_for(ball: Vector3, source: Vector3, clear := Vector3.ZERO, velocity := Vector3.ZERO) -> Node:
	var mark := DangerMark.new()
	root.add_child(mark)
	mark.show_run(0.5)
	mark.aim(_cam, ball, {"source": source, "dir": clear}, velocity)
	return mark


func _directions(ball: Vector3) -> void:
	var ball_px := _cam.unproject_position(ball)
	var seen := 0
	for k in 8:
		var screen := Vector2(sin(k * TAU / 8.0), -cos(k * TAU / 8.0))
		var source := _cam.project_position(ball_px + screen * 300.0, 30.0)
		var want: Vector2 = (_cam.unproject_position(source) - ball_px).normalized()
		var mark := _mark_for(ball, source)
		var red: PackedVector2Array = mark.wedge()
		var middle: Vector2 = (red[0] + red[1] + red[2]) / 3.0 - ball_px
		seen += 1
		_t.check("2a on screen, direction %d: the red wedge stands on the attacker's side" % k, _angle(middle, want) <= 5.0, "wedge %s want %s" % [middle, want])
		_t.check("2a direction %d: and its tip points in at the ball" % k, red[0].distance_to(ball_px) < red[1].distance_to(ball_px) and red[0].distance_to(ball_px) < red[2].distance_to(ball_px))
		mark.free()
	_t.check("2a looped", seen == 8)
	# Behind the camera (it looks toward -z from z 16): the way the source lies across the camera's
	# own right and up from the ball, which is the screen edge nearest it.
	var behind := 0
	for source in [Vector3(9.0, 1.0, 30.0), Vector3(-9.0, 1.0, 30.0), Vector3(0.0, 1.0, 40.0)]:
		var off: Vector3 = source - ball
		var want := Vector2(off.dot(_cam.global_basis.x), -off.dot(_cam.global_basis.y)).normalized()
		var mark := _mark_for(ball, source)
		behind += 1
		_t.check("2b behind the camera %s: the wedge stands toward its screen edge" % [source], _cam.is_position_behind(source) and _angle(mark.pointer, want) <= 5.0, "wedge %s want %s" % [mark.pointer, want])
		mark.free()
	_t.check("2b looped", behind == 3)
	_t.check("2c a source on the ball has no direction", DangerMark.screen_dir(_cam, ball, ball) == Vector2.ZERO)


func _geometry(ball: Vector3) -> void:
	var ball_px := _cam.unproject_position(ball)
	var mark := _mark_for(ball, Vector3(-8.0, 0.0, -10.0), Vector3.RIGHT)
	var last := INF
	for i in 11:
		mark.show_run(i / 10.0)
		var far: float = mark.wedge()[0].distance_to(ball_px)
		_t.check("3a at %d tenths of the warning the wedge is nearer than before" % i, far < last, "%.1f after %.1f" % [far, last])
		last = far
	_t.check("3a and it touches the ball as the hit lands", last <= mark.ball_box.size.x * 0.5 + 1.0, "tip %.1f px from the middle, ball %.1f" % [last, mark.ball_box.size.x * 0.5])
	var arrows: Array = mark.arrows()
	_t.eq("3b two arrowheads show the clear side", arrows.size(), 2)
	for arrow in arrows:
		_t.check("3b they stand on that side and point away from the ball", arrow[1].x > ball_px.x and arrow[1].distance_to(ball_px) > arrow[0].distance_to(ball_px))
		for point in arrow:
			_t.check("3b clear of the ball and inside rect()", not mark.ball_box.has_point(point) and mark.rect().grow(1.0).has_point(point), "point %s ball %s" % [point, mark.ball_box])
	mark.free()
	mark = _mark_for(ball, Vector3(-8.0, 0.0, -10.0), Vector3.RIGHT, Vector3.LEFT * 24.0)
	_t.check("3c at speed no arrow asks the ball to turn back", mark.arrows().is_empty() and mark.shown())
	mark.free()
	mark = _mark_for(ball, Vector3(-8.0, 0.0, -10.0), Vector3.RIGHT, Vector3.FORWARD * 24.0)
	_t.eq("3c an arrow across the way it rolls stays", mark.arrows().size(), 2)
	mark.free()
	mark = _mark_for(ball, Vector3(-8.0, 0.0, -10.0), Vector3.RIGHT, Vector3.LEFT * 4.0)
	_t.eq("3c and a slow ball is shown the way back", mark.arrows().size(), 2)
	mark.free()


# The source also rides the held body run (the chaser's lunge after its warning ends).
func _held() -> void:
	var from := Vector3(0.0, 0.0, 0.0)
	var lane: Node3D = Telegraph.lane(_world, _ground, Threat.Type.LANE, from, Vector3(0, 0, -1), 11.0, 2.8)
	lane.run_body(0.0, 2.4)
	lane.set_progress(1.0)
	var e := _escape_for(lane, Vector3(0.0, 0.0, -8.0))
	_t.check("5 held body run: the live lane keeps the escape up", float(e.get("run", -1.0)) == 1.0, str(e))
	_t.check("5 and it carries the lane's start as the source", e.has("source") and e["source"].is_equal_approx(lane.center), str(e.get("source")))
	lane.free()


# A chaser calls its mark off when the ball has sped up: no wedge and no way out point at a blow that cannot come,
# neither in the warning nor in the lunge.
func _called_off(ball: Vector3) -> void:
	for progress in [0.5, 1.0]:
		var lane: Node3D = Telegraph.lane(_world, _ground, Threat.Type.LANE, Vector3(-6.0, 0.0, -8.0), ball - Vector3(-6.0, 0.0, -8.0), Chaser.LUNGE_LENGTH, Chaser.LUNGE_WIDTH)
		lane.run_body(0.0, 2.0)
		lane.set_progress(progress)
		_t.check("6 before that it warns, progress %.1f" % progress, not _escape_for(lane, ball).is_empty())
		if not T.plant_active("--plant-stays-on"):
			lane.call_off()
		var e := _escape_for(lane, ball)
		_t.check("6 a lunge that can only miss: no wedge, no way out, progress %.1f" % progress, e.is_empty(), str(e))
		lane.free()
