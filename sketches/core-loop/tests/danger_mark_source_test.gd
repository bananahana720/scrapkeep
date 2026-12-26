extends SceneTree

# A warning has to say where the hit comes from and which way is clear. The dodge watch records
# the attack's source (a shell's launch point, a lane's start, a ring's middle), and the red wedge
# beside the ball points in from there. What is behind the lens never seems to come from ahead, however high it stands. Two
# cream arrowheads stand on the clear side.
# PLANT --plant-by-ground -> [2a from every side, above and below, the red stands on the attacker's side and points in]
# PLANT --plant-by-height -> [2a from every side, above and below, the red stands on the attacker's side and points in]

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const DangerMark := preload("res://src/ui/danger_mark.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const T := preload("res://tests/support/t.gd")

# Where the lens stands from the ball: high over it, and low behind it as in the parks.
const EYES := [Vector3(0.0, 13.0, 16.0), Vector3(0.0, 3.5, 7.9)]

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
	quit(_t.verdict())


func _angle(a: Vector2, b: Vector2) -> float:
	return rad_to_deg(absf(a.angle_to(b)))


# A real mark over a real camera: the escape goes in through aim(), the HUD's own call.
func _mark_for(ball: Vector3, source: Vector3, clear := Vector3.ZERO) -> Node:
	var mark := DangerMark.new()
	root.add_child(mark)
	mark.show_run(0.5)
	mark.aim(_cam, ball, {"source": source, "dir": clear})
	return mark


func _look(ball: Vector3, eye: Vector3, yaw: float) -> void:
	_cam.look_at_from_position(ball + eye.rotated(Vector3.UP, yaw), ball)


# One quarter of a degree at a time round the ball, past the lens on both sides.
func _walks_round(ball: Vector3) -> void:
	for eye: Vector3 in EYES:
		_look(ball, eye, 0.0)
		var worst := 0.0
		var where := []
		for far: float in [6.0, 12.0, 24.0]:
			for high: float in [-4.8, 0.0, 2.0, 4.8]:
				var last := Vector2.ZERO
				for i in 1441:
					var source := ball + Vector3(0.0, high, -far).rotated(Vector3.UP, i * TAU / 1440.0)
					var dir := DangerMark.source_dir(_cam, ball, source)
					if T.plant_active("--plant-by-height"):
						dir = DangerMark.screen_dir(_cam, ball, source)
					if i > 0 and _angle(dir, last) > worst:
						worst = _angle(dir, last)
						where = [far, high, i * 0.25]
					last = dir
		_t.check("2b the red does not jump while a machine walks round the ball", worst < 8.0, "lens %s: %.1f degrees at %s" % [eye, worst, where])


# What the dodge watch says of a blow from there: a body's lane, a shot or a boss's ring round its own middle.
func _strike(kind: String, from: Vector3, ball: Vector3) -> Dictionary:
	var mark: Node3D
	match kind:
		"machine":
			mark = Telegraph.lane(_world, _ground, Threat.Type.LANE, from, ball - from, 40.0, 4.0)
		"shot":
			mark = Telegraph.ring(_world, _ground, Threat.Type.PROJECTILE, ball, 3.6)
			mark.set_flight(from, Threat.lob_bump(Projectile.GRAVITY, 1.9))
		"ring":
			mark = Telegraph.ring(_world, _ground, Threat.Type.INSTANT, from, 40.0)
	mark.set_progress(0.5)
	var escape := _escape_for(mark, ball)
	mark.free()
	return escape


func _directions(ball: Vector3) -> void:
	var looks := 0
	var in_view := 0
	var wrong := {}
	for eye: Vector3 in EYES:
		for yaw: float in [0.0, 1.0, -2.4]:
			_look(ball, eye, yaw)
			var ball_px := _cam.unproject_position(ball)
			for k in 8:
				# Up is ahead of the lens, right is right.
				var way := Vector2(sin(k * TAU / 8.0), -cos(k * TAU / 8.0))
				for far: float in [6.0, 12.0, 24.0]:
					for high: float in [-4.8, -2.0, 0.0, 2.0, 4.8, 12.0]:
						var source := ball + Vector3(way.x * far, high, way.y * far).rotated(Vector3.UP, yaw)
						for kind: String in ["machine", "shot", "ring"]:
							var escape := _strike(kind, source, ball)
							var mark := _mark_for(ball, escape.get("source", Vector3.INF))
							if T.plant_active("--plant-by-height"):
								mark.pointer = DangerMark.screen_dir(_cam, ball, source)
							elif T.plant_active("--plant-by-ground"):
								mark.pointer = DangerMark.ground_dir(_cam, ball, source)
							var red: PackedVector2Array = mark.wedge()
							var middle: Vector2 = (red[0] + red[1] + red[2]) / 3.0 - ball_px
							looks += 1
							var ok := red[0].distance_to(ball_px) < minf(red[1].distance_to(ball_px), red[2].distance_to(ball_px))
							# A body's lane and a ring lie on the ground, whatever the height of who strikes.
							var shown: Vector3 = escape["source"]
							var off := _cam.unproject_position(shown) - ball_px
							var seen := not _cam.is_position_behind(shown) and _cam.get_viewport().get_visible_rect().has_point(ball_px + off)
							if seen and high < 12.0 and off.length() > mark.ball_box.size.x * 0.5:
								in_view += 1
								ok = ok and _angle(middle, off) < 30.0
							elif _cam.is_position_behind(source):
								ok = ok and middle.y > 0.0 and (absf(way.x) < 0.1 or signf(middle.x) == signf(way.x))
							if not ok:
								wrong[[eye, kind, k, far, high]] = middle.normalized()
							mark.free()
	_t.check("2a from every side, above and below, the red stands on the attacker's side and points in", looks == 2592 and in_view > 500 and wrong.is_empty(),
		"%d looks, %d in view, %d wrong %s" % [looks, in_view, wrong.size(), wrong])
	_walks_round(ball)
	_look(ball, EYES[0], 0.0)
	for high: float in [-1.0, 8.0]:
		var mark := _mark_for(ball, ball + Vector3.UP * high)
		_t.check("2c right under the ball it comes from below, right over it from above", mark.pointer == (Vector2.UP if high > 0.0 else Vector2.DOWN), "%.0f m: %s" % [high, mark.pointer])
		mark.free()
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
