extends RefCounted

# Centralized throttled, pooled 3D spatial audio helper.
# Lives in src/core/ so combat, build, world, and presentation layers can all
# share one bounded pool without upward layer imports or unmanaged AudioStreamPlayer3D spawns.

const MAX_POOL_VOICES := 16
const DEFAULT_MIN_GAP_MS := 50
const DEFAULT_VOICE_CAP := 2
const DEFAULT_UNIT_SIZE := 10.0
const DEFAULT_MAX_DISTANCE := 65.0
const DEFAULT_FILTER_CUTOFF_HZ := 5000.0
const DEFAULT_FILTER_DB := -24.0
const SILENT_DB := -60.0
const PRESENCE_CAP := 2
const JITTER_RNG_SEED := 0x5C8A9

static var _slots: Array[Dictionary] = []
static var _last_played_ms: Dictionary = {}
static var _presence_groups: Dictionary = {}
static var _room_duck_db: float = 0.0
static var _clock_override_ms: int = -1
static var _stats: Dictionary = {}
static var _rng: RandomNumberGenerator = _make_rng()


static func _make_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = JITTER_RNG_SEED
	return rng


static func reset_for_tests() -> void:
	for slot in _slots:
		var raw_player = slot.get("player")
		if is_instance_valid(raw_player):
			var player := raw_player as AudioStreamPlayer3D
			player.stop()
			player.stream = null
		var raw_anchor = slot.get("anchor")
		if is_instance_valid(raw_anchor):
			(raw_anchor as Node3D).queue_free()
	_slots.clear()
	_last_played_ms.clear()
	_presence_groups.clear()
	_room_duck_db = 0.0
	_clock_override_ms = -1
	_stats.clear()
	_rng = _make_rng()


static func jitter_pitch_and_db(cents: float, db: float) -> Vector2:
	var pitch_mult := 1.0
	if cents > 0.0:
		var c := _rng.randf_range(-cents, cents)
		pitch_mult = pow(2.0, c / 1200.0)
	var db_offset := _rng.randf_range(-db, db) if db > 0.0 else 0.0
	return Vector2(pitch_mult, db_offset)


static func now_ms() -> int:
	return _clock_override_ms if _clock_override_ms >= 0 else Time.get_ticks_msec()


static func set_clock_ms(ms: int) -> void:
	_clock_override_ms = ms


static func advance_clock_ms(delta_ms: int) -> void:
	if _clock_override_ms < 0:
		_clock_override_ms = Time.get_ticks_msec()
	_clock_override_ms += delta_ms


static func configure_spatial_player(
	p: AudioStreamPlayer3D,
	stream_val: AudioStream,
	bus_name: String,
	volume_db: float,
	unit_size: float = DEFAULT_UNIT_SIZE,
	max_dist: float = DEFAULT_MAX_DISTANCE,
	attenuation_model: AudioStreamPlayer3D.AttenuationModel = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE,
) -> AudioStreamPlayer3D:
	if p == null:
		return null
	p.stream = stream_val
	p.bus = bus_name
	p.volume_db = volume_db
	# Clamp max_db to volume_db so near-camera sources never boost up to Godot's +3 dB default.
	p.max_db = volume_db
	p.attenuation_model = attenuation_model
	p.unit_size = maxf(unit_size, 0.5)
	p.max_distance = 0.0 if attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED else maxf(max_dist, 1.0)
	p.attenuation_filter_cutoff_hz = DEFAULT_FILTER_CUTOFF_HZ
	p.attenuation_filter_db = DEFAULT_FILTER_DB
	p.max_polyphony = 1
	p.autoplay = false
	return p


