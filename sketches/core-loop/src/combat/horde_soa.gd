extends RefCounted

# While they are few (core/crowd_pace.gd) or beside an awake Warden or boss, so many of them take every step in full,
# wherever they stand. In any other crowd only those do that are near the ball or need it. The rest is paid like a distant
# one and still drawn whole.
const FULL_STEPS := 8
# So near to the ball each does, however many they are: here they touch it, hold it and make way for it.
const FULL_WITHIN_M := 8.0
const EnemyBase := preload("res://src/combat/enemy.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
# TURNED of ground_squares.gd: a square of the ground that is split from its north-west to its south-east corner.
const TURNED_SQUARE := 4

const FLAG_ALIVE := EnemyBase.SOA_FLAG_ALIVE
# Out past the first distance a machine that is drawn in full steps more rarely, inside the second it is itself again.
const AFAR_M := 70.0
const AFAR_BACK_M := 60.0
const FLAG_PRIORITY := EnemyBase.SOA_FLAG_PRIORITY
const FLAG_STD_FAR := EnemyBase.SOA_FLAG_STD_FAR
const FLAG_CHASER := EnemyBase.SOA_FLAG_CHASER
const FLAG_SWARM := EnemyBase.SOA_FLAG_SWARM
const FLAG_CROWD_STEER := EnemyBase.SOA_FLAG_CROWD_STEER
const FLAG_STEERS_MESH := EnemyBase.SOA_FLAG_STEERS_MESH
const FLAG_FLAT_PARENT := EnemyBase.SOA_FLAG_FLAT_PARENT
const FLAG_FLANKER := EnemyBase.SOA_FLAG_FLANKER
const FLAG_BATCHED := EnemyBase.SOA_FLAG_BATCHED
const FLAG_CLIPS_READY := EnemyBase.SOA_FLAG_CLIPS_READY
const FLAG_CAN_FAST := EnemyBase.SOA_FLAG_CAN_FAST
const FLAG_PROXIED := EnemyBase.SOA_FLAG_PROXIED
const FLAG_BAITED := EnemyBase.SOA_FLAG_BAITED
const FLAG_SOAKED := EnemyBase.SOA_FLAG_SOAKED
const FLAG_FROZEN := EnemyBase.SOA_FLAG_FROZEN
const FLAG_CHASER_CHASE := EnemyBase.SOA_FLAG_CHASER_CHASE
const FLAG_CHASER_LUNGE := EnemyBase.SOA_FLAG_CHASER_LUNGE
const FLAG_CAN_RALLY := EnemyBase.SOA_FLAG_CAN_RALLY
const FLAG_CUSTOM_PROXY_XF := EnemyBase.SOA_FLAG_CUSTOM_PROXY_XF
const FLAG_HAS_TERRAIN := EnemyBase.SOA_FLAG_HAS_TERRAIN
const FLAG_ON_FLOOR := EnemyBase.SOA_FLAG_ON_FLOOR
const FLAG_PLAYER_TARGET := EnemyBase.SOA_FLAG_PLAYER_TARGET
const FLAG_FLOW_LIVE := EnemyBase.SOA_FLAG_FLOW_LIVE
const FLAG_HAS_MOVE_IDX := EnemyBase.SOA_FLAG_HAS_MOVE_IDX
const FLAG_CUSTOM_MID := EnemyBase.SOA_FLAG_CUSTOM_MID
const FLAG_HOVER_FAR := EnemyBase.SOA_FLAG_HOVER_FAR

# Native C++ HordeStepperNative event codes (matched to native/horde_stepper/horde_stepper.cpp)
const EVT_NEAR_NATIVE_DUE := 1
const EVT_NEAR_DUE := 2
const EVT_NEAR_SLOPE_FB := 3
const EVT_SYNC_RATE := 4
const EVT_LOD_DUE := 5
const EVT_SWARM_DUE := 6
const EVT_MID_CUSTOM := 7
const EVT_CUSTOM_TARGET := 8
const EVT_SOAKED := 9
const EVT_FLASH_PAINT := 10
const EVT_YAW_CUSTOM := 11
const EVT_RELOCATE := 12
const EVT_MM_CUSTOM := 13
const EVT_BATCH_DIRTY := 14
const EVT_NODE_DEAD := 15

const FAR_SPEED := 4.5
const GRAVITY := EnemyBase.GRAVITY
const CELL_SIZE := 8.0
const INV_CELL := 1.0 / CELL_SIZE
const HASH_BUCKETS := 256
const HASH_MASK := HASH_BUCKETS - 1

# Chaser rank approach constants (matched to chaser.gd)
const CHASER_ROW_DEPTH := 2.6
const CHASER_SHOULDER := 1.05
const CHASER_SHOULDER_SEARCH := 5.4
const CHASER_PROXY_SPACING := 2.65
const CHASER_FAR_RANK_TICKS := 16

# Swarm remnant hover constants (matched to swarm_remnant.gd)
const SWARM_HOVER := 0.3
const SWARM_HOVER_HIGH := 3.4
const SWARM_CLIMB := 6.0
const SWARM_STATE_DIVING := 2

# Winch drone hover constants (matched to winch_drone.gd)
const WINCH_HOVER := 5.5
const WINCH_CLIMB := 4.0

# Analytic NEAR slope limit: tan(60 deg)
const NEAR_MAX_SLOPE := 1.7320508

# Native Option B extension handle (loaded if registered by GDExtension and not disabled)
var _native_checked := false
var _native_stepper: Object = null
var native_disabled := false
var _native_synced := false
var _native_active := false
var _hf_ground: Variant = null
var _hf_revision := -1
var _hf_offsets: Array[float] = []
var _hf_ready := false
var _hf_refused := false
var _sync_f := PackedFloat32Array()
var _sync_i := PackedInt32Array()
var _dirty_queue := PackedInt32Array()
var _dirty_mark := PackedByteArray()

# Persistent dense Structure-of-Arrays mob table (public so EnemyBase.soa_pull_into writes in 1 call)
var count := 0
var nodes: Array[EnemyBase] = []
var pos_x := PackedFloat32Array()
var pos_y := PackedFloat32Array()
var pos_z := PackedFloat32Array()
var vel_x := PackedFloat32Array()
var vel_y := PackedFloat32Array()
var vel_z := PackedFloat32Array()
var steer_x := PackedFloat32Array()
var steer_z := PackedFloat32Array()
var sep_x := PackedFloat32Array()
var sep_z := PackedFloat32Array()
var shoulder_x := PackedFloat32Array()
var shoulder_z := PackedFloat32Array()
var half_h := PackedFloat32Array()
var radius := PackedFloat64Array()
var yaw := PackedFloat32Array()
var flash := PackedFloat32Array()
var flash_dur := PackedFloat32Array()
var flash_mix := PackedFloat32Array()
var flash_peak := PackedFloat32Array()
var pending_acc := PackedFloat64Array()
var bait_acc := PackedFloat64Array()
var dist_sq := PackedFloat32Array()
var tier := PackedByteArray()
var flags := PackedInt32Array()
var serial := PackedInt32Array()
var rank := PackedInt32Array()
var last_tick := PackedInt32Array()
var manual_frame := PackedInt32Array()
var shoulder_tick := PackedInt32Array()
var proxy_slot := PackedInt32Array()
var batch_id := PackedInt32Array()
var spatial_cx := PackedInt32Array()
var spatial_cz := PackedInt32Array()
var swarm_id := PackedInt32Array()
var wing_state := PackedInt32Array()
var sw_fwd := PackedFloat32Array()
var sw_side := PackedFloat32Array()
var flash_dirty := PackedByteArray()
var clock_dirty := PackedByteArray()

# Flat spatial hash (zero Dictionary/Array allocations per tick)
var _cell_head := PackedInt32Array()
var _cell_next := PackedInt32Array()
var _cell_cx := PackedInt32Array()
var _cell_cz := PackedInt32Array()

# Archetype MultiMesh batch table (indices stored in batch_id)
var _batches: Array[InstanceBuffer] = []
var _batch_map: Dictionary = {}
var _batch_dirty := PackedByteArray()
var _batch_strides := PackedInt32Array()
var _batch_bufs: Array = []

# Unique Swarm rack table (stepped once per rack per tick)
var _swarms: Array = []
var _swarm_map: Dictionary = {}
var _swarm_state := PackedInt32Array()
var _swarm_high := PackedByteArray()
var _swarm_data := PackedFloat32Array()
var _last_ball_spd := 0.0

# Per-tick staging buffers for bulk terrain.heights() and MultiMesh packing
var _fast_idx := PackedInt32Array()
var _fast_dt := PackedFloat64Array()
var _fast_mode := PackedByteArray() # 0=FAR/MID grounded, 2=SWARM hover, 3=WINCH hover far
var _fast_xz := PackedVector2Array()
var _fast_base_y := PackedFloat32Array()
var _fast_orig_x := PackedFloat32Array()
var _fast_orig_z := PackedFloat32Array()
var _mm_idx := PackedInt32Array()
var _rank_keys := PackedInt64Array()

# Persistent Combat roster bookkeeping
var _node_to_idx: Dictionary = {}
var _last_enemy_count := -1
var _full_within := FULL_WITHIN_M
var _last_rank_tick := -100
var _last_rank_ball := Vector3.INF
var _last_uncloaked := true
var _firm_key := Vector3i.ZERO
var _near_indices := PackedInt32Array()
var _mid_indices := PackedInt32Array()


func _init() -> void:
	_cell_head.resize(HASH_BUCKETS)
	_sync_f.resize(21)
	_sync_i.resize(12)


func mark_dirty(i: int) -> void:
	# The script path scans soa_dirty directly. Only the native step drains this queue.
	if not _native_synced:
		return
	if i >= 0 and i < _dirty_mark.size() and _dirty_mark[i] == 0:
		_dirty_mark[i] = 1
		_dirty_queue.append(i)


func native_stepper() -> Object:
	if native_disabled:
		return null
	if not _native_checked:
		_native_checked = true
		if OS.get_environment("HORDE_NATIVE") == "0" or "--horde-native=0" in OS.get_cmdline_user_args():
			_native_stepper = null
		elif ClassDB.class_exists(&"HordeStepperNative"):
			_native_stepper = ClassDB.instantiate(&"HordeStepperNative")
	return _native_stepper


func is_native_active() -> bool:
	return _native_active


func clear() -> void:
	for i in count:
		var eb := nodes[i]
		if is_instance_valid(eb):
			flush_clocks_to(i, eb)
			eb.soa_unbind()
	count = 0
	nodes.clear()
	_node_to_idx.clear()
	_batches.clear()
	_batch_map.clear()
	_batch_dirty.clear()
	_batch_strides.clear()
	_batch_bufs.clear()
	_swarms.clear()
	_swarm_map.clear()
	_swarm_state.clear()
	_swarm_high.clear()
	_swarm_data.clear()
	_near_indices.clear()
	_mid_indices.clear()
	_last_enemy_count = -1
	_last_rank_tick = -100
	_last_rank_ball = Vector3.INF
	_last_uncloaked = true
	_native_synced = false
	_native_active = false
	_hf_ground = null
	_hf_revision = -1
	_hf_offsets.clear()
	_hf_ready = false
	_hf_refused = false
	_dirty_queue.clear()
	_dirty_mark.fill(0)


func remove_node(eb: EnemyBase) -> void:
	var idx_var: Variant = _node_to_idx.get(eb)
	if idx_var == null:
		return
	var i := int(idx_var)
	_node_to_idx.erase(eb)
	if i < 0 or i >= count or nodes[i] != eb:
		return
	if is_instance_valid(eb):
		flush_clocks_to(i, eb)
		eb.soa_unbind()
	# Pool reuse can precede the next rerank after other enemies were freed.
	var last := count - 1
	while last > i and not is_instance_valid(nodes[last]):
		_node_to_idx.erase(nodes[last])
		_remap_index_list(_near_indices, last, last)
		_remap_index_list(_mid_indices, last, last)
		last -= 1
	if i != last:
		_move_slot(i, last)
	count = last
	if nodes.size() > count:
		nodes.resize(count)
	_remap_index_list(_near_indices, i, last)
	_remap_index_list(_mid_indices, i, last)


static func _remap_index_list(arr: PackedInt32Array, removed: int, moved_from: int) -> void:
	var w := 0
	for k in arr.size():
		var v := arr[k]
		if v == removed:
			continue
		if v == moved_from:
			v = removed
		arr[w] = v
		w += 1
	if w != arr.size():
		arr.resize(w)


func register_spawned(eb: EnemyBase, player_ref: Variant, flow_cb: Callable, uncloaked: bool) -> void:
	if count == 0 or not is_instance_valid(eb) or eb.is_dead():
		return
	var existing: Variant = _node_to_idx.get(eb)
	if existing != null:
		var ei := int(existing)
		if ei >= 0 and ei < count and nodes[ei] == eb:
			_pull_node(ei, eb, player_ref, flow_cb, uncloaked)
			return
	var w := count
	count += 1
	_ensure_capacity(count)
	if w >= nodes.size():
		nodes.append(eb)
	else:
		nodes[w] = eb
	_node_to_idx[eb] = w
	_pull_node(w, eb, player_ref, flow_cb, uncloaked)
	if tier[w] == EnemyBase.LodTier.MID:
		_mid_indices.append(w)
	elif tier[w] == EnemyBase.LodTier.NEAR:
		_near_indices.append(w)


func _ensure_capacity(need: int) -> void:
	if pos_x.size() >= need:
		return
	var cap := maxi(64, pos_x.size())
	while cap < need:
		cap *= 2
	pos_x.resize(cap)
	pos_y.resize(cap)
	pos_z.resize(cap)
	vel_x.resize(cap)
	vel_y.resize(cap)
	vel_z.resize(cap)
	steer_x.resize(cap)
	steer_z.resize(cap)
	sep_x.resize(cap)
	sep_z.resize(cap)
	shoulder_x.resize(cap)
	shoulder_z.resize(cap)
	half_h.resize(cap)
	radius.resize(cap)
	yaw.resize(cap)
	flash.resize(cap)
	flash_dur.resize(cap)
	flash_mix.resize(cap)
	flash_peak.resize(cap)
	pending_acc.resize(cap)
	bait_acc.resize(cap)
	dist_sq.resize(cap)
	tier.resize(cap)
	flags.resize(cap)
	serial.resize(cap)
	rank.resize(cap)
	last_tick.resize(cap)
	manual_frame.resize(cap)
	shoulder_tick.resize(cap)
	proxy_slot.resize(cap)
	batch_id.resize(cap)
	spatial_cx.resize(cap)
	spatial_cz.resize(cap)
	swarm_id.resize(cap)
	wing_state.resize(cap)
	sw_fwd.resize(cap)
	sw_side.resize(cap)
	flash_dirty.resize(cap)
	clock_dirty.resize(cap)
	_cell_next.resize(cap)
	_cell_cx.resize(cap)
	_cell_cz.resize(cap)
	_dirty_mark.resize(cap)


func _batch_index(buf: InstanceBuffer) -> int:
	if buf == null:
		return -1
	var existing: Variant = _batch_map.get(buf)
	if existing != null:
		return int(existing)
	var idx := _batches.size()
	_batches.append(buf)
	_batch_map[buf] = idx
	_batch_dirty.append(0)
	_batch_strides.append(buf.buffer_stride())
	_batch_bufs.append(null)
	return idx


# Every rack that has had a drone in the table since it was last cleared, some of them empty by now.
func racks() -> Array:
	return _swarms


func _swarm_index(sw: Variant) -> int:
	if sw == null:
		return -1
	var existing: Variant = _swarm_map.get(sw)
	if existing != null:
		return int(existing)
	var idx := _swarms.size()
	_swarms.append(sw)
	_swarm_map[sw] = idx
	_swarm_state.append(0)
	_swarm_high.append(0)
	_swarm_data.resize((idx + 1) * 6)
	return idx


func flush_clocks_to(i: int, eb: EnemyBase) -> void:
	if i < 0 or i >= count or nodes[i] != eb:
		return
	if _native_active and _native_stepper != null:
		var fl: PackedFloat64Array = _native_stepper.call("read_slot_flush", i)
		if not fl.is_empty():
			pos_x[i] = float(fl[13])
			pos_y[i] = float(fl[14])
			pos_z[i] = float(fl[15])
			vel_x[i] = float(fl[5])
			vel_y[i] = float(fl[6])
			vel_z[i] = float(fl[7])
			steer_x[i] = float(fl[8])
			steer_z[i] = float(fl[9])
			shoulder_x[i] = float(fl[10])
			shoulder_z[i] = float(fl[11])
			shoulder_tick[i] = int(fl[12])
			last_tick[i] = int(fl[0])
			manual_frame[i] = int(fl[0])
			flash[i] = float(fl[3])
			if fl.size() >= 18:
				wing_state[i] = int(fl[17])
			if fl.size() >= 19:
				yaw[i] = float(fl[18])
			eb.soa_apply_clocks(int(fl[0]), fl[1], fl[2], float(fl[3]), fl[4] != 0.0,
				float(fl[5]), float(fl[6]), float(fl[7]), float(fl[8]), float(fl[9]),
				float(fl[10]), float(fl[11]), int(fl[12]))
			if (flags[i] & FLAG_STEERS_MESH) != 0 and fl.size() >= 19:
				eb.soa_set_far_yaw(yaw[i])
			if (flags[i] & FLAG_SWARM) != 0:
				eb.soa_apply_swarm_flight(Vector3(steer_x[i], 0.0, steer_z[i]), wing_state[i])
		return
	if clock_dirty[i] == 0 and flash_dirty[i] == 0:
		return
	var has_fl := flash_dirty[i] != 0
	clock_dirty[i] = 0
	flash_dirty[i] = 0
	var pend := pending_acc[i]
	var bait_d := bait_acc[i]
	pending_acc[i] = 0.0
	bait_acc[i] = 0.0
	eb.soa_apply_clocks(last_tick[i], pend, bait_d, flash[i], has_fl,
		vel_x[i], vel_y[i], vel_z[i], steer_x[i], steer_z[i],
		shoulder_x[i], shoulder_z[i], shoulder_tick[i])
	if (flags[i] & FLAG_SWARM) != 0:
		eb.soa_apply_swarm_flight(Vector3(steer_x[i], 0.0, steer_z[i]), wing_state[i])


func _push_slot_to_native(native: Object, i: int, eb: EnemyBase) -> void:
	_sync_f[0] = pos_x[i]
	_sync_f[1] = pos_y[i]
	_sync_f[2] = pos_z[i]
	_sync_f[3] = vel_x[i]
	_sync_f[4] = vel_y[i]
	_sync_f[5] = vel_z[i]
	_sync_f[6] = steer_x[i]
	_sync_f[7] = steer_z[i]
	_sync_f[8] = sep_x[i]
	_sync_f[9] = sep_z[i]
	_sync_f[10] = shoulder_x[i]
	_sync_f[11] = shoulder_z[i]
	_sync_f[12] = half_h[i]
	_sync_f[13] = radius[i]
	_sync_f[14] = yaw[i]
	_sync_f[15] = flash[i]
	_sync_f[16] = flash_dur[i]
	_sync_f[17] = flash_mix[i]
	_sync_f[18] = flash_peak[i]
	_sync_f[19] = sw_fwd[i]
	_sync_f[20] = sw_side[i]
	_sync_i[0] = flags[i]
	_sync_i[1] = serial[i]
	_sync_i[2] = rank[i]
	_sync_i[3] = last_tick[i]
	_sync_i[4] = manual_frame[i]
	_sync_i[5] = shoulder_tick[i]
	_sync_i[6] = proxy_slot[i]
	_sync_i[7] = batch_id[i]
	_sync_i[8] = spatial_cx[i]
	_sync_i[9] = spatial_cz[i]
	_sync_i[10] = swarm_id[i]
	_sync_i[11] = wing_state[i]
	var mesh := eb.soa_steers_mesh()
	var mid := mesh.get_instance_id() if (mesh != null and is_instance_valid(mesh)) else 0
	native.call("sync_slot", i, eb.get_instance_id(), mid, int(tier[i]), _sync_f, _sync_i, radius[i])


func _pull_node(i: int, eb: EnemyBase, player_ref: Variant, flow_cb: Callable, uncloaked: bool) -> void:
	var f := eb.soa_pull_into(self, i, player_ref, flow_cb, uncloaked)
	clock_dirty[i] = 0
	flash_dirty[i] = 0
	if i < _dirty_mark.size():
		_dirty_mark[i] = 0
	if (f & FLAG_PROXIED) != 0:
		batch_id[i] = _batch_index(eb.soa_proxy_buffer())
	else:
		batch_id[i] = -1
	if (f & FLAG_SWARM) != 0:
		var sw: Variant = eb.get("swarm")
		swarm_id[i] = _swarm_index(sw)
		wing_state[i] = eb.soa_swarm_state()
		var fl_v := eb.soa_swarm_flight()
		steer_x[i] = fl_v.x
		steer_z[i] = fl_v.z
		if sw != null:
			var rows_arr: Array = sw.rows
			var idx_in: int = int(eb.get("index"))
			var row := 0
			while row < rows_arr.size() and idx_in >= int(rows_arr[row]):
				idx_in -= int(rows_arr[row])
				row += 1
			var in_row := int(rows_arr[mini(row, rows_arr.size() - 1)]) if not rows_arr.is_empty() else 1
			var depth := float(rows_arr.size() - 1) * float(sw.ROW_GAP) * 0.5
			sw_fwd[i] = depth - float(row) * float(sw.ROW_GAP)
			sw_side[i] = (float(idx_in) - float(in_row - 1) * 0.5) * float(sw.SPACING)
		else:
			sw_fwd[i] = 0.0
			sw_side[i] = 0.0
	else:
		swarm_id[i] = -1
		wing_state[i] = -1
		sw_fwd[i] = 0.0
		sw_side[i] = 0.0
	if _native_synced and _native_stepper != null:
		_push_slot_to_native(_native_stepper, i, eb)


func _build_spatial_grid(n: int) -> void:
	_cell_head.fill(-1)
	for i in n:
		var f := flags[i]
		if (f & FLAG_ALIVE) == 0 or (f & FLAG_FROZEN) != 0:
			continue
		if (f & FLAG_BATCHED) == 0:
			var eb := nodes[i]
			if is_instance_valid(eb):
				var p := eb.position if (f & FLAG_FLAT_PARENT) != 0 else eb.global_position
				pos_x[i] = p.x
				pos_y[i] = p.y
				pos_z[i] = p.z
		var cx := floori(pos_x[i] * INV_CELL)
		var cz := floori(pos_z[i] * INV_CELL)
		_cell_cx[i] = cx
		_cell_cz[i] = cz
		var h := ((cx * 73856093) ^ (cz * 19349663)) & HASH_MASK
		_cell_next[i] = _cell_head[h]
		_cell_head[h] = i


func _soa_pack_approach(i: int, dx: float, dz: float, speed: float) -> Vector2:
	var ser := serial[i]
	var follows := (ser & 1) != 0
	var is_mid := tier[i] == EnemyBase.LodTier.MID
	var avoid := not is_mid
	var spacing := CHASER_PROXY_SPACING
	if (not follows and not avoid) or (flags[i] & FLAG_FLANKER) != 0:
		return Vector2(dx, dz)
	var ax := pos_x[i]
	var ay := pos_y[i]
	var az := pos_z[i]
	var inv_spd := 1.0 / speed
	var fwd_x := dx * inv_spd
	var fwd_z := dz * inv_spd
	var side_x := -fwd_z
	var side_z := fwd_x
	var search := maxf(CHASER_SHOULDER_SEARCH, spacing)
	var best_score := INF
	var lead_id := 0
	var lead_gap := 0.0
	var lead_offset := 0.0
	var spread_x := 0.0
	var spread_z := 0.0

	var min_cx := floori((ax - search) * INV_CELL)
	var max_cx := floori((ax + search) * INV_CELL)
	var min_cz := floori((az - search) * INV_CELL)
	var max_cz := floori((az + search) * INV_CELL)
	for cx in range(min_cx, max_cx + 1):
		for cz in range(min_cz, max_cz + 1):
			var h := ((cx * 73856093) ^ (cz * 19349663)) & HASH_MASK
			var j := _cell_head[h]
			while j >= 0:
				if j != i and _cell_cx[j] == cx and _cell_cz[j] == cz:
					var fj := flags[j]
					if (fj & FLAG_ALIVE) != 0 and absf(pos_y[j] - ay) <= 2.0:
						var ox := pos_x[j] - ax
						var oz := pos_z[j] - az
						var is_runner := (fj & FLAG_CHASER) != 0
						if avoid and (not is_runner or (fj & FLAG_CHASER_LUNGE) == 0):
							var d2 := ox * ox + oz * oz
							if d2 < spacing * spacing:
								var d := sqrt(d2)
								var lateral := ox * side_x + oz * side_z
								var fwd_dot := ox * fwd_x + oz * fwd_z
								var away_x: float
								var away_z: float
								if absf(fwd_dot) < 0.75:
									var sgn := float(signi(serial[j] - ser)) if absf(lateral) < 0.08 else -signf(lateral)
									away_x = side_x * sgn
									away_z = side_z * sgn
								else:
									var inv_d := -1.0 / maxf(d, 0.0001)
									away_x = ox * inv_d
									away_z = oz * inv_d
								var w := (spacing - d) * 3.0
								spread_x += away_x * w
								spread_z += away_z * w
						if is_runner and follows and (fj & FLAG_CHASER_CHASE) != 0 \
								and (serial[j] & 1) == 0 and (fj & FLAG_CAN_RALLY) != 0 and (fj & FLAG_FLANKER) == 0:
							var ahead := ox * fwd_x + oz * fwd_z
							if ahead >= -0.35 and ahead <= 4.8:
								var across := ox * side_x + oz * side_z
								var ex := ahead - CHASER_ROW_DEPTH
								var ey := absf(across) - CHASER_SHOULDER
								var score := ex * ex + ey * ey
								var jser := serial[j]
								if score < best_score or (score == best_score and jser < lead_id):
									best_score = score
									lead_id = jser
									lead_gap = ahead
									lead_offset = across
				j = _cell_next[j]

	var app_x := dx
	var app_z := dz
	if lead_id != 0:
		var shoulder := CHASER_SHOULDER if (lead_offset > 0.0 or (lead_offset == 0.0 and (ser & 3) == 1)) else -CHASER_SHOULDER
		var advance := clampf(1.0 + (lead_gap - CHASER_ROW_DEPTH) * 0.5, 0.16, 1.0)
		var shift := (lead_offset - shoulder) * 2.8
		app_x = dx * advance + side_x * shift
		app_z = dz * advance + side_z * shift
	var sp_len2 := spread_x * spread_x + spread_z * spread_z
	if sp_len2 > 12.25:
		var sp_s := 3.5 / sqrt(sp_len2)
		spread_x *= sp_s
		spread_z *= sp_s
	var out_x := app_x + spread_x
	var out_z := app_z + spread_z
	var out_len2 := out_x * out_x + out_z * out_z
	if out_len2 > speed * speed:
		var out_s := speed / sqrt(out_len2)
		out_x *= out_s
		out_z *= out_s
	return Vector2(out_x, out_z)


func _soa_spaced_approach(i: int, desired: Vector3, tick: int) -> Vector3:
	if desired == Vector3.ZERO or (flags[i] & FLAG_CROWD_STEER) == 0 or (flags[i] & FLAG_HAS_MOVE_IDX) == 0:
		return desired
	var side := Vector3(-desired.z, 0.0, desired.x).normalized()
	var st := shoulder_tick[i]
	var ser := serial[i]
	if st < 0 or tick - st >= 8 or ((tick + ser) & 7) == 0:
		var span := clampf(radius[i] * 2.0 + 1.0, 2.1, 3.6)
		var push := _soa_separation(i, span, side)
		shoulder_x[i] = push.x
		shoulder_z[i] = push.z
		shoulder_tick[i] = tick
	var sh := Vector3(shoulder_x[i], 0.0, shoulder_z[i])
	if sh == Vector3.ZERO:
		return desired
	var speed := desired.length()
	var forward := desired / speed
	var across := clampf(sh.dot(side), -speed * 0.64, speed * 0.64)
	var yield_front := clampf(-sh.dot(forward), 0.0, speed * 0.9)
	return (desired - forward * yield_front + side * across).limit_length(speed)


func _soa_separation(i: int, span: float, side: Vector3) -> Vector3:
	var pos := Vector3(pos_x[i], pos_y[i], pos_z[i])
	var ser_i := serial[i]
	var min_cx := floori((pos.x - span) * INV_CELL)
	var max_cx := floori((pos.x + span) * INV_CELL)
	var min_cz := floori((pos.z - span) * INV_CELL)
	var max_cz := floori((pos.z + span) * INV_CELL)
	var r_sq := span * span
	var push := Vector3.ZERO
	for cx in range(min_cx, max_cx + 1):
		for cz in range(min_cz, max_cz + 1):
			var h := ((cx * 73856093) ^ (cz * 19349663)) & HASH_MASK
			var j := _cell_head[h]
			while j >= 0:
				if j != i and _cell_cx[j] == cx and _cell_cz[j] == cz:
					var fj := flags[j]
					if (fj & FLAG_ALIVE) != 0 and (fj & FLAG_FROZEN) == 0:
						var away := pos - Vector3(pos_x[j], pos_y[j], pos_z[j])
						if absf(away.y) <= 2.0:
							away.y = 0.0
							var len_sq := away.length_squared()
							if len_sq < r_sq and absf(away.dot(side)) < 0.08:
								var bias := signi(ser_i - serial[j])
								push += side * bias * (span - sqrt(len_sq)) * 1.5
							if len_sq > 0.0001 and len_sq < r_sq:
								var dist := sqrt(len_sq)
								var normal := away / dist
								if absf(away.cross(side).y) < 0.75:
									normal = side * normal.dot(side)
								push += normal * (span - dist) * 3.8
				j = _cell_next[j]
	return push


static func _fade_hit_light(fl: float, dur: float, mix: float, peak: float) -> float:
	if fl <= 0.0:
		return 0.0
	if peak == 0.0:
		return fl * mix
	var elapsed := (1.0 - fl) * dur
	if elapsed < peak:
		return mix * lerpf(0.45, 1.0, elapsed / peak)
	return mix * (fl * dur) / (dur - peak)


func step_combat(combat: Node, delta: float, enemies: Array, preset: Dictionary,
		near_cap: int, mid_cap: int, player_ref: Variant, ball: Vector3,
		flow_cb: Callable, flow_live: bool, uncloaked: bool, ground_ref: Variant,
		horde_pool: RefCounted, spatial_hash: RefCounted,
		out_candidates: Array[EnemyBase], out_mid_list: Array, out_plated: Array) -> void:
	var tick := Engine.get_physics_frames()
	var horde_on := enemies.size() > near_cap

	# 1. Step existing SoA roster first (matching Combat order: step before re-rank)
	if count > 0:
		_step_current_roster(delta, tick, horde_on, player_ref, ball, flow_cb, flow_live, uncloaked, ground_ref, spatial_hash, false)
		for idx in _mid_indices:
			var on_its_way := nodes[idx] if idx < count else null
			if is_instance_valid(on_its_way) and on_its_way.is_whole() and on_its_way.is_arriving():
				on_its_way.watch_arrival(tick)

	# 2. Decide whether to re-rank or refresh proxies (post-step count matches base combat.gd)
	var n_enemies := enemies.size()
	var count_changed := n_enemies != _last_enemy_count
	var elapsed := tick - _last_rank_tick
	var do_rank := count == 0 or elapsed >= 10 or _last_rank_ball.distance_squared_to(ball) > 25.0 \
		or (count_changed and (elapsed >= 4 or n_enemies <= near_cap))
	if do_rank:
		# The next sorting comes after ten steps, or once the ball has gone five metres.
		var pace := _last_rank_ball.distance_to(ball) / maxi(elapsed, 1)
		_full_within = FULL_WITHIN_M + minf(pace * 10.0, 5.0 + pace) + pace if elapsed < 60 else FULL_WITHIN_M
		_last_rank_tick = tick
		_last_rank_ball = ball
	var do_proxies := (tick & 3) == 0 or count_changed or do_rank
	if not do_proxies:
		for k in _mid_indices.size():
			var idx := _mid_indices[k]
			if idx < count:
				var eb := nodes[idx]
				if is_instance_valid(eb) and (flags[idx] & FLAG_PROXIED) != 0 and eb.is_telegraphing():
					do_proxies = true
					break
		if not do_proxies:
			return

	_last_enemy_count = n_enemies

	# 3. Re-rank roster (in-place when membership unchanged -> zero redundant pulls!)
	if do_rank:
		_rerank_roster(enemies, preset, near_cap, mid_cap, horde_on, player_ref, ball,
			flow_cb, uncloaked, horde_pool, out_candidates, out_mid_list, out_plated)

	# 4. Update MID rank spacing & proxy visibility directly in SoA
	var n_mid := _mid_indices.size()
	if n_mid > 0:
		var grid_ready := false
		var half_step := int(tick / 4)
		for k in n_mid:
			var idx := _mid_indices[k]
			if idx >= count:
				continue
			var eb := nodes[idx]
			if not is_instance_valid(eb) or (flags[idx] & FLAG_ALIVE) == 0 or tier[idx] != EnemyBase.LodTier.MID:
				continue
			if ((half_step + serial[idx]) & 1) == 0:
				var f := flags[idx]
				if horde_on:
					if not grid_ready:
						if _native_active and _native_stepper != null and not do_rank and count > 0:
							var pos3: PackedFloat32Array = _native_stepper.call("read_positions", count)
							if pos3.size() >= count * 3:
								for pi in count:
									var o3 := pi * 3
									pos_x[pi] = pos3[o3]
									pos_y[pi] = pos3[o3 + 1]
									pos_z[pi] = pos3[o3 + 2]
						_build_spatial_grid(count)
						grid_ready = true
					var sx := steer_x[idx]
					var sz := steer_z[idx]
					if (f & FLAG_SWARM) != 0:
						sx = 0.0
						sz = 0.0
					elif _native_active and _native_stepper != null:
						var st_mid: PackedFloat64Array = _native_stepper.call("read_slot_state", idx)
						if st_mid.size() >= 8:
							sx = float(st_mid[6])
							sz = float(st_mid[7])
							steer_x[idx] = sx
							steer_z[idx] = sz
					var spd2 := sx * sx + sz * sz
					if spd2 <= 0.0 or eb.is_telegraphing() or (f & FLAG_FROZEN) != 0:
						sep_x[idx] = 0.0
						sep_z[idx] = 0.0
						eb.soa_set_separation_clean(Vector3.ZERO)
					elif eb.is_rallying():
						sep_x[idx] = 0.0
						sep_z[idx] = 0.0
						eb.soa_set_separation_clean(Vector3.ZERO)
					else:
						var steer_v := Vector3(sx, 0.0, sz)
						var adj := _soa_spaced_approach(idx, steer_v, tick)
						var sep_v := adj - steer_v
						sep_x[idx] = sep_v.x
						sep_z[idx] = sep_v.z
						eb.soa_set_separation_clean(sep_v)
						eb.soa_set_shoulder(Vector3(shoulder_x[idx], 0.0, shoulder_z[idx]), shoulder_tick[idx])
				else:
					var sep_v: Vector3 = spatial_hash.separation_for(eb.global_position, 2.0, 0.4, eb) if spatial_hash != null else Vector3.ZERO
					sep_x[idx] = sep_v.x
					sep_z[idx] = sep_v.z
					eb.soa_set_separation_clean(sep_v)
				if _native_synced and _native_stepper != null:
					_native_stepper.call("set_slot_sep", idx, sep_x[idx], sep_z[idx])
					if horde_on:
						_native_stepper.call("set_slot_shoulder", idx, shoulder_x[idx], shoulder_z[idx], shoulder_tick[idx])
			var want_proxy: bool = horde_pool.has_dressing(eb.kind) and not (eb.is_whole() or eb.is_shadow_caster_kind() or eb.is_telegraphing())
			if want_proxy != eb.is_proxy_rendered():
				eb.set_proxy_rendered(want_proxy)
				_pull_node(idx, eb, player_ref, flow_cb, uncloaked)
	var _unused := combat


func _move_slot(dst: int, src: int) -> void:
	if dst == src:
		return
	var moved := nodes[src]
	nodes[dst] = moved
	pos_x[dst] = pos_x[src]
	pos_y[dst] = pos_y[src]
	pos_z[dst] = pos_z[src]
	vel_x[dst] = vel_x[src]
	vel_y[dst] = vel_y[src]
	vel_z[dst] = vel_z[src]
	steer_x[dst] = steer_x[src]
	steer_z[dst] = steer_z[src]
	sep_x[dst] = sep_x[src]
	sep_z[dst] = sep_z[src]
	shoulder_x[dst] = shoulder_x[src]
	shoulder_z[dst] = shoulder_z[src]
	sw_fwd[dst] = sw_fwd[src]
	sw_side[dst] = sw_side[src]
	half_h[dst] = half_h[src]
	radius[dst] = radius[src]
	yaw[dst] = yaw[src]
	flash[dst] = flash[src]
	flash_dur[dst] = flash_dur[src]
	flash_mix[dst] = flash_mix[src]
	flash_peak[dst] = flash_peak[src]
	pending_acc[dst] = pending_acc[src]
	bait_acc[dst] = bait_acc[src]
	tier[dst] = tier[src]
	flags[dst] = flags[src]
	serial[dst] = serial[src]
	rank[dst] = rank[src]
	last_tick[dst] = last_tick[src]
	manual_frame[dst] = manual_frame[src]
	shoulder_tick[dst] = shoulder_tick[src]
	proxy_slot[dst] = proxy_slot[src]
	batch_id[dst] = batch_id[src]
	spatial_cx[dst] = spatial_cx[src]
	spatial_cz[dst] = spatial_cz[src]
	swarm_id[dst] = swarm_id[src]
	wing_state[dst] = wing_state[src]
	flash_dirty[dst] = flash_dirty[src]
	clock_dirty[dst] = clock_dirty[src]
	if dst < _dirty_mark.size() and src < _dirty_mark.size():
		_dirty_mark[dst] = _dirty_mark[src]
		_dirty_mark[src] = 0
		if _dirty_mark[dst] != 0:
			_dirty_queue.append(dst)
	if is_instance_valid(moved):
		_node_to_idx[moved] = dst
		moved.soa_rebind_idx(dst)
	if _native_synced and _native_stepper != null:
		_native_stepper.call("move_slot", dst, src)


func _rerank_roster(enemies: Array, preset: Dictionary, near_cap: int, mid_cap: int,
		horde_on: bool, player_ref: Variant, ball: Vector3, flow_cb: Callable, uncloaked: bool,
		horde_pool: RefCounted, out_candidates: Array[EnemyBase], out_mid_list: Array, out_plated: Array) -> void:
	var near_p2 := float(preset["near_promote"]) * float(preset["near_promote"])
	var near_d2 := float(preset["near_demote"]) * float(preset["near_demote"])
	var far_p2 := float(preset["far_promote"]) * float(preset["far_promote"])
	var far_d2 := float(preset["far_demote"]) * float(preset["far_demote"])
	var bx := ball.x
	var by := ball.y
	var bz := ball.z

	out_mid_list.clear()
	_near_indices.clear()
	_mid_indices.clear()
	_rank_keys.clear()

	# Periodically prune stale Swarm rack entries or freed InstanceBuffers (e.g. stage switch)
	var stale_batch := _swarms.size() > 96
	if not stale_batch:
		for b in _batches:
			if not is_instance_valid(b):
				stale_batch = true
				break
	if stale_batch:
		clear()

	# 1. Incremental swap-remove of any dead, freed, or departed slots (O(removed) instead of O(N)!)
	var seen_epoch := _node_to_idx.size() > 0
	var live_set: Dictionary = {}
	out_candidates.clear()
	out_plated.clear()
	var n_en := enemies.size()
	for k in n_en:
		var e: Variant = enemies[k]
		if not is_instance_valid(e):
			continue
		if not (e is EnemyBase):
			out_plated.append(e)
			continue
		var eb := e as EnemyBase
		if eb.is_dead():
			continue
		if eb.plating > 0.0:
			out_plated.append(eb)
		out_candidates.append(eb)
		if seen_epoch:
			live_set[eb] = true

	# Remove dead/freed/departed entries in O(removed) via swap-with-last
	var i := count - 1
	while i >= 0:
		var cur := nodes[i]
		if not is_instance_valid(cur) or cur.is_dead() or (seen_epoch and not live_set.has(cur)):
			if is_instance_valid(cur):
				flush_clocks_to(i, cur)
				cur.soa_unbind()
			_node_to_idx.erase(cur)
			var last := count - 1
			if i != last:
				_move_slot(i, last)
			count = last
		i -= 1
	if nodes.size() > count:
		nodes.resize(count)

	# 2. Pull latest positions from native C++ table in ONE bulk call for all surviving mobs
	var pos3 := PackedFloat32Array()
	if _native_active and _native_stepper != null and count > 0:
		pos3 = _native_stepper.call("read_positions", count)
	var has_pos3 := pos3.size() >= count * 3

	# 3. Append any newly spawned mobs in O(added)
	if count == 0:
		_last_uncloaked = uncloaked
	var n_cand := out_candidates.size()
	if n_cand > count:
		_ensure_capacity(n_cand)
		for k in n_cand:
			var eb := out_candidates[k]
			if not _node_to_idx.has(eb):
				var w := count
				count += 1
				if w >= nodes.size():
					nodes.append(eb)
				else:
					nodes[w] = eb
				_node_to_idx[eb] = w
				_pull_node(w, eb, player_ref, flow_cb, uncloaked)

	# 4. Score distances and build sort keys directly from SoA arrays
	for idx in count:
		var eb := nodes[idx]
		var f := flags[idx]
		if eb.soa_dirty:
			_pull_node(idx, eb, player_ref, flow_cb, uncloaked)
			f = flags[idx]
		elif (f & FLAG_BATCHED) == 0:
			var p := eb.position if (f & FLAG_FLAT_PARENT) != 0 else eb.global_position
			pos_x[idx] = p.x
			pos_y[idx] = p.y
			pos_z[idx] = p.z
		elif has_pos3 and idx * 3 + 2 < pos3.size():
			var o3 := idx * 3
			pos_x[idx] = pos3[o3]
			pos_y[idx] = pos3[o3 + 1]
			pos_z[idx] = pos3[o3 + 2]
		var dx := pos_x[idx] - bx
		var dy := pos_y[idx] - by
		var dz := pos_z[idx] - bz
		var d2 := dx * dx + dy * dy + dz * dz
		dist_sq[idx] = d2
		var limit := AFAR_BACK_M if eb.is_afar() else AFAR_M
		eb.set_afar(d2 > limit * limit)
		var sticky_bias := 0.85 if tier[idx] == EnemyBase.LodTier.NEAR else 1.0
		var order := -1 if (f & FLAG_PRIORITY) != 0 else mini(int(d2 * sticky_bias * 64.0), 0x7FFFFFFF)
		var tree_ord := mini(eb.get_index() if eb.is_inside_tree() else serial[idx], 0xFFFF)
		_rank_keys.append((order << 32) | (tree_ord << 16) | (idx & 0xFFFF))

	_rank_keys.sort()
	var near_used := 0
	var whole_used := 0
	var mid_used := 0
	# Beside an awake Warden or boss the machines that wait lean off each other, and have to look at every step for it.
	var full_cap := 0 if EnemyBase.crowded and LandingBook.fight_cap() <= 0 else mini(near_cap, FULL_STEPS)
	var full_d2 := _full_within * _full_within
	for rk in _rank_keys:
		var idx := int(rk & 0xFFFF)
		var eb := nodes[idx]
		var d2 := dist_sq[idx]
		var prev := tier[idx]
		var is_prio := (flags[idx] & FLAG_PRIORITY) != 0
		var next_tier := EnemyBase.LodTier.MID
		var rank_now := 999
		var whole := false
		if is_prio:
			next_tier = EnemyBase.LodTier.NEAR
			rank_now = near_used
			near_used += 1
		elif near_used + whole_used < near_cap and (d2 <= near_p2 or ((prev == EnemyBase.LodTier.NEAR or eb.is_whole()) and d2 <= near_d2)):
			rank_now = near_used + whole_used
			if near_used < full_cap or d2 < full_d2 or eb.needs_whole_step() or AttackBudget.is_next(eb):
				next_tier = EnemyBase.LodTier.NEAR
				near_used += 1
			else:
				whole = true
				whole_used += 1
		else:
			var far_by_dist := d2 >= far_d2 or (prev == EnemyBase.LodTier.FAR and d2 >= far_p2)
			var far_by_cap := mid_used >= mid_cap
			if (far_by_dist or far_by_cap) and not eb.is_telegraphing():
				next_tier = EnemyBase.LodTier.FAR
			else:
				next_tier = EnemyBase.LodTier.MID
				mid_used += 1
		var tier_changed := next_tier != prev
		eb.stay_whole(whole)
		if tier_changed:
			eb.set_lod_tier(next_tier)
		if next_tier != EnemyBase.LodTier.NEAR and not horde_pool.has_dressing(eb.kind):
			eb.set_proxy_rendered(false)
		eb.set_lod_horde_context(rank_now, horde_on, tier_changed)
		if next_tier == EnemyBase.LodTier.NEAR:
			_near_indices.append(idx)
			if tier_changed:
				eb.set_lod_separation(Vector3.ZERO)
		elif next_tier == EnemyBase.LodTier.MID:
			out_mid_list.append(eb)
			_mid_indices.append(idx)
		elif tier_changed:
			eb.clear_lod_separation()
		if tier_changed or eb.soa_dirty:
			_pull_node(idx, eb, player_ref, flow_cb, uncloaked)
		else:
			if rank[idx] != rank_now:
				rank[idx] = rank_now
				if _native_synced and _native_stepper != null:
					_native_stepper.call("set_slot_rank", idx, rank_now)

	# Keep NEAR step order aligned with SceneTree order (matching base _lod_candidates order)
	var n_near := _near_indices.size()
	if n_near > 1:
		var near_keys := PackedInt64Array()
		near_keys.resize(n_near)
		for nk in n_near:
			var nidx := _near_indices[nk]
			var neb := nodes[nidx]
			var tree_ord := neb.get_index() if (is_instance_valid(neb) and neb.is_inside_tree()) else serial[nidx]
			near_keys[nk] = (int(tree_ord) << 16) | (nidx & 0xFFFF)
		near_keys.sort()
		for nk in n_near:
			_near_indices[nk] = int(near_keys[nk] & 0xFFFF)


func step_batch_direct(candidates: Array, tick_dt: float, slot_tick: int,
		horde_on: bool, player_ref: Variant, ball_pos: Vector3, flow_cb: Callable,
		flow_live: bool, uncloaked: bool, ground_ref: Variant) -> void:
	var n := candidates.size()
	if n == 0:
		return
	for i in count:
		if i < nodes.size() and is_instance_valid(nodes[i]):
			nodes[i].soa_unbind()
	_batches.clear()
	_batch_map.clear()
	_batch_dirty.clear()
	_batch_strides.clear()
	_batch_bufs.clear()
	_swarms.clear()
	_swarm_map.clear()
	_swarm_state.clear()
	_swarm_high.clear()
	_swarm_data.clear()
	_ensure_capacity(n)
	var w := 0
	for idx in n:
		var eb_var: Variant = candidates[idx]
		if not is_instance_valid(eb_var) or not (eb_var is EnemyBase):
			continue
		var eb := eb_var as EnemyBase
		if w >= nodes.size():
			nodes.append(eb)
		else:
			nodes[w] = eb
		_pull_node(w, eb, player_ref, flow_cb, uncloaked)
		w += 1
	count = w
	_last_uncloaked = uncloaked
	if nodes.size() > w:
		nodes.resize(w)
	if w == 0:
		return
	_step_current_roster(tick_dt, slot_tick, horde_on, player_ref, ball_pos, flow_cb, flow_live, uncloaked, ground_ref, null, true)
	for i in count:
		var eb := nodes[i]
		if is_instance_valid(eb):
			flush_clocks_to(i, eb)
			eb.soa_unbind()
	count = 0


func _step_current_roster(tick_dt: float, slot_tick: int, horde_on: bool,
		player_ref: Variant, ball_pos: Vector3, flow_cb: Callable, flow_live: bool,
		uncloaked: bool, ground_ref: Variant, spatial_hash: RefCounted, direct_mode: bool) -> void:
	var n := count
	if n == 0:
		return
	# 0. Sync dirty nodes BEFORE stepping swarms so hitstop/death/batch/cloak flags are exact
	var all_anew := uncloaked != _last_uncloaked
	_last_uncloaked = uncloaked
	# Other ground under them all: each asks anew whether its height is all it needs.
	var land: Object = ground_ref
	if land != null and land.has_method("firm_key"):
		var firm_key: Vector3i = land.call("firm_key")
		all_anew = all_anew or firm_key != _firm_key
		_firm_key = firm_key
	var native := native_stepper()
	var try_native := native != null and not direct_mode and _ensure_native_heightfield(native, ground_ref)
	if try_native:
		if not _native_synced:
			for i in n:
				var eb := nodes[i]
				if is_instance_valid(eb):
					flush_clocks_to(i, eb)
					if eb.soa_dirty or all_anew:
						_pull_node(i, eb, player_ref, flow_cb, uncloaked)
					_push_slot_to_native(native, i, eb)
			_dirty_queue.clear()
			_dirty_mark.fill(0)
			_native_synced = true
		elif all_anew:
			for i in n:
				var eb := nodes[i]
				if is_instance_valid(eb):
					_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			_dirty_queue.clear()
			_dirty_mark.fill(0)
		elif not _dirty_queue.is_empty():
			var dq := _dirty_queue
			_dirty_queue = PackedInt32Array()
			for k in dq.size():
				var idx := dq[k]
				if idx >= 0 and idx < _dirty_mark.size():
					_dirty_mark[idx] = 0
				if idx >= 0 and idx < n:
					var eb := nodes[idx]
					if is_instance_valid(eb) and eb.soa_dirty:
						_pull_node(idx, eb, player_ref, flow_cb, uncloaked)
	else:
		if _native_active:
			if _native_stepper != null and n > 0:
				var pos3_fb: PackedFloat32Array = _native_stepper.call("read_positions", n)
				if pos3_fb.size() >= n * 3:
					for pi in n:
						var o3 := pi * 3
						pos_x[pi] = pos3_fb[o3]
						pos_y[pi] = pos3_fb[o3 + 1]
						pos_z[pi] = pos3_fb[o3 + 2]
			for i in n:
				var eb := nodes[i]
				if is_instance_valid(eb):
					flush_clocks_to(i, eb)
			_native_active = false
		if _native_synced:
			_native_synced = false
			_dirty_queue.clear()
			_dirty_mark.fill(0)
		for i in n:
			var eb := nodes[i]
			if not is_instance_valid(eb):
				flags[i] = 0
				continue
			if eb.soa_dirty or all_anew:
				_pull_node(i, eb, player_ref, flow_cb, uncloaked)

	# 1. Step unique Swarm racks ONCE per rack per tick only when a live, unfrozen batched drone steps
	var n_swarms := _swarms.size()
	_last_ball_spd = 0.0
	if n_swarms > 0:
		if player_ref != null and player_ref.has_method("planar_velocity"):
			_last_ball_spd = (player_ref.planar_velocity() as Vector3).length()
		var sw_stepped := PackedByteArray()
		sw_stepped.resize(n_swarms)
		for i in n:
			var sid := swarm_id[i]
			if sid < 0 or sid >= n_swarms or sw_stepped[sid] != 0:
				continue
			var f := flags[i]
			if (f & FLAG_ALIVE) == 0 or (f & FLAG_FROZEN) != 0 or (f & FLAG_BATCHED) == 0:
				continue
			var tr := tier[i]
			if tr == EnemyBase.LodTier.NEAR and not horde_on:
				continue
			var eb := nodes[i]
			if not is_instance_valid(eb) or eb.target == null:
				continue
			if tr != EnemyBase.LodTier.NEAR and ((f & FLAG_PRIORITY) != 0 or eb.is_physics_processing()):
				continue
			var lt := last_tick[i]
			var mf := manual_frame[i]
			if _native_active and _native_stepper != null:
				var st: PackedFloat64Array = _native_stepper.call("read_slot_state", i)
				if st.size() >= 11:
					lt = int(st[10])
					mf = lt
			if slot_tick == lt or slot_tick == mf:
				continue
			var playing: bool = flow_live if (f & FLAG_FLOW_LIVE) != 0 else eb.soa_in_play_direct()
			if not playing:
				continue
			var sw: Variant = _swarms[sid]
			if sw != null and sw.step_due(slot_tick):
				var is_far := tr == EnemyBase.LodTier.FAR
				var ticks := maxi(1, slot_tick - lt) if lt >= 0 else 1
				var sw_dt := minf(float(ticks) * tick_dt, 0.70) if is_far else tick_dt
				var sw_ball := ball_pos if (f & FLAG_PLAYER_TARGET) != 0 else eb.soa_ball_direct()
				var sw_spd := _last_ball_spd if (f & FLAG_PLAYER_TARGET) != 0 else (eb.target.planar_velocity() as Vector3).length()
				var state_before := int(sw.state)
				var scatters_before := int(sw.scatters)
				sw.step(sw_dt, sw_ball, sw_spd)
				var scattered_now := int(sw.scatters) != scatters_before
				var state_changed := int(sw.state) != state_before
				if scattered_now:
					var due := is_far or ((slot_tick + 2) & 15) == (serial[i] & 15)
					if lt < 0:
						due = true
					if tr != EnemyBase.LodTier.NEAR and (f & FLAG_CAN_FAST) != 0 and (is_far or not due):
						var elapsed := minf(float(ticks) * tick_dt, 0.70 if is_far else 0.30)
						var move_dt := elapsed if is_far else tick_dt
						eb.call("soa_finish_swarm_scatter_fast", slot_tick, elapsed, move_dt, is_far)
						_pull_node(i, eb, player_ref, flow_cb, uncloaked)
					for j in n:
						if swarm_id[j] == sid and is_instance_valid(nodes[j]) and nodes[j].soa_dirty:
							_pull_node(j, nodes[j], player_ref, flow_cb, uncloaked)
				elif state_changed:
					for j in n:
						if swarm_id[j] == sid and is_instance_valid(nodes[j]) and nodes[j].soa_dirty:
							_pull_node(j, nodes[j], player_ref, flow_cb, uncloaked)
			sw_stepped[sid] = 1
		for s in n_swarms:
			var sw: Variant = _swarms[s]
			if sw != null:
				_swarm_state[s] = int(sw.state)
				_swarm_high[s] = (1 if sw.flying_high() else 0) | (2 if sw.recovering() else 0)
				var ctr: Vector3 = sw.centre
				var fac: Vector3 = sw.facing
				var side_v := fac.cross(Vector3.UP).normalized()
				var s6 := s * 6
				_swarm_data[s6] = ctr.x
				_swarm_data[s6 + 1] = ctr.z
				_swarm_data[s6 + 2] = fac.x
				_swarm_data[s6 + 3] = fac.z
				_swarm_data[s6 + 4] = side_v.x
				_swarm_data[s6 + 5] = side_v.z

	# 1b. Step NEAR tier BEFORE MID/FAR move (SceneTree order, matching base step_lod_batch_fast
	# and keeping GDScript and native C++ parity for pack_centre() and spatial queries).
	if horde_on:
		_step_near_roster(tick_dt, slot_tick, player_ref, flow_cb, uncloaked, direct_mode)
	else:
		_step_afar(tick_dt, slot_tick, player_ref, flow_cb, uncloaked)

	# 2. Option B fast path: native C++ GDExtension hot-loop stepper (before O(N) GDScript scan!)
	if try_native:
		if _step_native(native, tick_dt, slot_tick, horde_on, player_ref, ball_pos, flow_cb, flow_live, uncloaked, ground_ref, spatial_hash):
			return
	_native_active = false

	# 3. Option A pure-GDScript path: build flat spatial grid if needed
	var need_grid := false
	for i in n:
		var f := flags[i]
		if (f & FLAG_ALIVE) != 0 and (f & FLAG_FROZEN) == 0 and tier[i] == EnemyBase.LodTier.FAR and (f & FLAG_SWARM) == 0 and horde_on:
			need_grid = true
			break

	if need_grid:
		_build_spatial_grid(n)

	_fast_idx.clear()
	_fast_dt.clear()
	_fast_mode.clear()
	_fast_xz.clear()
	_fast_base_y.clear()
	_fast_orig_x.clear()
	_fast_orig_z.clear()
	_mm_idx.clear()
	_batch_dirty.fill(0)

	var bx := ball_pos.x
	var bz := ball_pos.z
	var can_heights: bool = ground_ref != null and ground_ref.has_method("heights")

	for i in n:
		var f := flags[i]
		if (f & FLAG_ALIVE) == 0 or (f & FLAG_FROZEN) != 0:
			continue
		var eb := nodes[i]
		var tr := tier[i]

		# --- NEAR tier (already stepped in _step_near_roster above) ---
		if tr == EnemyBase.LodTier.NEAR:
			continue

		# --- MID & FAR tiers ---
		if (f & FLAG_PRIORITY) != 0:
			continue
		if eb.is_physics_processing():
			eb.soa_sync_rate()
			_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			f = flags[i]
		if (f & FLAG_BATCHED) == 0:
			continue
		var lt := last_tick[i]
		if slot_tick == lt or slot_tick == manual_frame[i]:
			continue
		var is_far := tr == EnemyBase.LodTier.FAR
		var due := is_far or ((slot_tick + 2) & 15) == (serial[i] & 15)
		if lt < 0:
			due = true
		var is_hover_far := is_far and (f & FLAG_HOVER_FAR) != 0
		if ((f & FLAG_CAN_FAST) != 0 or is_hover_far) and (is_far or not due):
			var ticks := maxi(1, slot_tick - lt) if lt >= 0 else 1
			var elapsed := minf(float(ticks) * tick_dt, 0.70 if is_far else 0.30)
			last_tick[i] = slot_tick
			manual_frame[i] = slot_tick
			var is_sw := (f & FLAG_SWARM) != 0
			var move_dt := elapsed
			if not is_far:
				pending_acc[i] += elapsed
				move_dt = tick_dt
			bait_acc[i] += elapsed
			clock_dirty[i] = 1
			if (f & FLAG_SOAKED) != 0 and not eb.soa_tick_soaked(elapsed):
				flags[i] = f & ~FLAG_SOAKED
			if flash[i] > 0.0:
				_advance_batch_flash(i, eb, elapsed)
			var dx := 0.0
			var dz := 0.0
			if is_far and not is_sw:
				var playing: bool = flow_live if (f & FLAG_FLOW_LIVE) != 0 else eb.soa_in_play_direct()
				if playing and eb.target != null:
					var tbx := bx
					var tbz := bz
					if (f & FLAG_PLAYER_TARGET) == 0:
						var bp := eb.soa_ball_direct()
						tbx = bp.x
						tbz = bp.z
					var rx := tbx - pos_x[i]
					var rz := tbz - pos_z[i]
					var d2 := rx * rx + rz * rz
					if d2 > 1.0:
						var scale_d := FAR_SPEED / sqrt(d2)
						var desired := Vector3(rx * scale_d, 0.0, rz * scale_d)
						dx = desired.x
						dz = desired.z
						if horde_on:
							if (f & FLAG_CHASER) != 0:
								if (f & FLAG_FLANKER) == 0:
									var stx := steer_x[i]
									var stz := steer_z[i]
									if (stx == 0.0 and stz == 0.0) or (slot_tick % CHASER_FAR_RANK_TICKS) == (serial[i] % CHASER_FAR_RANK_TICKS):
										var adj := _soa_pack_approach(i, dx, dz, FAR_SPEED)
										steer_x[i] = adj.x
										steer_z[i] = adj.y
										dx = adj.x
										dz = adj.y
									else:
										dx = stx
										dz = stz
							else:
								var adj := _soa_spaced_approach(i, desired, slot_tick)
								dx = adj.x
								dz = adj.z
				if (f & FLAG_STEERS_MESH) != 0 and (dx != 0.0 or dz != 0.0):
					var cur_yaw := yaw[i]
					if cur_yaw == INF or ((slot_tick + serial[i]) & 3) == 0:
						var next_yaw := atan2(-dx, -dz)
						var mesh := eb.soa_steers_mesh()
						if mesh != null and is_instance_valid(mesh):
							if (f & FLAG_FLAT_PARENT) == 0 or eb.basis != Basis.IDENTITY:
								var local_v := (eb.basis.transposed() if (f & FLAG_FLAT_PARENT) != 0 else eb.global_basis.transposed()) * Vector3(dx, 0.0, dz)
								next_yaw = atan2(-local_v.x, -local_v.z)
							if cur_yaw == INF:
								cur_yaw = mesh.rotation.y
							if absf(angle_difference(cur_yaw, next_yaw)) > 0.025:
								yaw[i] = next_yaw
								eb.soa_set_far_yaw(next_yaw)
								mesh.rotation.y = next_yaw
								var bid := batch_id[i]
								var pslot := proxy_slot[i]
								if bid >= 0 and pslot >= 0:
									if (f & FLAG_FLAT_PARENT) != 0 and eb.basis == Basis.IDENTITY:
										_batches[bid].write_slot_yaw_pos(pslot, cos(next_yaw), sin(next_yaw), pos_x[i], pos_y[i], pos_z[i])
									else:
										_batches[bid].write_slot_transform_deferred(pslot, eb.proxy_transform())
									_batch_dirty[bid] = 1
							else:
								yaw[i] = cur_yaw
								eb.soa_set_far_yaw(cur_yaw)
			elif is_sw:
				var playing: bool = flow_live if (f & FLAG_FLOW_LIVE) != 0 else eb.soa_in_play_direct()
				if playing:
					var sid := swarm_id[i]
					var sw_st := _swarm_state[sid] if sid >= 0 else -1
					var sw_stride := 8 if rank[i] >= 8 else 6
					if horde_on and rank[i] >= 2 and sw_st >= 0 and sw_st != SWARM_STATE_DIVING \
							and wing_state[i] == sw_st and ((serial[i] + slot_tick) % sw_stride) != 0:
						dx = steer_x[i]
						dz = steer_z[i]
					else:
						var sv := eb.soa_step_swarm_stride(move_dt, true)
						dx = sv.x
						dz = sv.z
						steer_x[i] = dx
						steer_z[i] = dz
						wing_state[i] = sw_st
			else:
				# MID non-due standard walker
				var playing: bool = flow_live if (f & FLAG_FLOW_LIVE) != 0 else eb.soa_in_play_direct()
				if playing:
					var sv := eb.soa_step_mid_stride(move_dt)
					dx = sv.x
					dz = sv.z
					steer_x[i] = dx
					steer_z[i] = dz
				else:
					steer_x[i] = 0.0
					steer_z[i] = 0.0
			if not is_sw:
				if (f & FLAG_CROWD_STEER) != 0:
					dx += sep_x[i]
					dz += sep_z[i]
				else:
					dx = 0.0
					dz = 0.0
			vel_x[i] = dx
			vel_z[i] = dz
			_fast_idx.append(i)
			_fast_dt.append(move_dt)
			_fast_mode.append(2 if is_sw else (3 if is_hover_far else 0))
			_fast_xz.append(Vector2(pos_x[i] + vel_x[i] * move_dt, pos_z[i] + vel_z[i] * move_dt))
			_fast_base_y.append(pos_y[i])
			_fast_orig_x.append(pos_x[i])
			_fast_orig_z.append(pos_z[i])
			continue

		# Scheduled due MID or non-standard FAR/MID (hoverers, knocked, rallying)
		eb.step_lod_due(tick_dt, slot_tick)
		_pull_node(i, eb, player_ref, flow_cb, uncloaked)

	# --- Pass 1: Bulk analytic terrain.heights() + flat SoA integration + inline node sync ---
	var n_fast := _fast_idx.size()
	if n_fast > 0:
		var ys: PackedFloat64Array = ground_ref.heights(_fast_xz) if can_heights else PackedFloat64Array()
		var has_ys := ys.size() == n_fast
		EnemyBase.soa_syncing = true
		for k in n_fast:
			var i := _fast_idx[k]
			var eb := nodes[i]
			var xz := _fast_xz[k]
			var nx := xz.x
			var nz := xz.y
			var move_dt := _fast_dt[k]
			var hh := half_h[i]
			var py := _fast_base_y[k]
			var vy := vel_y[i]
			var mode := _fast_mode[k]
			var gy: float
			if has_ys:
				gy = float(ys[k])
			elif eb.terrain != null:
				gy = eb.terrain.height(nx, nz)
			else:
				gy = py - (SWARM_HOVER if mode == 2 else hh)
			if mode == 2:
				# Exact swarm_remnant hover integration (matched to swarm_remnant.gd:_apply_hover)
				var sid := swarm_id[i]
				var hover := SWARM_HOVER_HIGH if (sid >= 0 and (_swarm_high[sid] & 1) != 0) else SWARM_HOVER
				var target_y := lerpf(py, gy + hover, minf(1.0, SWARM_CLIMB * move_dt))
				var next_y := maxf(target_y, gy + SWARM_HOVER)
				vel_y[i] = (next_y - py) / maxf(move_dt, 0.000001)
				vy = vel_y[i]
				py = py + vy * move_dt
			elif mode == 3:
				# Exact winch_drone hover integration (matched to winch_drone.gd:_move_body)
				var gy0: float = ground_ref.height(_fast_orig_x[k], _fast_orig_z[k]) if ground_ref != null else (eb.terrain.height(_fast_orig_x[k], _fast_orig_z[k]) if eb.terrain != null else 0.0)
				var diff := gy0 + WINCH_HOVER - py
				vy = diff * WINCH_CLIMB
				py = py + vy * (1.0 - exp(-WINCH_CLIMB * move_dt)) / WINCH_CLIMB
			else:
				var floor_y := gy + hh
				if vy > 0.0 or py > floor_y + 0.05:
					vy -= GRAVITY * move_dt
					py += vy * move_dt
					if py <= floor_y:
						py = floor_y
						vy = 0.0
				else:
					py = floor_y
					vy = 0.0
			pos_x[i] = nx
			pos_y[i] = py
			pos_z[i] = nz
			vel_y[i] = vy
			var f := flags[i]
			# Inline Node3D position write (zero GDScript call overhead; notifications paused during write)
			eb.set_notify_local_transform(false)
			if (f & FLAG_FLAT_PARENT) != 0:
				eb.position = Vector3(nx, py, nz)
			else:
				eb.global_position = Vector3(nx, py, nz)
			eb.set_notify_local_transform(true)
			if mode == 2 and (f & FLAG_PROXIED) == 0:
				var vx := vel_x[i]
				var vz := vel_z[i]
				if vx * vx + vz * vz > 0.25:
					eb.rotation.y = atan2(vx, vz)
			if (f & FLAG_HAS_MOVE_IDX) != 0 and spatial_hash != null:
				var ncx := floori(nx * INV_CELL)
				var ncz := floori(nz * INV_CELL)
				if ncx != spatial_cx[i] or ncz != spatial_cz[i]:
					spatial_cx[i] = ncx
					spatial_cz[i] = ncz
					spatial_hash.relocate(eb)
					if mode != 2 and eb.over_open_sky() and not eb.on_firm_ground():
						_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			if batch_id[i] >= 0 and proxy_slot[i] >= 0:
				_mm_idx.append(i)
		EnemyBase.soa_syncing = false

	# --- Pass 2: Zero-copy direct PackedFloat32Array writes + ONE bulk MultiMesh.buffer upload per archetype ---
	var n_mm := _mm_idx.size()
	var n_batches := _batches.size()
	if n_mm > 0 and n_batches > 0:
		for b_idx in n_batches:
			_batch_bufs[b_idx] = _batches[b_idx].take_raw_buffer() if is_instance_valid(_batches[b_idx]) else PackedFloat32Array()
		for k in n_mm:
			var i := _mm_idx[k]
			var bid := batch_id[i]
			var pslot := proxy_slot[i]
			if bid < 0 or bid >= n_batches or not is_instance_valid(_batches[bid]):
				continue
			var f := flags[i]
			var buf: PackedFloat32Array = _batch_bufs[bid]
			_batch_bufs[bid] = null
			var o := pslot * _batch_strides[bid]
			if (f & FLAG_FLAT_PARENT) != 0 and ((f & FLAG_CUSTOM_PROXY_XF) == 0 or (f & FLAG_STEERS_MESH) != 0):
				buf[o + 3] = pos_x[i]
				buf[o + 7] = pos_y[i]
				buf[o + 11] = pos_z[i]
			else:
				var eb := nodes[i]
				var xf: Transform3D = eb.proxy_transform() if (f & FLAG_CUSTOM_PROXY_XF) != 0 else eb.global_transform
				var b := xf.basis
				var org := xf.origin
				buf[o] = b.x.x
				buf[o + 1] = b.y.x
				buf[o + 2] = b.z.x
				buf[o + 3] = org.x
				buf[o + 4] = b.x.y
				buf[o + 5] = b.y.y
				buf[o + 6] = b.z.y
				buf[o + 7] = org.y
				buf[o + 8] = b.x.z
				buf[o + 9] = b.y.z
				buf[o + 10] = b.z.z
				buf[o + 11] = org.z
			_batch_bufs[bid] = buf
			_batch_dirty[bid] = 1
		for b_idx in n_batches:
			var buf: PackedFloat32Array = _batch_bufs[b_idx]
			_batch_bufs[b_idx] = null
			if is_instance_valid(_batches[b_idx]):
				_batches[b_idx].return_raw_buffer(buf, _batch_dirty[b_idx] != 0)
			_batch_dirty[b_idx] = 0
	elif n_batches > 0:
		for b_idx in n_batches:
			if _batch_dirty[b_idx] != 0 and is_instance_valid(_batches[b_idx]):
				_batches[b_idx].flush()
			_batch_dirty[b_idx] = 0


# In a small crowd every near machine steps by itself, and only those that stand afar take turns.
func _step_afar(tick_dt: float, slot_tick: int, player_ref: Variant, flow_cb: Callable, uncloaked: bool) -> void:
	for i in _near_indices:
		if i >= count or tier[i] != EnemyBase.LodTier.NEAR or (flags[i] & FLAG_ALIVE) == 0 or (flags[i] & FLAG_FROZEN) != 0:
			continue
		var eb := nodes[i]
		if is_instance_valid(eb) and eb.is_afar():
			eb.step_near_due(tick_dt, slot_tick)
			# Always: nobody else notes where it is now, and by that it is called back.
			_pull_node(i, eb, player_ref, flow_cb, uncloaked)


func _step_near_roster(tick_dt: float, slot_tick: int, player_ref: Variant, flow_cb: Callable,
		uncloaked: bool, direct_mode: bool) -> void:
	if direct_mode:
		for i in count:
			if tier[i] != EnemyBase.LodTier.NEAR:
				continue
			var f := flags[i]
			if (f & FLAG_ALIVE) == 0 or (f & FLAG_FROZEN) != 0:
				continue
			var eb := nodes[i]
			if not is_instance_valid(eb):
				continue
			if (f & FLAG_BATCHED) == 0:
				var ser := serial[i]
				var rk := rank[i]
				var due := ((slot_tick + 1) % 10 == ser % 10) if rk >= 8 else (slot_tick % 5 == ser % 5)
				if due or not eb.is_physics_processing():
					eb.step_near_due(tick_dt, slot_tick)
					if eb.soa_dirty:
						_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			else:
				eb.step_near_due(tick_dt, slot_tick)
				_pull_node(i, eb, player_ref, flow_cb, uncloaked)
		return
	# Collect any due/scheduled MID mobs (<= HORDE_MID_CAP, typically 0-2 per tick) so they
	# interleave in SceneTree order with NEAR mobs before Pass 1 moves fast-path MID/FAR mobs.
	var mid_sched_keys := PackedInt64Array()
	for mk in _mid_indices.size():
		var mi := _mid_indices[mk]
		if mi < 0 or mi >= count or tier[mi] != EnemyBase.LodTier.MID:
			continue
		var mf := flags[mi]
		if (mf & FLAG_ALIVE) == 0 or (mf & FLAG_FROZEN) != 0 or (mf & FLAG_PRIORITY) != 0:
			continue
		var meb := nodes[mi]
		if not is_instance_valid(meb):
			continue
		var m_phys := meb.is_physics_processing()
		if not m_phys and (mf & FLAG_BATCHED) == 0:
			continue
		var m_lt := last_tick[mi]
		if m_lt < 0 and _native_active and _native_stepper != null:
			var st_m: PackedFloat64Array = _native_stepper.call("read_slot_state", mi)
			if st_m.size() >= 11:
				m_lt = int(st_m[10])
				last_tick[mi] = m_lt
		var m_due := m_lt < 0 or ((slot_tick + 2) & 15) == (serial[mi] & 15)
		if m_phys or m_due or (mf & FLAG_CAN_FAST) == 0:
			var m_ord := mini(meb.get_index() if meb.is_inside_tree() else serial[mi], 0xFFFF)
			mid_sched_keys.append((m_ord << 16) | (mi & 0xFFFF))
	if mid_sched_keys.size() > 1:
		mid_sched_keys.sort()
	var n_near := _near_indices.size()
	var n_mid_s := mid_sched_keys.size()
	var nk := 0
	var mk := 0
	while nk < n_near or mk < n_mid_s:
		var take_mid := false
		if mk < n_mid_s:
			if nk >= n_near:
				take_mid = true
			else:
				var ni_peek := _near_indices[nk]
				var neb_peek := nodes[ni_peek] if (ni_peek >= 0 and ni_peek < count) else null
				var n_ord := mini(neb_peek.get_index() if (is_instance_valid(neb_peek) and neb_peek.is_inside_tree()) else (serial[ni_peek] if ni_peek >= 0 and ni_peek < count else 0xFFFF), 0xFFFF)
				if (mid_sched_keys[mk] >> 16) < n_ord:
					take_mid = true
		if take_mid:
			var mi := int(mid_sched_keys[mk] & 0xFFFF)
			mk += 1
			var meb := nodes[mi]
			if not is_instance_valid(meb):
				continue
			if meb.is_physics_processing():
				meb.soa_sync_rate()
				_pull_node(mi, meb, player_ref, flow_cb, uncloaked)
			if (flags[mi] & FLAG_BATCHED) == 0:
				continue
			var m_lt := last_tick[mi]
			if slot_tick == m_lt or slot_tick == manual_frame[mi]:
				continue
			var m_due := m_lt < 0 or ((slot_tick + 2) & 15) == (serial[mi] & 15)
			if m_due or (flags[mi] & FLAG_CAN_FAST) == 0:
				meb.step_lod_due(tick_dt, slot_tick)
				_pull_node(mi, meb, player_ref, flow_cb, uncloaked)
		else:
			var i := _near_indices[nk]
			nk += 1
			if i < 0 or i >= count or tier[i] != EnemyBase.LodTier.NEAR:
				continue
			var f := flags[i]
			if (f & FLAG_ALIVE) == 0 or (f & FLAG_FROZEN) != 0:
				continue
			var eb := nodes[i]
			if not is_instance_valid(eb):
				continue
			if (f & FLAG_BATCHED) == 0:
				var ser := serial[i]
				var rk := rank[i]
				var due := ((slot_tick + 1) % 10 == ser % 10) if rk >= 8 else (slot_tick % 5 == ser % 5)
				if due or not eb.is_physics_processing():
					eb.step_near_due(tick_dt, slot_tick)
					if eb.soa_dirty:
						_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			else:
				eb.step_near_due(tick_dt, slot_tick)
				_pull_node(i, eb, player_ref, flow_cb, uncloaked)


func _advance_batch_flash(i: int, eb: EnemyBase, elapsed: float) -> void:
	var fl := flash[i]
	if fl <= 0.0:
		return
	var next_fl := maxf(0.0, fl - elapsed / flash_dur[i])
	flash[i] = next_fl
	flash_dirty[i] = 1
	var bid := batch_id[i]
	var pslot := proxy_slot[i]
	if bid >= 0 and pslot >= 0:
		var lift := FlashGuard.whiten(_fade_hit_light(next_fl, flash_dur[i], flash_mix[i], flash_peak[i]))
		_batches[bid].write_slot_color_deferred(pslot, 1.0 + lift * 2.0, 1.0 + lift * 1.7, 1.0 + lift, 1.0)
		_batch_dirty[bid] = 1
	else:
		eb.soa_set_flash_and_paint(next_fl)
		flash_dirty[i] = 0


# A library built before height_at() takes every square of the ground for split the same way. That holds in most parks.
static func knows_ground(native: Object, squares: PackedByteArray) -> bool:
	return native.has_method("height_at") or not squares.has(TURNED_SQUARE)


func _ensure_native_heightfield(native: Object, ground_ref: Variant) -> bool:
	# One built before height_at() takes every square of the ground for split the same way.
	if ground_ref == null or not native.has_method("height_at"):
		_hf_ready = false
		return false
	var terr: Variant = ground_ref
	if not terr.has_method("native_floor_parts"):
		var gctx: Variant = ground_ref.get("ctx")
		if gctx == null:
			_hf_ready = false
			return false
		var gflow: Variant = gctx.get("flow")
		if gflow != null and bool(gflow.get("in_arena")):
			_hf_ready = false
			return false
		terr = gctx.get("terrain")
		if terr == null or not terr.has_method("native_floor_parts"):
			_hf_ready = false
			return false
	var ov: Variant = terr.get("overlays")
	if ov is Array and not (ov as Array).is_empty():
		_hf_ready = false
		return false
	var stg := int(terr.get("stage"))
	var revision: int = terr.stage_revision()
	var offsets: Array[float] = terr.roof_offsets(stg)
	var is_known: bool = terr == _hf_ground and revision == _hf_revision and offsets == _hf_offsets
	if is_known and (_hf_ready or _hf_refused):
		return _hf_ready
	var parts: Dictionary = terr.native_floor_parts(stg)
	var h_arr: PackedFloat32Array = parts.get("heights", PackedFloat32Array())
	if h_arr.is_empty():
		_hf_ready = false
		return false
	var holes: PackedByteArray = parts.get("holes", PackedByteArray())
	_hf_refused = not knows_ground(native, holes)
	if _hf_refused:
		_hf_ready = false
		_hf_ground = terr
		_hf_revision = revision
		_hf_offsets = offsets
		return false
	var under: PackedFloat32Array = parts.get("under", PackedFloat32Array())
	var park_side := int(terr.PARK_SIDE)
	var half: float
	var cells: int
	var side: int
	if h_arr.size() == park_side * park_side:
		half = float(terr.PARK_HALF)
		cells = int(terr.PARK_CELLS)
		side = park_side
	else:
		half = float(terr.HALF)
		cells = int(terr.CELLS)
		side = int(terr.SIDE)
	var inv_step := float(terr.INV_STEP)
	native.call("set_heightfield", h_arr, holes, under, half, cells, side, inv_step)
	_hf_ground = terr
	_hf_revision = revision
	_hf_offsets = offsets
	_hf_ready = true
	return true


func _step_native(native: Object, tick_dt: float, slot_tick: int, horde_on: bool,
		player_ref: Variant, ball_pos: Vector3, flow_cb: Callable, flow_live: bool,
		uncloaked: bool, ground_ref: Variant, spatial_hash: RefCounted) -> bool:
	var n := count
	_native_active = true
	for i in n:
		var f := flags[i]
		if (f & FLAG_ALIVE) != 0 and (f & FLAG_FROZEN) == 0 and (f & FLAG_PLAYER_TARGET) == 0 \
				and tier[i] != EnemyBase.LodTier.NEAR and ((f & FLAG_CAN_FAST) != 0 or (f & FLAG_HOVER_FAR) != 0):
			var eb := nodes[i]
			if is_instance_valid(eb) and eb.target != null:
				var bp := eb.soa_ball_direct()
				var tspd: float = (eb.target.planar_velocity() as Vector3).length() if (f & FLAG_SWARM) != 0 else 0.0
				native.call("set_slot_target", i, bp.x, bp.z, tspd)
			else:
				native.call("set_slot_target", i, NAN, NAN, 0.0)
	var n_batches := _batches.size()
	for b_idx in n_batches:
		_batch_bufs[b_idx] = _batches[b_idx].take_raw_buffer() if is_instance_valid(_batches[b_idx]) else PackedFloat32Array()
		_batch_dirty[b_idx] = 0

	var flash_scale := FlashGuard.WHITE_SHARE if FlashGuard.on else 1.0
	EnemyBase.soa_syncing = true
	var ev: PackedInt32Array = native.call("step_tick", n, tick_dt, slot_tick, horde_on, flow_live,
		ball_pos.x, ball_pos.z, _last_ball_spd, flash_scale, _swarm_state, _swarm_high, _swarm_data, _batch_strides, _batch_bufs)
	EnemyBase.soa_syncing = false

	# First mark dirty batches and return ALL MultiMesh buffers before running any GDScript callbacks
	var ev_len := ev.size()
	var k := 0
	while k + 1 < ev_len:
		if ev[k + 1] == EVT_BATCH_DIRTY:
			var bid := ev[k]
			if bid >= 0 and bid < n_batches:
				_batch_dirty[bid] = 1
		k += 2
	for b_idx in n_batches:
		var buf: PackedFloat32Array = _batch_bufs[b_idx]
		_batch_bufs[b_idx] = null
		if is_instance_valid(_batches[b_idx]):
			_batches[b_idx].return_raw_buffer(buf, _batch_dirty[b_idx] != 0)
		_batch_dirty[b_idx] = 0

	# Process the small set of non-standard / due / fallback events (~5-15 per tick)
	var extra_mm_dirty := false
	k = 0
	while k + 1 < ev_len:
		var i := ev[k]
		var code := ev[k + 1]
		k += 2
		if code == EVT_BATCH_DIRTY or i < 0 or i >= n:
			continue
		var eb := nodes[i]
		if code == EVT_NODE_DEAD or not is_instance_valid(eb):
			flags[i] = 0
			continue
		match code:
			EVT_NEAR_NATIVE_DUE:
				eb.step_near_due(tick_dt, slot_tick)
				if eb.soa_dirty:
					_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			EVT_NEAR_DUE:
				eb.step_near_due(tick_dt, slot_tick)
				_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			EVT_NEAR_SLOPE_FB:
				var st: PackedFloat64Array = native.call("read_slot_state", i)
				flush_clocks_to(i, eb)
				if st.size() >= 6:
					eb.soa_fallback_near_slide(tick_dt, Vector3(float(st[3]), 0.0, float(st[5])))
				_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			EVT_SYNC_RATE:
				eb.soa_sync_rate()
				_pull_node(i, eb, player_ref, flow_cb, uncloaked)
				if _step_single_batched_after_sync(native, i, eb, tick_dt, slot_tick, horde_on, player_ref, ball_pos, flow_cb, flow_live, uncloaked, ground_ref, spatial_hash):
					extra_mm_dirty = true
			EVT_LOD_DUE, EVT_CUSTOM_TARGET:
				eb.step_lod_due(tick_dt, slot_tick)
				_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			EVT_SWARM_DUE:
				flush_clocks_to(i, eb)
				var st: PackedFloat64Array = native.call("read_slot_state", i)
				if st.size() >= 11:
					pos_x[i] = float(st[0])
					pos_y[i] = float(st[1])
					pos_z[i] = float(st[2])
					flash[i] = float(st[9])
					last_tick[i] = int(st[10])
				var is_far := tier[i] == EnemyBase.LodTier.FAR
				var lt := last_tick[i]
				var ticks := maxi(1, slot_tick - lt) if lt >= 0 else 1
				var elapsed := minf(float(ticks) * tick_dt, 0.70 if is_far else 0.30)
				var move_dt := elapsed if is_far else tick_dt
				if flash[i] > 0.0:
					_advance_batch_flash(i, eb, elapsed)
					if batch_id[i] >= 0 and proxy_slot[i] >= 0:
						extra_mm_dirty = true
					eb.soa_set_flash_raw(flash[i])
				var sv := eb.soa_step_swarm_stride(move_dt, flow_live)
				var sid := swarm_id[i]
				var sw_st := _swarm_state[sid] if sid >= 0 else -1
				steer_x[i] = sv.x
				steer_z[i] = sv.z
				vel_x[i] = sv.x
				vel_z[i] = sv.z
				wing_state[i] = sw_st
				last_tick[i] = slot_tick
				manual_frame[i] = slot_tick
				var next_xz := Vector2(pos_x[i] + vel_x[i] * move_dt, pos_z[i] + vel_z[i] * move_dt)
				var nx := next_xz.x
				var nz := next_xz.y
				var gy: float = ground_ref.height(nx, nz)
				var hover := SWARM_HOVER_HIGH if (sid >= 0 and (_swarm_high[sid] & 1) != 0) else SWARM_HOVER
				var next_y := maxf(lerpf(pos_y[i], gy + hover, minf(1.0, SWARM_CLIMB * move_dt)), gy + SWARM_HOVER)
				var vy := (next_y - pos_y[i]) / maxf(move_dt, 0.000001)
				vel_y[i] = vy
				var py := pos_y[i] + vel_y[i] * move_dt
				pos_x[i] = nx
				pos_y[i] = py
				pos_z[i] = nz
				var f := flags[i]
				EnemyBase.soa_syncing = true
				eb.set_notify_local_transform(false)
				if (f & FLAG_FLAT_PARENT) != 0:
					eb.position = Vector3(nx, py, nz)
				else:
					eb.global_position = Vector3(nx, py, nz)
				eb.set_notify_local_transform(true)
				EnemyBase.soa_syncing = false
				if (f & FLAG_PROXIED) == 0 and sv.x * sv.x + sv.z * sv.z > 0.25:
					eb.rotation.y = atan2(sv.x, sv.z)
				if (f & FLAG_HAS_MOVE_IDX) != 0 and spatial_hash != null:
					var ncx := floori(nx * INV_CELL)
					var ncz := floori(nz * INV_CELL)
					if ncx != spatial_cx[i] or ncz != spatial_cz[i]:
						spatial_cx[i] = ncx
						spatial_cz[i] = ncz
						spatial_hash.relocate(eb)
				var bid := batch_id[i]
				var pslot := proxy_slot[i]
				if bid >= 0 and pslot >= 0:
					_batches[bid].write_slot_pos_only(pslot, nx, py, nz)
					_batch_dirty[bid] = 1
					extra_mm_dirty = true
				eb.velocity = Vector3(vel_x[i], vel_y[i], vel_z[i])
				eb.soa_apply_swarm_flight(Vector3(steer_x[i], 0.0, steer_z[i]), wing_state[i])
				eb.soa_record_step(slot_tick, elapsed, not is_far)
				if (flags[i] & FLAG_SOAKED) != 0 and not eb.soa_is_soaked():
					flags[i] = flags[i] & ~FLAG_SOAKED
				_push_slot_to_native(native, i, eb)
			EVT_MID_CUSTOM:
				flush_clocks_to(i, eb)
				var st: PackedFloat64Array = native.call("read_slot_state", i)
				if st.size() >= 11:
					pos_x[i] = float(st[0])
					pos_y[i] = float(st[1])
					pos_z[i] = float(st[2])
					vel_y[i] = float(st[4])
					flash[i] = float(st[9])
					last_tick[i] = int(st[10])
				var lt := last_tick[i]
				var ticks := maxi(1, slot_tick - lt) if lt >= 0 else 1
				var elapsed := minf(float(ticks) * tick_dt, 0.30)
				if flash[i] > 0.0:
					_advance_batch_flash(i, eb, elapsed)
					if batch_id[i] >= 0 and proxy_slot[i] >= 0:
						extra_mm_dirty = true
					eb.soa_set_flash_raw(flash[i])
				var sv := eb.soa_step_mid_stride(tick_dt) if flow_live else Vector3.ZERO
				var f := flags[i]
				var dx := (sv.x + sep_x[i]) if (f & FLAG_CROWD_STEER) != 0 else 0.0
				var dz := (sv.z + sep_z[i]) if (f & FLAG_CROWD_STEER) != 0 else 0.0
				steer_x[i] = sv.x
				steer_z[i] = sv.z
				vel_x[i] = dx
				vel_z[i] = dz
				last_tick[i] = slot_tick
				manual_frame[i] = slot_tick
				var next_xz := Vector2(pos_x[i] + vel_x[i] * tick_dt, pos_z[i] + vel_z[i] * tick_dt)
				var nx := next_xz.x
				var nz := next_xz.y
				var gy: float = ground_ref.height(nx, nz)
				var floor_y := gy + half_h[i]
				var py := pos_y[i]
				var vy := vel_y[i]
				if vy > 0.0 or py > floor_y + 0.05:
					vy -= GRAVITY * tick_dt
					py += vy * tick_dt
					if py <= floor_y:
						py = floor_y
						vy = 0.0
				else:
					py = floor_y
					vy = 0.0
				pos_x[i] = nx
				pos_y[i] = py
				pos_z[i] = nz
				vel_y[i] = vy
				EnemyBase.soa_syncing = true
				eb.set_notify_local_transform(false)
				if (f & FLAG_FLAT_PARENT) != 0:
					eb.position = Vector3(nx, py, nz)
				else:
					eb.global_position = Vector3(nx, py, nz)
				eb.set_notify_local_transform(true)
				EnemyBase.soa_syncing = false
				if (f & FLAG_HAS_MOVE_IDX) != 0 and spatial_hash != null:
					var ncx := floori(nx * INV_CELL)
					var ncz := floori(nz * INV_CELL)
					if ncx != spatial_cx[i] or ncz != spatial_cz[i]:
						spatial_cx[i] = ncx
						spatial_cz[i] = ncz
						spatial_hash.relocate(eb)
				var bid := batch_id[i]
				var pslot := proxy_slot[i]
				if bid >= 0 and pslot >= 0:
					_batches[bid].write_slot_pos_only(pslot, nx, py, nz)
					_batch_dirty[bid] = 1
					extra_mm_dirty = true
				eb.velocity = Vector3(vel_x[i], vel_y[i], vel_z[i])
				eb.soa_set_steer(Vector3(steer_x[i], 0.0, steer_z[i]))
				eb.soa_record_step(slot_tick, elapsed, true)
				if (flags[i] & FLAG_SOAKED) != 0 and not eb.soa_is_soaked():
					flags[i] = flags[i] & ~FLAG_SOAKED
				if not eb.gathers_pace():
					flags[i] = flags[i] & ~FLAG_CUSTOM_MID
				_push_slot_to_native(native, i, eb)
			EVT_SOAKED:
				var st: PackedFloat64Array = native.call("read_slot_state", i)
				if st.size() >= 9 and not eb.soa_tick_soaked(st[8]):
					flags[i] = flags[i] & ~FLAG_SOAKED
					native.call("set_slot_flags", i, flags[i])
			EVT_FLASH_PAINT:
				var st: PackedFloat64Array = native.call("read_slot_state", i)
				if st.size() >= 10:
					eb.soa_set_flash_and_paint(float(st[9]))
			EVT_YAW_CUSTOM:
				var st: PackedFloat64Array = native.call("read_slot_state", i)
				var mesh := eb.soa_steers_mesh()
				if st.size() >= 6 and mesh != null and is_instance_valid(mesh):
					var local_v := eb.global_basis.transposed() * Vector3(float(st[3]), 0.0, float(st[5]))
					var next_yaw := atan2(-local_v.x, -local_v.z)
					if absf(angle_difference(mesh.rotation.y, next_yaw)) > 0.025:
						mesh.rotation.y = next_yaw
						eb.soa_set_far_yaw(next_yaw)
						var bid := batch_id[i]
						var pslot := proxy_slot[i]
						if bid >= 0 and pslot >= 0:
							_batches[bid].write_slot_transform_deferred(pslot, eb.proxy_transform())
							_batch_dirty[bid] = 1
							extra_mm_dirty = true
			EVT_RELOCATE:
				if spatial_hash != null:
					spatial_hash.relocate(eb)
				if (flags[i] & FLAG_SWARM) == 0 and eb.over_open_sky() and not eb.on_firm_ground():
					_pull_node(i, eb, player_ref, flow_cb, uncloaked)
			EVT_MM_CUSTOM:
				var bid := batch_id[i]
				var pslot := proxy_slot[i]
				if bid >= 0 and pslot >= 0:
					var xf: Transform3D = eb.proxy_transform() if (flags[i] & FLAG_CUSTOM_PROXY_XF) != 0 else eb.global_transform
					_batches[bid].write_slot_transform_deferred(pslot, xf)
					_batch_dirty[bid] = 1
					extra_mm_dirty = true

	if extra_mm_dirty:
		for b_idx in n_batches:
			if _batch_dirty[b_idx] != 0:
				_batches[b_idx].flush()
				_batch_dirty[b_idx] = 0
	return true


func _step_single_batched_after_sync(native: Object, i: int, eb: EnemyBase, tick_dt: float,
		slot_tick: int, horde_on: bool, player_ref: Variant, ball_pos: Vector3,
		flow_cb: Callable, flow_live: bool, uncloaked: bool, ground_ref: Variant,
		spatial_hash: RefCounted) -> bool:
	var f := flags[i]
	if (f & FLAG_BATCHED) == 0:
		return false
	var lt := last_tick[i]
	if slot_tick == lt or slot_tick == manual_frame[i]:
		return false
	var is_far := tier[i] == EnemyBase.LodTier.FAR
	var due := is_far or ((slot_tick + 2) & 15) == (serial[i] & 15)
	if lt < 0:
		due = true
	var is_hover_far := is_far and (f & FLAG_HOVER_FAR) != 0
	if not (((f & FLAG_CAN_FAST) != 0 or is_hover_far) and (is_far or not due)):
		eb.step_lod_due(tick_dt, slot_tick)
		_pull_node(i, eb, player_ref, flow_cb, uncloaked)
		return false
	var ticks := maxi(1, slot_tick - lt) if lt >= 0 else 1
	var elapsed := minf(float(ticks) * tick_dt, 0.70 if is_far else 0.30)
	var is_sw := (f & FLAG_SWARM) != 0
	var move_dt := elapsed if is_far else tick_dt
	var mm_dirty := false
	if flash[i] > 0.0:
		_advance_batch_flash(i, eb, elapsed)
		if batch_id[i] >= 0 and proxy_slot[i] >= 0:
			mm_dirty = true
		eb.soa_set_flash_raw(flash[i])
	var dx := 0.0
	var dz := 0.0
	if is_far and not is_sw:
		var playing: bool = flow_live if (f & FLAG_FLOW_LIVE) != 0 else eb.soa_in_play_direct()
		if playing and eb.target != null:
			var tbx := ball_pos.x
			var tbz := ball_pos.z
			if (f & FLAG_PLAYER_TARGET) == 0:
				var bp := eb.soa_ball_direct()
				tbx = bp.x
				tbz = bp.z
			var rx := tbx - pos_x[i]
			var rz := tbz - pos_z[i]
			var d2 := rx * rx + rz * rz
			if d2 > 1.0:
				var scale_d := FAR_SPEED / sqrt(d2)
				var desired := Vector3(rx * scale_d, 0.0, rz * scale_d)
				dx = desired.x
				dz = desired.z
				if horde_on:
					var snap3: PackedFloat32Array = native.call("read_snap_positions", count)
					if snap3.size() >= count * 3:
						for pi in count:
							if pi == i:
								continue
							var o3 := pi * 3
							pos_x[pi] = snap3[o3]
							pos_y[pi] = snap3[o3 + 1]
							pos_z[pi] = snap3[o3 + 2]
					_build_spatial_grid(count)
					if (f & FLAG_CHASER) != 0:
						if (f & FLAG_FLANKER) == 0:
							var stx := steer_x[i]
							var stz := steer_z[i]
							if (stx == 0.0 and stz == 0.0) or (slot_tick % CHASER_FAR_RANK_TICKS) == (serial[i] % CHASER_FAR_RANK_TICKS):
								var adj := _soa_pack_approach(i, dx, dz, FAR_SPEED)
								steer_x[i] = adj.x
								steer_z[i] = adj.y
								dx = adj.x
								dz = adj.y
							else:
								dx = stx
								dz = stz
					else:
						var adj := _soa_spaced_approach(i, desired, slot_tick)
						dx = adj.x
						dz = adj.z
		if (f & FLAG_STEERS_MESH) != 0 and (dx != 0.0 or dz != 0.0):
			var cur_yaw := yaw[i]
			if cur_yaw == INF or ((slot_tick + serial[i]) & 3) == 0:
				var next_yaw := atan2(-dx, -dz)
				var mesh := eb.soa_steers_mesh()
				if mesh != null and is_instance_valid(mesh):
					if (f & FLAG_FLAT_PARENT) == 0 or eb.basis != Basis.IDENTITY:
						var local_v := (eb.basis.transposed() if (f & FLAG_FLAT_PARENT) != 0 else eb.global_basis.transposed()) * Vector3(dx, 0.0, dz)
						next_yaw = atan2(-local_v.x, -local_v.z)
					if cur_yaw == INF:
						cur_yaw = mesh.rotation.y
					if absf(angle_difference(cur_yaw, next_yaw)) > 0.025:
						yaw[i] = next_yaw
						eb.soa_set_far_yaw(next_yaw)
						mesh.rotation.y = next_yaw
						var ybid := batch_id[i]
						var yslot := proxy_slot[i]
						if ybid >= 0 and yslot >= 0:
							if (f & FLAG_FLAT_PARENT) != 0 and eb.basis == Basis.IDENTITY:
								_batches[ybid].write_slot_yaw_pos(yslot, cos(next_yaw), sin(next_yaw), pos_x[i], pos_y[i], pos_z[i])
							else:
								_batches[ybid].write_slot_transform_deferred(yslot, eb.proxy_transform())
							_batch_dirty[ybid] = 1
							mm_dirty = true
					else:
						yaw[i] = cur_yaw
						eb.soa_set_far_yaw(cur_yaw)
	elif is_sw:
		var playing: bool = flow_live if (f & FLAG_FLOW_LIVE) != 0 else eb.soa_in_play_direct()
		if playing:
			var sid := swarm_id[i]
			var sw_st := _swarm_state[sid] if sid >= 0 else -1
			var sw_stride := 8 if rank[i] >= 8 else 6
			if horde_on and rank[i] >= 2 and sw_st >= 0 and sw_st != SWARM_STATE_DIVING \
					and wing_state[i] == sw_st and ((serial[i] + slot_tick) % sw_stride) != 0:
				dx = steer_x[i]
				dz = steer_z[i]
			else:
				var sv := eb.soa_step_swarm_stride(move_dt, true)
				dx = sv.x
				dz = sv.z
				steer_x[i] = dx
				steer_z[i] = dz
				wing_state[i] = sw_st
	else:
		var playing: bool = flow_live if (f & FLAG_FLOW_LIVE) != 0 else eb.soa_in_play_direct()
		if playing:
			var sv := eb.soa_step_mid_stride(move_dt)
			dx = sv.x
			dz = sv.z
			steer_x[i] = dx
			steer_z[i] = dz
		else:
			steer_x[i] = 0.0
			steer_z[i] = 0.0
	if not is_sw:
		if (f & FLAG_CROWD_STEER) != 0:
			dx += sep_x[i]
			dz += sep_z[i]
		else:
			dx = 0.0
			dz = 0.0
	vel_x[i] = dx
	vel_z[i] = dz
	last_tick[i] = slot_tick
	manual_frame[i] = slot_tick
	var orig_x := pos_x[i]
	var orig_z := pos_z[i]
	var next_xz := Vector2(orig_x + vel_x[i] * move_dt, orig_z + vel_z[i] * move_dt)
	var nx := next_xz.x
	var nz := next_xz.y
	var py := pos_y[i]
	var vy := vel_y[i]
	var gy: float = ground_ref.height(nx, nz)
	if is_sw:
		var sid := swarm_id[i]
		var hover := SWARM_HOVER_HIGH if (sid >= 0 and (_swarm_high[sid] & 1) != 0) else SWARM_HOVER
		var target_y := lerpf(py, gy + hover, minf(1.0, SWARM_CLIMB * move_dt))
		var next_y := maxf(target_y, gy + SWARM_HOVER)
		vel_y[i] = (next_y - py) / maxf(move_dt, 0.000001)
		vy = vel_y[i]
		py = py + vy * move_dt
	elif is_hover_far:
		var gy0: float = ground_ref.height(orig_x, orig_z)
		var diff := gy0 + WINCH_HOVER - py
		vy = diff * WINCH_CLIMB
		py = py + vy * (1.0 - exp(-WINCH_CLIMB * move_dt)) / WINCH_CLIMB
	else:
		var floor_y := gy + half_h[i]
		if vy > 0.0 or py > floor_y + 0.05:
			vy -= GRAVITY * move_dt
			py += vy * move_dt
			if py <= floor_y:
				py = floor_y
				vy = 0.0
		else:
			py = floor_y
			vy = 0.0
	pos_x[i] = nx
	pos_y[i] = py
	pos_z[i] = nz
	vel_y[i] = vy
	EnemyBase.soa_syncing = true
	eb.set_notify_local_transform(false)
	if (f & FLAG_FLAT_PARENT) != 0:
		eb.position = Vector3(nx, py, nz)
	else:
		eb.global_position = Vector3(nx, py, nz)
	eb.set_notify_local_transform(true)
	EnemyBase.soa_syncing = false
	if is_sw and (f & FLAG_PROXIED) == 0 and vel_x[i] * vel_x[i] + vel_z[i] * vel_z[i] > 0.25:
		eb.rotation.y = atan2(vel_x[i], vel_z[i])
	if (f & FLAG_HAS_MOVE_IDX) != 0 and spatial_hash != null:
		var ncx := floori(nx * INV_CELL)
		var ncz := floori(nz * INV_CELL)
		if ncx != spatial_cx[i] or ncz != spatial_cz[i]:
			spatial_cx[i] = ncx
			spatial_cz[i] = ncz
			spatial_hash.relocate(eb)
	var bid := batch_id[i]
	var pslot := proxy_slot[i]
	if bid >= 0 and pslot >= 0:
		if (f & FLAG_FLAT_PARENT) != 0 and ((f & FLAG_CUSTOM_PROXY_XF) == 0 or (f & FLAG_STEERS_MESH) != 0):
			_batches[bid].write_slot_pos_only(pslot, nx, py, nz)
		else:
			var xf: Transform3D = eb.proxy_transform() if (f & FLAG_CUSTOM_PROXY_XF) != 0 else eb.global_transform
			_batches[bid].write_slot_transform_deferred(pslot, xf)
		_batch_dirty[bid] = 1
		mm_dirty = true
	eb.velocity = Vector3(vel_x[i], vel_y[i], vel_z[i])
	if is_sw:
		eb.soa_apply_swarm_flight(Vector3(steer_x[i], 0.0, steer_z[i]), wing_state[i])
	else:
		eb.soa_set_steer(Vector3(steer_x[i], 0.0, steer_z[i]))
	eb.soa_record_step(slot_tick, elapsed, not is_far)
	if (flags[i] & FLAG_SOAKED) != 0 and not eb.soa_is_soaked():
		flags[i] = flags[i] & ~FLAG_SOAKED
	if (f & FLAG_CROWD_STEER) != 0 and is_far and horde_on and not is_sw and (f & FLAG_CHASER) == 0:
		eb.soa_set_shoulder(Vector3(shoulder_x[i], 0.0, shoulder_z[i]), shoulder_tick[i])
	_push_slot_to_native(native, i, eb)
	return mm_dirty
