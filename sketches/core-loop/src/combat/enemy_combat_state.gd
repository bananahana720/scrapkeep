extends RefCounted

const DamageDoor := preload("res://src/combat/damage_door.gd")

const HEAT_GLOW := 2.0
const HEAT_BONUS := 1.15
const MAX_ARC_MARK_POOL := 64


class EnemyCombatState extends RefCounted:
	var id: int = 0
	var primed_until: float = -INF
	var has_primed: bool = false
	var prow_until: float = -INF
	var has_prow: bool = false
	var clamped_until: float = -INF
	var has_clamped: bool = false
	var marked_until: float = -INF
	var has_mark: bool = false
	var heat_glow: float = -INF
	var heat_ready: float = -INF
	var boss_add: bool = false
	var pendulum_zapped: bool = false
	var pulled_at: float = -INF
	var has_pulled: bool = false
	var reel_damage: float = 0.0
	var has_reel: bool = false
	var shred_amount: float = 0.0
	var shred_cap: float = 0.0
	var shred_idle: float = 0.0
	var has_shred: bool = false
	var guard_linker: Node3D = null
	var has_guard: bool = false
	var exposed_until: float = -INF
	var exposed_window: float = 0.0
	var exposed_verb: String = ""
	var exposed_mark: MeshInstance3D = null
	var has_exposed: bool = false
	var arc_until: float = -INF
	var arc_window: float = 0.0
	var arc_radius: float = 0.0
	var arc_mark: MeshInstance3D = null
	var arc_live_until: float = -INF
	var arc_jumps: int = 0
	var has_arc: bool = false

	func _init(enemy_id: int = 0) -> void:
		id = enemy_id

	func is_empty() -> bool:
		return not has_primed and not has_prow and not has_clamped and not has_mark \
			and heat_glow == -INF and heat_ready == -INF and not boss_add \
			and not pendulum_zapped and not has_pulled and not has_reel \
			and not has_shred and not has_guard and not has_exposed and not has_arc


var entries: Dictionary[int, EnemyCombatState] = {}
var _arc_mark_pool: Array[MeshInstance3D] = []
var _shred_count := 0
var _guard_count := 0
var _exposed_count := 0
var _arc_count := 0
var _pendulum_count := 0
var _pulled_count := 0
var _reel_count := 0
var _boss_add_count := 0


func state_of(id: int) -> EnemyCombatState:
	return entries.get(id)


func _ensure(id: int) -> EnemyCombatState:
	var s: EnemyCombatState = entries.get(id)
	if s == null:
		s = EnemyCombatState.new(id)
		entries[id] = s
	return s


func _prune(id: int, s: EnemyCombatState) -> void:
	if s != null and s.is_empty():
		var _erased := entries.erase(id)


# --- Primed (Conductive Primer) ------------------------------------------------
func set_primed(id: int, until: float) -> void:
	var s := _ensure(id)
	s.has_primed = true
	s.primed_until = until


func is_primed(id: int, clock: float) -> bool:
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.has_primed and s.primed_until > clock


func primer_expired(id: int, clock: float) -> bool:
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.has_primed and s.primed_until <= clock


func erase_primed(id: int) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_primed:
		return
	s.has_primed = false
	s.primed_until = -INF
	_prune(id, s)


# --- Prow stagger --------------------------------------------------------------
func set_prow(id: int, until: float) -> void:
	var s := _ensure(id)
	s.has_prow = true
	s.prow_until = until


func prow_ready(id: int, clock: float) -> bool:
	var s: EnemyCombatState = entries.get(id)
	return s == null or not s.has_prow or clock >= s.prow_until


func prow_staggered(id: int, clock: float) -> bool:
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.has_prow and clock < s.prow_until


func erase_prow(id: int) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_prow:
		return
	s.has_prow = false
	s.prow_until = -INF
	_prune(id, s)


# --- Clamped (Tarn) ------------------------------------------------------------
func set_clamped(id: int, until: float) -> void:
	var s := _ensure(id)
	s.has_clamped = true
	s.clamped_until = until


