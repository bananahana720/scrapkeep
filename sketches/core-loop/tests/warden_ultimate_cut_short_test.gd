extends SceneTree

const Game := preload("res://src/game.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# An ultimate in flight at a Warden's engage that is cut short instead of landing. The stage's band
# comes back into the fight on the engine's bar lines however late it starts: cut short in the
# engage's own frame, before the engine's pivot bar, during it or after it, from the stage and from a
# radio record that gives the music back at the engage. 0.2 s after the engage the stage's engine has
# not begun its pivot bar and a record's has. A recall only happens in the windup, so the engage's own
# frame is a recall and the later cuts are bails; both bring the band back the same way.
#
# Pumped one frame's worth at a time at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud
# checkout plays the stub tone tree: this proves timing, never how it sounds.

const MAX_OFF_BAR_MS := 5.0
# Each cut: seconds after the engage, the reason it is cut short, when that is, and whether the
# engine has begun its pivot bar and its fight by then.
const OWN_FRAME := {"after": 0.0, "reason": "recall", "when": "in the engage's own frame", "pivoted": false, "fighting": false}
const BEFORE_PIVOT := {"after": 0.2, "reason": "bail", "when": "before the pivot bar", "pivoted": false, "fighting": false}
const DURING_PIVOT := {"after": 0.2, "reason": "bail", "when": "during the pivot bar", "pivoted": true, "fighting": false}
const AFTER_PIVOT := {"after": 2.2, "reason": "bail", "when": "after the pivot bar", "pivoted": true, "fighting": true}

var t: T
# The first bar line of the band's last return, read as it comes back; -1 before it does.
var _band_back := -1


# Each case is called with the rate; a cut takes the record ("" is the stage itself) and the cut. Each
# case boots a game per rate, so the cases run in slices: warden_ultimate_cut_short_roam_test.gd and
# _miniboss_test.gd cut the records in the engage's frame and during the pivot bar,
# warden_ultimate_cut_late_test.gd and _miniboss_test.gd cut all three after it, and
# warden_ultimate_second_test.gd and _drop_test.gd start a second ultimate.
func _cases() -> Array:
	return [_cut_short.bind("", OWN_FRAME), _cut_short.bind("", BEFORE_PIVOT)]


func _suite() -> String:
	return "warden_ultimate_cut_short_test"


func _initialize() -> void:
	t = T.new(_suite())
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		for case: Callable in _cases():
			await case.call(hz)
	quit(t.verdict())


func _cut_short(hz: int, record: String, cut: Dictionary) -> void:
	var label := "%d Hz, %s, cut short %s" % [hz, "from the stage" if record == "" else "from the %s record" % record, cut["when"]]
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var frame := int(44100.0 / hz)
	_pump(audio, frame, 3.3)
	if record != "":
		t.check("%s: the record plays" % label, audio.radio_play(record, record, false))
		_pump(audio, frame, 2.0)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 2.5)
	_pump(audio, frame, 0.3)
	var engaged: int = engine.clock
	game.events.warden_engaged.emit(1)
	_pump(audio, frame, cut["after"])
	var pivoted: bool = engine.events_log.any(func(e): return e[0] == "pulse" and int(e[1]) >= engaged)
	t.check("%s: the cut comes %s" % [label, cut["when"]], pivoted == cut["pivoted"] and (engine.track == "warden") == cut["fighting"],
		"engine pivoted %s, track %s" % [pivoted, engine.track])
	game.events.ultimate_cancelled.emit("test_ultimate", cut["reason"], cut["reason"] == "recall")
	_pump(audio, frame, 6.0)
	_band_on_the_fight(label, audio)
	game.queue_free()
	await process_frame


# The stage's band plays the fight, and the engine's bars, which its phrase commits fall on, are the
# band's bars: whichever of the two began later, the engine's bars or the band, began on the other's
# bar line. Each counts in its own bar, so this holds at any tempo.
func _band_on_the_fight(label: String, audio) -> void:
	var engine = audio.engine
	var ace = audio.ace
	var playing: bool = audio.ace_playing() and ace.mode == "warden" and engine.track == "warden"
	t.check("%s: the stage's band plays the fight" % label, playing,
		"band %s, mode %s, section %s, engine %s/%s" % [audio.ace_playing(), ace.mode, ace.section, engine.track, engine.section])
	var engine_later: bool = int(engine.bar_origin) >= _band_back
	var bar: int = int(ace.grid_bar) if engine_later else int(engine.bar_len())
	var into := posmod(int(engine.bar_origin) - int(ace.origin), bar) if engine_later else posmod(_band_back - int(engine.bar_origin), bar)
	var off_ms := minf(into, bar - into) * 1000.0 / 44100.0
	t.check("%s: the engine's bars are the band's bars" % label, playing and off_ms <= MAX_OFF_BAR_MS,
		"%s, %.1f ms off" % ["the engine's bars began on the band's" if engine_later else "the band came back on the engine's bar", off_ms] if playing else "no band plays to measure")


func _boot() -> Game:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	game.run.mass = 100.0
	_band_back = -1
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	return game


func _pump(audio, frame: int, seconds: float) -> void:
	var until: int = audio.engine.clock + roundi(44100.0 * seconds)
	while audio.engine.clock < until:
		var was: bool = audio.ace_playing()
		audio.advance_music(mini(frame, until - audio.engine.clock))
		if not was and audio.ace_playing():
			_band_back = int(audio.ace.pending.get("at", audio.ace.origin))
