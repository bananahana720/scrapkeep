extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const Thunder := preload("res://src/core/thunder.gd")
const ChainTune := preload("res://src/presentation/chain_tune.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# The ball owns the thunder (src/core/thunder.gd):
#   a  switched off, which it is at the start, a shot and a gun's kill move camera and pad as before
#   b  switched on, neither does, whatever it hits or wrecks
#   c  the ball's own hits always do: a wreck more than a knock, and never more than with the switch off
#   d  four wrecks of the ball close together break a crowd, once; three do not, and four of a gun do not
#   e  each hit of a chain plays the next note of the tune, a pack hit at once is one hit, and a pause starts it again
#   f  a blow the player takes and a near miss feel the same either way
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
	t.check("a off at the start", not Thunder.on)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 40:
		await physics_frame
	_juice = _game.presentation.juice
	_audio = _game.presentation.audio
	_audio.sound_ready = true
	# Every clock of the game counts ticks, also the one of the sounds' room.
	SimClock.movie_input = true
	_game.events.enemy_struck.connect(func(enemy, kind, _force): _struck.append([enemy.get("kind"), kind, enemy.global_position, _game.player.ball_position()]))
	await _guns()
	await _steps()
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _crowds(hz)
		_chain(hz)
	Engine.physics_ticks_per_second = 90
	await _danger()
	await _quiet()
	_hush()
	Thunder.reset_for_tests()
	SimClock.reset_for_tests()
	_game.free()
	quit(t.verdict())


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
	t.eq("b a shot moves nothing", await _shoot(), [[], []])
	for kind in ["arc", "turret", "sticky", "rocket"]:
		t.eq("b nor does a hit of %s" % kind, await _felt(kind, 1, 900.0), [[], []])
		t.eq("b nor do five kills of %s" % kind, await _felt(kind, 5, 1.0), [[], []])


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
		seen.append([hurt] + _moved())
	t.check("f a blow and a near miss are felt", not seen[0][0][1].is_empty() and not seen[0][2].is_empty(), "%s" % [seen[0]])
	t.eq("f and the same either way", seen[1], seen[0])


func _hush() -> void:
	var row: Dictionary = MixRows.MAKE_ROOM[Thunder.HUSH]
	var warnings: Array = row["only"].filter(func(id): return id in MixRows.MAKE_ROOM or MixRows.BALL_STRIKES.has(id))
	t.eq("g no warning steps back for a crowd", warnings, [])
	t.check("g it is over in a second", float(row["hold_s"]) < 1.0)
	_audio.cue_log.clear()
	_audio.crowd_broken()
	t.check("g the crowd makes its room", _audio.cue_log.any(func(cue): return cue[1] == Thunder.HUSH and cue[2] == "room"), "%s" % [_audio.cue_log])
