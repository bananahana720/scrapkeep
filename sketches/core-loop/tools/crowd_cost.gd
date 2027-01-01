extends SceneTree
# What a crowd costs: one engine start, one park, more and more machines round a rolling ball.
# godot --path . --script tools/crowd_cost.gd -- --stage=5 --counts=0,24,64,128,256 --out=/abs/file.json
# Without a picture add --fixed-fps 90 before --script: one step to a picture, however slow the computer is.
# Drawn (without --headless) it also gives graphics time and draw calls. Give it a save folder of its own.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Director := preload("res://src/world/director.gd")
const LoadSlot := preload("res://tools/load_slot.gd")

const MARKS := {"nodes": Performance.OBJECT_NODE_COUNT, "resources": Performance.OBJECT_RESOURCE_COUNT, "orphans": Performance.OBJECT_ORPHAN_NODE_COUNT,
	"bodies": Performance.PHYSICS_3D_ACTIVE_OBJECTS, "pairs": Performance.PHYSICS_3D_COLLISION_PAIRS,
	"mesh_pipes": Performance.PIPELINE_COMPILATIONS_MESH, "surface_pipes": Performance.PIPELINE_COMPILATIONS_SURFACE, "draw_pipes": Performance.PIPELINE_COMPILATIONS_DRAW}
const KINDS := ["chaser", "chaser", "swarm_remnant", "lobber", "chaser", "swarm_remnant", "mag_trapper", "plated_brute"]
const RACK := 6
const FIRST_RING_M := 13.0
const RING_STEP_M := 5.0
const SPACING_M := 3.2
const SETTLE_TICKS := 90
const TURN_TICKS := 270
# A park goes on building itself for some 14 s after the start. Drawn runs wait for that.
const BUILT_S := 20.0



# Comes after every other node's step: the rest of a step is the physics engine's and the deferred calls'.
class Last:
	extends Node
	var at := 0

	func _init() -> void:
		process_physics_priority = 1 << 20

	func _physics_process(_delta: float) -> void:
		at = Time.get_ticks_usec()


var _game: Game
var _slots: Array[LoadSlot] = []
var _stage := 1
# Full machines, every drone of a rack counted, and light ones after a plus: 48+300. Fewer full ones than in the entry before is not possible.
var _counts: Array[String] = ["0", "24", "64", "128", "256"]
var _light := 0
var _seconds := 6.0
var _fire := false
var _music := true
# The machines this park sends of its own accord. Without it a mix of all worlds, half of it drones.
var _own := true
# Leaves the park's own machines at their posts.
var _posts := false
var _kinds: Array[String] = []
var _out := ""
var _recording := false
var _native := false
# Says why each machine takes the step it takes.
var _why := false
var _reasons := {}
var _asked := 0
# With -d before --script: what each function took while counting, printed by the engine's own debugger.
var _profile := false
var _drawn := false
var _tick_at := 0
var _picture_at := 0
var _ticks_us := 0
var _ticks := 0
var _steps: Array[float] = []
var _rows := {}
var _long := []
var _last := Last.new()
var _began := 0
var _before := {}


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast", "untyped_declaration", "integer_division")
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--stage": _stage = int(value)
			"--seconds": _seconds = float(value)
			"--fire": _fire = true
			"--mixed": _own = false
			"--posts": _posts = true
			"--hz": Engine.physics_ticks_per_second = int(value)
			"--no-music": _music = false
			"--profile": _profile = true
			"--why": _why = true
			"--native":
				_profile = true
				_native = true
			"--out": _out = value
			"--counts":
				_counts.clear()
				for part in value.split(","):
					_counts.append(part)
			_:
				printerr("crowd_cost: unknown switch " + arg)
				quit(2)
				return
	_drawn = DisplayServer.get_name() != "headless"
	if _drawn:
		root.size = Vector2i(1920, 1080)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	OS.low_processor_usage_mode_sleep_usec = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	physics_frame.connect(_on_tick)
	process_frame.connect(_on_picture)
	_run.call_deferred()


func _on_tick() -> void:
	var now := Time.get_ticks_usec()
	_close_tick(now)
	_tick_at = now
	_began = now


func _close_tick(now: int) -> void:
	if _tick_at == 0:
		return
	_ticks_us += now - _tick_at
	_ticks += 1
	if _recording:
		_steps.append((now - _tick_at) / 1000.0)
		_note("scripts_ms", (_last.at - _tick_at) / 1000.0)
		_note("engine_ms", (now - _last.at) / 1000.0)
		_mark((now - _tick_at) / 1000.0)
	_tick_at = 0


