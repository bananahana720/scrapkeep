extends SceneTree
# The blast in the Pit from the player's eye: the game's own camera, and only keys and a hand on the mouse once the
# ball is rolling. Runs headless too and then only prints what happens.
#   node scripts/pit-blast-film.mjs
# --take=ride: down the rail, crank, wait on the bench behind, over the edge as the rock goes, look back.
# --take=look: nobody rides. The clock stops at each of LOOKS and five cameras take a picture of the same moment.
# --take=front: crank, straight on over the block, off its front edge, and stand below the face until it comes.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PitBlast := preload("res://src/world/pit_blast.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const STAGE := 3
const FACE := "west_face"
const START := Vector3(-262.5, 0.0, -90.0)
const START_MPS := 14.0
const RAIL_END_Z := 57.0
const SETTLE_S := 3.0
const LIMIT_S := 45.0
## How fast the hand turns the view, in degrees a second.
const TURN_DPS := 210.0
const WAIT_AT := Vector3(-292.0, 0.0, 108.0)
const STOP_M := 8.0
## Seconds before the first shot at which the rider sets off for the edge.
const GO_S := 3.2
const FAR_OUT := Vector3(-60.0, 0.0, 108.0)
const BELOW := Vector3(-188.0, 0.0, 108.0)
const FACE_EYE := Vector3(-215.0, 0.0, 108.0)
const AFTER_S := 8.0
## Seconds of the pictures on the sheet, from the crank and from the moment the rock starts to move.
const FROM_CRANK := [-1.5, -0.3, 0.6, 2.0, 4.0, 6.0, 8.0]
const FROM_SLIDE := [-0.4, 0.2, 0.6, 1.0, 1.5, 2.0, 3.0, 4.5, 7.0]
## Seconds from the first shot at which everything stands still for the five cameras.
const LOOKS := [-8.0, -1.0, 0.6, 1.2, 1.5, 1.9, 2.4, 3.0, 4.0, 6.5]
const EYES := [
	[Vector3(-128.0, -70.0, 108.0), Vector3(-205.0, -70.0, 108.0)],
	[Vector3(-178.0, -77.0, 84.0), Vector3(-205.0, -70.0, 112.0)],
	[Vector3(-170.0, -58.0, 172.0), Vector3(-222.0, -68.0, 110.0)],
	[Vector3(-276.0, -51.0, 122.0), Vector3(-222.0, -63.0, 104.0)],
	[Vector3(-269.0, -56.0, 63.0), Vector3(-260.0, -57.2, 75.0)],
]
const EYE_FRAMES := 4

var game
var player
var blasts: PitBlast
var take := "ride"
var cranked_at := -1.0
var slid_at := -1.0
var dt := 1.0 / 90.0


func _initialize() -> void:
	_run()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--take="):
			take = arg.trim_prefix("--take=")
	seed(3)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	dt = 1.0 / Engine.physics_ticks_per_second
	for i in roundi(SETTLE_S / dt):
		await physics_frame
	blasts = game.world.blasts
	blasts.moment.connect(_on_moment)
	game.events.player_hit.connect(func(amount: float, source: String) -> void: _say("* hurt for %.1f by %s" % [amount, source]))
	if take == "look":
		await _look_round()
		game.free()
		quit()
		return
	var from := START
	from.y = game.ctx.terrain.height(from.x, from.z) + 1.05
	player.reset_to(from, Vector3(0.0, 0.0, START_MPS))
	game.camera.snap(Vector3(0.0, 0.0, 1.0))
	print("| take %s starts at film second %.2f" % [take, _now()])
	print("| film s    x      y      z     m/s   health   lamps lit   what")
	var step := "rail"
	var peak := 0.0
	for i in roundi(LIMIT_S / dt):
		step = _hands(step)
		if i % 45 == 0:
			_say(step)
		if slid_at >= 0.0:
			peak = maxf(peak, player.body().linear_velocity.length())
			if _now() > slid_at + AFTER_S:
				break
		await physics_frame
	print("| fastest after the rock moved %.1f m/s, caught %s, health %.0f of %.0f" % [peak, blasts.caught_ball(FACE), game.run.hp, game.run.max_hp])
	if cranked_at >= 0.0 and slid_at >= 0.0:
		var stills := PackedStringArray()
		for at: float in FROM_CRANK:
			stills.append("%.2f" % (cranked_at + at))
		for at: float in FROM_SLIDE:
			stills.append("%.2f" % (slid_at + at))
		print("STILLS " + " ".join(stills))
	game.free()
	quit()


