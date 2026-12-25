extends RefCounted

# A boss's music draws breath: for a few bars it steps back as the boss's core opens, the fight's own
# pause. Which boss, from which phase and how deep is a row in mix_rows.gd.

const MixRows := preload("res://src/presentation/mix_rows.gd")

var _row := {}
var _from := -1000.0
var _until := -1.0


# The core opened at clock, in seconds. Two breaths keep the row's distance.
func opened(boss: String, phase: int, clock: float) -> void:
	var row := MixRows.boss_breath(boss, phase)
	if row.is_empty() or clock < _from + float(row["apart_s"]):
		return
	_row = row
	_from = clock
	_until = clock + float(row["hold_s"])


# A warning is never heard over a band that holds its breath.
func warned() -> void:
	_until = -1.0


func db(bus: String, clock: float) -> float:
	return float(_row.get(bus, 0.0)) if clock < _until else 0.0
