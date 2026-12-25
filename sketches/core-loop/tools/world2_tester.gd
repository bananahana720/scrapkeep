extends "res://tools/self_play.gd"

# The self-play bot in the real game, with one row per picture of what the ball meets. scripts/world2-tester.mjs
# starts it, films it and judges the rows. It never touches the picture or the sound, except with --w2-plant.
#   --w2-out=<absolute folder>  rows.ndjson and events.ndjson go here
#   --w2-stage=3 --w2-seconds=75
#   --w2-fight  puts the ball FIGHT_FROM metres before the Warden, rolling at it, and the bot fights at once
#   --w2-hunt  bot_hunter.gd drives: it looks for machines and camps
#   --w2-plant=black|mute|hold|error  one fault, PLANT_AT seconds into the ride
const FIGHT_FROM := 90.0
const FIGHT_ROLL := 16.0
# A roaming bot leaves the Warden alone for longer than any ride lasts.
const ROAM_ENGAGE_BY := 400.0
const NEAR_M := 40.0
const AFTER_END_S := 4.0
const PLANT_AT := 20.0
const PLANT_FOR := {"black": 2.0, "mute": 5.0, "hold": 4.0, "error": 0.0}
const BotHunter := preload("res://tools/bot_hunter.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")

var _w2_stage := 3
var _w2_seconds := 75.0
var _w2_fight := false
var _w2_hunt := false
var _w2_plant := ""
var _busy := {}
var _met := {}
var _rows: FileAccess
var _told: FileAccess
var _ride_from := -1
var _ends_at := INF
var _planted := false
var _plant_node: CanvasLayer
var _plant_hush: AudioEffectAmplify
var _plant_spot := Vector3.INF
var _frame_from := 0
var _bot_usec := 0
var _last_draw := 0
var _cpu_ms := 0.0
var _wall_ms := 0.0


func _ready() -> void:
	super()
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--w2-out="):
			out = arg.trim_prefix("--w2-out=")
		elif arg.begins_with("--w2-stage="):
			_w2_stage = int(arg.trim_prefix("--w2-stage="))
		elif arg.begins_with("--w2-seconds="):
			_w2_seconds = float(arg.trim_prefix("--w2-seconds="))
		elif arg.begins_with("--w2-plant="):
			_w2_plant = arg.trim_prefix("--w2-plant=")
		elif arg == "--w2-fight":
			_w2_fight = true
		elif arg == "--w2-hunt":
			_w2_hunt = true
	_rows = FileAccess.open(out.path_join("rows.ndjson"), FileAccess.WRITE)
	_told = FileAccess.open(out.path_join("events.ndjson"), FileAccess.WRITE)
	if _rows == null or _told == null or (_w2_plant != "" and not PLANT_FOR.has(_w2_plant)):
		push_error("world2_tester: needs --w2-out=<folder> and a known plant")
		get_tree().quit.call_deferred(2)
		return
	get_tree().physics_frame.connect(_frame_begins)
	get_tree().process_frame.connect(_frame_begins)
	# Without a screen no picture is ever drawn: the next frame's start stands in for it.
	if DisplayServer.get_name() == "headless":
		get_tree().process_frame.connect(_frame_drawn)
	else:
		RenderingServer.frame_post_draw.connect(_frame_drawn)


func _new_driver():
	return BotHunter.new(game, _policy, _seed) if _w2_hunt else super()


func _start() -> void:
	super()
	_driver.engage_by = 0.0 if _w2_fight else ROAM_ENGAGE_BY
	var events = game.events
	events.player_blow.connect(func(blow: Dictionary):
		_tell("hurt", {"by": String(blow.source), "attack": String(blow.attack), "amount": blow.amount, "hull": blow.hull}))
	events.enemy_struck.connect(func(enemy: Node3D, kind: String, force: float):
		_tell("struck", {"who": String(enemy.get("kind")), "with": kind, "force": snappedf(force, 0.1), "warden": enemy == game.flow.warden}))
	events.enemy_killed.connect(func(kind: String, _at: Vector3, _scrap: int): _tell("killed", {"who": kind}))
	events.warden_sighted.connect(func(_stage_id: int): _tell("warden_sighted"))
	events.warden_engaged.connect(func(_stage_id: int): _tell("warden_engaged"))
	events.beacon_unsealed.connect(func(_stage_id: int): _tell("warden_broken"))
	events.player_died.connect(func(): _tell("died"))
	events.flow_changed.connect(func(state: String): _tell("flow", {"state": state}))
	events.event_started.connect(func(id: String): _tell("event", {"id": id}))