func is_clamped(id: int, clock: float) -> bool:
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.has_clamped and s.clamped_until > clock


func erase_clamped(id: int) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_clamped:
		return
	s.has_clamped = false
	s.clamped_until = -INF
	_prune(id, s)


# --- Line marks (Kest/Sable mark-on-kill) --------------------------------------
func set_mark(id: int, until: float) -> void:
	var s := _ensure(id)
	s.has_mark = true
	s.marked_until = until


func is_marked(id: int, clock: float) -> bool:
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.has_mark and s.marked_until > clock


func consume_mark_on_kill(id: int, clock: float) -> bool:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_mark:
		return false
	var live := s.marked_until > clock
	s.has_mark = false
	s.marked_until = -INF
	_prune(id, s)
	return live


# --- Heated --------------------------------------------------------------------
func record_heat_hit(id: int, now: float) -> Dictionary:
	var s := _ensure(id)
	var glowing := s.heat_glow > now
	var bonus := glowing and now >= s.heat_ready
	if bonus:
		s.heat_ready = now + HEAT_GLOW
	s.heat_glow = now + HEAT_GLOW
	return {"mult": HEAT_BONUS if bonus else 1.0, "lit": not glowing, "bonus": bonus}


func touch_heat_glow(id: int, until: float) -> void:
	var s := _ensure(id)
	s.heat_glow = until


func is_heated(id: int, clock: float) -> bool:
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.heat_glow > clock


func erase_heat(id: int) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null or (s.heat_glow == -INF and s.heat_ready == -INF):
		return
	s.heat_glow = -INF
	s.heat_ready = -INF
	_prune(id, s)


# --- Boss adds -----------------------------------------------------------------
func mark_boss_add(id: int) -> void:
	var s := _ensure(id)
	if not s.boss_add:
		s.boss_add = true
		_boss_add_count += 1


func is_boss_add(id: int) -> bool:
	if _boss_add_count == 0:
		return false
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.boss_add


func erase_boss_add(id: int) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.boss_add:
		return
	s.boss_add = false
	_boss_add_count -= 1
	_prune(id, s)


# --- Pendulum tesla zap --------------------------------------------------------
func mark_pendulum_zapped(id: int) -> void:
	var s := _ensure(id)
	if not s.pendulum_zapped:
		s.pendulum_zapped = true
		_pendulum_count += 1


func is_pendulum_zapped(id: int) -> bool:
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.pendulum_zapped


func clear_pendulum_zapped() -> void:
	if _pendulum_count == 0:
		return
	for id: int in entries.keys():
		var s: EnemyCombatState = entries[id]
		if s.pendulum_zapped:
			s.pendulum_zapped = false
			_pendulum_count -= 1
			_prune(id, s)


func has_any_pendulum_zapped() -> bool:
	return _pendulum_count > 0


# --- Pulled recent (Gravity Ledger) --------------------------------------------
func record_pulled(id: int, clock: float) -> void:
	var s := _ensure(id)
	if not s.has_pulled:
		s.has_pulled = true
		_pulled_count += 1
	s.pulled_at = clock


func erase_pulled(id: int) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_pulled:
		return
	s.has_pulled = false
	s.pulled_at = -INF
	_pulled_count -= 1
	_prune(id, s)


func prune_pulled(clock: float, window_s: float) -> Array[int]:
	var active: Array[int] = []
	if _pulled_count == 0:
		return active
	for id: int in entries.keys():
		var s: EnemyCombatState = entries[id]
		if not s.has_pulled:
			continue
		if clock - s.pulled_at > window_s:
			erase_pulled(id)
		else:
			active.append(id)
	return active


func clear_pulled() -> void:
	if _pulled_count == 0:
		return
	for id: int in entries.keys():
		erase_pulled(id)


func has_any_pulled() -> bool:
	return _pulled_count > 0


