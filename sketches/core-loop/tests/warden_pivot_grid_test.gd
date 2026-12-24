# smoke: timeout=360s
extends SceneTree

const Game := preload("res://src/game.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const Activities := preload("res://src/world/activities.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# When the Warden engages, the synth engine and the recorded band both pivot from the level's
# 172 BPM to the fight's 129 BPM over one bar, then play the fight on the slower grid. The
# engine's pivot bar must be as long as the band's 129 BPM pivot bar, so the phrase commits that
# change the band's layers keep landing on the band's bar lines. That holds whether the stage's
# band, the landmark's tune or a radio record was playing when the Warden engaged.
#
# A boss arena's anthem has no pivot, so entering an arena keeps the engine's own one-bar pivot:
# the length comes from the pack about to play, never the stage pack on its way out.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves timing, never how it sounds.

const MAX_OFF_BAR_MS := 5.0

var t := T.new("warden_pivot_grid_test")
var _commits: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	for hz in [60, 90, 120]:
		for from in ["stage", "landmark", "radio"]:
			await _engage(hz, from)
		await _arena(hz)
	quit(t.verdict())


func _engage(hz: int, from: String) -> void:
	var label := "%d Hz, from the %s" % [hz, from]
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	game.run.mass = 100.0
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	var engine = audio.engine
	if not t.check("%s: the recorded band plays the level" % label, Rows.pack_on_disk(audio.ace_manifest) and audio.ace_playing()):
		game.queue_free()
		await process_frame
		return
	var frame := int(44100.0 / hz)
	_pump(audio, frame, roundi(44100.0 * 3.3))
	if from == "landmark":
		var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % game.flow.stage_def().get("map", ""))
		game.player.reset_to(graph.position(graph.beacon_node))
		_pump(audio, frame, engine.step_len * 16 * 8 + 44100)
		t.check("%s: the landmark's tune plays" % label, audio.ace.flat and String(audio.music_state()["pack"]).contains("landmark"), audio.music_state()["pack"])
	elif from == "radio":
		audio.radio_play("event-scrap-stampede", "event-scrap-stampede", false)
		_pump(audio, frame, roundi(44100.0 * 2.0))
		t.check("%s: the radio record plays" % label, audio.ace.flat and audio.music_state()["pack"] == "event-scrap-stampede", audio.music_state()["pack"])
	engine.parameter_commit.connect(func(at: int, _values: Dictionary, _released: bool, _lift: bool, reason: String):
		if reason == "":
			_commits.append(at))
	game.events.warden_engaged.emit(1)
	audio.advance_music(0)
	_pump(audio, frame, roundi(44100.0 * 4.0))
	var ace = audio.ace
	t.check("%s: the band has pivoted into the fight at 129 BPM" % label, ace.mode == "warden" and ace.section not in ["", "calm", "travel", "pivot"] and absf(60.0 * 44100.0 / ace.grid_beat - 129.0) < 0.5,
		"mode %s, section %s, beat %d frames" % [ace.mode, ace.section, ace.grid_beat])
	var fight_from: int = engine.clock
	_commits.clear()
	_pump(audio, frame, ace.grid_bar * 8 * 2 + frame)
	var worst := 0.0
	for at in _commits:
		var into := posmod(at - int(ace.origin), int(ace.grid_bar))
		worst = maxf(worst, minf(into, ace.grid_bar - into) * 1000.0 / 44100.0)
	t.check("%s: phrase commits land on the band's bar lines through the fight" % label, _commits.size() >= 2 and worst <= MAX_OFF_BAR_MS,
		"%d commits after %.2f s, worst %.1f ms off the band's bar" % [_commits.size(), fight_from / 44100.0, worst])
	_commits.clear()
	game.queue_free()
	await process_frame


func _arena(hz: int) -> void:
	var label := "%d Hz, into Brindle's arena" % hz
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
	game.flow.enter_stage(2, Vector3.ZERO, false)
	audio.advance_music(0)
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 44100)
	var engine = audio.engine
	var bar: int = engine.bar_len()
	t.check("%s: the stage band has a pivot" % label, audio.ace_playing() and audio.ace.section_frames("pivot") > bar, audio.music_state()["pack"])
	var mark: int = engine.events_log.size()
	game.flow.enter_boss(Vector3.ZERO)
	audio.advance_music(0)
	_pump(audio, frame, bar * 3)
	t.check("%s: the arena plays a flat anthem" % label, audio.ace.flat and String(audio.music_state()["pack"]).begins_with("anthem-brindle"), audio.music_state()["pack"])
	var pulse := -1
	var fight := -1
	for entry in engine.events_log.slice(mark):
		if entry[0] == "pulse" and pulse < 0:
			pulse = int(entry[1])
		elif entry[0] == "track" and String(entry[2]).begins_with("brindle") and fight < 0:
			fight = int(entry[1])
	t.check("%s: the engine's fight starts one of its own bars after the pivot begins" % label, pulse >= 0 and fight - pulse == bar,
		"pivot at %d, fight at %d: %d frames, engine bar %d" % [pulse, fight, fight - pulse, bar])
	game.queue_free()
	await process_frame


func _pump(audio, frame: int, frames: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
