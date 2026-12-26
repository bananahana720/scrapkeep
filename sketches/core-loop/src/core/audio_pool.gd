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
const CROWD_FREE := 4
const CROWD_DB_PER_DOUBLING := 3.0
const CROWD_FLOOR_DB := -6.0

static var _slots: Array[Dictionary] = []
static var _last_played_ms: Dictionary = {}
static var _presence_groups: Dictionary = {}
static var _room_duck_db: float = 0.0
static var _clock_override_ms: int = -1
static var _stats: Dictionary = {}
static var _rng: RandomNumberGenerator = _make_rng()
static var _listener_pos: Vector3 = Vector3.ZERO
static var _has_listener_pos: bool = false
static var _time_scale: float = 1.0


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
	_listener_pos = Vector3.ZERO
	_has_listener_pos = false
	_time_scale = 1.0


static func set_listener_position(pos: Vector3) -> void:
	_listener_pos = pos
	_has_listener_pos = true


static func clear_listener_position() -> void:
	_listener_pos = Vector3.ZERO
	_has_listener_pos = false


static func set_time_scale(scale: float) -> void:
	_time_scale = clampf(scale, 0.25, 1.5)
	_prune_slots()
	for slot in _slots:
		if not bool(slot["active"]):
			continue
		var raw_player = slot.get("player")
		if is_instance_valid(raw_player):
			var player := raw_player as AudioStreamPlayer3D
			player.pitch_scale = maxf(float(slot.get("base_pitch", 1.0)) * _time_scale, 0.05)


static func time_scale() -> float:
	return _time_scale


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

	var bus_name := String(opts.get("bus", "SFX"))
	var unit_size := float(opts.get("unit_size", DEFAULT_UNIT_SIZE))
	var max_dist := float(opts.get("max_distance", DEFAULT_MAX_DISTANCE))
	var atten_model: AudioStreamPlayer3D.AttenuationModel = opts.get(
		"attenuation_model",
		AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE,
	) as AudioStreamPlayer3D.AttenuationModel
	var priority := int(opts.get("priority", 2 if bus_name == "CombatPriority" else 1))
	var allow_distant := bool(opts.get("allow_distant", false))
	var listener_pos: Variant = _resolve_listener_pos(parent, opts)
	if not allow_distant and atten_model != AudioStreamPlayer3D.ATTENUATION_DISABLED and max_dist > 0.0 and listener_pos is Vector3:
		if at.distance_squared_to(listener_pos as Vector3) >= max_dist * max_dist:
			_bump_stat("culled_distance")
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
		var victim_same := _steal_candidate(same_sound, listener_pos)
		same_sound.erase(victim_same)
		active_all.erase(victim_same)
		_release_slot(victim_same)
		_bump_stat("capped")

	while active_all.size() >= MAX_POOL_VOICES:
		var victim_any := _steal_candidate(active_all, listener_pos)
		var victim_prio := int(victim_any.get("priority", 1))
		if victim_prio > priority:
			_bump_stat("rejected_priority")
			return null
		if victim_prio == priority and listener_pos is Vector3:
			var lp := listener_pos as Vector3
			var incoming_d2 := at.distance_squared_to(lp)
			var victim_d2 := (victim_any.get("at", Vector3.ZERO) as Vector3).distance_squared_to(lp)
			if incoming_d2 > victim_d2 + 4.0:
				_bump_stat("rejected_priority")
				return null
		active_all.erase(victim_any)
		_release_slot(victim_any)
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

	var jitter_cents := float(opts.get("jitter_cents", 0.0))
	var jitter_db := float(opts.get("jitter_db", 0.0))
	var jitter := jitter_pitch_and_db(jitter_cents, jitter_db)
	var varied_base_db := base_db + jitter.y
	var live_sfx := 0
	for s in active_all:
		if String(s.get("bus", "SFX")) == "SFX":
			live_sfx += 1
	var c_db := crowd_db(live_sfx, priority) if bus_name == "SFX" else 0.0
	var effective_db := varied_base_db + c_db + (_room_duck_db if bus_name == "SFX" else 0.0)
	var varied_pitch := maxf(float(opts.get("pitch_scale", 1.0)) * jitter.x, 0.05)

	configure_spatial_player(player, stream_val, bus_name, effective_db, unit_size, max_dist, atten_model)
	player.name = String(opts.get("node_name", "Pooled_" + sound_id))
	player.pitch_scale = maxf(varied_pitch * _time_scale, 0.05)
	if opts.has("reach_m"):
		player.set_meta("reach_m", float(opts["reach_m"]))

	slot["sound"] = sound_id
	slot["bus"] = bus_name
	slot["base_db"] = varied_base_db
	slot["crowd_db"] = c_db
	slot["base_pitch"] = varied_pitch
	slot["priority"] = priority
	slot["at"] = at
	slot["started_ms"] = now
	slot["active"] = true
	_last_played_ms[sound_id] = now

	player.play()
	_bump_stat("played")
	return player


