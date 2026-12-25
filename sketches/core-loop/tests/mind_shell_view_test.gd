extends SceneTree
# smoke: timeout=60s
# The shell round the Mind's room is gone while it stands between the lens and the ball, and there again for every other
# view. The answer comes from the line itself: from a lens behind the wall it goes through the wall below its top.
# PLANT --plant-shell-stays -> [behind the wall the shell is gone]
# PLANT --plant-one-line -> [a lens that trembles at the wall changes it once]

const T := preload("res://tests/support/t.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")
const ShellView := preload("res://src/presentation/mind_shell_view.gd")
const RADIUS := 1.05


class Eyes extends RefCounted:
	var cam: Camera3D


class Ball extends RefCounted:
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at


var t := T.new("mind_shell_view_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rim := Vector2(MindRoom.rim_r(), MindRoom.rim_up())
	var shut := 0
	var bare := 0
	var seen := 0
	var clear := 0
	for ball_r: float in [10.0, 30.0, 38.0, 41.0, 43.0]:
		for ball_y: float in [1.0, 4.0, 7.5, 14.0]:
			for turn in range(0, 360, 15):
				for up: float in [-1.0, 2.5, 6.0, 12.0]:
					var ball := Vector3(ball_r, ball_y, 0.0)
					var eye := ball + Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn)) * 9.0 + Vector3.UP * up
					var top := _goes_through(eye, ball, rim.x)
					var gone := ShellView.stands_between(eye, ball, rim, false) and not T.plant_active("--plant-shell-stays")
					if top < rim.y + RADIUS:
						seen += 1
						shut += int(not gone)
					elif is_finite(top) and top > rim.y + ShellView.OVER_M.y or Vector2(eye.x, eye.z).length() < rim.x - 1.0:
						clear += 1
						bare += int(gone)
	t.check("behind the wall the shell is gone", shut == 0 and seen > 100, "%d of %d views shut" % [shut, seen])
	t.check("from inside and from over the wall it is there", bare == 0 and clear > 100, "%d of %d views bare" % [bare, clear])
	t.check("for a ball outside it is there", not ShellView.stands_between(Vector3(56.0, 3.0, 0.0), Vector3(50.0, 1.0, 0.0), rim, true))
	var turns := 0
	var was := false
	for i in 240:
		var at := rim.x + ShellView.PAST_M.x + 0.2 * sin(i * 0.7)
		var gone := ShellView.stands_between(Vector3(at, 4.0, 0.0), Vector3(at - 8.0, 2.0, 0.0), rim, was and not T.plant_active("--plant-one-line"))
		turns += int(gone != was)
		was = gone
	t.check("a lens that trembles at the wall changes it once", turns == 1, "%d changes" % turns)
	await _in_the_room(rim)
	quit(t.verdict())


func _in_the_room(rim: Vector2) -> void:
	var eyes := Eyes.new()
	eyes.cam = Camera3D.new()
	root.add_child(eyes.cam)
	var ball := Ball.new()
	var room := Node3D.new()
	root.add_child(room)
	var shell: Array[MeshInstance3D] = []
	for i in 3:
		var part := MeshInstance3D.new()
		room.add_child(part)
		shell.append(part)
	var view := ShellView.new()
	room.add_child(view)
	view.bind(shell, rim, eyes, ball)
	var shown: Array[bool] = []
	for behind: bool in [false, true, false]:
		ball.at = Vector3(42.0, 4.0, 0.0)
		eyes.cam.global_position = ball.at + Vector3(9.0 if behind else -9.0, 2.0, 0.0)
		await process_frame
		await process_frame
		for part in shell:
			shown.append(part.visible)
	t.check("in the running room the three parts of the shell go and come back", shown == [true, true, true, false, false, false, true, true, true], str(shown))
	room.free()
	eyes.cam.free()


# How high the line from a lens outside to the ball is where it goes through the wall. A lens inside: never.
func _goes_through(eye: Vector3, ball: Vector3, wall: float) -> float:
	if Vector2(eye.x, eye.z).length() <= wall:
		return INF
	for i in 2001:
		var at := ball.lerp(eye, i / 2000.0)
		if Vector2(at.x, at.z).length() >= wall:
			return at.y
	return INF