func _physics_process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	if _quit_code < 0:
		_plant_step()
		if _ride_from < 0 and _driver != null and not _menus:
			_begin_ride()
	super(delta)
	_bot_usec += Time.get_ticks_usec() - began


func _begin_ride() -> void:
	if game.run.stage != _w2_stage or not game.flow.in_stage() or get_tree().paused or game.player.frozen() or game.launch_take.busy():
		return
	if _w2_fight and not _to_warden():
		return
	_ride_from = Engine.get_process_frames()
	_tell("ride", {"map": String(game.flow.stage_def().get("map", "")), "pilot": game.run.class_id(), "hull": game.run.max_hp,
		"heft": snappedf(game.run.heft(), 0.01), "parts": game.run.parts.size(), "chunks": _chunks()})


func _to_warden() -> bool:
	var warden = game.flow.warden
	if not is_instance_valid(warden):
		return false
	var ball: Vector3 = game.player.ball_position()
	var way: Vector3 = (warden.global_position - ball) * Vector3(1, 0, 1)
	if way.length() > FIGHT_FROM:
		way = way.normalized()
		var at: Vector3 = warden.global_position - way * FIGHT_FROM
		at.y = game.ctx.terrain.height(at.x, at.z) + 1.5
		game.player.reset_to(at, way * FIGHT_ROLL)
		game.camera.snap(way)
	return true


func _ride_s() -> float:
	return (Engine.get_process_frames() - _ride_from) / 60.0 if _ride_from >= 0 else -1.0


# The bot's run is over by a death or a win: the picture goes on a little, so the end can be seen.
func _end_run(code: int) -> void:
	if _ride_from < 0 or _ends_at <= _ride_s():
		super(code)
	elif is_inf(_ends_at):
		_tell("bot_done", {"outcome": _driver.outcome, "code": code})
		_ends_at = _ride_s() + AFTER_END_S


func _plant_step() -> void:
	if _w2_plant == "":
		return
	var since := _ride_s() - PLANT_AT
	var on := since >= 0.0 and since < float(PLANT_FOR[_w2_plant])
	if since >= 0.0 and not _planted:
		_planted = true
		_tell("plant", {"id": _w2_plant})
		if _w2_plant == "error":
			var nobody: Variant = null
			nobody.planted_fault()
	match _w2_plant:
		"black":
			if on and _plant_node == null:
				_plant_node = CanvasLayer.new()
				_plant_node.layer = 128
				var sheet := ColorRect.new()
				sheet.color = Color.BLACK
				sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
				_plant_node.add_child(sheet)
				add_child(_plant_node)
			elif not on and _plant_node != null:
				_plant_node.queue_free()
				_plant_node = null
		"mute":
			# The game sets the bus's own mute again whenever it applies its volumes, so an effect holds the sound down.
			if on and _plant_hush == null:
				_plant_hush = AudioEffectAmplify.new()
				_plant_hush.volume_db = -80.0
				AudioServer.add_bus_effect(0, _plant_hush)
			elif not on and _plant_hush != null:
				for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
					if AudioServer.get_bus_effect(0, i) == _plant_hush:
						AudioServer.remove_bus_effect(0, i)
				_plant_hush = null
		"hold":
			if on:
				if not _plant_spot.is_finite():
					_plant_spot = game.player.ball_position()
				game.player.reset_to(_plant_spot)


func _frame_begins() -> void:
	if _frame_from == 0:
		_frame_from = Time.get_ticks_usec()


# The film's picture is written after this, so its cost stays out of cpu_ms and is in wall_ms.
func _frame_drawn() -> void:
	var now := Time.get_ticks_usec()
	_cpu_ms = (now - _frame_from - _bot_usec) / 1000.0 if _frame_from > 0 else 0.0
	_wall_ms = (now - _last_draw) / 1000.0 if _last_draw > 0 else 0.0
	_last_draw = now
	_frame_from = 0
	_bot_usec = 0
	if _ride_from < 0 or _quit_code >= 0:
		return
	# What comes behind the park's gate is another ride.
	var gone: bool = game.run.stage != _w2_stage or game.flow.state_name() == "boss"
	if not gone:
		_write_row()
		_tell_attacks()
		if (Engine.get_process_frames() - _ride_from) % 60 == 0:
			_tell_crew()
	if gone or _ride_s() >= minf(_w2_seconds, _ends_at):
		_tell("end")
		_ends_at = -1.0
		_end_run(0)