# --- Reel hits -----------------------------------------------------------------
func add_reel_damage(id: int, dealt: float) -> void:
	var s := _ensure(id)
	if not s.has_reel:
		s.has_reel = true
		_reel_count += 1
	s.reel_damage += dealt


func take_reel_damage_for(first: Node3D) -> float:
	if _reel_count == 0:
		return 0.0
	var out := 0.0
	if first != null:
		var s: EnemyCombatState = entries.get(first.get_instance_id())
		out = s.reel_damage if s != null and s.has_reel else 0.0
	else:
		for s: EnemyCombatState in entries.values():
			if s.has_reel:
				out = maxf(out, s.reel_damage)
	clear_reel_hits()
	return out


func clear_reel_hits() -> void:
	if _reel_count == 0:
		return
	for id: int in entries.keys():
		var s: EnemyCombatState = entries[id]
		if s.has_reel:
			s.has_reel = false
			s.reel_damage = 0.0
			_reel_count -= 1
			_prune(id, s)


func has_any_reel_hits() -> bool:
	return _reel_count > 0


# --- Armor shred ---------------------------------------------------------------
func add_shred(id: int, punch: float, plating_now: float, per_punch: float) -> void:
	var s := _ensure(id)
	if not s.has_shred:
		s.has_shred = true
		_shred_count += 1
	s.shred_cap = maxf(s.shred_cap, plating_now)
	s.shred_amount = minf(s.shred_amount + punch * per_punch, s.shred_cap)
	s.shred_idle = 0.0


func shred_of(id: int) -> float:
	if _shred_count == 0:
		return 0.0
	var s: EnemyCombatState = entries.get(id)
	return s.shred_amount if s != null and s.has_shred else 0.0


func has_any_shred() -> bool:
	return _shred_count > 0


func erase_shred(id: int) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_shred:
		return
	s.has_shred = false
	s.shred_amount = 0.0
	s.shred_cap = 0.0
	s.shred_idle = 0.0
	_shred_count -= 1
	_prune(id, s)


func decay_shred(delta: float, grace: float, hold_decay: float, rest_decay: float, floor_val: float) -> void:
	if _shred_count == 0:
		return
	for id: int in entries.keys():
		var s: EnemyCombatState = entries[id]
		if not s.has_shred:
			continue
		var enemy := instance_from_id(id) as Node3D
		if DamageDoor.dead(enemy):
			erase_shred(id)
			continue
		s.shred_idle += delta
		var resting := s.shred_idle > grace
		s.shred_amount *= exp(-(rest_decay if resting else hold_decay) * delta)
		if resting and s.shred_amount < floor_val:
			erase_shred(id)


# --- Guards (Linker) -----------------------------------------------------------
func set_guard(partner_id: int, linker: Node3D) -> void:
	var s := _ensure(partner_id)
	var valid := is_instance_valid(linker)
	if not s.has_guard and valid:
		s.has_guard = true
		_guard_count += 1
	elif s.has_guard and not valid:
		s.has_guard = false
		_guard_count -= 1
	s.guard_linker = linker if valid else null
	_prune(partner_id, s)


func guard_raw(id: int) -> Node3D:
	if _guard_count == 0:
		return null
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_guard:
		return null
	if not is_instance_valid(s.guard_linker):
		set_guard(id, null)
		return null
	return s.guard_linker


func has_any_guards() -> bool:
	return _guard_count > 0


func erase_guard_for_linker(partner_id: int, linker: Node3D) -> void:
	if partner_id == 0:
		for id: int in entries.keys():
			var s_all: EnemyCombatState = entries.get(id)
			if s_all != null and s_all.has_guard and (not is_instance_valid(s_all.guard_linker) or s_all.guard_linker == linker):
				set_guard(id, null)
		return
	var s: EnemyCombatState = entries.get(partner_id)
	if s != null and s.has_guard and (not is_instance_valid(s.guard_linker) or s.guard_linker == linker):
		set_guard(partner_id, null)


