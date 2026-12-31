extends RefCounted

const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")

const DIR := "res://assets/audio/world/"
const BUS := "Ambient"
const SILENT_DB := -60.0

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
	p.stream = s
	p.bus = BUS
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.max_distance = 0.0
	p.unit_size = float(r["unit_m"])
	p.pitch_scale = float(r.get("pitch", 1.0))
	p.set_meta("reach_m", float(r["reach_m"]))
	p.volume_db = float(r["db"])
	p.position = r.get("at", Vector3.ZERO)
	host.add_child(p)
	return p


static func tend(p: AudioStreamPlayer3D, base_db: float) -> float:
	var lens := p.get_viewport().get_camera_3d() if p.is_inside_tree() else null
	var dist := lens.global_position.distance_to(p.global_position) if lens != null else p.unit_size
	p.volume_db = base_db + falloff_db(dist, p.unit_size, float(p.get_meta("reach_m", 0.0)))
	return p.volume_db


static func one_shot(key: String, parent: Node, at: Vector3, extra_db := 0.0) -> AudioStreamPlayer3D:
	if parent == null or not parent.is_inside_tree() or stream(key) == null:
		return null
	var anchor := Node3D.new()
	anchor.name = "WorldSound_" + key
	parent.add_child(anchor)
	var p := voice(key, anchor)
	p.finished.connect(anchor.queue_free)
	strike(p, key, at, extra_db)
	return p


# Plays a voice that stands ready, from `at`.
static func strike(p: AudioStreamPlayer3D, key: String, at: Vector3, extra_db := 0.0) -> void:
	(p.get_parent() as Node3D).global_position = at
	tend(p, float(row(key)["db"]) + extra_db)
	p.play()
	heard(key, p)


static func heard(key: String, p: AudioStreamPlayer3D) -> void:
	if audio == null or not is_instance_valid(audio) or p == null or p.volume_db <= SILENT_DB:
		return
	audio.note_cue("world_fx", String(row(key).get("file", key)), p.volume_db, p.bus)


static func falloff_db(dist: float, unit: float, reach: float) -> float:
	if dist >= reach:
		return -80.0
	var fade := 1.0 - smoothstep(maxf(unit, reach * 0.75), reach, dist)
	return maxf(-80.0, linear_to_db(fade * minf(1.0, unit / maxf(dist, 0.001))))
