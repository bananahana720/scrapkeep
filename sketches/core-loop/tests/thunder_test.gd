extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const Thunder := preload("res://src/core/thunder.gd")
const TornTools := preload("res://src/build/torn_tools.gd")
const ChainTune := preload("res://src/presentation/chain_tune.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# The ball owns the thunder (src/core/thunder.gd):
#   a  switched off a shot and a gun's kill move camera and pad as before
#   b  switched on, neither does, whatever it hits or wrecks; the shot itself ticks lightly on the pad
#   c  the ball's own hits always do: a wreck more than a knock, and never more than with the switch off
#   d  four wrecks of the ball close together break a crowd, once; three do not, and four of a gun do not
#   i  a charge grows with each machine it wrecks, also with one that was swung or thrown, and a gun's wrecks never do
#   e  each hit of a chain plays the next note of the tune, a pack hit at once is one hit, and a pause starts it again
#   j  the ball holds the melody while its tune or the band's answer runs, and lets go after
#   f  a blow the player takes and a near miss feel the same either way
#   h  a warning or the switch takes back the band's answer
#   g  the quiet after a crowd never reaches a warning, and the crowd's hush ends

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")

const FAR := Vector3(0.0, 0.0, 9.0)

var t := T.new("thunder_test")
var _game
var _juice
var _audio
var _struck := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	t.check("a on at the start", Thunder.on)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# The tools torn off the last wrecks would strike the next machine as well.
	TornTools.on = false
	for i in 40:
		await physics_frame
	_juice = _game.presentation.juice
	_audio = _game.presentation.audio
	_audio.sound_ready = true
	# Every clock of the game counts ticks, also the one of the sounds' room.
	SimClock.movie_input = true
	# The ball stays where it is: it must hit nothing that this test did not ask for.
	_game.player.process_mode = Node.PROCESS_MODE_DISABLED
	_game.events.enemy_struck.connect(func(enemy, kind, _force): _struck.append([enemy.get("kind"), kind, enemy.global_position, _game.player.ball_position()]))
	await _cases()
	Thunder.reset_for_tests()
	SimClock.reset_for_tests()
	_game.free()
	quit(t.verdict())


func _cases() -> void:
	await _guns()
	await _steps()
	await _weak_point()
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _crowds(hz)
		await _charge(hz)
		await _later(hz)
		_chain(hz)
		_answer(hz)
		_melody(hz)
	Engine.physics_ticks_per_second = 90
	await _danger()
	await _quiet()
	_hush()


func _quiet(seconds := 0.7) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame
	_struck.clear()
	_juice.hook_log.clear()
	_juice.rumble_log.clear()
	_juice.multi_log.clear()


# Far apart, held still: a wreck that flies must not take the next one with it.
func _machine(hp: float, place: int) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _game.player.ball_position() + (FAR * 3.0).rotated(Vector3.UP, place * TAU / 8.0) + Vector3.UP * 12.0)
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	enemy.hp = hp
	return enemy


# What camera and pad did for these hits: [the camera's facts, the pad's facts with their strength].
func _felt(kind: String, count: int, hp: float, apart_s := 0.0) -> Array:
	await _quiet()
	var pack := range(count).map(func(i): return _machine(hp, i))
	for enemy in pack:
		_game.ctx.spawner.strike(enemy, kind, 24.0)
		for i in roundi(apart_s * Engine.physics_ticks_per_second):
			await physics_frame
	await process_frame
	await process_frame
	var dead := pack.filter(func(enemy): return not is_instance_valid(enemy) or enemy.is_dead()).size()
	if _struck.size() != count:
		print(_struck)
	t.eq("only the %d %s hits land" % [count, kind], _struck.map(func(row): return row[1]), range(count).map(func(_i): return kind))
	t.eq("%d of %d %s hits wreck" % [count if hp < 2.0 else 0, count, kind], dead, count if hp < 2.0 else 0)
	var out := _moved()
	for enemy in pack:
		if is_instance_valid(enemy):
			enemy.queue_free()
	return out


# A held machine is no move of the camera.
func _moved() -> Array:
	return [_juice.hook_log.filter(func(row): return row[0] != "hit_stop"), _juice.rumble_log.duplicate()]


func _strength(felt: Array, fact: String) -> float:
	var rows: Array = felt[1].filter(func(row): return row[0] == fact)
	return 0.0 if rows.is_empty() else float(rows[0][2])


func _times(felt: Array, fact: String) -> int:
	return felt[1].filter(func(row): return row[0] == fact).size()