# --- Exposure (Cannon plate) & Arc marks ---------------------------------------
func set_exposure(id: int, until: float, window: float, verb: String, mark: MeshInstance3D = null) -> void:
	var s := _ensure(id)
	if not s.has_exposed:
		s.has_exposed = true
		_exposed_count += 1
	s.exposed_until = until
	s.exposed_window = window
	s.exposed_verb = verb
	s.exposed_mark = mark


func is_exposed(id: int, clock: float) -> bool:
	if _exposed_count == 0:
		return false
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.has_exposed and s.exposed_until > clock


func exposure_expired(id: int, clock: float) -> bool:
	if _exposed_count == 0:
		return false
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.has_exposed and s.exposed_until <= clock


func drop_exposure(id: int, release_mark := true) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_exposed:
		return
	if release_mark and is_instance_valid(s.exposed_mark):
		_release_mark_node(s.exposed_mark, false)
	s.has_exposed = false
	s.exposed_until = -INF
	s.exposed_window = 0.0
	s.exposed_verb = ""
	s.exposed_mark = null
	_exposed_count -= 1
	_prune(id, s)


func acquire_pooled_arc_mark() -> MeshInstance3D:
	while not _arc_mark_pool.is_empty():
		var raw: Variant = _arc_mark_pool.pop_back()
		if is_instance_valid(raw):
			var pooled: MeshInstance3D = raw
			if not pooled.is_queued_for_deletion():
				return pooled
	return null


func pool_arc_mark(mark: MeshInstance3D) -> void:
	if is_instance_valid(mark) and not mark.is_queued_for_deletion() and _arc_mark_pool.size() < MAX_ARC_MARK_POOL:
		mark.visible = false
		_arc_mark_pool.append(mark)


func set_arc_mark(id: int, until: float, window: float, radius: float, mark: MeshInstance3D) -> void:
	var s := _ensure(id)
	if not s.has_arc:
		s.has_arc = true
		_arc_count += 1
	s.arc_until = until
	s.arc_window = window
	s.arc_radius = radius
	s.arc_mark = mark


func set_arc_live(id: int, live_until: float, jumps: int) -> MeshInstance3D:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_arc:
		return null
	s.arc_live_until = live_until
	s.arc_jumps = jumps
	return s.arc_mark if is_instance_valid(s.arc_mark) else null


func is_arc_marked(id: int, clock: float) -> bool:
	if _arc_count == 0:
		return false
	var s: EnemyCombatState = entries.get(id)
	return s != null and s.has_arc and s.arc_until > clock


func live_arc_left(id: int, clock: float) -> float:
	if not is_arc_marked(id, clock):
		return 0.0
	var s: EnemyCombatState = entries[id]
	return maxf(0.0, minf(s.arc_live_until, s.arc_until) - clock)


func spend_live_arc(id: int, clock: float) -> int:
	if live_arc_left(id, clock) <= 0.0:
		return 0
	var s: EnemyCombatState = entries[id]
	s.arc_live_until = -INF
	if is_instance_valid(s.arc_mark):
		_hide_live_belt(s.arc_mark)
	return s.arc_jumps


func find_live_arc_near(target: Node3D, clock: float, max_range: float) -> Node3D:
	if _arc_count == 0:
		return null
	var best: Node3D = null
	var best_m := max_range
	for s: EnemyCombatState in entries.values():
		if not s.has_arc or s.arc_live_until <= clock:
			continue
		var held := instance_from_id(s.id) as Node3D
		if not is_instance_valid(held) or bool(held.call("is_dead")):
			continue
		var far := held.global_position.distance_to(target.global_position)
		if far < best_m:
			best_m = far
			best = held
	return best


func drop_arc_mark(id: int) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null or not s.has_arc:
		return
	if is_instance_valid(s.arc_mark):
		_hide_live_belt(s.arc_mark)
		_release_mark_node(s.arc_mark, true)
	s.has_arc = false
	s.arc_until = -INF
	s.arc_window = 0.0
	s.arc_radius = 0.0
	s.arc_mark = null
	s.arc_live_until = -INF
	s.arc_jumps = 0
	_arc_count -= 1
	_prune(id, s)