static func crowd_db(live_sfx: int, priority: int) -> float:
	if priority >= 2 or live_sfx <= CROWD_FREE:
		return 0.0
	return maxf(CROWD_FLOOR_DB, -CROWD_DB_PER_DOUBLING * log(float(live_sfx) / float(CROWD_FREE)) / log(2.0))


static func set_room_duck(duck_db: float) -> void:
	_room_duck_db = duck_db
	_prune_slots()
	for slot in _slots:
		if not bool(slot["active"]) or String(slot["bus"]) != "SFX":
			continue
		var raw_player = slot.get("player")
		if is_instance_valid(raw_player):
			var player := raw_player as AudioStreamPlayer3D
			var level := float(slot["base_db"]) + float(slot.get("crowd_db", 0.0)) + _room_duck_db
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
		"culled_distance": int(_stats.get("culled_distance", 0)),
		"rejected_priority": int(_stats.get("rejected_priority", 0)),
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
		"base_pitch": 1.0,
		"priority": 1,
		"at": Vector3.ZERO,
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


static func _resolve_listener_pos(parent: Node, opts: Dictionary) -> Variant:
	if opts.has("listener_pos") and opts["listener_pos"] is Vector3:
		return opts["listener_pos"] as Vector3
	if _has_listener_pos:
		return _listener_pos
	if parent != null and parent.is_inside_tree():
		var vp := parent.get_viewport()
		if vp != null:
			var listener := vp.get_audio_listener_3d()
			if listener != null and is_instance_valid(listener):
				return listener.global_position
			var cam := vp.get_camera_3d()
			if cam != null and is_instance_valid(cam):
				return cam.global_position
	return null


static func _steal_candidate(list: Array[Dictionary], listener_pos: Variant) -> Dictionary:
	var best: Dictionary = list[0]
	var has_lp := listener_pos is Vector3
	var lp: Vector3 = listener_pos as Vector3 if has_lp else Vector3.ZERO
	var best_prio := int(best.get("priority", 1))
	var best_d2 := (best.get("at", Vector3.ZERO) as Vector3).distance_squared_to(lp) if has_lp else 0.0
	var best_ms := int(best.get("started_ms", 0))
	for i in range(1, list.size()):
		var cand: Dictionary = list[i]
		var prio := int(cand.get("priority", 1))
		var d2 := (cand.get("at", Vector3.ZERO) as Vector3).distance_squared_to(lp) if has_lp else 0.0
		var ms := int(cand.get("started_ms", 0))
		var better := false
		if prio != best_prio:
			better = prio < best_prio
		elif has_lp and absf(d2 - best_d2) > 1.0:
			better = d2 > best_d2
		else:
			better = ms < best_ms
		if better:
			best = cand
			best_prio = prio
			best_d2 = d2
			best_ms = ms
	return best


static func _bump_stat(key: String) -> void:
	_stats[key] = int(_stats.get(key, 0)) + 1
