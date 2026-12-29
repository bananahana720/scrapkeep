extends RefCounted

# The noise of a machine that is dragged along or stuck: one hard clank, then a rattle that comes from
# wherever the machine is at that moment, so the player hears where to turn.

const EVERY := [0.16, 0.24, 0.18, 0.3]
const PITCH := [1.25, 0.95, 1.45, 1.1]

var _unit
var _wait := 0.0
var _knocks := 0


func _init(unit) -> void:
	_unit = unit


func clank(cue: String) -> void:
	_wait = EVERY[0]
	_knocks = 0
	var audio = _audio()
	if audio != null:
		audio.play_at(cue, _unit.global_position, 4.0, 0.72, "SFX", "bench_clank", 2)


func rattle(cue: String, delta: float, db := 0.0) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var beat := _knocks % EVERY.size()
	_knocks += 1
	_wait = EVERY[beat]
	var audio = _audio()
	if audio == null:
		return
	audio.play_at(cue, _unit.global_position, db, PITCH[beat], "SFX", "clank", 1)
	if beat % 2 == 0:
		audio.play_at(cue, _unit.global_position, db + 3.0, 0.8 * PITCH[beat], "SFX", "grown_rattle", 1)


func _audio() -> Variant:
	var ctx = _unit.fleet.ctx if _unit.fleet != null else null
	var shown = ctx.root.get("presentation") if ctx != null and ctx.root != null else null
	return shown.get("audio") if shown != null else null