func has_any_exposure() -> bool:
	return _exposed_count > 0 or _arc_count > 0


func clear_exposure() -> void:
	if _exposed_count == 0 and _arc_count == 0:
		return
	for id: int in entries.keys():
		drop_exposure(id)
		drop_arc_mark(id)


func step_exposure(clock: float) -> void:
	if _exposed_count == 0 and _arc_count == 0:
		return
	for id: int in entries.keys():
		var s: EnemyCombatState = entries.get(id)
		if s == null:
			continue
		var alive := is_instance_valid(instance_from_id(id))
		if s.has_exposed:
			_step_one_exposure(id, s, clock, alive)
		if s.has_arc:
			_step_one_arc(id, s, clock, alive)


func _step_one_exposure(id: int, s: EnemyCombatState, clock: float, alive: bool) -> void:
	var left := s.exposed_until - clock
	if left <= 0.0 or not alive:
		drop_exposure(id)
	elif is_instance_valid(s.exposed_mark) and s.exposed_window > 0.0:
		s.exposed_mark.set_instance_shader_parameter("left", left / s.exposed_window)


func _step_one_arc(id: int, s: EnemyCombatState, clock: float, alive: bool) -> void:
	var left := s.arc_until - clock
	if left <= 0.0 or not alive:
		drop_arc_mark(id)
		return
	if is_instance_valid(s.arc_mark) and s.arc_window > 0.0:
		s.arc_mark.set_instance_shader_parameter("left", left / s.arc_window)
	if s.arc_live_until <= clock and is_instance_valid(s.arc_mark):
		_hide_live_belt(s.arc_mark)


static func _hide_live_belt(mark: MeshInstance3D) -> void:
	if not is_instance_valid(mark):
		return
	var belt := mark.get_node_or_null("Live") as MeshInstance3D
	if belt != null:
		belt.visible = false


func _release_mark_node(mark: MeshInstance3D, poolable: bool) -> void:
	if not is_instance_valid(mark):
		return
	if mark.get_parent() != null:
		mark.get_parent().remove_child(mark)
	if poolable and mark.name == "ArcMark" and not mark.is_queued_for_deletion() and _arc_mark_pool.size() < MAX_ARC_MARK_POOL:
		mark.visible = false
		_arc_mark_pool.append(mark)
	else:
		mark.queue_free()


# --- Lifecycle cleanup ---------------------------------------------------------
func on_enemy_died(id: int) -> void:
	var s: EnemyCombatState = entries.get(id)
	if s == null:
		return
	erase_primed(id)
	erase_prow(id)
	erase_clamped(id)
	erase_heat(id)
	drop_exposure(id)
	drop_arc_mark(id)
	erase_boss_add(id)
	if s.pendulum_zapped:
		s.pendulum_zapped = false
		_pendulum_count -= 1
	erase_pulled(id)
	_prune(id, s)


func clear_all() -> void:
	clear_exposure()
	entries.clear()
	_shred_count = 0
	_guard_count = 0
	_exposed_count = 0
	_arc_count = 0
	_pendulum_count = 0
	_pulled_count = 0
	_reel_count = 0
	_boss_add_count = 0


func dispose_pool() -> void:
	for s: EnemyCombatState in entries.values():
		if is_instance_valid(s.exposed_mark) and s.exposed_mark.get_parent() == null:
			s.exposed_mark.free()
		if is_instance_valid(s.arc_mark) and s.arc_mark.get_parent() == null:
			s.arc_mark.free()
	entries.clear()
	_shred_count = 0
	_guard_count = 0
	_exposed_count = 0
	_arc_count = 0
	_pendulum_count = 0
	_pulled_count = 0
	_reel_count = 0
	_boss_add_count = 0
	for raw: Variant in _arc_mark_pool:
		if is_instance_valid(raw):
			var mark: Node = raw
			mark.free()
	_arc_mark_pool.clear()
