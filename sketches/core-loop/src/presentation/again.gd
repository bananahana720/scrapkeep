extends RefCounted

# What a sound is worth when it comes again and again and says the same (MixRows.AGAIN). The first after a pause is
# always as it was made. The ones after it differ a little in level and pitch, spread evenly and the same on every run,
# and may grow quieter or let one stand for several.
const MixRows := preload("res://src/presentation/mix_rows.gd")

# By sound: {n: how many came before without a pause, at: the last one asked for, heard: the last one that played}
var _runs := {}


# -> {"plays": whether it is heard, "db": how much quieter, "pitch": what its pitch is multiplied by}
func next(sound: String, now: float, shot := false, fight := false) -> Dictionary:
	var row: Dictionary = MixRows.again_row(sound, shot, fight)
	if row.is_empty():
		return {"plays": true, "db": 0.0, "pitch": 1.0}
	var run: Dictionary = _runs.get_or_add(sound, {"n": 0, "at": -INF, "heard": -INF})
	run["n"] = int(run["n"]) + 1 if now >= float(run["at"]) and now - float(run["at"]) <= float(row["pause_s"]) else 0
	run["at"] = now
	var n: int = run["n"]
	if n >= int(row.get("free", 0)) and n > 0 and now - float(run["heard"]) < float(row.get("gap_s", 0.0)):
		return {"plays": false, "db": 0.0, "pitch": 1.0}
	run["heard"] = now
	return {"plays": true, "db": MixRows.again_db(row, n), "pitch": MixRows.again_pitch(row, n)}


func forget() -> void:
	_runs.clear()
