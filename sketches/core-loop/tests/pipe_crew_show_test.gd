extends SceneTree

# What one sees of the three workers and their pipe (pipe_crew_show.gd): plates big enough to read from the rolling ball,
# upside down when the pipe has been hit until they notice, and nobody in the picture while they are inside.

const T := preload("res://tests/support/t.gd")
const PipeCrew := preload("res://src/presentation/pipe_crew.gd")
const PipeCrewShow := preload("res://src/presentation/pipe_crew_show.gd")

const ROW := {"at": [14.0, 0.0], "yaw_deg": 0.0, "road": 1.0, "near_m": 15.0, "room": [12.0, -8.0, 20.0, 60.0]}
# So many pixels high on a screen of 1080 a plate has to be, for so long.
const READ_PX := 45.0
const READ_S := 0.6

var _t := T.new("pipe_crew_show_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for pace: float in [12.0, 22.0]:
		for lane: float in [0.0, 6.0, 10.0]:
			_reads(pace, lane)
	_hit()
	for stops: float in [0.0, 6.0, 14.0]:
		for off: float in [-1.8, 0.0, 1.8]:
			_hit_and_looked_at(stops, off)
	quit(_t.verdict())


func _show(row := ROW) -> PipeCrewShow:
	var bodies := []
	for i in 3:
		var body := Node3D.new()
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		body.add_child(mesh)
		bodies.append([body, null])
	var show := PipeCrewShow.new()
	root.add_child(show)
	show.setup(bodies, row, 4, func(_x: float, _z: float) -> float: return 0.0)
	return show


func _reads(pace: float, lane: float) -> void:
	var show := _show()
	var ball := Vector3(lane, 1.0, -50.0)
	var read := 0.0
	var beside := 0
	while ball.z < 10.0:
		ball.z += pace / 60.0
		show.step(1.0 / 60.0, ball, Vector3.BACK * pace)
		var eye := Transform3D(Basis.from_euler(Vector3(-0.3, PI, 0.0)), ball + Vector3(0.0, 4.0, -7.7))
		var good := 0
		for plate: Node3D in show.plates():
			var from := eye.affine_inverse() * plate.global_position
			var on := Vector2(from.x, from.y) / -from.z / tan(deg_to_rad(40.0))
			var px := PipeCrewShow.PLATE.y / -from.z / tan(deg_to_rad(40.0)) * 540.0
			var facing := (-plate.global_basis.z).normalized().dot((eye.origin - plate.global_position).normalized())
			var upright := plate.global_basis.y.normalized().y > 0.8
			good += 1 if plate.visible and from.z < -1.0 and absf(on.x) < 16.0 / 9.0 and absf(on.y) < 1.0 and px >= READ_PX and facing > 0.4 and upright and show.crew.out >= 1.0 else 0
		read += 1.0 / 60.0 if good == 3 else 0.0
		if absf(ball.z) < 4.0:
			beside += show.people().filter(func(body: Node3D) -> bool: return body.visible).size()
	var what := "at %d m/s, %.0f m away" % [pace, 14.0 - lane]
	_t.check(what + ": all three numbers can be read", read >= READ_S, "%.2f s" % read)
	_t.eq(what + ": and as it goes by nobody is outside", beside, 0)
	show.free()


func _hit() -> void:
	var show := _show()
	var ball := Vector3(14.0, 1.0, -30.0)
	var down := 0
	var up := 0.0
	for i in 60 * 8:
		ball.z += 20.0 / 60.0
		show.step(1.0 / 60.0, ball, Vector3.BACK * 20.0)
		if show.crew.state == PipeCrew.DIZZY and show.crew.out >= 1.0:
			var upright := show.plates().filter(func(plate: Node3D) -> bool: return plate.global_basis.y.normalized().y > 0.8).size()
			down += 1 if upright == 0 and up == 0.0 else 0
			up += 1.0 / 60.0 if upright == 3 else 0.0
	_t.check("after a hit the numbers are upside down at first", down > 30, "%d steps" % down)
	_t.check("and then upright, long enough to read them", up >= 1.0, "%.2f s" % up)
	show.free()


# Where there is little room the pipe stops before the ball has gone by. Wherever the ball stops then, and turns to look, the
# numbers can be read: on this face of the plates or on the other one.
func _hit_and_looked_at(stops: float, off: float) -> void:
	var row := ROW.duplicate()
	row["room"] = [13.0, -5.0, 5.0, 15.0]
	var show := _show(row)
	var ball := Vector3(14.0 + off, 1.0, -30.0)
	var pace := 20.0
	var read := 0.0
	var steps := 0
	while steps < 60 * 7:
		steps += 1
		if ball.z > stops - 8.0 and show.crew.trick == "ram":
			pace = maxf(pace - 28.0 / 60.0, 0.0)
		ball.z += pace / 60.0
		show.step(1.0 / 60.0, ball, Vector3.BACK * pace)
		var eye := ball + (ball - show.crew.pos).slide(Vector3.UP).normalized() * 7.7 + Vector3.UP * 4.0
		var good := show.plates().filter(func(plate: Node3D) -> bool:
			var facing := (-plate.global_basis.z).normalized().dot((eye - plate.global_position).normalized())
			var face: Node3D = plate.get_node("Front" if facing > 0.0 else "Back")
			return plate.visible and show.crew.out >= 1.0 and face.visible and absf(facing) > 0.4 and plate.global_basis.y.normalized().y > 0.8)
		read += 1.0 / 60.0 if good.size() == 3 else 0.0
	_t.check("hit %.1f m off its middle, and the ball stops at %.0f m: the numbers can be read from there" % [off, ball.z], read >= 1.0, "%.2f s" % read)
	_t.check("  the same number on both faces", show.plates().all(func(plate: Node3D) -> bool: return plate.get_node("Front").mesh == plate.get_node("Back").mesh))
	show.free()