# The longest steps, with what came into being meanwhile: that tells a load or a shader from plain work.
func _mark(took: float) -> void:
	var now := {}
	for key: String in MARKS:
		now[key] = Performance.get_monitor(MARKS[key])
	now["enemies"] = _bodies()
	now["sum_scripts_ms"] = float(_before.get("sum_scripts_ms", 0.0)) + (_last.at - _began) / 1000.0
	if not _before.is_empty():
		var gone := {}
		for key: String in now:
			if now[key] != _before[key]:
				gone[key] = snappedf(now[key] - _before[key], 0.01)
		if took > 20.0:
			var who := []
			for e in get_nodes_in_group("enemy"):
				who.append("%s%s/%s/%s%s %s" % ["!" if e.is_telegraphing() else "", e.kind, e.get("phase"), e.lod_tier, "w" if e.is_whole() else "", (e.global_position - _game.player.ball_position()).round()])
			print("DUMP ", _steps.size(), " ", snappedf(took, 0.1), " ball ", _game.player.ball_position().round(), " | ", " ; ".join(who))
		_long.append([snappedf(took, 0.1), _steps.size(), gone])
	_before = now


# One picture runs from one process_frame to the next: its scripts and its drawing first, then the steps of the next.
func _on_picture() -> void:
	var now := Time.get_ticks_usec()
	_close_tick(now)
	if _recording and _picture_at > 0:
		_note("frame_ms", (now - _picture_at) / 1000.0)
		_note("steps_in_frame_ms", _ticks_us / 1000.0)
		_note("rest_ms", (now - _picture_at - _ticks_us) / 1000.0)
		_note("draws", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_note("gpu_ms", RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		_note("render_cpu_ms", RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
	_picture_at = now
	_ticks_us = 0
	_ticks = 0


func _note(key: String, value: float) -> void:
	if not _rows.has(key):
		_rows[key] = []
	(_rows[key] as Array).append(value)


func _run() -> void:
	seed(1)
	root.add_child(_last)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	var hands := Intent.Scripted.new()
	_game.player.source = hands
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	if _stage > 1:
		_game.flow.enter_stage(_stage, Vector3.ZERO, false)
	_game.world.director.paused = true
	_kinds.assign(KINDS)
	if _own:
		_kinds.clear()
		var director: Director = _game.world.director
		for pack: Dictionary in director.authored:
			_kinds.append_array(PackMuster.cast(pack["kinds"], director.world, director.dial_stage))
	print("KINDS park %d: %s" % [_stage, " ".join(_kinds)])
	if not _music:
		# Without a sound card the music is mixed in script, which no player pays for.
		_game.presentation.audio.set_process(false)
	var built := Time.get_ticks_msec() + (int(BUILT_S * 1000.0) if _drawn else 0)
	while Time.get_ticks_msec() < built:
		await process_frame
	for _i in SETTLE_TICKS:
		await physics_frame
	if not _posts:
		for enemy in get_nodes_in_group("enemy"):
			enemy.queue_free()
	_game.ctx.calm = false
	var home: Vector3 = _game.player.ball_position()
	var report := []
	for entry in _counts:
		var count := int(entry.get_slice("+", 0))
		_light = int(entry.get_slice("+", 1)) if entry.contains("+") else 0
		_game.player.reset_to(home, Vector3.ZERO)
		while _bodies() < count:
			_add(home, count - _bodies())
		_recording = false
		for i in SETTLE_TICKS:
			await _one_tick(hands, home, i)
		_rows.clear()
		_steps.clear()
		_long.clear()
		_before.clear()
		_picture_at = 0
		_recording = true
		if _profile:
			print("PROFILE park %d machines %d" % [_stage, count])
			ProjectSettings.set_setting("debug/settings/profiler/max_functions", 65536)
			EngineDebugger.profiler_enable(&"servers", true, [65536, _native])
		var i := 0
		var near := 0.0
		var bodies := 0.0
		while i < _seconds * Engine.physics_ticks_per_second:
			await _one_tick(hands, home, i)
			near += _near(30.0)
			if _why and i % 15 == 7:
				_ask_why()
			bodies += _bodies()
			i += 1
		_recording = false
		if _profile:
			EngineDebugger.profiler_enable(&"servers", false)
		if _why:
			var keys := _reasons.keys()
			keys.sort_custom(func(a: String, b: String) -> bool: return _reasons[a] > _reasons[b])
			for key: String in keys.slice(0, 400):
				print("WHY %5.2f %s" % [float(_reasons[key]) / _asked, key])
			_reasons.clear()
			_asked = 0
		var row := {"stage": _stage, "machines": count, "light": _light_alive(), "alive": snappedf(bodies / i, 0.1), "within_30_m": snappedf(near / i, 0.1),
			"native": _game.combat.crowd_table().is_native_active(),
			"tick_ms": _stats(_steps)}
		for key: String in _rows:
			row[key] = _stats(_rows[key])
		report.append(row)
		print("CROWD park %d machines %s alive %.1f near %.0f | picture %s | step %s (scripts %s, engine %s) | rest %s | gpu %s | draws %s" % [_stage, "%d+%d" % [count, _light_alive()],
			row["alive"], row["within_30_m"], _short(row["frame_ms"]), _short(row["tick_ms"]), _short(row["scripts_ms"]), _short(row["engine_ms"]), _short(row["rest_ms"]),
			_short(row["gpu_ms"]), _short(row["draws"])])
		_long.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for mark: Array in _long.slice(0, 6):
			print("LONG %s ms at step %d: %s" % mark)
	if _out != "":
		var file := FileAccess.open(_out, FileAccess.WRITE)
		file.store_string(JSON.stringify({"drawn": _drawn, "hz": Engine.physics_ticks_per_second,
			"processor": OS.get_processor_name(), "graphics": RenderingServer.get_video_adapter_name(), "rows": report}, "\t"))
		file.close()
	_game.free()
	quit(0)


func _one_tick(hands: Intent.Scripted, home: Vector3, i: int) -> void:
	var turn := TAU * float(i % TURN_TICKS) / TURN_TICKS
	hands.hold = {"move": Vector2(cos(turn), sin(turn)) * 0.35, "fire_held": _fire}
	await physics_frame
	_game.run.hp = _game.run.max_hp
	var ball: Vector3 = _game.player.ball_position()
	if ball.distance_to(home) > 25.0:
		_game.player.reset_to(home, Vector3.ZERO)
		ball = home
	for slot in _slots:
		slot.maintain(ball, _game.ctx.spawner, _ground)


# How many machines on average are in each rank and why, one line to a mixture of reasons.
func _ask_why() -> void:
	_asked += 1
	for e: Node in get_nodes_in_group("enemy"):
		if _asked % 12 == 5 and e.get("machine") != null and e.machine.get("_rolling"):
			var b = e.machine
			print("ROLL ", e.kind, " tier ", e.lod_tier, " upright ", snappedf((b.get_parent() as Node3D).basis.y.y, 0.0001), " feet ", e.on_its_feet(), " floor ", e.is_on_floor(), " vy ", e.velocity.y, " lift ", b._lift, " on ", b._rolls_on, " up ", b._up, " seat ", b._feet, " scale ", e.scale.y, " frozen ", e._hitstop_frozen)
		if not "lod_tier" in e or e.is_dead():
			continue
		var why := []
		for ask: String in ["is_telegraphing", "_needs_active_physics", "is_big_body", "_in_tube", "_off_the_ground", "_wall_ahead", "_needs_airborne_wake"]:
			if e.call(ask):
				why.append(ask)
		if e.is_in_group("attacking"):
			why.append("attacking")
		for flag: String in ["_is_priority", "hangs", "_falls", "stands_out", "_afar"]:
			if e.get(flag):
				why.append(flag)
		if not e.get("_arrival_ready"):
			why.append("arriving")
		if e._knocked_speed() >= 1.0:
			why.append("knocked")
		if e.lod_tier == 1:
			why = [e.kind]
			if not e._standard_far_move: why.append("own-far-move")
			if e._sky_line > -INF and not e.on_firm_ground(): why.append("edge" if e._movement_index != null else "no-index")
			if e._knock != Vector3.ZERO: why.append("knock")
			if not e._clips_tried: why.append("no-clips")
			if e.is_pressed() or e._reel_left > 0.0 or e._slow_left > 0.0 or e._rally_left > 0.0 or e._knockdown_left > 0.0: why.append("held")
			if e._in_tube(): why.append("tube")
		elif e.lod_tier == 0:
			why.append("| " + e.kind)
		var far: float = e.global_position.distance_to(_game.player.ball_position())
		var line := "%s %s %s rank %s %s| %s" % [["NEAR", "MID", "FAR"][e.lod_tier] if e.lod_tier < 3 else str(e.lod_tier), "every step" if e.is_physics_processing() else "batched", "0-2" if e._lod_horde_rank < 3 else ("3-7" if e._lod_horde_rank < 8 else "8+"), "", "<8m " if far < 8.0 else ("<16m " if far < 16.0 else ""), " ".join(why)]
		_reasons[line] = _reasons.get(line, 0) + 1


func _light_alive() -> int:
	return 0


# What the game steps, not what the tool put there: one rack brings a drone for each of its places.
func _bodies() -> int:
	return _game.combat.spatial_hash.size()


func _add(home: Vector3, room: int) -> void:
	var left := _slots.size()
	var radius := FIRST_RING_M
	while left >= int(TAU * radius / SPACING_M):
		left -= int(TAU * radius / SPACING_M)
		radius += RING_STEP_M
	var angle := left * SPACING_M / radius
	var off := Vector3(cos(angle), 0.0, sin(angle)) * radius
	var kind: String = _kinds[_slots.size() % _kinds.size()]
	if kind == "swarm_remnant" and room < RACK:
		kind = "chaser"
	_slots.append(LoadSlot.new(_game.ctx.spawner.spawn_enemy(kind, _ground(home + off)), kind, off))


func _ground(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 1.4)


func _near(reach: float) -> int:
	var ball: Vector3 = _game.player.ball_position()
	var n := 0
	for enemy: Node3D in get_nodes_in_group("enemy"):
		if enemy.global_position.distance_to(ball) < reach:
			n += 1
	return n


func _stats(values: Array) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	var at := func(q: float) -> float: return snappedf(sorted[int((sorted.size() - 1) * q)], 0.001)
	return {"n": sorted.size(), "p50": at.call(0.5), "p95": at.call(0.95), "p99": at.call(0.99), "max": at.call(1.0)}


func _short(stats: Dictionary) -> String:
	return "%.2f/%.2f" % [stats["p50"], stats["p99"]]
