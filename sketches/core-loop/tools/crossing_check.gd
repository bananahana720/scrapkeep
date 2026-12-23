extends Node

# Loaded by the normal boot path with --self-play-script (scripts/crossing-check.mjs). Counts the graphics
# pipelines the game has to build at the two moments the player would feel them: the first rocket, and the
# ride off the Dam into the Flume. The counts follow from what is drawn, not from how fast the PC is.
# --plant-cold rides and fires without waiting for the warm-up, so both counts must go over their limits.
# --reject-ahead changes the ball's health in flight, so what was built ahead of it is thrown away at entry.

const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")

const KINDS := [
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
]
const WARM_LIMIT_S := 300.0
const ROCKET_FRAMES := 8
const PARK_FRAMES := 60

var game: Node
var _frames := 0
var _seen := 0
var _last := 0
var _longest := 0
var _entered := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.frame_post_draw.connect(_drawn)
	_route.call_deferred()


func _drawn() -> void:
	var now := Time.get_ticks_usec()
	var built := 0
	for kind: RenderingServer.RenderingInfo in KINDS:
		built += RenderingServer.get_rendering_info(kind)
	if _last:
		_longest = maxi(_longest, now - _last)
	if built != _seen:
		print("CROSSING_FRAME n=%d pipelines=%d ms=%d" % [_frames, built - _seen, (now - _last) / 1000])
	_seen = built
	_last = now
	_frames += 1


func _draw_frames(count: int) -> void:
	var until := _frames + count
	while _frames < until:
		await get_tree().process_frame


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame


func _route() -> void:
	while game.has_meta(&"intro_hold"):
		await get_tree().process_frame
	await _press(KEY_SPACE)
	while game.flow.state_name() != "class_select":
		await get_tree().process_frame
	while game.run == null:
		await get_tree().process_frame
	game.run.run_seed_override = 1
	while not game.screens.roster_visible():
		await RenderingServer.frame_post_draw
	while game.screens.prologue_showing():
		await get_tree().create_timer(0.5).timeout
		await _press(KEY_E)
	await get_tree().create_timer(1.0).timeout
	await _press(KEY_1)
	await _play(1)
	var cold := "--plant-cold" in OS.get_cmdline_user_args()
	if not cold:
		var warm: Node = game.get_node("BakeWarm")
		var began := Time.get_ticks_msec()
		# A player is on the Dam for minutes: the warm-up and the next park's ground are both done by the ride.
		while warm.is_processing() or not game.ctx.terrain.is_ready(2):
			if Time.get_ticks_msec() - began > WARM_LIMIT_S * 1000.0:
				print("CROSSING_FAIL the next park was still being made ready after %d s" % WARM_LIMIT_S)
				get_tree().quit(1)
				return
			await get_tree().process_frame
		print("CROSSING_WARM n=%d" % _frames)
		await _draw_frames(30)
	var rack = game.build.active_rack()
	while rack.active_id == "":
		await get_tree().process_frame
	rack.rack(ActiveDefs.STARTER)
	var before := _seen
	print("CROSSING_ROCKET fired=%s" % rack.press())
	while rack.winding > 0.0:
		await get_tree().process_frame
	await _draw_frames(ROCKET_FRAMES)
	var rocket := _seen - before
	before = _seen
	game.events.stage_entered.connect(func(stage: int, _retry: bool) -> void:
		if stage == 2 and not _entered:
			_entered = _seen
			_longest = 0)
	_ride_out()
	if "--reject-ahead" in OS.get_cmdline_user_args():
		while game.world.activities.last_ahead_steps.is_empty() and game.run.stage == 1:
			await get_tree().process_frame
		print("CROSSING_REJECT in flight=%s" % (game.run.stage == 1))
		game.run.max_hp += 0.001
	await _play(2)
	await _draw_frames(PARK_FRAMES)
	var acts = game.world.activities
	print("CROSSING_ADOPTED %d of %d, built ahead %d" % [acts.last_entry_adopted, acts.sites.size(), acts.last_ahead_steps.size()])
	print("CROSSING_RESULT rocket=%d ride=%d crossing=%d longest_ms=%d" % [rocket, _entered - before, _seen - _entered, _longest / 1000])
	get_tree().quit()


# Start near the crest and ride over it, as a player does, without the climb.
func _ride_out() -> void:
	var player = game.player
	player.reset_to(game.ctx.terrain.drop_point(0.0, 581.0, player.tuning.RADIUS + 0.05), Vector3.BACK * 30)
	game.flow.unseal()
	game.build.gates.close()
	game.events.reward_chosen.emit("")


func _play(stage: int) -> void:
	while not game.flow.in_stage() or game.run.stage != stage or game.launch_take.busy() \
			or not game.ctx.terrain.is_ready(stage) or game.player.frozen() or get_tree().paused:
		if get_tree().paused:
			await _press(KEY_1)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	print("CROSSING_PLAY stage=%d n=%d" % [stage, _frames])
