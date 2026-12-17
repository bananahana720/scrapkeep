extends SceneTree

const MusicRows := preload("res://src/presentation/music_rows.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const T := preload("res://tests/support/t.gd")

# Every radio take's bar grid follows its labelled tempo, and the take loops from its file's end
# back to entry. The packer baked each file's last 10 ms into the audio just before entry, and the
# game loops the Ogg natively with no crossfade of its own, so a loop that starts anywhere else is
# a hard cut. bars is the nearest whole number of bars from entry to the end: a whole song is
# rarely whole bars at its true tempo. The manifests are committed; no Oggs are read.

var _t := T.new("radio_take_grid_test")


func _initialize() -> void:
	var checked := 0
	for id in RadioTakes.take_ids():
		var path := MusicRows.take_manifest(id)
		_t.check("%s has a manifest" % id, path != "")
		if path == "":
			continue
		var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var c: Dictionary = m["clips"]["main"]
		if T.plant_active("--plant-loop-off-entry") and id == "take-propeller-chop":
			c["loop_offset"] = int(c["entry"]) + int(c["bar"]) / 3
		var beat := int(c["beat"])
		var bar := int(c["bar"])
		var entry := int(c["entry"])
		_t.check("%s beat is its labelled tempo" % id, absf(beat - float(m["rate"]) * 60.0 / float(c["bpm"])) <= 0.5, "%s BPM, beat %d" % [c["bpm"], beat])
		_t.check("%s bar is %d beats" % [id, int(c["beats_per_bar"])], bar == int(c["beats_per_bar"]) * beat)
		_t.check("%s loops from its file's end" % id, bool(c["loop"]) and int(c["exit"]) == int(c["sample_count"]))
		_t.check("%s loops back to entry, where its join is baked" % id, int(c["loop_offset"]) == entry, "loop_offset %d, entry %d" % [int(c["loop_offset"]), entry])
		_t.check("%s bars is the nearest whole count" % id, int(c["bars"]) == roundi(float(int(c["exit"]) - entry) / bar), "%d bars of %d over %d frames" % [int(c["bars"]), bar, int(c["exit"]) - entry])
		checked += 1
	_t.eq("every catalogue take was checked", checked, RadioTakes.take_ids().size())
	quit(_t.verdict())
