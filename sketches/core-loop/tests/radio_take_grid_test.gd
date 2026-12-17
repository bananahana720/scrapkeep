extends SceneTree

const MusicRows := preload("res://src/presentation/music_rows.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const T := preload("res://tests/support/t.gd")

# Every radio take's bar grid is its labelled tempo, and the stretch the game loops holds whole
# bars of it. A take plays from entry with the grid anchored there, then its voices wrap from
# sample_count back to loop_offset while the grid runs on; the beat stays on the music after the
# wrap only when sample_count - loop_offset is whole bars. A whole song rarely is, so loop_offset
# sits up to a bar from entry, where the song's leftover fraction of a bar puts the grid's phase.
# The manifests are committed; no Oggs are read.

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
		if T.plant_active("--plant-loop-at-entry") and id == "take-propeller-chop":
			c["loop_offset"] = c["entry"]
		var beat := int(c["beat"])
		var bar := int(c["bar"])
		var count := int(c["sample_count"])
		var offset := int(c["loop_offset"])
		_t.check("%s beat is its labelled tempo" % id, absf(beat - float(m["rate"]) * 60.0 / float(c["bpm"])) <= 0.5,"%s BPM, beat %d" % [c["bpm"], beat])
		_t.check("%s bar is %d beats" % [id, int(c["beats_per_bar"])], bar == int(c["beats_per_bar"]) * beat)
		_t.check("%s loops from its file's end" % id, bool(c["loop"]) and int(c["exit"]) == count)
		_t.check("%s loops whole bars" % id, count - offset == int(c["bars"]) * bar, "%d frames from loop_offset, %d bars of %d" % [count - offset, int(c["bars"]), bar])
		_t.check("%s loop starts within a bar of entry" % id, offset >= 0 and absi(offset - int(c["entry"])) < bar, "loop_offset %d, entry %d" % [offset, int(c["entry"])])
		checked += 1
	_t.eq("every catalogue take was checked", checked, RadioTakes.take_ids().size())
	quit(_t.verdict())
