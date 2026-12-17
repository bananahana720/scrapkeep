extends SceneTree

const Game := preload("res://src/game.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# A radio record that is not pinned gives the music back when the Warden engages. The stage's
# band then takes the fight on its own bar grid, whichever record was on: one with sections of
# its own (the title theme, a Warden take) or one flat loop (a boss's fight music). The engine's
# phrase commits, which change the band's layers, land on the band's bar lines through the fight.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves timing, never how it sounds. Each record boots a
# game per rate, so the boss's fight music runs as its own slice,
# warden_radio_boss_take_grid_test.gd.

const MAX_OFF_BAR_MS := 5.0

var t: T
var _commits: Array[int] = []


# Each record, with whether its pack is one flat loop (true) or has sections of its own (false).
func _records() -> Dictionary:
	return {"title": false, "warden-1-2": false}


func _suite() -> String:
	return "warden_radio_take_grid_test"


func _initialize() -> void:
	t = T.new(_suite())
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		for record in _records():
			await _engage(hz, record)
	quit(t.verdict())


func _engage(hz: int, record: String) -> void:
	var label := "%d Hz, from the %s record" % [hz, record]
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
	var stage_pack: String = audio.music_state()["pack"]
	var frame := int(44100.0 / hz)
	_pump(audio, frame, roundi(44100.0 * 3.3))
	var flat: bool = _records()[record]
	t.check("%s: the record plays %s" % [label, "as a flat loop of its own" if flat else "with sections of its own"],
		audio.radio_play(record, record, false) and audio.ace.flat == flat and audio.music_state()["pack"] != stage_pack,
		"pack %s, flat %s" % [audio.music_state()["pack"], audio.ace.flat])
	_pump(audio, frame, roundi(44100.0 * 2.0))
	engine.parameter_commit.connect(func(at: int, _values: Dictionary, _released: bool, _lift: bool, reason: String):
		if reason == "":
			_commits.append(at))
	game.events.warden_engaged.emit(1)
	audio.advance_music(0)
	_pump(audio, frame, roundi(44100.0 * 4.0))
	var ace = audio.ace
	t.check("%s: the stage's band has pivoted into the fight at 129 BPM" % label,
		audio.radio_hold == "" and audio.music_state()["pack"] == stage_pack and ace.mode == "warden"
			and ace.section not in ["", "calm", "travel", "pivot"] and absf(60.0 * 44100.0 / ace.grid_beat - 129.0) < 0.5,
		"radio %s, pack %s, mode %s, section %s, beat %d frames" % [audio.radio_hold, audio.music_state()["pack"], ace.mode, ace.section, ace.grid_beat])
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


func _pump(audio, frame: int, frames: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
