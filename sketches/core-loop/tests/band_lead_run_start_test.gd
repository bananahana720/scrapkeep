extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")

# W1-43: the recorded band keeps its lead line when a run starts. A fresh run has collected no
# scrap yet and must not read as low armour. A Warden's break leaves the
# music engine's release set to the next stage, and a death at low armour leaves the last
# armour reading in the engine's committed values; a new run's first stage must not read either.
# The Oggs are gitignored, so a cloud checkout plays the stub tone tree: this proves levels and
# timing, never how the lead sounds.

const STORE_DIR := "user://band_lead_run_start_test/"
const STORE := STORE_DIR + "run.json"

var t := T.new("band_lead_run_start_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _fresh_run()
	for how in ["a Stage 1 retry", "a second run on the same seed", "a Continue"]:
		await _starts_over(how)
	await _later_retry()
	await _cold_continue()
	await _run_start_after("break")
	await _run_start_after("low_armour")
	await _run_start_after("danger_floor")
	quit(t.verdict())


# A fresh run starts with no scrap, so its armour reads under the strip line. That run has not
# been hurt: the lead plays from the first bar, and the strip waits until the armour has been
# built past the line and lost again.
func _fresh_run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	var engine = audio.engine
	if not t.check("fresh: the recorded band plays the level", Rows.pack_on_disk(audio.ace_manifest) and audio.ace_playing()):
		game.queue_free()
		await process_frame
		return
	var ace: Ace = audio.ace
	t.check("fresh: the run starts with no scrap", game.run.armor_mode and game.run.mass < 30.0, "mass %.1f" % game.run.mass)
	var bar: int = engine.step_len * Harmony.STEPS_PER_BAR
	var phrase: int = bar * Harmony.PHRASE_BARS
	_pump(audio, bar)
	t.check("fresh: the lead plays from the first bar", ace.parameter_gain("other") >= Ace.LEAD_FLOOR - 0.001 and _lead(ace) > 0.0,
		"armour %s, lead gain %.2f, live lead target %.3f" % [ace.parameters.get("armour"), ace.parameter_gain("other"), _lead(ace)])
	_pump(audio, phrase * 2)
	t.check("fresh: the lead stays while the run collects nothing", ace.parameter_gain("other") >= Ace.LEAD_FLOOR - 0.001 and _lead(ace) > 0.0,
		"armour %s, lead gain %.2f, live lead target %.3f" % [ace.parameters.get("armour"), ace.parameter_gain("other"), _lead(ace)])
	game.run.mass = 100.0
	_pump(audio, phrase)
	game.run.mass = 10.0
	_pump(audio, phrase * 2)
	t.check("fresh: armour built and then lost strips the lead", ace.parameter_gain("other") == 0.0 and _lead(ace) == 0.0,
		"armour %s, lead gain %.2f, live lead target %.3f" % [ace.parameters.get("armour"), ace.parameter_gain("other"), _lead(ace)])
	game.queue_free()
	await process_frame


# Stage 1 retried and a second run on the same seed (same run id) go back to the scrap the run
# began with. They have nothing to lose yet, so the lead plays again until the armour is built and
# lost once more. A run continued from the title keeps what the player had, scrap and armour too:
# with its armour whole, the lead plays there as well.
func _starts_over(how: String) -> void:
	_clear_store()
	var game = _boot(how == "a Continue")
	if how == "a second run on the same seed":
		game.run.run_seed_override = 7
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	var phrase: int = audio.engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS
	game.run.mass = 100.0
	_pump(audio, phrase * 2)
	var first_run: String = game.run.run_id
	var began := true
	match how:
		"a Stage 1 retry":
			game.flow.retry_stage()
		"a second run on the same seed":
			game.flow.new_run()
		"a Continue":
			game.flow.show_title()
			began = game.flow.resume_run()
	game.player.set_frozen(true)
	audio.advance_music(0)
	_pump(audio, phrase * 2)
	var kept := how == "a Continue"
	var scrap_right: bool = game.run.mass == 100.0 if kept else game.run.mass < 30.0
	t.check("after %s: Stage 1 with the same id and %s" % [how, "all the scrap the player had" if kept else "the scrap it began with"], began and game.run.stage == 1 and scrap_right and game.run.run_id == first_run,
		"started %s, stage %d, mass %.1f, run %s then %s" % [began, game.run.stage, game.run.mass, first_run, game.run.run_id])
	var ace: Ace = audio.ace
	t.check("after %s: the lead plays again" % how, ace.parameter_gain("other") >= Ace.LEAD_FLOOR - 0.001 and _lead(ace) > 0.0,
		"armour %s, lead gain %.2f, live lead target %.3f" % [ace.parameters.get("armour"), ace.parameter_gain("other"), _lead(ace)])
	game.queue_free()
	await process_frame
	_clear_store()


# A run that built its armour and entered Stage 2 hurt has lost it; retrying Stage 2 puts it
# back at that hurt entrance, so the lead stays stripped.
func _later_retry() -> void:
	var game = _boot(false)
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	var phrase: int = audio.engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS
	game.run.mass = 100.0
	_pump(audio, phrase * 2)
	game.run.mass = 10.0
	game.flow.enter_stage(2, Vector3.ZERO, false)
	game.player.set_frozen(true)
	audio.advance_music(0)
	_pump(audio, phrase * 2)
	game.run.mass = 100.0
	_pump(audio, phrase)
	game.flow.retry_stage()
	game.player.set_frozen(true)
	audio.advance_music(0)
	_pump(audio, phrase * 2)
	var ace: Ace = audio.ace
	t.check("a hurt Stage 2 retried: the run is back at its hurt entrance", game.run.stage == 2 and game.run.mass < 30.0, "stage %d, mass %.1f" % [game.run.stage, game.run.mass])
	t.check("a hurt Stage 2 retried: the lead stays stripped", ace.parameter_gain("other") == 0.0 and _lead(ace) == 0.0,
		"armour %s, lead gain %.2f, live lead target %.3f" % [ace.parameters.get("armour"), ace.parameter_gain("other"), _lead(ace)])
	game.queue_free()
	await process_frame


# A save made at a hurt Stage 2 entrance and continued on a fresh boot cannot know the armour
# was built before, so it starts with the lead and strips it once the armour is built and lost.
func _cold_continue() -> void:
	_clear_store()
	var game = _boot(true)
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	var phrase: int = audio.engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS
	game.run.mass = 100.0
	_pump(audio, phrase * 2)
	game.run.mass = 15.0
	game.flow.enter_stage(2, Vector3.ZERO, false)
	game.free()
	game = _boot(true)
	await process_frame
	var began: bool = game.flow.resume_run()
	game.player.set_frozen(true)
	audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	_pump(audio, phrase * 2)
	var ace: Ace = audio.ace
	t.check("a hurt Stage 2 continued on a fresh boot: the lead plays", began and game.run.stage == 2 and game.run.mass < 30.0 and ace.parameter_gain("other") >= Ace.LEAD_FLOOR - 0.001 and _lead(ace) > 0.0,
		"started %s, stage %d, mass %.1f, armour %s, lead gain %.2f" % [began, game.run.stage, game.run.mass, ace.parameters.get("armour"), ace.parameter_gain("other")])
	game.queue_free()
	await process_frame
	_clear_store()


func _boot(store: bool) -> Game:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	var game := Game.new()
	game.test_mode = true
	if store:
		DirAccess.make_dir_recursive_absolute(STORE_DIR)
		game.run_store_path = STORE
	root.add_child(game)
	game.ctx.calm = true
	return game


func _clear_store() -> void:
	if not DirAccess.dir_exists_absolute(STORE_DIR):
		return
	for name in DirAccess.get_files_at(STORE_DIR):
		DirAccess.remove_absolute(STORE_DIR + name)
	DirAccess.remove_absolute(STORE_DIR)


func _run_start_after(left_behind: String) -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	game.run.mass = 100.0
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio._flush_flow()
	var engine = audio.engine
	if not t.check("%s: the recorded band plays the level" % left_behind, Rows.pack_on_disk(audio.ace_manifest) and audio.ace_playing()):
		game.queue_free()
		await process_frame
		return
	var ace: Ace = audio.ace
	var phrase: int = engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS
	_pump(audio, phrase * 2 + 1)
	if left_behind == "break":
		game.flow._unseal()
		audio._flush_flow()
		_pump_until(audio, func() -> bool: return ace.section == "return", phrase * 8)
		_pump(audio, phrase * 3)
		t.check("%s: the run before left the engine's release set" % left_behind, engine.parameters_released(), "released %s" % engine.parameters_released())
	elif left_behind == "danger_floor":
		engine.parameter_danger("drop_flood")
		t.check("%s: the run before left a committed danger floor" % left_behind, engine.parameter_committed_danger_floor > 0.0, str(engine.parameter_committed_danger_floor))
	else:
		game.run.mass = 5.0
		_pump(audio, phrase * 2 + 1)
		t.check("%s: the run before left a low armour reading" % left_behind, float(engine.parameter_committed_values.get("armour", 1.0)) < 0.3, str(engine.parameter_committed_values))
	game.run.mass = 100.0
	var class_id: String = String(game.run.class_def.id) if game.run.get("class_def") != null else "sable"
	game.ctx.events.run_started.emit(class_id)
	audio._flush_flow()
	# The band the player hears now: after a break the park's roaming record took over, and the new run
	# puts the park's own band back on. The band from before the break stays off.
	ace = audio.ace
	if left_behind == "danger_floor":
		t.eq("%s: committed danger floor resets on run start" % left_behind, engine.parameter_committed_danger_floor, 0.0)
	var now := ace.parameter_gain("other")
	t.check("%s: the lead's gain is up the moment the new run starts" % left_behind, ace.mode == "level" and now >= Ace.LEAD_FLOOR - 0.001, "mode %s, gain %.2f, released %s, armour %s" % [ace.mode, now, ace.parameter_released, ace.parameters.get("armour")])
	_pump(audio, phrase * 2 + 1)
	t.check("%s: the band is up on the new run's first stage" % left_behind, ace.mode == "level" and ace.parameter_enabled, "mode %s" % ace.mode)
	var gain := ace.parameter_gain("other")
	var live := _lead(ace)
	t.check("%s: the lead layer is up right after a run starts" % left_behind, gain >= Ace.LEAD_FLOOR - 0.001 and live > 0.0,
		"released %s, armour %s, lead gain %.2f, live lead target %.3f" % [ace.parameter_released, ace.parameters.get("armour"), gain, live])
	game.queue_free()
	await process_frame


func _lead(ace: Ace) -> float:
	var level := 0.0
	for v in ace.voices:
		if v.stem == "other":
			level = maxf(level, v.target)
	return level


func _pump(audio, frames: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio._pump(mini(4096, until - audio.engine.clock))


func _pump_until(audio, done: Callable, limit: int) -> bool:
	var until: int = audio.engine.clock + limit
	while audio.engine.clock < until and not done.call():
		audio._pump(1024)
	return done.call()