static func play_one_shot(
	parent: Node,
	at: Vector3,
	stream_val: AudioStream,
	sound_id: String,
	opts: Dictionary = {},
) -> AudioStreamPlayer3D:
	var require_in_tree := bool(opts.get("require_in_tree", true))
	if parent == null or stream_val == null or (require_in_tree and not parent.is_inside_tree()):
		return null

	var base_db := float(opts.get("volume_db", 0.0))
	var allow_silent := bool(opts.get("allow_silent", false))
	if not allow_silent and base_db <= SILENT_DB:
		_bump_stat("culled")
		return null

	_prune_slots()

	var now := now_ms()
	var min_gap_ms := int(opts.get("min_gap_ms", DEFAULT_MIN_GAP_MS))
	if min_gap_ms > 0 and _last_played_ms.has(sound_id) and (now - int(_last_played_ms[sound_id])) < min_gap_ms:
		_bump_stat("throttled")
		return null

	var max_voices := maxi(int(opts.get("max_voices", DEFAULT_VOICE_CAP)), 1)
	var same_sound: Array[Dictionary] = []
	var active_all: Array[Dictionary] = []
	for slot in _slots:
		if not bool(slot["active"]):
			continue
		active_all.append(slot)
		if String(slot["sound"]) == sound_id:
			same_sound.append(slot)

	while same_sound.size() >= max_voices:
		var oldest_same := _oldest_slot(same_sound)
		same_sound.erase(oldest_same)
		active_all.erase(oldest_same)
		_release_slot(oldest_same)
		_bump_stat("capped")

	while active_all.size() >= MAX_POOL_VOICES:
		var oldest_any := _oldest_slot(active_all)
		active_all.erase(oldest_any)
		_release_slot(oldest_any)
		_bump_stat("evicted")

	var slot := _acquire_slot(parent)
	if slot.is_empty():
		return null

	var anchor: Node3D = slot["anchor"] as Node3D
	var player: AudioStreamPlayer3D = slot["player"] as AudioStreamPlayer3D
	var anchor_name := String(opts.get("anchor_name", ""))
	if anchor_name != "":
		anchor.name = anchor_name
	else:
		anchor.name = "AudioPoolSlot"
	anchor.global_position = at

	var bus_name := String(opts.get("bus", "SFX"))
	var unit_size := float(opts.get("unit_size", DEFAULT_UNIT_SIZE))
	var max_dist := float(opts.get("max_distance", DEFAULT_MAX_DISTANCE))
	var atten_model: AudioStreamPlayer3D.AttenuationModel = opts.get(
		"attenuation_model",
		AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE,
	) as AudioStreamPlayer3D.AttenuationModel
	var jitter_cents := float(opts.get("jitter_cents", 0.0))
	var jitter_db := float(opts.get("jitter_db", 0.0))
	var jitter := jitter_pitch_and_db(jitter_cents, jitter_db)
	var varied_base_db := base_db + jitter.y
	var effective_db := varied_base_db + (_room_duck_db if bus_name == "SFX" else 0.0)

	configure_spatial_player(player, stream_val, bus_name, effective_db, unit_size, max_dist, atten_model)
	player.name = String(opts.get("node_name", "Pooled_" + sound_id))
	player.pitch_scale = maxf(float(opts.get("pitch_scale", 1.0)) * jitter.x, 0.05)
	if opts.has("reach_m"):
		player.set_meta("reach_m", float(opts["reach_m"]))

	slot["sound"] = sound_id
	slot["bus"] = bus_name
	slot["base_db"] = varied_base_db
	slot["started_ms"] = now
	slot["active"] = true
	_last_played_ms[sound_id] = now

	player.play()
	_bump_stat("played")
	return player


static func set_room_duck(duck_db: float) -> void:
	_room_duck_db = duck_db
	_prune_slots()
	for slot in _slots:
		if not bool(slot["active"]) or String(slot["bus"]) != "SFX":
			continue
		var raw_player = slot.get("player")
		if is_instance_valid(raw_player):
			var player := raw_player as AudioStreamPlayer3D
			var level := float(slot["base_db"]) + _room_duck_db
			player.volume_db = level
			player.max_db = level


static func register_presence(group_id: String, player: AudioStreamPlayer3D) -> void:
	if player == null or not is_instance_valid(player):
		return
	var group: Array = _presence_groups.get(group_id, [])
	if not group.has(player):
		group.append(player)
	_presence_groups[group_id] = group


static func unregister_presence(group_id: String, player: AudioStreamPlayer3D) -> void:
	if not _presence_groups.has(group_id):
		return
	var group: Array = _presence_groups[group_id]
	group.erase(player)
	if group.is_empty():
		_presence_groups.erase(group_id)


static func tend_presence(group_id: String, origin: Vector3, cap: int = PRESENCE_CAP) -> int:
	if not _presence_groups.has(group_id):
		return 0
	var raw: Array = _presence_groups[group_id]
	var alive: Array = []
	for p in raw:
		if is_instance_valid(p) and (p as Node).is_inside_tree():
			alive.append(p)
	_presence_groups[group_id] = alive
	if alive.is_empty():
		return 0
	var ranked: Array = []
	for p in alive:
		var sp := p as AudioStreamPlayer3D
		var d2 := origin.distance_squared_to(sp.global_position)
		ranked.append({"player": sp, "d2": d2, "id": sp.get_instance_id()})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := float(a["d2"])
		var db := float(b["d2"])
		if not is_equal_approx(da, db):
			return da < db
		return int(a["id"]) < int(b["id"])
	)
	var limit := maxi(cap, 0)
	var playing_count := 0
	for i in ranked.size():
		var sp: AudioStreamPlayer3D = ranked[i]["player"] as AudioStreamPlayer3D
		var allow := i < limit
		if allow:
			if not sp.playing:
				sp.play()
			playing_count += 1
		elif sp.playing:
			sp.stop()
	return playing_count


