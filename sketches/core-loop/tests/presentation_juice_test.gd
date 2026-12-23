# smoke: solo (a freeze may not last longer than 400 ms of real time)
extends SceneTree

const Game := preload("res://src/game.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Juice := preload("res://src/presentation/juice.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")


class StrikeTarget extends Node3D:
	var radius := 0.8
	var half_height := 1.3


# Juice through the real game: the camera hooks fire for dash, slam and launch; a
# landing loads the springs; the hits of one frame send one stop, never above the
# spine's 60 ms cap, counted in game steps on real localized hitstop (enemy freeze and
# is_hit_stopped()) while Engine.time_scale stays 1.0. Real time only catches a hang: a busy
# machine can stand still for 100 ms in the middle of a freeze of the right length. The
# damage bands, spacing and budget have their own test, presentation_hitstop_test.

const STOP_CAP_S := 0.06
const HANG_MS := 400.0

var _game
var _juice
var _failures := 0
var _step := 0
var _wait_until := 0
var _wait_step := 0
var _enemy: StrikeTarget
var _stop := {"steps": 0, "ms": 0.0}
var _enemy_freeze := {"steps": 0, "ms": 0.0}
var _min_time_scale := 1.0
var _sent_before := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


# Sample localized hitstop on both physics ticks and render frames: a loaded frame can run
# several physics ticks before the next _process(), so sampling only in _process() can miss the
# entire 3-5 tick stop and read 0 ms (w32 gate).
func _sample_freeze() -> void:
	_min_time_scale = minf(_min_time_scale, Engine.time_scale)
	if _game != null:
		_clock(_stop, _game.is_hit_stopped())
	if is_instance_valid(_enemy):
		_clock(_enemy_freeze, not _enemy.is_physics_processing())


# Keeps the longest stay of `on`, in game steps and in real time.
func _clock(watch: Dictionary, on: bool) -> void:
	if on and not watch.has("from"):
		watch["from"] = [Engine.get_physics_frames(), Time.get_ticks_usec()]
	elif not on and watch.has("from"):
		watch["steps"] = maxi(watch["steps"], Engine.get_physics_frames() - watch["from"][0])
		watch["ms"] = maxf(watch["ms"], (Time.get_ticks_usec() - watch["from"][1]) / 1000.0)
		watch.erase("from")


# The steps a stop of `seconds` fills, and one more for when it is looked at.
func _steps_for(seconds: float) -> int:
	return ceili(seconds * Engine.physics_ticks_per_second) + 1


func _physics_process(_delta: float) -> bool:
	_sample_freeze()
	return false


func _process(_delta: float) -> bool:
	if _game == null or _game.flow == null:
		return false
	var now := Time.get_ticks_msec()
	# Measure how long the spine really holds the freeze, in real time.
	_sample_freeze()
	if now < _wait_until or Engine.get_physics_frames() < _wait_step:
		return false
	match _step:
		0:
			_juice = _game.presentation.juice
			# The pickup fountain wears the rung, but a common part (or an old uncommon id)
			# flashes sandstone, since mint flashes mean live; rare_plus wears the relic rung.
			for pair in [["focus_lens", Palette.SANDSTONE], ["reserve_tank", Palette.SANDSTONE],
					["sunforged_core", Palette.COBALT], ["warden_ward", Palette.AMBER]]:
				_check("fountain tint " + pair[0], Juice.part_tint(pair[0]) == pair[1], "%s -> %s" % [pair[0], Juice.part_tint(pair[0])])
			# An element still wins over the rung, as before the ladder: the fountain says what it does.
			var arc: Color = EventKinds.juice("part_gained")["element"].get("arc", Color.BLACK)
			_check("fountain tint arc_coil", Juice.part_tint("arc_coil") == arc, "common arc part -> %s" % Juice.part_tint("arc_coil"))
			# Without combat's resolver a hit lands for its force.
			_juice.plating_of = Callable()
			_juice.resolve_of = Callable()
			_game.ctx.calm = true
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_enemy = StrikeTarget.new()
			_enemy.set_physics_process(true)
			_game.add_child(_enemy)
			_enemy.global_position = _game.player.ball_position() + Vector3(0.0, 0.0, -4.0)
			_next(0)
		1:
			# Let stage assets finish and start with a full second of hit-stop budget.
			var warm := _game.get_node_or_null("BakeWarm") as Node
			if warm != null and not warm.is_warmed():
				return false
			_next(1000)
		2:
			var before: float = _game.camera._punch
			_game.events.dashed.emit(Vector3.FORWARD)
			_check("dash punch", _logged("punch_fov", "dashed") and _game.camera._punch > before, "dashed -> punch_fov, camera fov punch %.1f deg" % _game.camera._punch)
			_game.events.landed.emit(20.0)
			_check("landing load", _juice.squash_amount() > 0.2, "a 20 m/s landing loads the springs by %.2f" % _juice.squash_amount())
			_game.events.slammed.emit(_game.player.ball_position(), 1.2, 1.0)
			_check("slam kick", _logged("kick", "slammed") and _logged("punch_fov", "slammed"), "slammed -> camera kick and a zoom-in punch")
			_check("slam no stop", _sent_for("slammed").is_empty(), "a slam on open ground asks for no hit-stop; only a break-through does")
			_game.events.launched.emit(Vector3(0.0, 20.0, 20.0))
			_check("launch punch", _logged("punch_fov", "launched") and _logged("kick", "launched"), "launched -> fov punch and kick")
			_next(400)
		3:
			_sent_before = _sent().size()
			var sprays: int = _juice.vfx.spawned.get("impact_spray", 0)
			var sounds: int = _juice.audio.cue_log_total
			var was_ready: bool = _juice.audio.sound_ready
			_juice.audio.sound_ready = true
			var body: String = EventKinds.weigh("enemy_struck", {"kind": "ram"})["body"]
			_juice.audio.clear_sound_gap(body)
			# The ball touches the lower side of an upright capsule. The spray
			# stays at that seam even when the next, weaker hit is elsewhere.
			var at: Vector3 = _game.player.shown_position() + Vector3.FORWARD * Tuning.RADIUS
			_enemy.global_position = at + Vector3.FORWARD * _enemy.radius + Vector3.UP * 0.3
			for i in 5:
				_game.events.enemy_struck.emit(_enemy, "ram", 30.0)
			_enemy.global_position += Vector3.RIGHT * 3.0
			_game.events.enemy_struck.emit(_enemy, "ram", 10.0)
			_game.events.enemy_struck.emit(_enemy, "arc", 99.0)
			_game.events.enemy_struck.emit(_enemy, "stomp", 5.0)
			var logged_before: int = _juice.hit_stop_log.size()
			_juice.flush()
			var played: Array = _juice.audio.cues_since(sounds).filter(func(c: Array): return c[1] == body and c[2] == "now")
			var spray: Node = _juice.vfx.root.get_node("ImpactSpray")
			var live := spray.get_children().filter(func(c): return c.visible)
			_check("heavy contact", _juice.vfx.spawned.get("impact_spray", 0) == sprays + 1 and live.size() == 1
				and live[0].global_position.is_equal_approx(at) and played.size() == 1,
				"one spray at the strongest contact, one body sound in the same flush")
			var reduced: bool = _game.camera.reduced_motion
			_game.camera.reduced_motion = true
			_juice.vfx.impact_spray(at, Vector3.RIGHT, 1.4)
			_check("reduced motion", _juice.vfx.spawned.get("impact_spray", 0) == sprays + 1,
				"the extra spray stays off")
			_game.camera.reduced_motion = reduced
			_game.events.slammed.emit(at, 1.0, 1.0)
			played = _juice.audio.cues_since(sounds).filter(func(c: Array): return c[1] == body and c[2] == "now")
			_check("one low layer", played.size() == 1, "a simultaneous slam cannot double the ram sound")
			_juice.audio.sound_ready = was_ready
			var sent := _sent().size() - _sent_before
			_check("no stack", sent == 1 and _juice.hit_stop_log.size() - logged_before == 1,
				"eight hits in one frame ask once and send %d stop" % sent)
			_next(200)
		4:
			_juice.reset_stops()
			_game.camera._shake = 0.0
			var gun_base: int = _juice.hit_stop_log.size()
			var sprays: int = _juice.vfx.spawned.get("impact_spray", 0)
			var cues_before: int = _juice.audio.cue_log_total if _juice.audio != null else 0
			_juice.resolve_of = func(_e, _k, force): return {"dealt": force * 2.0, "punch": force, "full": true, "part": "", "plating": 0.0}
			for gun in ["runner", "arc", "turret"]:
				_game.events.enemy_struck.emit(_enemy, gun, 14.0)
			_game.events.enemy_struck.emit(_enemy, "runner", 40.0)
			_juice.flush()
			_juice.resolve_of = Callable()
			var pinged: bool = _juice.audio != null and _juice.audio.cues_since(cues_before).any(func(c: Array): return c[1] == "crit_ping")
			_check("guns do not stop", _juice.hit_stop_log.size() == gun_base and _game.camera._shake == 0.0,
				"laser, arc and turret hits, crits among them, ask for %d stops and the camera shake is %.2f" % [_juice.hit_stop_log.size() - gun_base, _game.camera._shake])
			_check("gun crit pings", pinged, "a crit on a gun kind still plays crit_ping")
			var body: String = EventKinds.weigh("enemy_struck", {"kind": "ram"})["body"]
			_check("gun crit stays light", _juice.vfx.spawned.get("impact_spray", 0) == sprays
				and not _juice.audio.cues_since(cues_before).any(func(c: Array): return c[1] == body),
				"no heavy spray or low layer on a gun hit")
			_juice.reset_stops()
			_game.events.enemy_struck.emit(_enemy, "sticky", 16.0)
			_juice.flush()
			var bomb_shake: float = _game.camera._shake
			_check("bombs stop and shake", _sent_for("enemy_struck").size() >= 1 and bomb_shake > 0.0,
				"a sticky hit sends a stop and shakes the camera %.2f" % bomb_shake)
			_game.camera._shake = 0.0
			for blast in ["overdrive", "burst", "spill"]:
				_juice.reset_stops()
				_game.camera._shake = 0.0
				var blast_base := _sent().size()
				_game.ctx.spawner.last_impact = {"key": blast, "enemy": _enemy.get_instance_id()}
				_game.events.enemy_struck.emit(_enemy, "runner" if blast == "overdrive" else "arc", 16.0)
				_juice.flush()
				_check("%s blast stops and shakes" % blast, _sent().size() > blast_base and _game.camera._shake > 0.0,
					"a %s hit published under a gun kind sends %d stops and shakes the camera %.2f" % [blast, _sent().size() - blast_base, _game.camera._shake])
			_juice.reset_stops()
			_game.camera._shake = 0.0
			var other_base := _sent().size()
			_game.ctx.spawner.last_impact = {"key": "overdrive", "enemy": _enemy.get_instance_id() + 1}
			_game.events.enemy_struck.emit(_enemy, "runner", 16.0)
			_juice.flush()
			_check("another enemy's record is ignored", _sent().size() == other_base and _game.camera._shake == 0.0, "an impact record for a different enemy leaves a runner bolt with no stop and no shake")
			_game.ctx.spawner.last_impact = {}
			_game.camera._shake = 0.0
			_juice.reset_stops()
			var rams_before := _sent().size()
			_game.events.enemy_struck.emit(_enemy, "ram", 20.0)
			_juice.flush()
			_check("rams stop and shake", _sent().size() > rams_before and _game.camera._shake > 0.0,
				"a ram sends a stop and shakes the camera %.2f" % _game.camera._shake)
			_juice.reset_stops()
			var mixed_base := _sent().size()
			for i in 30:
				_game.events.enemy_struck.emit(_enemy, "sticky" if i % 2 == 0 else "ram", 40.0)
				_juice.flush()
			var mixed := 0.0
			for entry in _sent().slice(mixed_base):
				mixed += entry[1] * 1000.0
			_check("mixed burst keeps the budget", mixed <= EventKinds.STOP_BUDGET_MS + 0.5, "30 bomb and ram hits send %.0f ms of stop (budget %.0f)" % [mixed, EventKinds.STOP_BUDGET_MS])
			_game.camera._shake = 0.0
			_juice.hook_log.clear()
			_juice.squash(0.0, Vector3.FORWARD)
			_game.events.player_blow.emit({"amount": 10.0, "lost": 10.0, "hull": 10.0, "armoured": 0.0, "source": "chaser", "from": Vector3.INF, "side": Vector3.INF, "by": null, "marked": false})
			_check("damage taken does not shake", _logged("hit_scrape", "player_hit") and absf(_juice.squash_amount()) > 0.0 and _game.camera._shake == 0.0,
				"a hit taken squashes the shell by %.2f and leaves the camera shake at %.2f" % [_juice.squash_amount(), _game.camera._shake])
			_next(200)
		5:
			var within := true
			var values: Array = []
			for entry in _sent():
				within = within and entry[1] > 0.0 and entry[1] <= Game.HIT_STOP_MAX
				values.append(entry[1])
			_check("stop length", within, "every sent stop is under the spine's %.0f ms cap: %s" % [Game.HIT_STOP_MAX * 1000.0, values])
			var lifted: bool = not _game.is_hit_stopped() and _enemy.is_physics_processing()
			_check("real freeze",
				_stop["steps"] > 0 and _stop["steps"] <= _steps_for(STOP_CAP_S) and _stop["ms"] < HANG_MS
					and _enemy_freeze["steps"] > 0 and _enemy_freeze["steps"] <= _steps_for(Game.HIT_STOP_MAX) and _enemy_freeze["ms"] < HANG_MS
					and lifted and is_equal_approx(_min_time_scale, 1.0) and is_equal_approx(Engine.time_scale, 1.0),
				"longest localized stop %d steps (at most %d) in %.0f ms, enemy freeze %d steps (at most %d) in %.0f ms, lifted %s, time scale %.2f" % [
					_stop["steps"], _steps_for(STOP_CAP_S), _stop["ms"], _enemy_freeze["steps"], _steps_for(Game.HIT_STOP_MAX), _enemy_freeze["ms"], lifted, _min_time_scale])
			print("presentation_juice_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
			_game.free()
			quit(0 if _failures == 0 else 1)
			return true
	return false


func _next(wait_ms: int) -> void:
	_step += 1
	_wait_until = Time.get_ticks_msec() + wait_ms
	_wait_step = Engine.get_physics_frames() + ceili(wait_ms * 0.001 * Engine.physics_ticks_per_second)


func _logged(hook: String, fact: String) -> bool:
	for entry in _juice.hook_log:
		if entry[0] == hook and entry[1] == fact:
			return true
	return false


func _sent() -> Array:
	return _juice.hit_stop_log.filter(func(entry: Array): return entry[1] > 0.0)


func _sent_for(fact: String) -> Array:
	return _sent().filter(func(entry: Array): return entry[2] == fact).map(func(entry: Array): return entry[1])


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])
