extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")

# Every way into a new attempt, one row each, read on the recorded band's first frame. The run has
# built its armour to 600 and entered the attempt hurt at 20, so the attempt reads 0.2 against its own
# peak of 100 and the lead is stripped from that first frame, whatever state the flow was in when the
# attempt began. A run start and a Continue cannot know the armour was built: they read none, and
# the lead plays.
# Only first frames are read, so the music is pumped in 4096-frame chunks, as in
# band_lead_armour_attempt_test.gd. The Oggs are gitignored, so a cloud checkout plays the stub tone
# tree: this proves levels, never how the lead sounds.

const HURT := 20.0
const HURT_ARMOUR := 0.2
const NO_ARMOUR := -1.0
const STORE_DIR := "user://band_lead_attempt_entry_test/"
const STORE := STORE_DIR + "run.json"

var t: T


# Each row boots its own game, so the rows run in two slices: these, and the ways in from a death,
# a boss and an arena in band_lead_attempt_entry_arena_test.gd.
func _rows() -> Array:
	return [
		{"way": "a run start", "enter": _run_start, "armour": NO_ARMOUR},
		{"way": "a Continue into a stage", "enter": _continue_into_stage, "armour": NO_ARMOUR},
		{"way": "a new stage", "enter": _new_stage, "armour": HURT_ARMOUR},
		{"way": "a stage retry while alive", "enter": _retry_alive, "armour": HURT_ARMOUR},
	]


func _suite() -> String:
	return "band_lead_attempt_entry_test"


func _initialize() -> void:
	t = T.new(_suite())
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for row: Dictionary in _rows():
		var game: Game = await (row["enter"] as Callable).call()
		_first_frame(row, game)
		game.queue_free()
		await process_frame
	_clear_store()
	quit(t.verdict())


func _first_frame(row: Dictionary, game: Game) -> void:
	var label: String = row["way"]
	var ace: Ace = game.presentation.audio.ace
	var want: float = row["armour"]
	var got := float(ace.parameters.get("armour", NO_ARMOUR))
	var detail := "flow %s, mass %.1f, band mode %s, band armour %s, lead gain %.2f" % [game.flow.state_name(), game.run.mass, ace.mode, ace.parameters.get("armour"), ace.parameter_gain("other")]
	if want == NO_ARMOUR:
		t.check("%s: the band's first frame reads no armour" % label, not ace.parameters.has("armour"), detail)
		t.check("%s: the lead plays from the first frame" % label, ace.parameter_gain("other") >= Ace.LEAD_FLOOR - 0.001, detail)
	else:
		t.check("%s: the band's first frame reads this attempt's armour" % label, is_equal_approx(got, want), detail)
		t.check("%s: the lead is stripped from the first frame" % label, ace.parameter_gain("other") == 0.0, detail)


func _run_start() -> Game:
	var game := _boot()
	t.check("a run start: the run starts with no scrap", game.run.mass < 30.0, "mass %.1f" % game.run.mass)
	return game


# A save made at a hurt Stage 2 entrance, continued on a fresh boot.
func _continue_into_stage() -> Game:
	_clear_store()
	var game := _boot(true)
	_build_armour(game)
	game.run.mass = HURT
	game.flow.enter_stage(2, Vector3.ZERO, false)
	game.free()
	game = _add_game(true)
	await process_frame
	var began: bool = game.flow.resume_run()
	t.check("a Continue into a stage: the save resumes at its hurt Stage 2 entrance", began and game.run.stage == 2 and is_equal_approx(game.run.mass, HURT),
		"began %s, stage %d, mass %.1f" % [began, game.run.stage, game.run.mass])
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	_settle(game)
	return game


func _new_stage() -> Game:
	var game := _boot()
	_build_armour(game)
	game.run.mass = HURT
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_settle(game)
	return game


func _retry_alive() -> Game:
	var game := _hurt_stage_two()
	game.run.mass = 100.0
	_pump(game, _phrase(game))
	t.check("a stage retry while alive: the flow is in play", game.flow.in_play(), game.flow.state_name())
	game.flow.retry_stage()
	_settle(game)
	return game


# Stage 2 entered hurt after a 600 peak in Stage 1.
func _hurt_stage_two() -> Game:
	var game := _boot()
	_build_armour(game)
	game.run.mass = HURT
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_settle(game)
	_pump(game, _phrase(game))
	return game


func _build_armour(game: Game) -> void:
	game.run.mass = 600.0
	_pump(game, _phrase(game) * 2)


func _boot(store := false) -> Game:
	var game := _add_game(store)
	game.flow.press_start()
	game.flow.choose_class(0)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	_settle(game)
	t.check("the recorded band plays the level", Rows.pack_on_disk(audio.ace_manifest) and audio.ace_playing() and game.run.armor_mode)
	return game


func _add_game(store: bool) -> Game:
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


func _settle(game: Game) -> void:
	game.player.set_frozen(true)
	game.presentation.audio.advance_music(0)


func _phrase(game: Game) -> int:
	return game.presentation.audio.engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS


func _pump(game: Game, frames: int) -> void:
	var audio = game.presentation.audio
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(4096, until - audio.engine.clock))
