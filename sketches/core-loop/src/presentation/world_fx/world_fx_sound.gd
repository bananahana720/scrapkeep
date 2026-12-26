extends RefCounted

const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const AudioPool := preload("res://src/core/audio_pool.gd")

const DIR := "res://assets/audio/world/"
const BUS := "Ambient"
const SILENT_DB := -60.0
const ONE_SHOT_GAP_MS := 60
const ONE_SHOT_VOICE_CAP := 2

static var audio = null
static var _streams := {}


static func reset_for_tests() -> void:
	audio = null
	_streams.clear()


static func row(key: String) -> Dictionary:
	return Specs.SOUNDS.get(key, {})


static func path(key: String) -> String:
	return DIR + String(row(key).get("file", key)) + ".wav"


static func stream(key: String) -> AudioStreamWAV:
	if _streams.has(key):
		return _streams[key]
	var r := row(key)
	var out: AudioStreamWAV = FoleyAudio.looped_wav(path(key), r["play"] == "loop") if not r.is_empty() else null
	_streams[key] = out
	return out


static func pcm(file: String) -> AudioStreamWAV:
	return FoleyAudio.wav(DIR + file + ".wav", true)


static func voice(key: String, host: Node3D) -> AudioStreamPlayer3D:
	var s := stream(key)
	if s == null or host == null:
		return null
	var r := row(key)
	var p := AudioStreamPlayer3D.new()
	p.name = "Sound_" + key
	AudioPool.configure_spatial_player(p, s, BUS, float(r["db"]), float(r["unit_m"]), 0.0, AudioStreamPlayer3D.ATTENUATION_DISABLED)
	p.set_meta("reach_m", float(r["reach_m"]))
	p.position = r.get("at", Vector3.ZERO)
	host.add_child(p)
	return p


static func _listener_node(node: Node) -> Node3D:
	if node == null or not node.is_inside_tree():
		return null
	var vp := node.get_viewport()
	if vp == null:
		return null
	var listener := vp.get_audio_listener_3d()
	if listener != null and is_instance_valid(listener):
		return listener
	return vp.get_camera_3d()


static func tend(p: AudioStreamPlayer3D, base_db: float) -> float:
	var ear := _listener_node(p)
	var dist := ear.global_position.distance_to(p.global_position) if ear != null else p.unit_size
	p.volume_db = base_db + falloff_db(dist, p.unit_size, float(p.get_meta("reach_m", 0.0)))
	p.max_db = p.volume_db
	return p.volume_db


static func one_shot(key: String, parent: Node, at: Vector3, extra_db := 0.0) -> AudioStreamPlayer3D:
	var s := stream(key)
	if parent == null or not parent.is_inside_tree() or s == null:
		return null
	var r := row(key)
	var unit_m := float(r["unit_m"])
	var reach_m := float(r["reach_m"])
	var ear := _listener_node(parent)
	var dist := ear.global_position.distance_to(at) if ear != null else unit_m
	var level := float(r["db"]) + extra_db + falloff_db(dist, unit_m, reach_m)
	if level <= SILENT_DB:
		return null
	var p := AudioPool.play_one_shot(parent, at, s, "world_fx:" + key, {
		"bus": BUS,
		"priority": 0,
		"volume_db": level,
		"unit_size": unit_m,
		"max_distance": 0.0,
		"attenuation_model": AudioStreamPlayer3D.ATTENUATION_DISABLED,
		"min_gap_ms": ONE_SHOT_GAP_MS,
		"max_voices": ONE_SHOT_VOICE_CAP,
		"jitter_cents": 60.0,
		"anchor_name": "WorldSound_" + key,
		"node_name": "Sound_" + key,
		"reach_m": reach_m,
	})
	if p != null:
		heard(key, p)
	return p


static func heard(key: String, p: AudioStreamPlayer3D) -> void:
	if audio == null or not is_instance_valid(audio) or p == null or p.volume_db <= SILENT_DB:
		return
	audio.note_cue("world_fx", String(row(key).get("file", key)), p.volume_db, p.bus)


static func falloff_db(dist: float, unit: float, reach: float) -> float:
	if dist >= reach:
		return -80.0
	var fade := 1.0 - smoothstep(maxf(unit, reach * 0.75), reach, dist)
	return maxf(-80.0, linear_to_db(fade * minf(1.0, unit / maxf(dist, 0.001))))
