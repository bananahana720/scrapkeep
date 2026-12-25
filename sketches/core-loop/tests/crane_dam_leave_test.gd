# smoke: timeout=300s (the real Dam park, headless)
extends SceneTree

# Beaten at the Dam, the gate crane (combat/rogue_fisher.gd) leaves without ever landing past the line its place row
# names, leaves_short_of_z, so that it is gone from the slam that follows. It is put on the stands it takes ahead of
# the ball, the ball rolls on down the canal, and it is beaten. Every landing is printed, when it is gone, and how
# many of its leaps began in the picture. The field is put into the row here.
# Plant: _leave_spot() takes no account of the line.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")

const SHORT_OF_Z := 235.0
# Where the ball is when it is beaten, and the stands the crane holds then.
const CASES := [
	[90.0, [Vector2(117.5, 128), Vector2(137, 128)]],
	[150.0, [Vector2(117.5, 178), Vector2(137, 178)]],
	[180.0, [Vector2(117.5, 178), Vector2(137, 178)]],
]
const SPEEDS := [14.0, 20.0, 29.0]
const WAY_X := 128.0
const BALL_STOPS_Z := 384.0
const AT_MOST_S := 60.0

var t := T.new("crane_dam_leave_test")
var game


func _initialize() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(1):
			break
	var row: Dictionary = RogueDirector.read_sites("park_dam").rogue_places[0].duplicate(true)
	row["leaves_short_of_z"] = SHORT_OF_Z
	var furthest := 0.0
	var latest := 0.0
	var stayed := 0
	var landings := 0
	for one in CASES:
		for speed: float in SPEEDS:
			for stand: Vector2 in one[1]:
				var seen: Dictionary = await _leaves(row, stand, float(one[0]), speed)
				furthest = maxf(furthest, seen.furthest)
				landings += seen.landings.size()
				stayed += int(not seen.gone)
				latest = maxf(latest, seen.after)
				print("     beaten at z %d, ball %d m/s, from %s: lands %s; %s after %.1f s; %d of %d leaps begin in the picture" % [
					one[0], speed, stand, ", ".join(seen.landings), "gone" if seen.gone else "STILL THERE", seen.after, seen.in_picture, seen.leaps])
	t.check("it never lands or stands beyond the line", furthest <= SHORT_OF_Z, "as far as z %.0f" % furthest)
	t.check("and it is gone in the end", stayed == 0, "%d stayed; the last went after %.1f s" % [stayed, latest])
	t.check("(control) it leapt away", landings > 0, "%d landings" % landings)
	game.free()
	quit(t.verdict())


func _ball_to(z: float, speed: float) -> void:
	var rolls := Vector3(0.0, 0.0, speed if z < BALL_STOPS_Z else 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(WAY_X, minf(z, BALL_STOPS_Z), 1.05), rolls)


func _leaves(row: Dictionary, stand: Vector2, ball_z: float, speed: float) -> Dictionary:
	var hz := Engine.physics_ticks_per_second
	var z := ball_z
	_ball_to(z, speed)
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", game.ctx.terrain.drop_point(stand.x, stand.y, 3.6))
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place(row)
	game.camera.snap(Vector3.BACK)
	await physics_frame
	rogue.begin_act(rogue.Act.AIM)
	rogue.take_damage(1.0e6)
	rogue.break_off()
	var seen := {"landings": [], "furthest": stand.y, "gone": false, "after": 0.0, "leaps": 0, "in_picture": 0}
	var flew := false
	for tick in int(AT_MOST_S * hz):
		if not is_instance_valid(rogue) or rogue.is_queued_for_deletion():
			seen.gone = true
			break
		z += speed / hz
		_ball_to(z, speed)
		var at: Vector3 = rogue.global_position
		var flies: bool = rogue.in_flight()
		if flies and not flew:
			seen.leaps += 1
			var camera := root.get_camera_3d()
			seen.in_picture += int(camera != null and camera.is_position_in_frustum(at))
		elif flew and not flies:
			seen.landings.append("z %.0f (x %.0f)" % [at.z, at.x])
		if not flies:
			seen.furthest = maxf(seen.furthest, at.z)
		flew = flies
		seen.after = float(tick) / hz
		await physics_frame
	if is_instance_valid(rogue):
		rogue.queue_free()
		await physics_frame
	return seen
