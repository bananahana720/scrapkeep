# smoke: fixed-fps=90
# PLANT --plant=mark -> [the wind-up is seen, not heard]
extends SceneTree

# Rule: a lobber that loads is seen, not heard. Its shell warns once, from the throw to the landing. A wind-up that is
# broken off was never heard. The cluster shot marks the ground it hits, and that mark says "leave".
# A sound that belongs to a wind-up (attack_warning) ends with it, and is one voice for two that load together.
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

const DRAW := "lob_draw"
const RING := "leave_spot"
const MARK := "threat_tick"
const FAR := 74.0
const LET_GO_FRAMES := 5
const MOST_FRAMES := 700

var _t := T.new("lobber_draw_test")
var _game
var _audio
var _here := Vector3.ZERO
var _plant := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant="):
			_plant = arg.trim_prefix("--plant=")
	_run.call_deferred()


func _run() -> void:
	await _boot()
	_lengths()
	await _one_shot("at 40 m", 40.0)
	await _one_shot("at the edge of its range", FAR)
	await _cluster()
	await _broken("knocked down", func(lobber): lobber.knockdown(1.0))
	await _broken("told to stop", func(lobber): lobber.break_attack())
	await _late()
	await _run_out()
	await _one_voice_for_two()
	quit(_t.verdict())


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 17
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_audio = _game.presentation.audio
	_audio.bake_now()
	_audio.allow_spatial_without_live_output = true
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	_here = _game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	await _frames(3)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _lengths() -> void:
	_t.near("the draw is as long as the wind-up", _seconds(DRAW), Lobber.TELEGRAPH, 0.01)
	var heard := _thirds(DRAW)
	_t.check("the draw only grows", heard[0] < heard[1] and heard[1] < heard[2], "strength of its thirds %s" % [heard])


func _seconds(sound: String) -> float:
	var wav: AudioStreamWAV = SfxBank.stream(sound)
	return wav.get_length()


func _thirds(sound: String) -> Array:
	var samples := SfxBank.samples(sound)
	var third := samples.size() / 3
	var out := []
	for part in 3:
		var sum := 0.0
		for i in range(part * third, (part + 1) * third):
			sum += samples[i] * samples[i]
		out.append(snappedf(sqrt(sum / third), 0.001))
	return out


# A lobber this far off the resting ball, with its next attack open to it, and the list of its phases.
func _lobber(gap: float) -> Array:
	for group in ["enemy", "enemy_shot", "telegraph", "threat"]:
		for node in get_nodes_in_group(group):
			if is_instance_valid(node):
				node.free()
	for meta in [AttackBudget.LAST_META, AttackBudget.VOLLEY_META]:
		if root.has_meta(meta):
			root.remove_meta(meta)
	_game.player.body().freeze = false
	_game.player.reset_to(_here)
	await physics_frame
	_game.player.body().freeze = true
	var lobber = _game.combat.spawn_enemy("lobber", _game.ctx.terrain.drop_point(_here.x + gap, _here.z, 1.5))
	await _frames(20)
	_audio.cue_log.clear()
	var phases := []
	lobber.attack_phase.connect(func(facts: Dictionary) -> void: phases.append(facts["phase"]))
	return [lobber, phases]


func _starts() -> Array:
	return _audio.cue_log.filter(func(cue): return cue[2] == "now" and cue[1] in [DRAW, RING, MARK]).map(func(cue): return cue[1])


func _voices(sound: String) -> Array:
	return _audio.spatial_slots().filter(func(slot): return slot["playing"] and slot["sound"] == sound)


func _until(phases: Array, phase: String) -> bool:
	for i in MOST_FRAMES:
		if phase in phases:
			return true
		await physics_frame
	return false


# The mark the lobber puts up while it loads.
func _loading_mark() -> Node:
	for node in get_nodes_in_group("threat"):
		if node.get("thrower_kind") == "lobber":
			return node
	return null


