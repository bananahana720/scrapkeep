extends "res://tools/capture_rig.gd"

# Films what the Pit's hoist answers to five passes at a skip, through the game's own camera: a roll that is too weak, a
# flight over the bar, a roll beside the posts, a slam on that same line and a slam that counts.
# Then the last piece, slammed out at the hole. FILM lines give the second of the film each one starts, is answered
# and ends at. Needs a renderer.
#   godot --path sketches/core-loop --fixed-fps 60 --resolution 1600x900 --write-movie <absolute folder>/pit_reads.avi \
#     --script res://tools/pit_reads_film.gd -- --out=<absolute folder>
# `--passes=beside,counts` after `--` films those passes alone. `--dry` runs without a picture, for the lines alone.
# `--stills` after `--` saves a picture every STILL_EVERY seconds from half a second before each answer.

const STAGE := 3
const FPS := 60.0
# The game loads much in the background; starting a run or a stage on top of it can freeze it for good.
const SETTLE_FRAMES := 300
const READY_FRAMES := 3000
const START := 118.0
const AFTER_SECONDS := 5.0
const MOST_SECONDS := 14.0
const STILL_EVERY := 0.2
const ANSWERS := ["hoist_struck", "hoist_weak", "hoist_tap", "hoist_miss"]
# The way a pass comes in and how fast.
const PASSES := [["too_weak", "roll", 14.0], ["over_the_bar", "over", 30.0], ["beside", "beside", 26.0], ["slam_beside", "slam", 26.0], ["counts", "slam", 24.0]]
# The last piece: slams on the spot at the hole, so far apart, from this far beside its middle.
const LAST_EVERY := 2.0
const LAST_BESIDE := 5.0

var pit
var rig
var heard: Array[String] = []
var _first_frame := 0


func _initialize() -> void:
	_parse_out_arg()
	if not _require_out_dir(not "--dry" in OS.get_cmdline_user_args()):
		return
	_run.call_deferred()


func _tool_tag() -> String:
	return "pit_reads_film"


func _run() -> void:
	seed(1)
	_first_frame = Engine.get_process_frames()
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await _frames(SETTLE_FRAMES)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	await _frames(SETTLE_FRAMES)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in READY_FRAMES:
		if game.ctx.terrain.is_ready(STAGE):
			break
		await process_frame
	await _frames(SETTLE_FRAMES)
	var warden = game.flow.warden
	if not is_instance_valid(warden) or warden.mount_driver == null or warden.mount_driver.pit == null:
		_fail("the Pit stands no hoist")
		return
	pit = warden.mount_driver.pit
	pit.begin_with_cage(warden, false)
	rig = pit.rig
	game.events.world_fact.connect(func(kind: String, _at: Vector3): heard.append(kind))
	game.events.slammed.connect(func(at: Vector3, _strength: float, _flat: float):
		var local: Vector3 = at - rig.global_position
		print("FILM slam at %.2f s, %.1f m out, %.1f m aside" % [_at(), local.dot(rig.bearings[0]), local.dot(rig.bearings[0].cross(Vector3.UP))]))
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--passes="):
			only = arg.trim_prefix("--passes=").split(",")
	for row: Array in PASSES:
		if only.is_empty() or row[0] in only:
			await _film(row)
	if only.is_empty():
		await _film_last()
	quit(0)


func _at() -> float:
	return (Engine.get_process_frames() - _first_frame) / FPS


func _film(row: Array) -> void:
	var out_way: Vector3 = rig.bearings[0]
	var from: Vector3 = rig.global_position + out_way * START + (out_way.cross(Vector3.UP) * 16.0 if row[0].contains("beside") else Vector3.ZERO)
	from.y = _gh(from.x, from.z) + 1.05
	game.player.source.hold = {"move": Vector2(0, 1)}
	game.player.reset_to(from, -out_way * float(row[2]))
	game.camera.snap(-out_way)
	heard.clear()
	print("FILM %s starts at %.2f s" % [row[0], _at()])
	var hopped := false
	var told := -1.0
	var clock := 0.0
	var next_still := 0.0
	var on_ramp := 0
	while clock < MOST_SECONDS and (told < 0.0 or clock - told < AFTER_SECONDS):
		await physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
		var ball: Vector3 = game.player.shown_position()
		var along: float = (ball - rig.global_position).dot(out_way)
		game.player.source.hold = {"move": Vector2(0, 1)} if told < 0.0 or along > 0.0 else {}
		if row[1] == "slam" and told < 0.0:
			if along < 45.6 and not hopped:
				hopped = true
				game.player.source.press["jump_pressed"] = true
			if along < 41.0 and along > 24.0:
				game.player.source.hold["brake_held"] = true
		elif row[1] == "over" and along < 62.0 and not hopped:
			hopped = true
			game.player.reset_to(Vector3(ball.x, rig.global_position.y + rig.dish_depth + 21.0, ball.z), -out_way * float(row[2]) + Vector3.UP * 7.0)
		for fall: Dictionary in pit.ore.falls:
			on_ramp += 1 if pit.hoist.phase == 0 and rig.beside_ramps(fall["at"], 0.0) != fall["at"] else 0
		var said := heard.filter(func(kind): return kind in ANSWERS)
		if told < 0.0 and not said.is_empty():
			told = clock
			print("FILM %s answered %s at %.2f s" % [row[0], said[0], _at()])
		if "--stills" in OS.get_cmdline_user_args() and along < 50.0 and clock >= next_still:
			next_still = clock + STILL_EVERY
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(out.path_join("%s_%05.2f.jpg" % [row[0], clock]), 0.9)
	print("FILM %s ends at %.2f s, cage at %.1f m, %d ticks with ore over a ramp" % [row[0], _at(), pit.hoist.height, on_ramp])
	game.player.source.hold = {}


func _film_last() -> void:
	game.player.source.hold = {}
	pit.hoist.open_left = 0.0
	pit.hoist.lose_chunk(1)
	var out_way: Vector3 = rig.bearings[0]
	var at: Vector3 = rig.global_position + out_way * 60.0
	at.y = _gh(at.x, at.z) + 1.05
	game.player.reset_to(at)
	game.camera.snap(-out_way)
	print("FILM last_piece starts at %.2f s" % _at())
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
	at = rig.global_position + out_way * LAST_BESIDE
	at.y = rig.ground.height(at.x, at.z) + 1.05
	game.player.reset_to(at)
	game.camera.snap(-out_way)
	var clock := 0.0
	var next_still := 0.0
	var next_slam := 1.0
	var slams := 0
	while clock < LAST_EVERY * 3.0 + 3.0:
		await physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
		if slams < 3 and clock >= next_slam:
			slams += 1
			next_slam += LAST_EVERY
			game.player.source.press["jump_pressed"] = true
			print("FILM last_piece slam %d at %.2f s, %d timbers stand" % [slams, _at(), rig.timbers_left()])
		var since := clock - (next_slam - LAST_EVERY)
		game.player.source.hold = {"brake_held": true} if slams > 0 and since > 0.3 and since < 1.2 else {}
		if "--stills" in OS.get_cmdline_user_args() and clock >= next_still:
			next_still = clock + STILL_EVERY
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(out.path_join("last_%05.2f.jpg" % clock), 0.9)
	print("FILM last_piece ends at %.2f s, %d timbers stand" % [_at(), rig.timbers_left()])
	game.player.source.hold = {}
