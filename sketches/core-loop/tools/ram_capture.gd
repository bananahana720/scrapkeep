extends "res://tools/capture_rig.gd"

# Rolls the ball into a thing that a hit opens, at a chosen speed, and prints the ball's speed
# frame by frame around the contact. The ball is set down on a line and coasts; the camera is
# the game's own. Films need a display; the numbers do not.
#   godot --path sketches/core-loop [--write-movie <file>.avi] --fixed-fps 60 \
#     --resolution 1600x900 --script res://tools/ram_capture.gd -- \
#     --thing=cage --stage=1 --speed=14 [--angle=0] [--lane=0] [--hz=90]
# TRACE lines: tick, seconds from contact, planar speed, distance to the thing. RESULT is one line
# of JSON. MARK gives the drawn frame on which the thing first answered, for cutting the film.

const Palette := preload("res://src/core/palette.gd")

const SETTLE_FRAMES := 240
const BALL_Y := 1.05
const RUN_UP_S := 0.8
const RUN_UP_M := 4.0
const BEFORE_S := 0.6
const AFTER_S := 1.6

var thing_name := "cage"
var stage := 1
var speed := 14.0
var angle := 0.0
var lane := 0.0
var run_up := 0.0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		if arg.begins_with("--thing="):
			thing_name = value
		elif arg.begins_with("--stage="):
			stage = int(value)
		elif arg.begins_with("--speed="):
			speed = float(value)
		elif arg.begins_with("--angle="):
			angle = float(value)
		elif arg.begins_with("--lane="):
			lane = float(value)
		elif arg.begins_with("--run="):
			run_up = float(value)
		elif arg.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(value)
	root.size = Vector2i(1600, 900)
	_run.call_deferred()


func _tool_tag() -> String:
	return "ram_capture"


func _fail(why: String) -> void:
	push_error("ram_capture: " + why)
	quit(1)


# The node, the point on it to aim at, and the way it faces.
func _find() -> Dictionary:
	match thing_name:
		"cage":
			var cages: Array = game.world.rescue.cages
			if cages.is_empty():
				return {}
			var cage = cages[0]
			# A hanging cage stands where its sling is, out over the edge.
			var sling := cage.find_child("Sling", false, false) as Node3D
			return {"node": cage, "at": sling.global_position if sling != null else cage.global_position,
				"face": cage.global_basis.z, "air": sling != null}
	return {}


func _planar() -> float:
	var v: Vector3 = game.player.state.velocity
	return Vector2(v.x, v.z).length()


func _run() -> void:
	if not await _boot_park(0):
		return
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in SETTLE_FRAMES:
		await process_frame
	var found := _find()
	if found.is_empty():
		_fail("stage %d stands no %s" % [stage, thing_name])
		return
	var at: Vector3 = found["at"]
	var into: Vector3 = -(found["face"] as Vector3)
	into = Vector3(into.x, 0.0, into.z).normalized().rotated(Vector3.UP, deg_to_rad(angle))
	var run := run_up if run_up > 0.0 else speed * RUN_UP_S + RUN_UP_M
	var start := at - into * run + into.cross(Vector3.UP) * lane
	start.y = at.y + BALL_Y if found.get("air", false) else game.ctx.terrain.height(start.x, start.z) + BALL_Y
	game.player.reset_to(start, into * speed)
	game.player.body().global_position = start
	game.camera.snap(into)
	var rate := Engine.physics_ticks_per_second
	var rows: Array = []
	var contact := -1
	var mark := -1
	var limit := int((run / maxf(speed, 1.0) * 2.0 + AFTER_S) * rate)
	for tick in limit:
		await physics_frame
		var ball: Vector3 = game.player.ball_position()
		var away := Vector2(ball.x - at.x, ball.z - at.z).length()
		rows.append([tick, _planar(), away])
		if contact < 0 and away <= 2.6 + absf(lane):
			contact = tick
			mark = Engine.get_frames_drawn()
		if contact >= 0 and tick - contact >= int(AFTER_S * rate):
			break
	if contact < 0:
		_fail("the ball never reached the %s (nearest %.1f m)" % [thing_name, rows.map(func(r): return r[2]).min()])
		return
	for row in rows:
		var t := float(row[0] - contact) / rate
		if t >= -BEFORE_S and t <= 0.5:
			print("TRACE %d %+.3f %.2f %.2f" % [row[0], t, row[1], row[2]])
	var before: float = rows[maxi(contact - 3, 0)][1]
	var at_hit: float = rows[contact][1]
	var after: float = rows[mini(contact + int(0.3 * rate), rows.size() - 1)][1]
	var least := INF
	for i in range(contact, mini(contact + int(0.3 * rate), rows.size())):
		least = minf(least, rows[i][1])
	print("MARK frame=%d" % mark)
	print("RESULT %s" % JSON.stringify({"thing": thing_name, "stage": stage, "set": speed, "angle": angle,
		"hz": rate, "before": snappedf(before, 0.01), "at": snappedf(at_hit, 0.01),
		"after_0.3s": snappedf(after, 0.01), "least": snappedf(least, 0.01)}))
	quit(0)