func _shoot() -> Array:
	await _quiet()
	var from: Vector3 = _game.player.shown_position()
	_game.ctx.events.shot_fired.emit("arc_gun", from, from + FAR)
	return _moved()


func _guns() -> void:
	Thunder.on = false
	var shot: Array = await _shoot()
	t.check("a a shot kicks and rumbles", ["kick", "shot_fired"] in shot[0] and _times(shot, "shot_fired") == 1, "%s" % [shot])
	var kill: Array = await _felt("turret", 2, 1.0)
	t.check("a so do two kills of a gun", not kill[0].is_empty() and not kill[1].is_empty(), "%s" % [kill])
	Thunder.on = true
	shot = await _shoot()
	t.check("b a shot moves no camera and only ticks on the pad", shot[0].is_empty() and _strength(shot, "shot_fired") < 0.12 and shot[1].size() == 1, "%s" % [shot])
	for kind in ["arc", "turret", "sticky", "rocket"]:
		t.eq("b nor does a hit of %s" % kind, await _felt(kind, 1, 900.0), [[], []])
		t.eq("b nor do five kills of %s" % kind, await _felt(kind, 5, 1.0), [[], []])


	await _quiet()
	_game.ctx.events.sticky_detonated.emit(_game.player.shown_position() + Vector3.RIGHT * 3.0, false)
	await process_frame
	await process_frame
	t.eq("b nor does a charge beside the ball", _moved(), [[], []])
	await _breaks()


# What `how` does to a piece of the park: [camera, pad], after making sure the piece broke.
func _broken(what: String, how: Callable) -> Array:
	await _quiet()
	var at: Vector3 = _game.player.shown_position() + FAR
	var pieces := Destructibles.new()
	pieces.build({"destructible_rows": [
		{"id": "camp", "tier": 3, "at": at, "size": Vector3(2.0, 3.0, 2.0), "hp": 1.0, "sets_off": ["next"]},
		{"id": "next", "tier": 3, "at": at + FAR, "size": Vector3(2.0, 3.0, 2.0), "hp": 1.0},
	]}, {"root": _game, "weight": _juice.on_piece_shattered})
	pieces.finish_build()
	how.call(pieces, at)
	t.eq("%s breaks the piece" % what, pieces.intact_count(), 0)
	await process_frame
	await process_frame
	pieces.teardown()
	pieces.free()
	return _moved()


func _breaks() -> void:
	var bolt := func(pieces, at): pieces.on_damage(at, 1.0, 9999.0, "damage")
	var slam := func(pieces, at): pieces.on_blast(at, 3.0, "slam", 5, 5)
	Thunder.on = false
	t.check("a a piece shot down moves camera and pad", not (await _broken("a bolt", bolt))[1].is_empty())
	Thunder.on = true
	t.eq("b a piece shot down moves nothing, nor what it sets off", await _broken("a bolt", bolt), [[], []])
	for id in Weapons.ALL + ["cannon_rail", "sticky", "scrap_rocket", "quake_knock", "second_bell"]:
		t.eq("b nor one broken by %s" % id, await _broken(id, func(pieces, at): pieces.on_blast(at, 3.0, id, 5, 5)), [[], []])
	t.check("b one the ball breaks does", not (await _broken("a slam", slam))[1].is_empty())
	t.check("b also while a charge goes off far away", not (await _broken("a slam", func(pieces, at):
		_game.ctx.events.sticky_detonated.emit(at + Vector3.RIGHT * 50.0, false)
		slam.call(pieces, at)))[1].is_empty())


func _steps() -> void:
	for kind in Thunder.BALL:
		Thunder.on = false
		var before := _strength(await _felt(kind, 1, 1.0), "ram")
		Thunder.on = true
		var knock: Array = await _felt(kind, 1, 900.0)
		var wreck: Array = await _felt(kind, 1, 1.0)
		var soft := _strength(knock, "ram")
		var hard := _strength(wreck, "ram")
		t.check("c a %s knocks, then wrecks" % kind, soft > 0.05 and hard > soft * 1.3 and hard <= before * 1.05, "%.2f %.2f, off %.2f" % [soft, hard, before])
		t.check("c a %s that only knocks still moves the camera" % kind, ["kick", "enemy_struck"] in knock[0], "%s" % [knock[0]])


# A boss's weak point tells of itself right after the blow that found it: only the ball's own moves the camera.
func _weak_point() -> void:
	for kind: String in ["ram", "turret"]:
		await _quiet()
		var target := _machine(900.0, 0)
		_game.ctx.events.enemy_struck.emit(target, kind, 24.0)
		_game.ctx.events.boss_weak_point_hit.emit("hatch_0")
		await process_frame
		var moved := _moved()
		t.eq("c a %s on a weak point %s" % [kind, "zooms in" if kind == "ram" else "moves nothing"], _times(moved, "boss_weak_point_hit"), 1 if kind == "ram" else 0)
		if kind == "turret":
			t.eq("c nor its blow", moved, [[], []])
		target.queue_free()


