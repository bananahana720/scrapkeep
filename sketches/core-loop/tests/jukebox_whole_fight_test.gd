# guards: src/presentation/audio.gd _tend_spin_side
# guards: src/presentation/audio.gd _tend_ear
extends SceneTree

@warning_ignore_start("return_value_discarded")

# A boss record put on at the jukebox plays the whole fight: every part from its written build to its last note, the
# next one on the very frame the one before ends, and round again. Stopping it, or putting on another record, also
# calls off a part that already waits, and the radio stays on one pack. Hearing a fight's packs finds the records
# that nothing else plays.
#
# The packs are chirps with a build (tests/support/lead_in_packs.gd). The real _process of the audio node is stepped by hand, so a
# part that is never tended never comes.

const Audio := preload("res://src/presentation/audio.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const PhaseMusic := preload("res://src/presentation/phase_music.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const T := preload("res://tests/support/t.gd")

const RECORD := "boss-brindle"
const OPENING := "anthem-brindle"
const HEAVY := "anthem-brindle-heavy"
const FINAL := "anthem-brindle-heavier"
const LEADS := {OPENING: 2, HEAVY: 2, FINAL: 4}
const OTHER := "roam-1-1"
const SONG := LeadIn.SAMPLES - LeadIn.ENTRY
const STEP := 735
const FINDS := {
	"anthem-brindle": ["brindle-p1-requisition"],
	"anthem-brindle-heavy": ["brindle-p2-furnace"],
	"anthem-brindle-heavier": ["brindle-p3-scuttle", "euro-brindle-p3"],
	"anthem-waking-heavier": ["waking-final", "euro-waking-final"],
	"anthem-mind-heavier": ["mind-final", "euro-mind-final"],
	"anthem-champion": ["euro-champion"],
}

var t := T.new("jukebox_whole_fight_test")
var _audio: Rig


class FakeCtx:
	extends RefCounted
	var events: Node
	var tuning: RefCounted = null
	var run: RefCounted = null
	var player: Node3D = null


class Rig:
	extends Audio
	func ace_wanted() -> bool:
		return true


class Ear:
	extends Audio
	var plays := ""
	func music_state() -> Dictionary:
		return {"mode": "play", "track": "", "section": "", "lounge": false, "zone": "", "pack": plays}
	func listen(seconds: float) -> void:
		_tend_ear(seconds)


func _initialize() -> void:
	LeadIn.install()
	for id: String in LEADS:
		LeadIn.stand_in(id, LEADS[id])
	_run.call_deferred()


func _run() -> void:
	_finds()
	var ctx := FakeCtx.new()
	ctx.events = GameEvents.new()
	_audio = Rig.new()
	_audio.setup(ctx)
	root.add_child(_audio)
	_audio.set_process(false)
	await process_frame
	_audio.bake_now()
	_audio.camp_theme(true)
	_play(STEP * 60)
	_whole_round()
	_stopped()
	_replaced()
	_radio()
	_audio.free()
	ctx.events.free()
	LeadIn.uninstall()
	quit(t.verdict())


func _finds() -> void:
	for pack: String in TuneRows.FOUND_WITH:
		for id: String in TuneRows.FOUND_WITH[pack]:
			t.check("%s, found with %s, is a record on the shelf" % [id, pack], not TuneRows.row(id).is_empty())
	for pack: String in FINDS:
		t.eq("hearing %s finds its records, once" % pack, _heard(pack), FINDS[pack])
	t.eq("a record put on at the jukebox finds nothing", _heard(FINAL, RECORD), [])
	for boss: String in PhaseMusic.ANTHEM_PHASES:
		var last: String = PhaseMusic.ANTHEM_PHASES[boss][2]
		t.check("fixture: %s is on disk and is the last phase" % last, PhaseMusic.final_plan(boss, PhaseMusic.available)["track"] == last)
		var found := _heard(last)
		t.check("%s leads to a record on the shelf" % last, not found.is_empty() and found.all(func(id: String) -> bool: return not TuneRows.row(id).is_empty()), str(found))


# What the ear reports of a pack that plays: nothing within three seconds, then its records, and no second time.
func _heard(pack: String, on_jukebox := "") -> Array:
	var ear := Ear.new()
	var found := []
	ear.tune_heard.connect(func(id: String) -> void: found.append(id))
	ear.plays = pack
	ear.spinning = on_jukebox
	ear.listen(3.0)
	if not found.is_empty():
		found.append("too early")
	for i in 4:
		ear.listen(3.0)
	ear.free()
	return found


func _whole_round() -> void:
	_audio.spin(RECORD)
	var parts := _play(4 * SONG + STEP * 30)
	t.eq("the record plays opening, heavy, heavier and the opening again", parts.map(func(p: Dictionary) -> String: return p.pack).slice(0, 4), [OPENING, HEAVY, FINAL, OPENING])
	for i in mini(parts.size(), 4):
		t.check("part %d comes in on the top of its build" % (i + 1), parts[i].opened == LeadIn.ENTRY, str(parts[i]))
		if i > 0:
			t.eq("part %d starts on the frame part %d ends" % [i + 1, i], parts[i].at, parts[i - 1].at + SONG)
			t.check("part %d sounds whole until then, and is gone as part %d starts" % [i, i + 1], parts[i].whole and parts[i].left <= Ace.STOP_RAMP + STEP, str(parts[i]))


func _stopped() -> void:
	_audio.spin(RECORD)
	_until_waiting()
	_audio.stop_spin()
	var parts := _play(SONG + STEP * 60)
	t.check("stopping the record while its next part waits ends it", parts.all(func(p: Dictionary) -> bool: return not LEADS.has(p.pack)) and not LEADS.has(_pack()) and _audio.spinning == "",
		"%s, then %s" % [parts, _pack()])


func _replaced() -> void:
	_audio.spin(RECORD)
	_until_waiting()
	_audio.spin(OTHER)
	var parts := _play(SONG + STEP * 60)
	t.check("another record put on while a part waits plays instead of it", _audio.spinning == OTHER and not LEADS.has(_pack()) and parts.all(func(p: Dictionary) -> bool: return not LEADS.has(p.pack)),
		"%s, then %s" % [parts, _pack()])
	_audio.spin(RECORD)
	_until_waiting()
	_audio.spin(RECORD)
	parts = _play(SONG + STEP * 60)
	t.eq("the same record put on again while a part waits starts over", parts.map(func(p: Dictionary) -> String: return p.pack), [OPENING, HEAVY])


func _radio() -> void:
	_audio.spin(RECORD, true)
	var parts := _play(2 * SONG)
	t.eq("the radio stays on the one pack", parts.map(func(p: Dictionary) -> String: return p.pack), [OPENING])
	_audio.stop_spin()


func _until_waiting() -> void:
	_play(STEP * 30)
	var until: int = _audio.engine.clock + 2 * SONG
	while _audio.ace.pending.is_empty() and _audio.engine.clock < until:
		_step()
	t.check("fixture: the next part waits", _pack() == HEAVY and not _audio.ace.pending.is_empty(), _pack())


func _pack() -> String:
	return String(_audio.music_state()["pack"])


func _step() -> void:
	_audio._process(1.0 / 60.0)
	_audio.advance_music(STEP)


# Steps the audio node for frames of music and lists every section that began: its pack, the frame, where in the clip it
# opened, whether the drums before it were at full level a moment earlier, and for how long after it they still sounded.
func _play(frames: int) -> Array:
	var parts := []
	var until: int = _audio.engine.clock + frames
	var seen := _entry()
	var drums: Ace.Voice = _drums()
	var gain := 0.0
	var full := 0.0
	var before: Ace.Voice = null
	while _audio.engine.clock < until:
		_step()
		var now := _entry()
		if now != seen and now[1] >= 0:
			before = drums
			drums = _drums()
			parts.append({"pack": _pack(), "at": now[1], "opened": drums.pos - (_audio.ace.clock - now[1]) if drums != null else -1,
				"whole": full > 0.0 and is_equal_approx(gain, full), "left": 0})
			seen = now
			full = 0.0
		if before != null and not parts.is_empty() and before.gain > 0.0001:
			parts[-1].left = _audio.ace.clock - parts[-1].at
		if _audio.ace != null and _audio.ace.section != "":
			drums = _drums()
		if _entry() == seen and (_audio.ace.pending.is_empty() or not _audio.ace.pending.get("begun", false)):
			gain = drums.gain if drums != null else 0.0
			full = maxf(full, gain)
	return parts


# The band and the frame its latest section began on.
func _entry() -> Array:
	var ace: Ace = _audio.ace
	if ace != null:
		for i in range(ace.events_log.size() - 1, -1, -1):
			if ace.events_log[i][0] == "enter":
				return [ace.get_instance_id(), int(ace.events_log[i][1])]
	return [0, -1]


func _drums() -> Ace.Voice:
	if _audio.ace != null:
		for v: Ace.Voice in _audio.ace.voices:
			if v.stem == "drums":
				return v
	return null
