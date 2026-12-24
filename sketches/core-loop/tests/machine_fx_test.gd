# smoke: solo
extends SceneTree

# Machine effects (presentation/machine_fx.gd): what enemies and bosses throw off. Headless,
# particles do not simulate (fx_library_test), so this pins what fires, when and in what
# class: arrival, wind-up and release, hits, deaths, the four specials' moments and sounds,
# a boss phase, the fall's timing, and the governor. No word is put up over a machine.
const T := preload("res://tests/support/t.gd")
const Flight := preload("res://src/presentation/pickup_flight.gd")
const Motion := preload("res://src/presentation/enemy_motion.gd")
const MachineFx := preload("res://src/presentation/machine_fx.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Density := preload("res://src/presentation/density.gd")

const WORD_REACH := 8.0

var t := T.new("machine_fx_test")


class FakeSpecial extends Node3D:
	signal attack_phase(facts: Dictionary)
	signal special_tell(moment: String)
	signal died(at: Vector3, scrap_value: int)
	var kind := "foreman"
	var faction := "fleet"
	var half_height := 1.2
	func cable_ends() -> Array:
		return [global_position, global_position + Vector3(6, 3, 0)]


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _moments(fx, name: String) -> Array:
	return fx.moments.filter(func(m: Array): return m[1] == name)


# The words standing within reach of a machine: every label in the game that is drawn and has letters.
func _words_over(at: Vector3) -> Array:
	var found: Array = []
	for label: Label3D in root.find_children("*", "Label3D", true, false):
		var off := label.global_position - at
		if label.is_visible_in_tree() and label.modulate.a > 0.0 and label.text.to_lower() != label.text.to_upper() \
				and Vector2(off.x, off.z).length() < WORD_REACH:
			found.append(label.text)
	return found


func _cues(audio) -> Array:
	return audio.cue_log.map(func(cue: Array): return cue[0])


func _run() -> void:
	var game = preload("res://src/game.gd").new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.flow.press_start()
	game.flow.choose_class(0)
	var waited := 0
	while not game.flow.in_stage() and waited < 120:
		waited += 1
		await physics_frame
	var fx = game.find_children("MachineFx", "", true, false)
	t.check("presentation builds one MachineFx", fx.size() == 1)
	fx = fx[0]
	Density.live().force(0.0)

	t.check("machine pools sum to the pinned ceiling", FxLibrary.ceiling("machine") == FxLibrary.MACHINE_CEILING, str(FxLibrary.ceiling("machine")))
	t.check("vfx ceiling unchanged by machine specs", FxLibrary.ceiling() == FxLibrary.ceiling("vfx") and FxLibrary.ceiling() <= FxLibrary.CEILING)
	t.check("every moment names machine specs", MachineFx.MOMENTS.values().all(func(f: Dictionary):
		return f.values().all(func(m: Dictionary): return m.keys().all(func(id): return FxLibrary.spec(id).get("owner", "") == "machine"))))
	t.eq("a reactor is ancient", MachineFx.family_of("reactor"), "ancient")
	t.eq("a chaser is fleet", MachineFx.family_of_kind("chaser"), "fleet")

	# Arrival and death of an ordinary crew unit.
	var ball: Vector3 = game.player.ball_position()
	var chaser: Node3D = game.ctx.spawner.spawn_enemy("chaser", ball + Vector3(14, 1, 0))
	await _frames(2)
	t.check("a spawned chaser arrives in steam and brass", _moments(fx, "arrive").any(func(m: Array): return m[2] == "fleet"))

	# Wind-up: a follow that builds, then a release puff on the strike.
	chaser.attack_phase.emit({"phase": "windup", "progress": 0.0, "row": "", "at": chaser.global_position})
	t.check("a wind-up starts a steam jet on the body", fx._windups.has(chaser.get_instance_id()) and fx.alive_follows() >= 1)
	chaser.attack_phase.emit({"phase": "strike", "progress": 1.0, "row": "", "at": chaser.global_position})
	t.check("the strike lets go: jet stopped, release fired", not fx._windups.has(chaser.get_instance_id()) and _moments(fx, "release").size() == 1)

	# A heavy hit throws sparks and steam and is heard; a second one inside the gap is dropped.
	var audio = game.presentation.audio
	var sparks: int = fx.spawned.get("brass_spark", 0)
	var steam: int = fx.spawned.get("steam_puff", 0)
	audio.cue_log.clear()
	game.ctx.events.enemy_struck.emit(chaser, "ram", 50.0)
	t.check("a heavy hit throws sparks and steam", fx.spawned.get("brass_spark", 0) == sparks + 1
		and fx.spawned.get("steam_puff", 0) == steam + 1)
	t.check("a heavy hit is heard", _cues(audio).has("enemy_struck"), str(_cues(audio)))
	t.eq("no word stands over a machine that was hit", _words_over(chaser.global_position), [])
	sparks = fx.spawned.get("brass_spark", 0)
	game.ctx.events.enemy_struck.emit(chaser, "ram", 50.0)
	t.eq("a second hit on one body within the gap fires nothing", fx.spawned.get("brass_spark", 0), sparks)
	game.ctx.spawner.strike(chaser, "ram", 99999.0)
	await _frames(2)
	t.check("a dead crew unit sighs steam", _moments(fx, "death").size() >= 1)

	# A special: spawn, presence, a tell with its effects and sound, then the break.
	var foreman := FakeSpecial.new()
	game.ctx.root.add_child(foreman)
	foreman.global_position = ball + Vector3(-12, 0, 6)
	game.ctx.events.enemy_spawned.emit(foreman, "foreman")
	t.check("the Foreman's spawn moment fires", _moments(fx, "foreman_spawn").size() == 1)
	t.check("its presence follows the body", fx._follows.any(func(f: Dictionary): return f["node"] == foreman))
	t.eq("its tell plays foreman_tell", fx.special_moment("foreman", "tell", foreman), "foreman_tell")
	t.eq("audio and picture read one row", MachineFx.special_sound("foreman", "tell"), "foreman_tell")
	var rings: int = fx.spawned.get("phase_ring", 0)
	audio.cue_log.clear()
	foreman.special_tell.emit("tell")
	t.eq("the body's own tell signal fires the moment", _moments(fx, "foreman_tell").size(), 2)
	t.check("a tell throws its ring and is heard", fx.spawned.get("phase_ring", 0) == rings + 1
		and _cues(audio).has("special_tell"), str(_cues(audio)))
	t.eq("no word stands over a machine that tells", _words_over(foreman.global_position), [])
	sparks = fx.spawned.get("brass_spark", 0)
	audio.cue_log.clear()
	foreman.died.emit(foreman.global_position, 6)
	t.check("the Foreman breaks in sparks and is heard", _moments(fx, "foreman_break").size() == 1
		and fx.spawned.get("brass_spark", 0) > sparks and _cues(audio).has("special_break"), str(_cues(audio)))
	t.eq("no word stands over a machine that broke", _words_over(foreman.global_position), [])
	foreman.queue_free()
	await _frames(1)
	t.check("its presence stops with it", not fx._follows.any(func(f: Dictionary): return f["node"] == foreman))

	for name in MachineFx.SPECIALS:
		var row: Dictionary = MachineFx.SPECIALS[name]
		t.check("%s has a spawn, a tell, a break and their sounds" % name, row.has("spawn") and row.has("tell")
			and (row.has("break") or (row.has("break_split") and row.has("break_clean")))
			and ["tell", "presence", "spawn"].all(func(m: String): return MachineFx.special_sound(name, m) != ""))

	var splitter := FakeSpecial.new()
	splitter.kind = "splitter"
	game.ctx.root.add_child(splitter)
	game.ctx.events.enemy_spawned.emit(splitter, "splitter")
	splitter.set_meta("split", true)
	splitter.died.emit(splitter.global_position, 6)
	t.check("a rammed Splitter breaks the wrong way", _moments(fx, "splitter_break_split").size() == 1)
	splitter.queue_free()
	var linker := FakeSpecial.new()
	linker.kind = "linker"
	game.ctx.root.add_child(linker)
	fx.special_moment("linker", "tell", linker)
	t.check("the Linker's tell runs an arc down its cable", fx._cables.size() == 1)
	linker.queue_free()

	# The governor thins body effects but never a tell.
	Density.live().force(1.0)
	t.eq("at full density a crew hit's sparks are thinned", fx._thin(10, "P5"), int(round(10 * Density.live().band()["alpha"] / 0.9)))
	t.eq("a tell is never thinned", fx._thin(10, "P1"), 10)
	Density.live().force(0.0)

	# A boss phase, then the fall: blasts first, then the ring.
	var boss_at := ball + Vector3(0, 0, 20)
	var rings_before: int = fx.spawned.get("phase_ring", 0)
	fx.boss_phase("waking", boss_at)
	t.check("a boss phase fires its burst", fx.spawned.get("phase_ring", 0) == rings_before + 1)
	t.eq("no word stands over a boss that turns", _words_over(boss_at), [])
	rings_before = fx.spawned.get("phase_ring", 0)
	fx.boss_phase("brindle", boss_at)
	t.check("Brindle's phase fires its burst", fx.spawned.get("phase_ring", 0) == rings_before + 1)
	t.eq("no word stands over Brindle", _words_over(boss_at), [])
	var start: float = fx._clock
	var fall_at := ball + Vector3(0, 0, 30)
	fx.boss_fall("brindle", fall_at)
	t.eq("Brindle's fall queues its blasts and ring", fx._queue.size(), MachineFx.FALL_BLASTS + 1)
	fx._queue.clear()
	rings_before = fx.spawned.get("phase_ring", 0)
	fx.boss_fall("waking", fall_at)
	var blasts: Array = fx._queue.filter(func(item: Dictionary): return item.has("effects"))
	t.eq("the fall queues its blasts and ring", blasts.size(), MachineFx.FALL_BLASTS + 1)
	t.check("the ring comes after the last blast", is_equal_approx(float(blasts.back()["at"]) - start,
		MachineFx.FALL_GAP * MachineFx.FALL_BLASTS))
	var words: Array = []
	var waited_frames := 0
	while not fx._queue.is_empty() and waited_frames < 600:
		waited_frames += 1
		await process_frame
		words.append_array(_words_over(fall_at))
	t.check("the fall plays out to its ring", fx._queue.is_empty() and fx.spawned.get("phase_ring", 0) == rings_before + 1)
	t.eq("no word stands over a boss that falls", words, [])

	await _dazed_plumes(game, fx, ball)

	# Pools: twenty wind-ups at once never error; the extras just skip.
	var bodies: Array = []
	for i in 20:
		var body := FakeSpecial.new()
		body.kind = "chaser"
		game.ctx.root.add_child(body)
		bodies.append(body)
		fx.follow("steam_jet", body, 10, 1.0)
	t.check("follows never exceed the pool", fx.alive_follows() <= int(FxLibrary.spec("steam_jet")["pool"]) + 6)
	for body in bodies:
		body.queue_free()
	await _frames(2)
	fx.clear()
	t.eq("clear stops every follow", fx.alive_follows(), 0)

	game.queue_free()
	await _frames(2)
	quit(t.verdict())


# A real stunned machine: the plume starts with the stun, ends with it, and only the nearest few get one.
func _dazed_plumes(game, fx, ball: Vector3) -> void:
	var bodies: Array = []
	for i in 8:
		var body: Node3D = game.ctx.spawner.spawn_enemy("swatter", ball + Vector3(8.0 + 2.0 * i, 1.0, 10.0))
		body.set_physics_process(false)
		bodies.append(body)
	await _ticks(20)
	t.check("an awake machine has no plume", not fx.steaming(bodies[0]))
	bodies[0].stun_left = 5.0
	await _ticks(20)
	t.check("a stunned machine steams", fx.steaming(bodies[0]))
	t.check("its neighbour does not", not fx.steaming(bodies[1]))
	bodies[0].stun_left = 0.0
	await _ticks(20)
	t.check("the plume ends with the stun", not fx.steaming(bodies[0]))
	for body in bodies:
		body.stun_left = 5.0
	await _ticks(20)
	var steaming := bodies.filter(func(body: Node3D): return fx.steaming(body))
	var from: Vector3 = game.player.shown_position()
	var nearest := bodies.duplicate()
	nearest.sort_custom(func(a: Node3D, b: Node3D):
		return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	t.check("six plumes at once, over the nearest six", steaming.size() == 6
		and nearest.slice(0, 6).all(func(body: Node3D): return body in steaming), str(steaming.size()))
	for body in bodies:
		body.queue_free()
	await _frames(2)
