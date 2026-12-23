extends Node


const BotDriver := preload("res://tools/bot_driver.gd")
const QaWatch := preload("res://tools/qa_watch.gd")
const ArcLog := preload("res://tools/arc_log.gd")
const WeavingInput := preload("res://tools/weaving_input.gd")
const Carry := preload("res://tools/carry.gd")
const EyeFilm := preload("res://tools/eye_film.gd")
const ObjectiveView := preload("res://src/ui/objective_view.gd")
const RunState := preload("res://src/core/run_state.gd")
const FrameProbe := preload("res://tools/frame_probe.gd")
const Arena := preload("res://src/boss/arena.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const KEY_DOWN_S := 0.1
const KEY_GAP_S := 0.5
const MENU_STALL_S := 60.0
const DEAD_WAIT_S := 2.0
const REFUSED_WAIT_S := 2.0
const EYES_READ_S := 3.0
const ENDING_STALL_S := 300.0

var _render_errors := preload("res://tools/render_errors.gd").new()
var game: Node
var _driver
var _goal_at := -1.0
var _hold := 30.0
var _hands_off: Array = []
var _min := 0.0
var _seed := 1
var _pilot := ""
var _policy := "skipper"
var _rings := ""
var _ring_prev_earned := 0
var _ring_prev_spent := 0
var _ring_prev_hull := 0.0
var _ring_hull_lost := 0.0
var _ring_buys := {"line": 0, "repair": 0, "dear": 0}
var _from := 0
var _boss := false
var _until := "2"
var _ending_from := -1.0
var _rolling := false
var _stall := 120.0
var _fight_end := -1.0
var _exit_taken := false
var _after_exit := -1.0
var _stage := 0
var _beat := 0.0
var _dwell := 0.0
var _beat_at := 0.0
var _quit_code := -1
var _plant_stall := false
var _plant_after_exit := false
var _keys := false
var _continue := false
var _plant_death := -1.0
var _menus := false
var _menu_at := 0.0
var _await_out := false
var _key := KEY_NONE
var _pressed_at := -10.0
var _play_at := -1.0
var _died := false
var _prologue := 0
var _c_at := -1.0
var _offered := false
var _plant_end := false
var _plant_limit := 0.0
var _stage_limit := 0.0
var _watch_on := false
var _watch
var _arc_file := ""
var _arc
# A second's plain record of the ball, to show that recording changes nothing
# (scripts/run-arc-check.mjs).
var _trace_file: FileAccess
var _trace_s := 0.0
var _trace_due := 0.0
var _arc_plant := false
var _weave := false
var _carry := false
var _read_gap := 0.0
var _stages: Array[int] = []
var _watch_told := false
var _film_dir := ""
var _film_every := 10.0
var _film
var _film_live := false
var _film_world := 1.0
var _clock := 0.0
var _eyes := false
var _plant_hide := ""
var _held_at := -1.0
var _probe
var _frame_stall_ms := 0
var _next_stall_at := 0.0


func _ready() -> void:
	_render_errors.start()
	process_physics_priority = -1
	process_mode = Node.PROCESS_MODE_ALWAYS
	var probe_file := ""
	var probe_signals := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--self-play-hold="):
			_hold = float(arg.trim_prefix("--self-play-hold="))
		elif arg.begins_with("--self-play-hand-off="):
			_hands_off.append(arg.trim_prefix("--self-play-hand-off="))
		elif arg.begins_with("--self-play-min="):
			_min = float(arg.trim_prefix("--self-play-min="))
		elif arg.begins_with("--self-play-seed="):
			_seed = int(arg.trim_prefix("--self-play-seed="))
		elif arg.begins_with("--self-play-pilot="):
			_pilot = arg.trim_prefix("--self-play-pilot=")
		elif arg.begins_with("--self-play-policy="):
			_policy = arg.trim_prefix("--self-play-policy=")
		elif arg.begins_with("--self-play-rings="):
			_rings = arg.trim_prefix("--self-play-rings=")
		elif arg.begins_with("--self-play-from="):
			_from = int(arg.trim_prefix("--self-play-from="))
		elif arg.begins_with("--self-play-boss="):
			_boss = arg.trim_prefix("--self-play-boss=") == "1"
		elif arg.begins_with("--self-play-until="):
			_until = arg.trim_prefix("--self-play-until=")
		elif arg.begins_with("--self-play-stall="):
			_stall = float(arg.trim_prefix("--self-play-stall="))
		elif arg.begins_with("--self-play-script="):
			pass
		elif arg.begins_with("--self-play-save="):
			if not String(game.storage_dir).ends_with("self-play-" + arg.trim_prefix("--self-play-save=")):
				push_error("self-play: --self-play-save wants a plain folder name (no dots, slashes or spaces at the ends), got '%s'" % arg.trim_prefix("--self-play-save="))
				get_tree().quit.call_deferred(2)
		elif arg == "--self-play-plant-end":
			_plant_end = true
		elif arg == "--self-play-plant-stall":
			_plant_stall = true
		elif arg == "--self-play-plant-after-exit":
			_plant_after_exit = true
		elif arg.begins_with("--self-play-keys="):
			_keys = arg.trim_prefix("--self-play-keys=") == "1"
		elif arg.begins_with("--self-play-continue="):
			_continue = arg.trim_prefix("--self-play-continue=") == "1"
		elif arg.begins_with("--self-play-plant-death="):
			_plant_death = float(arg.trim_prefix("--self-play-plant-death="))
		elif arg.begins_with("--self-play-stage-limit="):
			_stage_limit = float(arg.trim_prefix("--self-play-stage-limit="))
		elif arg.begins_with("--self-play-plant-limit="):
			_plant_limit = float(arg.trim_prefix("--self-play-plant-limit="))
		elif arg.begins_with("--self-play-dwell="):
			_dwell = float(arg.trim_prefix("--self-play-dwell="))
		elif arg.begins_with("--self-play-beat="):
			_beat = float(arg.trim_prefix("--self-play-beat="))
		elif arg.begins_with("--self-play-watch="):
			_watch_on = arg.trim_prefix("--self-play-watch=") == "1"
		elif arg.begins_with("--self-play-arc="):
			_arc_file = arg.trim_prefix("--self-play-arc=")
		elif arg.begins_with("--self-play-trace="):
			_trace_file = FileAccess.open(arg.trim_prefix("--self-play-trace="), FileAccess.WRITE)
		elif arg.begins_with("--self-play-trace-s="):
			_trace_s = float(arg.trim_prefix("--self-play-trace-s="))
		elif arg == "--self-play-arc-plant":
			_arc_plant = true
		elif arg == "--self-play-weave":
			_weave = true
		elif arg == "--self-play-carry":
			_carry = true
		elif arg.begins_with("--self-play-film="):
			_film_dir = arg.trim_prefix("--self-play-film=")
		elif arg.begins_with("--self-play-film-every="):
			_film_every = float(arg.trim_prefix("--self-play-film-every="))
		elif arg.begins_with("--self-play-film-world="):
			_film_world = float(arg.trim_prefix("--self-play-film-world="))
		elif arg.begins_with("--self-play-film-live="):
			_film_live = arg.trim_prefix("--self-play-film-live=") == "1"
		elif arg.begins_with("--self-play-plant-hide="):
			_plant_hide = arg.trim_prefix("--self-play-plant-hide=")
			if _plant_hide != "objective":
				push_error("self-play: --self-play-plant-hide wants objective, got '%s'" % _plant_hide)
				get_tree().quit.call_deferred(2)
		elif arg.begins_with("--self-play-eyes="):
			_eyes = arg.trim_prefix("--self-play-eyes=") == "1"
		elif arg.begins_with("--self-play-probe="):
			probe_file = arg.trim_prefix("--self-play-probe=")
		elif arg.begins_with("--self-play-probe-signals="):
			probe_signals = arg.trim_prefix("--self-play-probe-signals=") == "1"
		elif arg.begins_with("--self-play-frame-stall-ms="):
			_frame_stall_ms = maxi(0, int(arg.trim_prefix("--self-play-frame-stall-ms=")))
			_next_stall_at = 1.0
	if probe_file != "":
		_probe = FrameProbe.new()
		_probe.watch(game, probe_file, probe_signals, self)
	if not (_policy in BotDriver.POLICIES or _policy in BotDriver.PROFILES):
		push_error("self-play: unknown policy '%s'" % _policy)
		get_tree().quit.call_deferred(2)
	if _rings != "" and not (_rings in ["spend", "save"]):
		push_error("self-play: --self-play-rings wants spend or save, got '%s'" % _rings)
		get_tree().quit.call_deferred(2)
	if _eyes and not _keys:
		push_error("self-play: --self-play-eyes needs --self-play-keys=1 (a player's game is started by its keys)")
		get_tree().quit.call_deferred(2)
	if _keys and _from > 1:
		push_error("self-play: --self-play-keys starts at the title; it cannot be used with --self-play-from")
		get_tree().quit.call_deferred(2)
	if not _until in ["win", "title"] and not (_until.is_valid_int() or (_until.begins_with("exit") and _until.trim_prefix("exit").is_valid_int())):
		push_error("self-play: --self-play-until wants <stage>, exit<stage>, win or title, got '%s'" % _until)
		get_tree().quit.call_deferred(2)
	if _headless_sim():
		SimClock.ticks = true


func _headless_sim() -> bool:
	return DisplayServer.get_name() == "headless" and _probe == null


func _exit_tree() -> void:
	_render_errors.finish(get_tree())
	if _arc != null:
		_arc.close(_driver.outcome if _driver != null else "", _quit_code)
	if _probe != null:
		_probe.write()


func _physics_process(delta: float) -> void:
	if _probe == null:
		_step(delta)
		return
	var started := Time.get_ticks_usec()
	_step(delta)
	_probe.bot_us += Time.get_ticks_usec() - started


func _step(delta: float) -> void:
	_clock += delta
	if game.flow != null and is_instance_valid(game.flow.warden):
		var tender = game.flow.warden
		if tender.mount_driver != null and tender.mount_driver.get("caisson") != null:
			var machine = tender.mount_driver.caisson
			if tender.chunks_left() == 1:
				var crowd := 0
				var bowl := 0
				var ranges = []
				for foe in get_tree().get_nodes_in_group("enemy"):
					if foe != tender and "kind" in foe and foe.kind != "vault" and (foe.global_position * Vector3(1,0,1)).distance_to(Vector3(0,0,350)) <= 54.0:
						crowd += 1
						var gap = (foe.global_position * Vector3(1,0,1)).distance_to(Vector3(0,0,350))
						ranges.append([foe.kind,gap])
						if gap<=40.0:
							bowl += 1
				print("CROWD ",game.run.stage_time, " ",crowd," ",bowl," ",ranges if crowd>2 else [])
			if machine.riding >= 0:
				var way = machine.ways[machine.riding]
				var lens = get_viewport().get_camera_3d()
				var ball: Vector3 = game.player.shown_position()
				var loc = lens.unproject_position(ball) / get_viewport().get_visible_rect().size
				var lost = lens.is_position_behind(ball) or not Rect2(0,0,1,1).has_point(loc)
				print("BORE ",game.run.stage_time, " ",machine.riding, " ",int(lost), " ",way.hides(ball,lens.global_position,1.0)," ",loc," ",way.locate(ball).x)
			if machine.flying >= 0 or machine.riding < 0:
				print("LINE ",game.run.stage_time, " ",tender.chunks_left()," ",machine.lit," ",machine.alternate," ",machine.flying," ",game.player.shown_position()," ",game.player.state.velocity, " ",machine.rig.falls.size()," ",machine.job())
			if machine.rig.falls.size() or machine.flying >= 0:
				var cam = get_viewport().get_camera_3d()
				var p = tender.global_position
				var size = get_viewport().get_visible_rect().size
				var xy = cam.unproject_position(p)
				var h = xy.distance_to(cam.unproject_position(p + Vector3.UP * 6.0)) / size.y
				var clear = xy.distance_to(cam.unproject_position(game.player.shown_position())) / size.y > 0.09
				var seen = not cam.is_position_behind(p) and Rect2(Vector2.ZERO, size).has_point(xy)
				print("VIEW ", game.run.stage_time, " ", Engine.get_process_frames(), " ",machine.rig.falls.size()," ",machine.flying," ",int(seen)," ",int(clear)," ",h," ",xy/size)
	if game.flow == null:
		return
	if _frame_stall_ms > 0 and game.flow.in_play() and _clock >= _next_stall_at:
		_next_stall_at = _clock + 1.0
		OS.delay_msec(_frame_stall_ms)
	if _film_dir != "" and _film == null:
		_film = EyeFilm.new()
		if not _film.setup(game, _film_dir, _film_every, _film_live, _film_world):
			get_tree().quit(2)
			return
	if _film != null:
		_film.step(delta)
	if _driver == null:
		if _headless_sim():
			var ground = game.ctx.terrain.park_ground(1)
			if ground != null and not ground.is_ready():
				ground.finish()
			var rows = game.ctx.terrain.park_rows(1)
			if rows != null and not rows.is_ready():
				rows.finish()
		if not (game.ctx.terrain.is_ready(1) and (not _headless_sim() or game.ctx.terrain.rows_ready(1))):
			return
		_start()
		return
	if _arc != null:
		_arc.step(delta, _now())
		# Planted fault: a recorder that touches the ball must fail the check.
		if _arc_plant and _now() >= 5.0:
			_arc_plant = false
			game.player.body().apply_central_impulse(Vector3(0.5, 0.0, 0.0))
	_trace_step()
	if _quit_code >= 0:
		if _now() >= _min:
			get_tree().quit(_quit_code)
		return
	if _plant_hide != "" and game.hud != null:
		for piece in game.hud.get_children():
			if piece.get_script() == ObjectiveView:
				piece.modulate.a = 0.0
	if _eyes:
		_answer_held()
	else:
		_answer_workshop()
	_release()
	var state: String = game.flow.state_name()
	if _beat > 0.0 and _now() - _beat_at >= _beat:
		_beat_at = _now()
		var b: Vector3 = game.player.shown_position()
		print("READ ",game.run.stage_time," ",game.run.hp," ",game.run.max_hp," ",game.player.state.velocity," ",_driver.goal() if _driver.has_method("goal") else "")
		if is_instance_valid(game.flow.warden):
			var w = game.flow.warden
			if w.mount_driver != null and w.mount_driver.get("caisson") != null:
				var m = w.mount_driver.caisson
				print("MACHINE ",m.job()," ",m.lit," ",m.riding," ",m.flying," ",w.global_position)
		print("self-play: beat %.1f s stage %d %s%s stage_time %.1f pos %.0f,%.0f,%.0f" % [_now(), game.run.stage, state, " PAUSED" if get_tree().paused else "", game.run.stage_time, b.x, b.y, b.z])
	if _menus:
		_press_menus(state)
		_watch_tick(delta)
		return
	if _ending_from >= 0.0:
		_play_ending(state)
		return
	if _plant_death >= 0.0 and _death_step():
		_watch_tick(delta)
		return
	if _plant_stall:
		_driver.source.hold = {}
		if _fight_end < 0.0:
			_fight_end = _now()
		if _now() - _fight_end > _stall:
			_stalled("exit")
		_watch_tick(delta)
		return
	if _plant_after_exit:
		_driver.source.hold = {}
		_exit_taken = true
	elif _driver.tick(delta):
		_watch_tick(delta)
		_finish()
		return
	_watch_tick(delta)
	if _fight_end < 0.0 and state == "gates" and not _exit_taken:
		_fight_end = _now()
	if _fight_end >= 0.0 and _goal_at < 0.0 and _now() - _fight_end > _stall:
		_stalled("exit")
		return
	if not _exit_taken or state == "boss" or state == "lap":
		_after_exit = -1.0
	elif _after_exit < 0.0:
		_after_exit = _now()
	elif _goal_at < 0.0 and _now() - _after_exit > _stall:
		_stalled("after-exit")
		return
	if _goal_at >= 0.0 and _now() >= maxf(_goal_at + _hold, _min):
		print("self-play: done at %.2f s" % _now())
		_end_run(0)


func _trace_step() -> void:
	if _trace_file == null or _now() < _trace_due:
		return
	_trace_due += 1.0
	var run = game.run
	var at: Vector3 = game.player.ball_position()
	var v: Vector3 = game.player.state.velocity
	_trace_file.store_line("%.2f %d %.4f %.4f %.4f %.4f %.4f %.4f %.3f %.3f %d" % [_now(), run.stage, at.x, at.y, at.z,
		v.x, v.y, v.z, run.hp, run.mass, run.cogs])
	_trace_file.flush()
	if _trace_s > 0.0 and _now() >= _trace_s:
		get_tree().quit(0)


func _press_menus(state: String) -> void:
	var in_play: bool = game.flow.in_play()
	if _await_out and not in_play:
		_await_out = false
	if in_play and not _await_out:
		_menus = false
		print("self-play: in play by keys at %.2f s" % _now())
		return
	if _now() - _menu_at > MENU_STALL_S:
		print("self-play: menus stalled in '%s' at %.2f s" % [state, _now()])
		_end_run(3)
		return
	if _key != KEY_NONE or _now() - _pressed_at < KEY_GAP_S:
		return
	var reading: bool = _eyes and (state == "dead" or state == "summary" or (state == "class_select" and game.screens.prologue_showing()))
	if reading and _now() - maxf(_pressed_at, _menu_at) < EYES_READ_S * (1.0 if state == "class_select" else 2.0):
		return
	# A film lingers on the title and the pilot cards so they can be seen.
	if state in ["title", "class_select"] and _now() - maxf(_pressed_at, _menu_at) < _dwell:
		return
	match state:
		"title":
			if not _continue or _died:
				_press(_new_run_key())
			elif _c_at < 0.0:
				_c_at = _now()
				_offered = game.flow.continue_ready
				if _offered:
					print("self-play: continue pressed at %.2f s" % _now())
				_press(KEY_C)
			elif not _offered and _now() - _c_at >= REFUSED_WAIT_S:
				print("self-play: no Continue offered at %.2f s (C pressed, the title stands)%s" % [_now(), _why_refused()])
				_end_run(1)
		"class_select":
			if game.screens.prologue_showing():
				_prologue += 1
				_press(KEY_E)
				if _film != null:
					_film.page()
			else:
				if _prologue > 0:
					print("self-play: prologue read with %d presses at %.2f s" % [_prologue, _now()])
					_prologue = 0
				print("self-play: pilot %d picked by key at %.2f s" % [_driver.class_index + 1, _now()])
				_press(KEY_1 + _driver.class_index)
		"dead", "summary":
			if _now() - _menu_at >= DEAD_WAIT_S:
				print("self-play: new run pressed on '%s' at %.2f s" % [state, _now()])
				_press(KEY_N)


# Play starts with the pilot of last time. Another pilot, or a new run beside a saved one, goes by the pilot page.
func _new_run_key() -> Key:
	var flow = game.flow
	var usual = game.gate_pilot()
	if flow.continue_ready or usual == null or flow.classes.find(usual) != _driver.class_index:
		return KEY_P
	return KEY_SPACE


# Watches the pictures and supper, rolls through the lap, and presses on from the run's numbers.
func _play_ending(state: String) -> void:
	if state == "title":
		if _goal_at < 0.0:
			_goal_at = _now()
			print("self-play: back at the title at %.2f s" % _now())
		elif _now() >= maxf(_goal_at + _hold, _min):
			_end_run(0)
		return
	if _now() - _ending_from > ENDING_STALL_S:
		print("self-play: ending stalled in '%s' at %.2f s" % [state, _now()])
		_end_run(3)
		return
	if _rolling != (state == "lap"):
		_rolling = state == "lap"
		_send(KEY_W, _rolling)
		_pressed_at = _now()
	var numbers: bool = state == "summary" and not game.screens.ending_open()
	if numbers and _key == KEY_NONE and _now() - _pressed_at >= EYES_READ_S * 2.0:
		_press(KEY_ENTER)


func _press(key: Key) -> void:
	_key = key
	_pressed_at = _now()
	_send(key, true)


func _release() -> void:
	if _key != KEY_NONE and _now() - _pressed_at >= KEY_DOWN_S:
		_send(_key, false)
		_key = KEY_NONE


func _send(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = down
	Input.parse_input_event(event)


func _death_step() -> bool:
	if not _died:
		if _play_at < 0.0:
			_play_at = _now()
		if _now() - _play_at < _plant_death:
			return false
		_died = true
		_driver.source.hold = {}
		var run = game.run
		var held := "hp=%.2f mass=%.2f cogs=%d parts=%d picks=%d" % [run.hp, run.mass, run.cogs, run.parts.size(), game.player.tree.picks.size()]
		run.damage(RunState.SCRIPTED_KILL, "chaser")
		if run.alive():
			print("self-play: planted death did not land at %.2f s (stage %d, hp %.1f)" % [_now(), run.stage, run.hp])
			_end_run(3)
			return true
		print("self-play: planted death at %.2f s (stage %d) holding %s" % [_now(), run.stage, held])
		_menus = true
		_await_out = true
		_menu_at = _now()
		return true
	if _goal_at < 0.0:
		_goal_at = _now()
		print("self-play: second run in play at %.2f s stage %d hp %.0f of %.0f" % [_now(), game.run.stage, game.run.hp, game.run.max_hp])
	if _now() >= maxf(_goal_at + _hold, _min):
		print("self-play: done at %.2f s" % _now())
		_end_run(0)
	return true


func _answer_workshop() -> void:
	var workshop: Node = game.get_node_or_null("Workshop")
	if workshop != null and workshop.get("pick") != null and workshop.pick.is_open():
		workshop.choose(0)


func _answer_held() -> void:
	if not get_tree().paused or _menus:
		_held_at = -1.0
		return
	if _held_at < 0.0:
		_held_at = _now()
		return
	if _now() - _held_at < EYES_READ_S or _key != KEY_NONE or _now() - _pressed_at < KEY_GAP_S:
		return
	_held_at = _now()
	var workshop: Node = game.get_node_or_null("Workshop")
	var menu: Node = game.get_node_or_null("PauseMenu")
	if menu != null and menu.is_open():
		print("self-play: the game paused itself at %.2f s; closed with Esc" % _now())
		_press(KEY_ESCAPE)
	elif workshop != null and workshop.pick.is_open():
		print("self-play: kit pick taken with 1 at %.2f s" % _now())
		_press(KEY_1)
	elif workshop != null and workshop.briefing():
		print("self-play: start pick taken with 1 at %.2f s" % _now())
		_press(KEY_1)


func _end_run(code: int) -> void:
	_tell_watch()
	if _film != null and _quit_code < 0:
		print("self-play: film %d frames (%d drawn) in %s" % [_film.frames, _film.drawn, _film_dir])
	_quit_code = code


func _watch_tick(delta: float) -> void:
	if _watch != null and not get_tree().paused:
		_watch_step(delta)


func _watch_step(delta: float) -> void:
	_watch.step(delta)
	_read_gap += delta
	if _read_gap < 1.0:
		return
	_watch.read_text(_read_gap)
	_read_gap = 0.0


func _tell_watch() -> void:
	if _watch == null or _watch_told:
		return
	_watch_told = true
	var c: Dictionary = _watch.counts
	print("self-play: watch stuck=%d hung=%d wedged=%d fell=%d objectives=%d blank_max=%.1f bar_off_max=%.1f stages=%s" % [int(c.get("stuck", 0)),
		int(c.get("hung", 0)), int(c.get("wedged", 0)), int(c.get("fell", 0)), _watch.plates, _watch.blank_max, _watch.bar_off_max,
		",".join(_stages.map(func(n): return str(n)))])
	var record: Dictionary = _driver.record(_now())
	var casts: Dictionary = record.get("slot_casts", {})
	print("self-play: skills slot2=%d slot3=%d set_pieces=%d" % [int(casts.get("special", 0)), int(casts.get("line", 0)), int(record.get("ultimates", 0))])
	_print_ring_summary()


func _print_ring_summary() -> void:
	if game == null or game.run == null:
		return
	var run = game.run
	var relic_count := 0
	for p in run.parts:
		if String(p).begins_with("relic:"):
			relic_count += 1
	print("self-play: ring_summary policy=%s rings=%s seed=%d outcome=%s stage=%d earned=%d spent=%d left=%d parts=%d relics=%d hull_lost=%.1f line_buys=%d dear_buys=%d" % [
		_policy, _rings if _rings != "" else "none", _seed, _driver.outcome if _driver != null else "",
		run.stage, run.earned_cogs, run.spent_cogs, run.cogs, run.parts.size(), relic_count,
		_ring_hull_lost, int(_ring_buys["line"]), int(_ring_buys["dear"])])


func _start() -> void:
	_driver = BotDriver.new(game, _policy, _seed)
	_driver.ring_policy = _rings
	if _pilot != "":
		_driver.class_index = BotDriver.class_index_for(_seed, _pilot)
	game.run.run_seed_override = _seed
	_driver.hands_off = _hands_off
	if _weave:
		_driver.source = WeavingInput.new()
	_driver.tree_policy = "random"
	if _stage_limit > 0.0:
		_driver.stage_limit = _stage_limit
	if _plant_limit > 0.0:
		_driver.stage_limit = _plant_limit
	if _plant_end:
		_driver._end("planted_end")
	game.events.stage_entered.connect(_on_stage_entered)
	game.events.caisson_knock.connect(func(at, v): print("KNOCK ",game.run.stage_time, " ",at, " ",v))
	game.events.warden_engaged.connect(func(_stage_id): print("ENGAGE ",game.run.stage_time))
	game.events.beacon_unsealed.connect(func(_stage_id): print("BROKEN ",game.run.stage_time))
	game.events.player_blow.connect(func(info): print("BLOW ",game.run.stage_time," ",JSON.stringify(info)," ",game.player.state.velocity.length()))
	game.events.player_hit.connect(func(amount, source): print("HURT ",game.run.stage_time," ",source," ",amount," ",game.run.hp," ",game.run.max_hp," ",game.player.state.velocity.length()))
	game.events.posture_changed.connect(func(w, _p, _s):
		if w.has_method("chunks_left"): print("CHUNK ",game.run.stage_time," ",w.chunks_left()))
	game.events.stage_cleared.connect(_on_stage_cleared)
	game.events.part_gained.connect(func(_id: String, source: String):
		if source == "fabricator":
			_ring_buys["line"] = int(_ring_buys["line"]) + 1
		elif source == "dear_ring":
			_ring_buys["dear"] = int(_ring_buys["dear"]) + 1)
	game.events.player_hit.connect(func(amount: float, _source: String):
		_ring_hull_lost += maxf(0.0, amount))
	game.events.world_fact.connect(func(kind: String, _at: Vector3):
		if kind == "fabricator_used":
			pass)
	if _arc_file != "":
		_arc = ArcLog.new()
		_arc.setup(game, _arc_file)
	if _watch_on:
		_watch = QaWatch.new()
		_watch.setup(game, _driver, String(game.storage_dir).path_join("qa.ndjson"))
		game.events.boss_arena_entered.connect(func(): print("self-play: boss arena entered at %.2f s" % _now()))
		game.events.boss_defeated.connect(func(): print("self-play: boss defeated at %.2f s" % _now()))
	if _keys:
		if _pilot == "":
			for i in game.flow.classes.size():
				if game.pilot_unlocked(game.flow.classes[i]):
					_driver.class_index = i
					break
		if _driver.class_index < 0 or _driver.class_index >= 9 or not game.pilot_unlocked(game.flow.classes[_driver.class_index]):
			push_error("self-play: --self-play-keys cannot pick pilot %d: it is locked on this save, or past key 9" % (_driver.class_index + 1))
			get_tree().quit.call_deferred(2)
			return
		_leave_saved_picks()
		if _eyes:
			_driver.tree_policy = ""
		_driver.wire()
		if _eyes:
			game.bot_driven = false
		_menus = true
		_menu_at = _now()
	elif _continue and not game.flow.continue_ready:
		print("self-play: no Continue offered at %.2f s%s" % [_now(), _why_refused()])
		_end_run(1)
		return
	else:
		_leave_saved_picks()
		_driver.start(_continue)
		if _from > 1:
			game.flow.enter_stage(_from, Vector3.ZERO, false)
		if _carry:
			var key := "boss%d" % game.ctx.stages.world_of(game.run.stage) if _boss else str(game.run.stage)
			var carried := Carry.apply(game, key)
			print("self-play: carried %s" % JSON.stringify(carried))
			if _arc != null:
				_arc.note(carried)
		if _boss:
			if _from == 2:
				for _i in 64:
					if Arena.warm_ahead():
						break
			game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
	print("self-play: %s seed %d until %s started at %.2f s" % [_policy, _seed, _until, _now()])


func _leave_saved_picks() -> void:
	if _continue:
		_driver.tree_policy = ""


func _why_refused() -> String:
	var why: String = game.flow.continue_refusal()
	return "" if why == "" else ": " + why


func _finish() -> void:
	var outcome: String = _driver.outcome
	if _goal_at >= 0.0:
		print("self-play: done at %.2f s" % _now())
		_end_run(0)
	elif outcome == "won" and _until in ["win", "title"]:
		print("self-play: run won at %.2f s" % _now())
		if _until == "win":
			_end_run(0)
			return
		_driver.source.hold = {}
		_ending_from = _now()
	elif outcome == "stalled" or outcome == "boss_stalled" or outcome == "fight_capped":
		_stalled("exit" if _fight_end >= 0.0 else outcome)
	else:
		print("self-play: run ended '%s' at stage %d before the goal at %.2f s" % [outcome, game.run.stage, _now()])
		_end_run(1)


func _stalled(what: String) -> void:
	var p: Vector3 = game.player.ball_position()
	print("self-play: stalled at stage %d %s at %.2f s pos %.1f,%.1f,%.1f" % [game.run.stage, what, _now(), p.x, p.y, p.z])
	_end_run(3)


func _on_stage_entered(stage: int, retry := false) -> void:
	if _headless_sim():
		var rows = game.ctx.terrain.park_rows(stage)
		if rows != null and not rows.is_ready():
			rows.finish()
	_stage = stage
	_fight_end = -1.0
	_exit_taken = false
	_after_exit = -1.0
	if not retry:
		_stages.append(stage)
	print("self-play: stage %d entered%s at %.2f s" % [stage, " (retry)" if retry else "", _now()])
	var run = game.run
	print("self-play: carry stage=%d hp=%.2f mass=%.2f cogs=%d parts=%s picks=%s" % [stage, run.hp, run.mass, run.cogs,
		"+".join(PackedStringArray(Array(run.parts))), "+".join(PackedStringArray(Array(game.player.tree.picks)))])
	if _until.is_valid_int() and stage >= int(_until) and _goal_at < 0.0 and not retry and _plant_death < 0.0:
		_goal_at = _now()


func _on_stage_cleared(stage: int) -> void:
	print("self-play: stage %d exit taken at %.2f s" % [stage, _now()])
	var run = game.run
	var d_earned: int = run.earned_cogs - _ring_prev_earned
	var d_spent: int = run.spent_cogs - _ring_prev_spent
	var d_hull: float = _ring_hull_lost - _ring_prev_hull
	_ring_prev_earned = run.earned_cogs
	_ring_prev_spent = run.spent_cogs
	_ring_prev_hull = _ring_hull_lost
	var relic_count := 0
	for p in run.parts:
		if String(p).begins_with("relic:"):
			relic_count += 1
	print("self-play: ring_stage stage=%d earned=%d spent=%d left=%d cum_earned=%d cum_spent=%d parts=%d relics=%d hull_lost=%.1f line_buys=%d dear_buys=%d" % [
		stage, d_earned, d_spent, run.cogs, run.earned_cogs, run.spent_cogs, run.parts.size(), relic_count, d_hull,
		int(_ring_buys["line"]), int(_ring_buys["dear"])])
	_fight_end = -1.0
	_exit_taken = true
	if _until == "exit%d" % stage and _goal_at < 0.0:
		_goal_at = _now()


func _now() -> float:
	return _clock if _film_dir != "" or _headless_sim() or SimClock.movie_input else Time.get_ticks_msec() / 1000.0