func _write_row() -> void:
	var ball: Vector3 = game.player.ball_position()
	var near := 0
	var nearest := INF
	for foe in get_tree().get_nodes_in_group("enemy"):
		if foe.get("kind") == "vault" or (foe.has_method("is_dead") and foe.is_dead()):
			continue
		var gap: float = foe.global_position.distance_to(ball)
		nearest = minf(nearest, gap)
		near += int(gap < NEAR_M)
	var warden = game.flow.warden
	_rows.store_line(JSON.stringify({"f": Engine.get_process_frames(), "at": _v(ball), "speed": snappedf(game.player.state.velocity.length(), 0.1),
		"hp": snappedf(game.run.hp, 0.1), "near": near, "nearest": snappedf(nearest, 0.1) if is_finite(nearest) else null,
		"attacking": get_tree().get_nodes_in_group(AttackBudget.ATTACKING).size(), "chunks": _chunks(),
		"warden_m": snappedf(warden.global_position.distance_to(ball), 0.1) if is_instance_valid(warden) else null,
		"state": game.flow.state_name(), "held": get_tree().paused or game.player.frozen() or game.launch_take.busy(), "goal": _driver.goal_now(),
		"mounted": game.player.kit.mounted, "hooked": game.player.kit.hooked, "brake": bool(_driver.source.hold.get("brake_held", false)),
		"cpu_ms": snappedf(_cpu_ms, 0.01), "wall_ms": snappedf(_wall_ms, 0.01), "music_db": _bus_db("Music"), "sfx_db": _bus_db("SFX"),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}))


# Every wind-up near the ball, whether it needs a turn or not, and every machine the director sent, as it lands.
func _tell_attacks() -> void:
	var ball: Vector3 = game.player.ball_position()
	for foe in get_tree().get_nodes_in_group("enemy"):
		if foe == game.flow.warden or foe.is_dead():
			continue
		var id: int = foe.get_instance_id()
		var way: Vector3 = foe.global_position - ball
		if foe.has_meta("pack_seq") and not _met.has(id):
			_met[id] = true
			_tell("landed", {"id": id, "who": foe.get("kind"), "pack": foe.get_meta("pack_seq"), "gap": snappedf(way.length(), 0.1), "up": snappedf(way.y, 0.1),
				"camp": String(foe.get_meta("home_id", ""))})
		var busy: bool = foe.is_in_group(AttackBudget.ATTACKING) or foe.winding_up()
		if busy and not _busy.has(id) and way.length() < NEAR_M:
			_tell("attack", {"who": foe.get("kind"), "gap": snappedf(way.length(), 0.1), "tier": game.player.speed_tier()})
		if busy:
			_busy[id] = true
		else:
			_busy.erase(id)


# Once a second: why the director sends nobody, or whom.
func _tell_crew() -> void:
	var director = game.world.director
	var ball: Vector3 = game.player.ball_position()
	var flat := Vector2(ball.x, ball.z)
	var run: Vector3 = game.player.state.velocity
	var who := []
	for foe in get_tree().get_nodes_in_group("enemy"):
		if foe != game.flow.warden and foe.get("kind") != "vault" and not foe.is_dead():
			who.append([foe.get("kind"), int(foe.global_position.distance_to(ball)), int(foe.get_meta("pack_seq", -1)), foe.get_instance_id()])
	_tell("crew", {"clock": snappedf(director.stage_time, 0.1), "held": game.world.director_held(), "cap": director.cap(), "coming": director.arrivals.size(),
		"camps": director._window_homes(flat, director._heading(Vector2(run.x, run.z), Vector2(game.ctx.heading().x, game.ctx.heading().z))).map(func(h: Dictionary) -> String: return h.id),
		"breather": director.breather_at(flat), "every": snappedf(director.interval(), 0.01), "wait": snappedf(director._timer, 0.1), "packs": director.packs.size(), "broken": director._stopped_kinds.keys(), "who": who})


func _bus_db(bus_name: String) -> float:
	var bus := AudioServer.get_bus_index(bus_name)
	return snappedf(maxf(-120.0, AudioServer.get_bus_peak_volume_left_db(bus, 0)), 0.1) if bus >= 0 else -120.0


func _chunks() -> int:
	var warden = game.flow.warden
	return warden.chunks_left() if is_instance_valid(warden) and warden.has_method("chunks_left") else -1


func _tell(kind: String, more := {}) -> void:
	if _told == null:
		return
	var row := {"f": Engine.get_process_frames(), "kind": kind}
	if game.player != null:
		row["at"] = _v(game.player.ball_position())
	row.merge(more)
	_told.store_line(JSON.stringify(row))
	_told.flush()


static func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1)]