static func active_count(sound_id: String = "") -> int:
	_prune_slots()
	var count := 0
	for slot in _slots:
		if not bool(slot["active"]):
			continue
		if sound_id == "" or String(slot["sound"]) == sound_id:
			count += 1
	return count


static func pool_size() -> int:
	_prune_slots()
	return _slots.size()


static func stats() -> Dictionary:
	return {
		"played": int(_stats.get("played", 0)),
		"reused": int(_stats.get("reused", 0)),
		"throttled": int(_stats.get("throttled", 0)),
		"capped": int(_stats.get("capped", 0)),
		"evicted": int(_stats.get("evicted", 0)),
		"culled": int(_stats.get("culled", 0)),
		"active": active_count(),
		"pool_size": pool_size(),
	}


static func _acquire_slot(parent: Node) -> Dictionary:
	for slot in _slots:
		var raw_parent = slot.get("parent")
		var raw_anchor = slot.get("anchor")
		var raw_player = slot.get("player")
		if not bool(slot["active"]) and is_instance_valid(raw_parent) and raw_parent == parent and is_instance_valid(raw_anchor) and is_instance_valid(raw_player):
			_bump_stat("reused")
			return slot
	if _slots.size() >= MAX_POOL_VOICES:
		for i in _slots.size():
			var idle_slot: Dictionary = _slots[i]
			if not bool(idle_slot["active"]):
				var old_player = idle_slot.get("player")
				if is_instance_valid(old_player):
					var p := old_player as AudioStreamPlayer3D
					p.stop()
					p.stream = null
				var old_anchor = idle_slot.get("anchor")
				if is_instance_valid(old_anchor):
					(old_anchor as Node3D).queue_free()
				_slots.remove_at(i)
				break
	var anchor := Node3D.new()
	anchor.name = "AudioPoolSlot"
	parent.add_child(anchor)
	var player := AudioStreamPlayer3D.new()
	anchor.add_child(player)
	var slot := {
		"anchor": anchor,
		"player": player,
		"parent": parent,
		"sound": "",
		"bus": "SFX",
		"base_db": 0.0,
		"started_ms": 0,
		"active": false,
	}
	player.finished.connect(func() -> void:
		_release_slot(slot)
	)
	_slots.append(slot)
	return slot


static func _release_slot(slot: Dictionary) -> void:
	slot["active"] = false
	slot["sound"] = ""
	var raw_player = slot.get("player")
	if is_instance_valid(raw_player):
		var player := raw_player as AudioStreamPlayer3D
		if player.playing:
			player.stop()
		player.stream = null
	var raw_anchor = slot.get("anchor")
	if is_instance_valid(raw_anchor):
		(raw_anchor as Node3D).name = "AudioPoolSlot"


static func _prune_slots() -> void:
	var i := _slots.size() - 1
	while i >= 0:
		var slot: Dictionary = _slots[i]
		var raw_anchor = slot.get("anchor")
		var raw_player = slot.get("player")
		var raw_parent = slot.get("parent")
		if not is_instance_valid(raw_anchor) or not is_instance_valid(raw_player) or not is_instance_valid(raw_parent):
			if is_instance_valid(raw_player):
				var p := raw_player as AudioStreamPlayer3D
				p.stop()
				p.stream = null
			if is_instance_valid(raw_anchor):
				(raw_anchor as Node3D).queue_free()
			_slots.remove_at(i)
		elif bool(slot["active"]) and not (raw_player as AudioStreamPlayer3D).playing:
			_release_slot(slot)
		i -= 1


static func _oldest_slot(list: Array[Dictionary]) -> Dictionary:
	var oldest: Dictionary = list[0]
	for i in range(1, list.size()):
		if int(list[i]["started_ms"]) < int(oldest["started_ms"]):
			oldest = list[i]
	return oldest


static func _bump_stat(key: String) -> void:
	_stats[key] = int(_stats.get(key, 0)) + 1
