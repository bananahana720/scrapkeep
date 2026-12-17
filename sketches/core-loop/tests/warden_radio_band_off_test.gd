extends SceneTree

const Game := preload("res://src/game.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# Some radio records turn the recorded band off while they play: the miniboss record runs on the
# synth engine alone, and an ultimate cut into a record ends the band until it lands. When such
# a record is not pinned, it still gives the music back at the Warden's engage: the stage's band
# takes the fight and pivots into it on the engine's grid, as it does from any other record.
# What play had already queued, like a stinger due on the next beat, still plays through it.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves timing, never how it sounds.

const MAX_OFF_BAR_MS := 5.0

var t: T
var _commits: Array[int] = []


# Each case: the record, and whether an ultimate fires just before the engage and lands after it.
# Each boots a game per rate, so the roam record runs as its own slice,
# warden_radio_band_off_ultimate_test.gd.
func _cases() -> Array:
	return [["miniboss", false], ["title", true]]


func _suite() -> String:
	return "warden_radio_band_off_test"


func _initialize() -> void:
	t = T.new(_suite())
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		for case in _cases():
			await _engage(hz, case[0], case[1])
	quit(t.verdict())


func _engage(hz: int, record: String, ultimate: bool) -> void:
	var label := "%d Hz, from the %s record%s" % [hz, record, " cut by an ultimate" if ultimate else ""]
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
	t.check("%s: the record plays" % label, audio.radio_play(record, record, false) and audio.radio_hold == record, "radio %s" % audio.radio_hold)
	_pump(audio, frame, roundi(44100.0 * 2.0))
	if ultimate:
		game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.0)
		_pump(audio, frame, roundi(44100.0 * 0.5))
	var before := "band %s, pack %s, engine %s" % [audio.ace_playing(), audio.music_state()["pack"], audio.music_state()["mode"]]
	engine.parameter_commit.connect(func(at: int, _values: Dictionary, _released: bool, _lift: bool, reason: String):
		if reason == "":
			_commits.append(at))
	var stinger_due: int = engine.schedule_stinger("stage_entered")
	game.events.warden_engaged.emit(1)
	audio.advance_music(0)
	if ultimate:
		# As in play, the ultimate lands after the engage; its drop plays before the band comes back.
		_pump(audio, frame, roundi(44100.0 * 1.5))
		game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
		_pump(audio, frame, roundi(44100.0 * 12.0))
	else:
		_pump(audio, frame, roundi(44100.0 * 4.0))
	t.check("%s: a stinger play queued just before the engage still plays" % label,
		engine.stinger_starts.any(func(s): return s[0] == "stage_entered" and int(s[1]) >= stinger_due),
		"due at %d; stingers since: %s" % [stinger_due, engine.stinger_starts.filter(func(s): return int(s[1]) >= stinger_due)])
	var ace = audio.ace
	t.check("%s: the stage's band has pivoted into the fight at 129 BPM" % label,
		audio.radio_hold == "" and audio.ace_playing() and audio.music_state()["pack"] == stage_pack and ace.mode == "warden"
			and ace.section not in ["", "calm", "travel", "pivot"] and absf(60.0 * 44100.0 / ace.grid_beat - 129.0) < 0.5,
		"before the engage: %s; after: radio %s, band %s, pack %s, mode %s, section %s, beat %d frames" % [before, audio.radio_hold, audio.ace_playing(),
			audio.music_state()["pack"], ace.mode, ace.section, ace.grid_beat])
	_commits.clear()
	_pump(audio, frame, ace.grid_bar * 8 * 2 + frame)
	var worst := 0.0
	for at in _commits:
		var into := posmod(at - int(ace.origin), int(ace.grid_bar))
		worst = maxf(worst, minf(into, ace.grid_bar - into) * 1000.0 / 44100.0)
	t.check("%s: phrase commits land on the band's bar lines through the fight" % label, _commits.size() >= 2 and worst <= MAX_OFF_BAR_MS,
		"%d commits, worst %.1f ms off the band's bar" % [_commits.size(), worst])
	_commits.clear()
	game.queue_free()
	await process_frame


func _pump(audio, frame: int, frames: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(frame, until - audio.engine.clock))
