extends SceneTree

# guards: src/presentation/audio.gd band_walks_out
# PLANT --plant-drums-first -> [90 Hz: for the great ball the drums are the last to go]
# PLANT --plant-all-at-once -> [90 Hz: they leave a bar apart, the first on a bar]

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Audio := preload("res://src/presentation/audio.gd")
const GreatBoss := preload("res://src/presentation/great_boss.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")

# The band leaves a fight one part after the other (audio.gd band_walks_out): the drums first, or in the order a boss names.

const DRUMS_FIRST: Array[String] = ["drums", "bass", "other"]

var t := T.new("band_walks_out_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/anthem_mind")).any(func(name: String) -> bool: return name.ends_with(".ogg")):
		var _r1 := AceStub.install()
	for hz: int in [60, 90, 120]:
		var usual := _leave(hz, [])
		var _r2 := t.eq("%d Hz: the drums leave first, then the bass, then the rest" % hz, usual.order, DRUMS_FIRST)
		var great := _leave(hz, DRUMS_FIRST if T.plant_active("--plant-drums-first") else GreatBoss.LEAVES)
		var _r3 := t.eq("%d Hz: for the great ball the drums are the last to go" % hz, great.order, ["other", "bass", "drums"])
		for row: Dictionary in [usual, great]:
			var at: Array = row.at
			var _r4 := t.check("%d Hz: they leave a bar apart, the first on a bar" % hz, at.size() == 3 and row.at[0] == row.bar_at and row.at[1] - row.at[0] == row.bar and row.at[2] - row.at[1] == row.bar,
				"%s, a bar is %d, the next was at %d" % [row.at, row.bar, row.bar_at])
			var _r5 := t.check("%d Hz: then nobody plays, and the bars still count" % hz, row.silent and row.counts)
	quit(t.verdict())


# Lets the band leave, and gives who went in which order and at which sample, read from what the band is told to play.
func _leave(hz: int, leaves: Array[String]) -> Dictionary:
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.engine.mode = MusicEngine.PLAY
	audio.sound_ready = true
	audio.ace = Ace.new(Rows.resolve_manifest(Rows.take_manifest("anthem-mind")))
	audio.engine.grid = audio.ace
	audio.ace.native_mode = true
	audio.ace.start_boss(0)
	_play(audio, hz, 2.0)
	var out := {"order": [], "at": [], "bar": audio.ace.grid_bar, "bar_at": audio.engine.next_bar()}
	if T.plant_active("--plant-all-at-once"):
		audio.ace.leave_at(out.bar_at, {"drums": 0.0, "bass": 0.0, "other": 0.0}, 100)
	elif leaves.is_empty():
		audio.band_walks_out()
	else:
		audio.band_walks_out(leaves)
	var order: Array = out.order
	var went: Array = out.at
	var booked: Array = audio.ace.actions.filter(func(a: Dictionary) -> bool: return a.type == "leave")
	for i in hz * 12:
		_play(audio, hz, 1.0 / hz)
		for stem: String in DRUMS_FIRST:
			if audio.ace.remains.get(stem, 1.0) == 0.0 and stem not in order:
				order.append(stem)
				went.append(booked.filter(func(a: Dictionary) -> bool: return Dictionary(a.remains).has(stem))[0].at)
	out["silent"] = not audio.music_heard()
	out["counts"] = audio.ace_playing()
	audio.free()
	return out


func _play(audio: Audio, hz: int, seconds: float) -> void:
	for i in roundi(seconds * hz):
		audio.ace.step_native(floori(float(Harmony.RATE) / hz))
		audio.engine.clock = audio.ace.clock
