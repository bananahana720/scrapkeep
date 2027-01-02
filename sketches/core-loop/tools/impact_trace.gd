extends SceneTree

# What every channel does for one blow, on one clock: for each kind of blow, comfort level and physics rate one
# TRACE line of JSON with how long the machine is held, how far the lens is kicked and
# how often, what the pad got, which light burns and which sounds began on the blow's own tick. Runs without a display.
#   godot --headless --path sketches/core-loop --fixed-fps 60 --script res://tools/impact_trace.gd -- [--hz=90] [--comfort=0,0.25,0.5,1] [--pictures]
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument", "untyped_declaration")

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const CountingCamera := preload("res://tools/support/counting_camera.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const KINDS := ["light_shot", "power_shot", "ram_knock", "ram_wreck", "on_beat_ram", "on_beat_wreck", "crowd_broken", "posture_break", "player_hit"]
const WATCH_S := 0.45
const REST_S := 1.2


class YardGame extends Game:
	func _chosen_table() -> Script:
		return YardTable


var _game: Game
var _hz := 90
var _levels: Array = [0.0, 0.25, 0.5, 1.0]
var _nth := 0


func _initialize() -> void:
	SimClock.ticks = true
	for arg in OS.get_cmdline_user_args():
		match arg.get_slice("=", 0):
			# Seats the pictures of the machines as well, so that their wait can be read. Much slower.
			"--pictures": EnemyClips.headless = true
			"--hz": _hz = int(arg.get_slice("=", 1))
			"--comfort": _levels = Array(arg.get_slice("=", 1).split(",")).map(func(v): return float(v))
	_run.call_deferred()


func _ticks(seconds: float) -> void:
	for i in ceili(seconds * _hz):
		await physics_frame


func _run() -> void:
	_game = YardGame.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	var yard: Node = Yard.hook(_game, "one_hooker")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	_game.ctx.calm = true
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	Engine.physics_ticks_per_second = _hz
	_game.presentation.audio.sound_ready = true
	var counts: Node3D = CountingCamera.put_on(_game.camera)
	_game.player.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(REST_S)
	for level: float in _levels:
		var juice = _game.presentation.juice
		for id in ["shake", "hitstop", "rumble"]:
			juice.set_comfort(id, level)
		for kind: String in KINDS:
			print("TRACE ", JSON.stringify(await _one(kind, level, counts)))
	_game.free()
	SimClock.reset_for_tests()
	quit()


func _machine(hp: float) -> Node3D:
	_nth += 1
	var at: Vector3 = _game.player.ball_position() + Vector3(0.0, 0.0, -9.0 - 3.0 * (_nth % 5)).rotated(Vector3.UP, 0.4 * (_nth % 5 - 2))
	var enemy: Node3D = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.z, 1.0))
	enemy.hp = hp
	return enemy


# For each channel [first, strongest, last] in milliseconds after the blow: last is where a tenth of the top is left.
func _spans(tracks: Dictionary) -> Dictionary:
	var spans := {}
	for name: String in tracks:
		var line: Array = tracks[name]
		var top: float = line.max()
		if top <= 0.001:
			continue
		var on: Array = range(line.size()).filter(func(i): return line[i] >= top * 0.1)
		spans[name] = [on[0], line.find(top), on[-1]].map(func(i): return roundi((i + 1) * 1000.0 / _hz)) + [snappedf(top, 0.001)]
	return spans


func _one(kind: String, level: float, eye: Node3D) -> Dictionary:
	var juice = _game.presentation.juice
	var audio = _game.presentation.audio
	var light = _game.presentation.vfx.hit_light
	var fx = _game.presentation.player_fx
	var wreck := kind in ["ram_wreck", "on_beat_wreck", "crowd_broken"]
	var pack: Array = []
	for i in {"crowd_broken": 4, "posture_break": 1, "player_hit": 0}.get(kind, 1):
		pack.append(_machine(1.0 if wreck else 900.0))
	await _ticks(0.5)
	juice.reset_stops()
	juice.hit_stop_log.clear()
	juice.hook_log.clear()
	juice.rumble_log.clear()
	audio.cue_log.clear()
	eye.sent.clear()
	light.clear()
	var beats: int = fx.spawned.get("beat_burst", 0)
	audio.beat_offset_hook = func() -> float: return 0.0 if kind.begins_with("on_beat") else 0.3
	# The ball rolls at the machine it rams, as in play: the lens is kicked along its way.
	if not pack.is_empty():
		_game.player.state.velocity = (pack[0].global_position - _game.player.shown_position()).slide(Vector3.UP).normalized() * 24.0
	match kind:
		"player_hit":
			var from: Vector3 = _game.player.shown_position() + Vector3.BACK * 4.0
			_game.ctx.events.player_blow.emit({"amount": 20.0, "lost": 20.0, "hull": 20.0, "armoured": 0.0, "source": "cutter", "from": from, "side": from,
				"attack": "", "by": null, "marked": true, "shove": Vector3.ZERO, "frame": 0})
		"posture_break":
			_game.combat.strike(pack[0], "ram", 24.0)
			juice.weigh("posture_break", {"staggered": true}, pack[0].global_position)
		_:
			for enemy in pack:
				_game.combat.strike(enemy, {"light_shot": "turret", "power_shot": "sticky"}.get(kind, "ram"), 24.0)
	var sounds: int = audio.cue_log.size()
	var held := 0
	var lens := 0.0
	var rank := -1
	var tracks := {"lens": [], "view": [], "shake": [], "light": [], "stop": []}
	for i in ceili(WATCH_S * _hz):
		await physics_frame
		tracks.lens.append(eye.kick_offset().length())
		tracks.view.append(absf(eye.fov_punch()))
		tracks.shake.append(eye.shake_amplitude())
		tracks.light.append(float(light.live()))
		tracks.stop.append(float(_game.machines_held() > 0))
		held += 1 if _game.machines_held() > 0 else 0
		lens = maxf(lens, eye.kick_offset().length())
		rank = maxi(rank, light.rank())
	var out := {"kind": kind, "hz": _hz, "comfort": level, "sent_ms": juice.hit_stop_log.map(func(row): return snappedf(row[1] * 1000.0, 0.1)),
		"held_ms": snappedf(held * 1000.0 / _hz, 0.1), "kicks": eye.sent.map(func(m): return snappedf(m, 0.001)), "lens_m": snappedf(lens, 0.001),
		"pad": juice.rumble_log.filter(func(row): return row[4]).map(func(row): return [row[0], snappedf(row[1], 0.001), snappedf(row[2], 0.001)]),
		"pad_ms": juice.rumble_log.filter(func(row): return row[4]).map(func(row): return roundi(row[3] * 1000.0)), "ms": _spans(tracks), "light": rank, "beat_light": fx.spawned.get("beat_burst", 0) - beats, "sounds_on_tick": sounds}
	var drawn: Node = pack[0].seated_clips() if not pack.is_empty() and is_instance_valid(pack[0]) else null
	if drawn != null and drawn.has_method("contact_held_s"):
		out["picture_held_ms"] = roundi(drawn.contact_held_s() * 1000.0)
	for enemy in pack:
		if is_instance_valid(enemy):
			enemy.queue_free()
	await _ticks(REST_S)
	return out