func _charge(hz: int) -> void:
	var kicks: Array = []
	for count in [1, 2, 3]:
		var felt: Array = await _felt("ram", count, 1.0, 0.1)
		kicks.append(_juice.thump_kick)
		t.eq("i %d: a charge that wrecks %d leans in %d times" % [hz, count, count - 1], _grew(felt), count - 1)
	t.check("i %d: each wreck kicks harder than the last" % hz, kicks[0] * 1.2 < kicks[1] and kicks[1] * 1.1 < kicks[2] and kicks[2] < kicks[0] * 2.0, "%s" % [kicks])
	t.check("i %d: the first of them already kicks as hard as one ever did" % hz, float(kicks[0]) >= 0.7, "%.3f m" % float(kicks[0]))
	t.eq("i %d: two too far apart are two charges" % hz, _grew(await _felt("ram", 2, 1.0, 0.7)), 0)
	t.eq("i %d: a swung machine's wreck is the ball's" % hz, _grew(await _felt("flail", 1, 1.0)), 1)
	t.eq("i %d: a turret's wrecks are not" % hz, _grew(await _felt("turret", 2, 1.0)), 0)
	await _quiet(1.2)
	t.eq("i %d: one machine thrown at another by something else is not" % hz, _grew(await _felt("pin", 2, 1.0)), 0)
	await _felt("ram", 1, 900.0)
	t.eq("i %d: one the ball threw is" % hz, _grew(await _felt("pin", 1, 1.0)), 1)
	Thunder.on = false
	t.eq("i %d: off, no charge grows" % hz, _grew(await _felt("ram", 3, 1.0, 0.1)), 0)
	Thunder.on = true


func _grew(felt: Array) -> int:
	return felt[0].filter(func(row): return row[1] == "charge_grows").size()


# Machines the ball struck and that die without another strike are the ball's. Others are not, whatever the ball did last.
func _later(hz: int) -> void:
	for ours in [true, false]:
		await _quiet()
		var pack := range(5).map(func(i): return _machine(900.0, i))
		for enemy in pack.slice(0, 4 if ours else 1):
			_game.ctx.spawner.strike(enemy, "ram", 1.0)
		await _quiet(0.3)
		if ours:
			_game.ctx.spawner.strike(pack[4], "turret", 1.0)
		for enemy in pack.slice(0, 4) if ours else pack.slice(1):
			enemy.take_damage(99999.0)
		await process_frame
		await process_frame
		t.eq("d %d: four that die later count %s" % [hz, "if the ball struck them" if ours else "not if it did not"], _times(_moved(), "crowd_broken"), 1 if ours else 0)
		for enemy in pack:
			if is_instance_valid(enemy):
				enemy.queue_free()


# The band's answer comes after a long chain, and a warning, the switch or a new try takes it back.
func _answer(hz: int) -> void:
	_audio.engine.mode = MusicEngine.PLAY
	for how in ["nothing", "a warning", "the switch"]:
		_audio.clock += 10.0
		_links(hz, [0.0, 0.5, 0.5, 0.5])
		_audio.clock += Thunder.CHAIN_S + 0.1
		_audio.tend_ball_chain()
		t.check("e %d: the band has an answer" % hz, _audio.answer_due() > 0)
		if how == "a warning":
			_audio.clear_sound_gap()
			_audio.play("enemy_struck", 0.0, 1.0, "SFX", "threat_whistle", 3)
		elif how == "the switch":
			Thunder.on = false
			_audio.tend_ball_chain()
			Thunder.on = true
		t.eq("h %d: %s calls it off" % [hz, how], _audio.answer_due() == 0, how != "nothing")


# One melody at a time: whether the ball's tune holds it.
func _melody(hz: int) -> void:
	_audio.engine.mode = MusicEngine.PLAY
	_audio.clock += 10.0
	_audio.tend_ball_chain()
	_audio.engine.clock += 60 * Harmony.RATE
	t.check("j %d: at first nobody holds the melody" % hz, not _audio.ball_sings())
	_links(hz, [0.0, 0.5, 0.5, 0.5])
	t.check("j %d: the ball does while its tune runs" % hz, _audio.ball_sings())
	_audio.clock += Thunder.CHAIN_S + 0.1
	_audio.tend_ball_chain()
	t.check("j %d: and while the band answers it" % hz, _audio.answer_due() > 0 and _audio.ball_sings())
	_audio.engine.clock += 60 * Harmony.RATE
	t.check("j %d: and lets go when the answer is over" % hz, not _audio.ball_sings())


