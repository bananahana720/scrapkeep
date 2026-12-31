extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const T := preload("res://tests/support/t.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")

# A save made in a boss arena, continued on a fresh boot, opens in the arena with the arena's music:
# the boss's band from the first frame the music plays, the boss's track once the engine's restart
# has landed, never the first stage's, and the armour the arena itself measured. The run has built
# its armour to 600 and enters the arena at 150, so the arena reads its armour as full.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves which music plays, never how it sounds.

const STORE_DIR := "user://run_resume_arena_music_test/"
const STORE := STORE_DIR + "run.json"
const ARENA_MASS := 150.0
const FULL_ARMOUR := 1.0

var t := T.new("run_resume_arena_music_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _continue_into_arena(hz)
	_clear_store()
	quit(t.verdict())


func _continue_into_arena(hz: int) -> void:
	var label := "%d Hz, a Continue into a boss arena" % hz
	_clear_store()
	var game := _add_game()
	game.flow.press_start()
	game.flow.choose_class(0)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	_settle(game)
	var stage_pack: String = audio.music_state()["pack"]
	game.run.mass = 600.0
	_pump(audio, 4096, _phrase(audio) * 2)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_settle(game)
	game.run.mass = ARENA_MASS
	game.flow.save_cleared(Vector3.ZERO)
	game.free()
	game = _add_game()
	await process_frame
	audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	var began: bool = game.flow.resume_run()
	game.player.set_frozen(true)
	var arena: Dictionary = audio.music_state()
	t.check("%s: the save resumes in the arena" % label, began and game.flow.state_name() == "boss" and game.flow.in_arena,
		"began %s, flow %s, in the arena %s" % [began, game.flow.state_name(), game.flow.in_arena])
	t.check("%s: the arena opens its own band" % label, arena["pack"] != "" and arena["pack"] != stage_pack,
		"band %s, the first stage's %s" % [arena["pack"], stage_pack])
	audio.advance_music(0)
	_arena_band(label + ", the first frame", audio, arena["pack"])
	_pump(audio, int(44100.0 / hz), roundi(44100.0 * 4.0))
	_arena_band(label + ", 4 s on", audio, arena["pack"])
	var state: Dictionary = audio.music_state()
	t.check("%s, 4 s on: the engine plays the boss's track" % label, state["track"] in ["brindle", "waking", "mind"] and state["mode"] == "play",
		"engine %s, mode %s" % [state["track"], state["mode"]])
	game.queue_free()
	await process_frame


func _arena_band(label: String, audio, pack: String) -> void:
	var state: Dictionary = audio.music_state()
	t.check("%s: the band plays the arena's pack" % label, state["pack"] == pack, "band %s, the arena's %s" % [state["pack"], pack])
	var armour := float(audio.ace.parameters.get("armour", -1.0))
	t.check("%s: the band reads the armour the arena measured" % label, is_equal_approx(armour, FULL_ARMOUR),
		"armour %s" % audio.ace.parameters.get("armour"))


func _add_game() -> Game:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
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


func _phrase(audio) -> int:
	return audio.engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS


func _pump(audio, frame: int, frames: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