func _look_round() -> void:
	var ground: Vector3 = blasts.world_of(FACE, Vector3(0.0, 0.0, 58.0))
	for go: String in ["the first time", "again"]:
		var began := Time.get_ticks_usec()
		var mark := Telegraph.secondary_lane(blasts, game.ctx.terrain, Threat.Type.INSTANT, ground, Vector3.RIGHT, PitBlast.RUN_M, 62.0, 2.5)
		print("| laying the red lane took %.2f ms %s" % [(Time.get_ticks_usec() - began) / 1000.0, go])
		mark.free()
	game.presentation.hide_ui()
	var eye := Camera3D.new()
	eye.fov = 70.0
	eye.far = 2000.0
	root.add_child(eye)
	eye.make_current()
	blasts.crank(FACE)
	var stills := PackedStringArray()
	for at: float in LOOKS:
		while blasts.fuse_left(FACE) > -at and blasts.phase_of(FACE) != PitBlast.Phase.DOWN:
			await physics_frame
		if blasts.phase_of(FACE) == PitBlast.Phase.DOWN:
			while _now() < slid_at + at - PitBlast.SLIDE_AT_S:
				await physics_frame
		paused = true
		for look: Array in EYES:
			eye.look_at_from_position(look[0], look[1])
			for i in EYE_FRAMES:
				await process_frame
			stills.append("%.3f" % (_now() - 0.03))
		slid_at += EYES.size() * EYE_FRAMES / 60.0 if slid_at >= 0.0 else 0.0
		paused = false
	print("STILLS " + " ".join(stills))


func _on_moment(_id: String, what: String, _at: Vector3) -> void:
	if what == "crank":
		cranked_at = _now()
	elif what == "slide":
		slid_at = _now()
	_say("* " + what)


func _now() -> float:
	return Engine.get_frames_drawn() / 60.0 if DisplayServer.get_name() != "headless" else Engine.get_physics_frames() * dt


func _say(what: String) -> void:
	var ball: Vector3 = player.shown_position()
	print("| %6.2f  %6.1f %6.1f %6.1f  %5.1f   %5.0f    %d           %s" % [_now(), ball.x, ball.y, ball.z,
		player.body().linear_velocity.length(), game.run.hp, blasts.lamps_lit(FACE), what])


# One look at the scene and one decision about the keys. Returns what the player is doing now.
func _hands(step: String) -> String:
	var ball: Vector3 = player.shown_position()
	var speed: float = player.body().linear_velocity.length()
	match step:
		"rail":
			_roll(ball + Vector3(0.0, 0.0, 30.0))
			return "to the crank" if ball.z > RAIL_END_Z else step
		"to the crank":
			_roll(blasts.post_of(FACE))
			if blasts.phase_of(FACE) != PitBlast.Phase.WHOLE:
				return "away from it" if take == "ride" else "over the block"
		"away from it":
			if _flat(WAIT_AT - ball) > STOP_M:
				_roll(WAIT_AT)
				return step
			return "waits and looks"
		"waits and looks":
			_look(FAR_OUT)
			_keys(Vector2.ZERO, true)
			return "over the edge" if blasts.fuse_left(FACE) < GO_S else step
		"over the edge":
			_roll(FAR_OUT)
			return "looks back" if slid_at >= 0.0 and _now() > slid_at + 4.5 else step
		"looks back":
			_look(FACE_EYE)
			_keys(Vector2.ZERO, true)
		"over the block":
			_roll(FACE_EYE if ball.x < FACE_EYE.x - 8.0 else FAR_OUT)
			return "stands below" if ball.x > -199.0 else step
		"stands below":
			# Whoever is hit stays where it threw them.
			var off := BELOW.x - ball.x if slid_at < 0.0 else 0.0
			if absf(off) > 4.0 and speed < 9.0 and player.state.grounded:
				_look(FACE_EYE)
				_keys(Vector2(0.0, -signf(off)), false)
			else:
				_look(FACE_EYE)
				_keys(Vector2.ZERO, true)
	return step


func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


func _roll(to: Vector3, brake := false) -> void:
	_look(to)
	_keys(Vector2(0.0, 1.0), brake)


func _keys(move: Vector2, brake: bool) -> void:
	player.source.hold = {"move": move, "brake_held": brake}


func _look(to: Vector3) -> void:
	var ball: Vector3 = player.shown_position()
	var left := wrapf(atan2(ball.x - to.x, ball.z - to.z) - game.camera.yaw, -PI, PI)
	var most := deg_to_rad(TURN_DPS) * dt
	game.camera.look(Vector2(-clampf(left * 8.0 * dt, -most, most) / game.camera.mouse_sensitivity, 0.0))