func _one_shot(where: String, gap: float) -> void:
	var made: Array = await _lobber(gap)
	_t.check("%s it loads" % where, await _until(made[1], "windup"))
	await _frames(3)
	var mark := _loading_mark()
	_t.check("%s its mark is up, and its row keeps it silent" % where, mark != null and not WindupRows.mark_heard("lobber") and WindupRows.mark_heard("chaser"))
	if _plant == "mark" and mark != null:
		mark.set("thrower_kind", "")
		_audio.warn_threat_now(mark)
	await _frames(20)
	_t.eq("%s the wind-up is seen, not heard" % where, _starts(), [])
	_t.check("%s it throws" % where, await _until(made[1], "strike"))
	await _frames(LET_GO_FRAMES)
	_t.eq("%s the throw is one warning" % where, _starts(), [RING])
	var counting: Array = _audio.warning_voices().filter(func(voice): return voice["sound"] == RING)
	var shells := get_nodes_in_group("enemy_shot")
	_t.eq("%s one shell, one voice" % where, [shells.size(), counting.size()], [1, 1])
	if shells.size() != 1 or counting.size() != 1:
		return
	var says := float(counting[0]["lands"])
	var landed := [-1.0]
	shells[0].exploded.connect(func(_at, _radius, _hit) -> void: landed[0] = _audio.clock)
	for i in MOST_FRAMES:
		if landed[0] >= 0.0:
			break
		await physics_frame
	_t.near("%s it ends at the landing" % where, says, landed[0], 0.05)
	_t.eq("%s and nothing more was said for this throw" % where, _starts(), [RING])


func _cluster() -> void:
	var made: Array = await _lobber(7.0)
	_t.check("near by it loads a cluster", await _until(made[1], "windup"))
	await _frames(20)
	_t.eq("the cluster is its mark's warning alone", _starts(), [MARK])
	_t.check("the cluster is thrown", await _until(made[1], "strike") and made[0].cluster_shots == 1)


func _broken(how: String, act: Callable) -> void:
	var made: Array = await _lobber(40.0)
	await _until(made[1], "windup")
	await _frames(30)
	act.call(made[0])
	await _frames(LET_GO_FRAMES)
	_t.check("%s: the wind-up is off" % how, "cancelled" in made[1], str(made[1]))
	_t.eq("%s: nothing was heard of it" % how, _starts(), [])


# After a knock-down the wind-up goes on where its clock stands, so little of it may be left.
func _late() -> void:
	await _lobber(FAR)
	var ball: Vector3 = _game.player.shown_position()
	var late: Dictionary = _audio.attack_warning(DRAW, ball + Vector3(30.0, 0.0, 0.0), 0.3, null, 1.0, 0.0, true)
	var voices := _voices(DRAW)
	_t.eq("a late wind-up draws too", voices.size(), 1)
	if voices.size() == 1:
		# The player starts in the frame after the call.
		await _frames(3)
		_t.check("and only its last part, so it still peaks at the throw", voices[0]["player"].get_playback_position() >= _seconds(DRAW) - 0.31,
			"at %.2f s of %.2f" % [voices[0]["player"].get_playback_position(), _seconds(DRAW)])
	_audio.end_attack_warning(late)


# The queue forgets an attack once its time is over. Its sound still stops when the attack says it has ended.
func _run_out() -> void:
	await _lobber(FAR)
	var ball: Vector3 = _game.player.shown_position()
	var over: Dictionary = _audio.attack_warning(DRAW, ball + Vector3(30.0, 0.0, 0.0), 0.2)
	await _frames(ceili(0.3 * Engine.physics_ticks_per_second))
	_t.eq("a draw whose time is over may still sound", _voices(DRAW).size(), 1)
	_audio.end_attack_warning(over)
	_t.eq("and stops when the throw is told", _voices(DRAW).size(), 0)


func _one_voice_for_two() -> void:
	await _lobber(FAR)
	var ball: Vector3 = _game.player.shown_position()
	var first: Dictionary = _audio.attack_warning(DRAW, ball + Vector3(30.0, 0.0, 0.0), 1.3)
	var second: Dictionary = _audio.attack_warning(DRAW, ball + Vector3(32.0, 0.0, 4.0), 1.3)
	_t.eq("two that load together on one side are one voice", _voices(DRAW).size(), 1)
	_audio.end_attack_warning(first)
	_t.eq("it goes on while one of them still loads", _voices(DRAW).size(), 1)
	_audio.end_attack_warning(second)
	_t.eq("and stops with the last", _voices(DRAW).size(), 0)