func _crowds(hz: int) -> void:
	Thunder.on = true
	t.eq("d %d: three are no crowd" % hz, _times(await _felt("ram", 3, 1.0, 0.1), "crowd_broken"), 0)
	t.eq("d %d: four are, over 0.4 s" % hz, _times(await _felt("ram", 4, 1.0, 0.13), "crowd_broken"), 1)
	t.eq("d %d: seven at once are one crowd" % hz, _times(await _felt("ram", 7, 1.0), "crowd_broken"), 1)
	t.eq("d %d: four too far apart are none" % hz, _times(await _felt("ram", 4, 1.0, 0.35), "crowd_broken"), 0)
	t.eq("d %d: four of a turret are none" % hz, _times(await _felt("turret", 4, 1.0), "crowd_broken"), 0)
	Thunder.on = false
	t.eq("d %d: off, there is no such step" % hz, _times(await _felt("ram", 4, 1.0), "crowd_broken"), 0)
	Thunder.on = true


# The links that hits this far apart make, each after a clock that moves in steps of the game.
func _links(hz: int, gaps: Array) -> Array:
	var out := []
	var target := _machine(900.0, 0)
	_audio.ball_chain = 0
	_audio.clock += 10.0
	for gap in gaps:
		for i in roundi(gap * hz):
			_audio.clock += 1.0 / hz
		_audio.cue_log.clear()
		_audio.clear_sound_gap()
		_game.ctx.events.enemy_struck.emit(target, "ram", 24.0)
		out.append(_audio.cue_log.filter(func(row): return String(row[1]).contains(ChainTune.SOLO)).map(func(row): return row[1]))
	target.queue_free()
	return out


func _chain(hz: int) -> void:
	var tune: String = Harmony.CLASS_MOTIFS[0]
	var want := [[]]
	for links in range(2, 6):
		want.append([SfxBank.grid_note_id(ChainTune.SOLO, ChainTune.note(tune, links))])
	t.eq("e %d: five hits play the tune" % hz, _links(hz, [0.0, 0.5, 0.5, 1.0, 2.0]), want)
	t.eq("e %d: a pack hit at once is one hit" % hz, _links(hz, [0.0, 0.034, 0.034]), [[], [], []])
	t.eq("e %d: a pause starts it again" % hz, _links(hz, [0.0, 0.5, 3.0, 0.5]), [[], want[1], [], want[1]])
	Thunder.on = false
	t.eq("e %d: off, there is no tune" % hz, _links(hz, [0.0, 0.5, 0.5]), [[], [], []])
	Thunder.on = true


func _blow() -> Dictionary:
	var from: Vector3 = _game.player.shown_position() + Vector3.BACK * 4.0
	return {"amount": 20.0, "lost": 20.0, "hull": 20.0, "armoured": 0.0, "source": "cutter", "from": from, "side": from, "attack": "",
		"by": null, "marked": true, "shove": Vector3.ZERO, "frame": 0}


func _danger() -> void:
	var seen := []
	for on in [false, true]:
		Thunder.on = on
		await _quiet()
		_game.ctx.events.player_blow.emit(_blow())
		var hurt := _moved()
		await _quiet()
		_game.ctx.events.near_miss.emit("ram", _game.player.shown_position())
		var near := _moved()
		# The ball's heat answers a near miss too, and how much depends on the ones before.
		seen.append([hurt, near[0], near[1].filter(func(row): return row[0] == "near_miss")])
	t.check("f a blow and a near miss are felt", not seen[0][0][1].is_empty() and not seen[0][2].is_empty(), "%s" % [seen[0]])
	t.eq("f and the same either way", seen[1], seen[0])


func _hush() -> void:
	var row: Dictionary = MixRows.MAKE_ROOM[Thunder.HUSH]
	var warnings: Array = row["only"].filter(func(id): return id in MixRows.MAKE_ROOM or id in ["clank", "ball_blow"] or id in SfxBank.DANGER_SOUNDS)
	t.eq("g no warning steps back for a crowd", warnings, [])
	t.check("g it is over in a second", float(row["hold_s"]) < 1.0)
	_audio.cue_log.clear()
	_audio.crowd_broken()
	t.check("g the crowd makes its room", _audio.cue_log.any(func(cue): return cue[1] == Thunder.HUSH and cue[2] == "room"), "%s" % [_audio.cue_log])
