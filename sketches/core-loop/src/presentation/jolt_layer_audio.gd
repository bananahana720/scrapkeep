extends RefCounted

const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const AudioPool := preload("res://src/core/audio_pool.gd")

const DIR := "res://assets/audio/specials/jolt_layer_"
const TELL_LEAD := 1.0
const TRIM_DB := {"presence": -14.0, "tell": -4.0, "jam": -4.0, "fizzle": -4.0, "break": -3.0}
const UNIT_SIZE := 12.0
const MAX_DISTANCE := 70.0
const ONE_SHOT_GAP_MS := 60
const ONE_SHOT_VOICE_CAP := 2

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
	return FoleyAudio.spatial_player("Jolt_" + part, s, FoleyAudio.sfx_bus(), float(TRIM_DB.get(part, 0.0)), UNIT_SIZE, MAX_DISTANCE, host)


static func one_shot(part: String, parent: Node, at: Vector3) -> bool:
	var s := stream(part)
	if s == null:
		return false
	var bus := "CombatPriority" if (part == "tell" and AudioServer.get_bus_index("CombatPriority") >= 0) else FoleyAudio.sfx_bus()
	return AudioPool.play_one_shot(parent, at, s, "jolt_layer_" + part, {
		"bus": bus,
		"priority": 2 if part == "tell" else 1,
		"volume_db": float(TRIM_DB.get(part, 0.0)),
		"unit_size": UNIT_SIZE,
		"max_distance": MAX_DISTANCE,
		"min_gap_ms": ONE_SHOT_GAP_MS,
		"max_voices": ONE_SHOT_VOICE_CAP,
		"jitter_cents": 40.0,
		"jitter_db": 1.0,
		"node_name": "Jolt_" + part,
		"require_in_tree": false,
	}) != null
