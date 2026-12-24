extends RefCounted

const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")

const DIR := "res://assets/audio/specials/jolt_layer_"
const TELL_LEAD := 1.0
const TRIM_DB := {"presence": -14.0, "tell": -4.0, "jam": -4.0, "fizzle": -4.0, "break": -3.0}
const UNIT_SIZE := 12.0
const MAX_DISTANCE := 70.0

static var _streams := {}


static func reset_for_tests() -> void:
	_streams.clear()


static func path(part: String) -> String:
	return DIR + part + ".wav"


static func stream(part: String) -> AudioStreamWAV:
	if _streams.has(part):
		return _streams[part]
	var out := FoleyAudio.looped_wav(path(part), part == "presence")
	_streams[part] = out
	return out


static func player(part: String, host: Node3D) -> AudioStreamPlayer3D:
	var s := stream(part)
	if s == null or host == null:
		return null
	var bus := MixRows.lane_bus("warn") if part == "tell" else FoleyAudio.sfx_bus()
	return FoleyAudio.spatial_player("Jolt_" + part, s, bus, float(TRIM_DB.get(part, 0.0)), UNIT_SIZE, MAX_DISTANCE, host)


static func one_shot(part: String, parent: Node, at: Vector3) -> bool:
	if stream(part) == null:
		return false
	return FoleyAudio.play_one_shot_at(parent, at, func(anchor): return player(part, anchor), false) != null
