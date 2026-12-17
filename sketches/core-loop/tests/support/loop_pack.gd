extends RefCounted

# A stand-in flat pack whose loop is not a whole number of bars, like a radio take labelled at its
# true tempo. tests/fixtures/ace_stub/click_loop.ogg holds a 4 ms click on every beat from DOWNBEAT
# to the end of the file (made with numpy and `ffmpeg -c:a libvorbis -q:a 3`), and is used for all
# three stems.

const RATE := 44100
const ENTRY := 4096
const BEAT := 11025
const BAR := 4 * BEAT
const DOWNBEAT := 7096
const COUNT := 109610
const LOOP := COUNT - ENTRY
const CLICKS := "res://tests/fixtures/ace_stub/click_loop.ogg"
const STEMS := ["drums", "bass", "other"]


# Writes the pack under user://<dir>/ and returns its manifest path. downbeat < 0 leaves the field out.
static func write(dir: String, downbeat := DOWNBEAT) -> String:
	var root := "user://".path_join(dir)
	DirAccess.make_dir_recursive_absolute(root)
	var files := {}
	var bytes := FileAccess.get_file_as_bytes(CLICKS)
	for stem in STEMS:
		var name := "main.%s.ogg" % stem
		var out := FileAccess.open(root.path_join(name), FileAccess.WRITE)
		out.store_buffer(bytes)
		out.close()
		files[stem] = name
	var clip := {"bpm": 240.0, "beat": BEAT, "bar": BAR, "beats_per_bar": 4, "bars": roundi(float(LOOP) / BAR),
		"entry": ENTRY, "exit": COUNT, "loop": true, "loop_offset": ENTRY, "loop_to_bar": 1, "sample_count": COUNT,
		"key_offset": 0, "files": files}
	if downbeat >= 0:
		clip["downbeat"] = downbeat
	var flat := {}
	for stem in STEMS:
		flat[stem] = {"volume_db": 0.0, "lowpass_hz": null}
	var manifest := {"format": 1, "theme": dir, "flat": true, "rate": RATE, "stems": STEMS, "pre_roll": ENTRY,
		"join_ms": 10.0, "silent_db": -80.0, "clips": {"main": clip},
		"sections": {"main": {"clip": "main", "enter": "bar", "phase": "start", "profile": "full"}},
		"profiles": {"full": flat, "lounge": flat},
		"breath": {"hard": {"stems": flat, "ramp_in_ms": 8.0, "ramp_out_ms": 8.0}}}
	var path := root.path_join("manifest.json")
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest, " "))
	out.close()
	return path


# Where the stand-in's audio is at a clock, for a pack that started its entry at `start` and has
# wrapped as often as the clock says.
static func file_pos(clock: int, start: int) -> int:
	return ENTRY + posmod(clock - start, LOOP)
