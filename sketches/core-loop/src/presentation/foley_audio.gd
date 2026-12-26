extends RefCounted

const AudioPool := preload("res://src/core/audio_pool.gd")

const DIR := "res://assets/audio/foley/"
const WHINE_LEAD := 2.0
const COLLAPSE_LAND := 0.12
const LOOPS := ["prop_crew_presence"]
const TRIM_DB := {"lift_cage_arrive": -4.0, "zipline_whine": -6.0, "zipline_snap": -4.0, "cave_in_rumble": -5.0,
	"cave_in_debris": -4.0, "prop_crew_presence": -14.0, "prop_crew_strain": -4.0, "prop_crew_collapse": -3.0}
const UNIT_SIZE := 12.0
const MAX_DISTANCE := 80.0
const ONE_SHOT_GAP_MS := 55
const ONE_SHOT_VOICE_CAP := 2
const WORLD_FOLEY_KINDS := ["valve", "gate", "contraption"]

static var _streams := {}


static func reset_for_tests() -> void:
	_streams.clear()


static func world_foley_id(world: int, kind: String) -> String:
	var w := clampi(world, 1, 3)
	var k := kind if kind in WORLD_FOLEY_KINDS else "contraption"
	return "foley_w%d_%s" % [w, k]


static func world_foley_stream(world: int, kind: String) -> AudioStreamWAV:
	var sfx_bank := preload("res://src/presentation/sfx_bank.gd")
	return sfx_bank.stream(world_foley_id(world, kind))


static func play_world_foley(world: int, kind: String, parent: Node, at: Vector3) -> bool:
	var id := world_foley_id(world, kind)
	var sfx_bank := preload("res://src/presentation/sfx_bank.gd")
	var s: AudioStreamWAV = sfx_bank.stream(id)
	if s == null:
		return false
	# World 3 foley is in KEYED_SOUNDS: keep pitch exact, apply subtle gain jitter only.
	var cents := 0.0 if clampi(world, 1, 3) == 3 else 50.0
	return AudioPool.play_one_shot(parent, at, s, id, {
		"bus": sfx_bus(),
		"priority": 0,
		"volume_db": sfx_bank.trim_db(id),
		"unit_size": UNIT_SIZE,
		"max_distance": MAX_DISTANCE,
		"min_gap_ms": ONE_SHOT_GAP_MS,
		"max_voices": ONE_SHOT_VOICE_CAP,
		"jitter_cents": cents,
		"jitter_db": 1.2,
		"node_name": "Foley_" + id,
	}) != null


static func path(id: String) -> String:
	return DIR + id + ".wav"


static func sfx_bus() -> String:
	return "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"


static func stream(id: String) -> AudioStreamWAV:
	if _streams.has(id):
		return _streams[id]
	var out := looped_wav(path(id), id in LOOPS)
	_streams[id] = out
	return out


static func looped_wav(p: String, should_loop := false) -> AudioStreamWAV:
	var out := wav(p)
	if out != null and should_loop:
		out = out.duplicate()
		out.loop_mode = AudioStreamWAV.LOOP_FORWARD
		out.loop_begin = 0
		out.loop_end = out.data.size() / (2 * (2 if out.stereo else 1))
	return out


static func wav(p: String, raw := false) -> AudioStreamWAV:
	if not raw and ResourceLoader.exists(p):
		return load(p) as AudioStreamWAV
	if FileAccess.file_exists(p):
		return from_riff(FileAccess.get_file_as_bytes(p))
	return null


static func from_riff(bytes: PackedByteArray) -> AudioStreamWAV:
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	var at := 12
	while at + 8 <= bytes.size():
		var tag := bytes.slice(at, at + 4).get_string_from_ascii()
		var size := bytes.decode_u32(at + 4)
		if tag == "fmt ":
			out.stereo = bytes.decode_u16(at + 10) == 2
			out.mix_rate = bytes.decode_u32(at + 12)
		elif tag == "data":
			out.data = bytes.slice(at + 8, at + 8 + size)
			return out
		at += 8 + size + (size & 1)
	return null


static func spatial_player(node_name: String, stream_val: AudioStream, bus_name: String, volume_db: float, unit_size: float, max_dist: float, host: Node3D = null) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	AudioPool.configure_spatial_player(p, stream_val, bus_name, volume_db, unit_size, max_dist)
	if host != null:
		host.add_child(p)
	return p


static func play_one_shot_at(parent: Node, at: Vector3, make_player: Callable, require_in_tree := true) -> AudioStreamPlayer3D:
	if parent == null or (require_in_tree and not parent.is_inside_tree()):
		return null
	var anchor := Node3D.new()
	parent.add_child(anchor)
	anchor.global_position = at
	var p: AudioStreamPlayer3D = make_player.call(anchor)
	if p == null:
		anchor.queue_free()
		return null
	p.finished.connect(anchor.queue_free)
	p.play()
	return p


static func player(id: String, host: Node3D) -> AudioStreamPlayer3D:
	var s := stream(id)
	if s == null or host == null:
		return null
	return spatial_player("Foley_" + id, s, sfx_bus(), float(TRIM_DB.get(id, 0.0)), UNIT_SIZE, MAX_DISTANCE, host)


static func one_shot(id: String, parent: Node, at: Vector3) -> bool:
	var s := stream(id)
	if s == null:
		return false
	return AudioPool.play_one_shot(parent, at, s, "foley:" + id, {
		"bus": sfx_bus(),
		"priority": 0,
		"volume_db": float(TRIM_DB.get(id, 0.0)),
		"unit_size": UNIT_SIZE,
		"max_distance": MAX_DISTANCE,
		"min_gap_ms": ONE_SHOT_GAP_MS,
		"max_voices": ONE_SHOT_VOICE_CAP,
		"jitter_cents": 50.0,
		"jitter_db": 1.2,
		"node_name": "Foley_" + id,
	}) != null
