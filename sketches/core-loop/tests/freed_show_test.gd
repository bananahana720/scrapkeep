extends SceneTree

# What the one let out of a cage shows (freed_show.gd): the plate carries the number of the line they say, a thrown
# thing leaves the hand, and nothing they threw is left behind.

const T := preload("res://tests/support/t.gd")
const FreedShow := preload("res://src/presentation/freed_show.gd")

var _t := T.new("freed_show_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for line: Array in [["dam_judge.freed.1", ["9", "9"]], ["dam_judge.freed.2", ["4", "4"]], ["dam_judge.freed.3", ["7", "7"]], ["", []], ["dam_judge.freed.8", []]]:
		var judge := _let_out("dam_judge", Vector3(0.0, 1.0, 0.0), 10.0)
		judge.says(line[0])
		_t.eq("the plate for '%s'" % line[0], judge.find_children("*", "Label3D", true, false).map(func(l: Label3D) -> String: return l.text), line[1])
		judge.free()
	for who: String in ["rivet", "tally"]:
		var thrower := _let_out(who, Vector3(0.0, 1.0, 0.0), 10.0)
		_play(thrower, 10.0, 2.4)
		var flying := root.find_children("Key" if who == "rivet" else "Button", "Node3D", false, false)
		_t.eq("%s has thrown it" % who, flying.size(), 1)
		thrower.free()
		await process_frame
		_t.check("%s: nothing is left of it" % who, flying.all(func(n) -> bool: return not is_instance_valid(n)))
	var stranger := _let_out("somebody_new", Vector3(0.0, 1.0, 0.0), 10.0)
	_play(stranger, 10.0, 2.0)
	_t.check("somebody without a row of their own still runs", stranger.run.state == FreedShow.FreedRun.RUN)
	stranger.free()
	# 0.25 s after the hit a ball at 25 m/s is 6 m past the cage, and has its back to it.
	var late := _let_out("dam_judge", Vector3(0.0, 1.0, 8.0), 25.0)
	var ball := _play(late, 25.0, 2.0)
	_t.check("a fast ball already past the cage has them ahead of it", late.position.z > ball.z + 2.0, "%.1f m" % (late.position.z - ball.z))
	late.free()
	quit(_t.verdict())


func _let_out(who: String, ball: Vector3, pace: float) -> FreedShow:
	var seat := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = BoxMesh.new()
	seat.add_child(body)
	root.add_child(seat)
	seat.position = Vector3(1.5, 1.3, 2.0)
	var out := FreedShow.new()
	root.add_child(out)
	out.setup(seat, null, who, ball, Vector3(0.0, 0.0, pace), func(_x: float, _z: float) -> float: return 0.0)
	return out


func _play(out: FreedShow, pace: float, seconds: float) -> Vector3:
	var ball := Vector3(0.0, 1.0, 8.0 if pace > 20.0 else 0.0)
	for i in roundi(seconds * 60.0):
		ball.z += pace / 60.0
		out.step(1.0 / 60.0, ball, Vector3(0.0, 0.0, pace))
	return ball
