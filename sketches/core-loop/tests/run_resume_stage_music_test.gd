extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")

# A save made on a later stage, continued on a fresh boot, opens on that stage's music: its band from
# the first frame the music plays and its theme once the engine's restart has landed, never the
# first stage's. One stage of each world past the first stage: 2, 4 and 6.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves which music plays, never how it sounds.

const STORE_DIR := "user://run_resume_stage_music_test/"
const STORE := STORE_DIR + "run.json"
const STAGES := [2, 4, 6]

var t := T.new("run_resume_stage_music_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		for stage: int in STAGES:
			await _continue_into_stage(hz, stage)
	_clear_store()
	quit(t.verdict())


func _continue_into_stage(hz: int, stage: int) -> void:
	var label := "%d Hz, a Continue into stage %d" % [hz, stage]
	var frame := int(44100.0 / hz)
	_clear_store()
	var game := _add_game()
	game.flow.press_start()
	game.flow.choose_class(0)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	_settle(game)
	var first_pack: String = audio.music_state()["pack"]
	t.eq("%s: a new run starts at the rolling level" % label, audio.ace.arrival, 0.0)
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	_settle(game)
	_pump(audio, frame, 44100 * 4)
	var pack: String = audio.music_state()["pack"]
	var theme: int = audio.engine.theme
	t.check("%s: the stage has a band of its own" % label, pack != "" and pack != first_pack, "band %s, the first stage's %s" % [pack, first_pack])
	game.free()
	game = _add_game()
	await process_frame
	audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	var began: bool = game.flow.resume_run()
	_settle(game)
	t.check("%s: the save resumes on the stage" % label, began and game.flow.stage() == stage, "began %s, stage %d" % [began, game.flow.stage()])
	t.check("%s, the first frame: the band plays the stage's pack" % label, audio.music_state()["pack"] == pack,
		"band %s, the stage's %s" % [audio.music_state()["pack"], pack])
	var raised: float = audio.ace.arrival
	_pump(audio, frame, 44100 * 4)
	t.check("%s: the band starts above the rolling level and comes down" % label, raised > 0.5 and raised < 1.0 and audio.ace.arrival < raised - 0.2,
		"%.2f, 4 s on %.2f" % [raised, audio.ace.arrival])
	var state: Dictionary = audio.music_state()
	t.check("%s, 4 s on: the band plays the stage's pack" % label, state["pack"] == pack, "band %s, the stage's %s" % [state["pack"], pack])
	t.check("%s, 4 s on: the engine plays the stage's theme" % label, state["track"] == "level" and state["mode"] == "play" and audio.engine.theme == theme,
		"engine %s, mode %s, theme %d (the stage's %d)" % [state["track"], state["mode"], audio.engine.theme, theme])
	game.queue_free()
	await process_frame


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


func _pump(audio, frame: int, frames: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
