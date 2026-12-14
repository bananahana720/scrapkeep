extends Node

const EventKinds := preload("res://src/core/event_kinds.gd")
const ElementField := preload("res://src/build/element_field.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const Density := preload("res://src/presentation/density.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const ImpactSpray := preload("res://src/presentation/impact_spray.gd")


const SHOWN_SECONDS := 0.105
const COOLDOWN_SECONDS := 1.0
const SIZE_FROM := 0.95
const SIZE_TO := 1.75
const SYNC_INTERVAL := 0.08

var ctx
var vfx
var drawn := 0

var _clock := 0.0
var _sync_left := 0.0
var _last := {}
var _wound := {}
var _persistent := {}
var _pushed := {}
var _slice_idx := 0
var _cached_field
var _cached_combat


func setup(ctx_ref, vfx_ref) -> void:
	ctx = ctx_ref
	vfx = vfx_ref
	name = "StatusMarks"
	add_to_group(PlayerFx.MARKS_GROUP)
	if ctx.events.has_signal("enemy_spawned") and not ctx.events.is_connected("enemy_spawned", _on_spawned):
		ctx.events.connect("enemy_spawned", _on_spawned)
	if ctx.events.has_signal("stage_content_cleared") and not ctx.events.is_connected("stage_content_cleared", _on_cleared):
		ctx.events.connect("stage_content_cleared", _on_cleared)


func _on_cleared(_reason: String) -> void:
	_persistent.clear()
	_pushed.clear()


func _physics_process(delta: float) -> void:
	_clock += delta
	_sync_left -= delta
	if _sync_left <= 0.0:
		_sync_horde_slice()


func _sync_horde_slice() -> void:
	if not is_inside_tree():
		_sync_left = SYNC_INTERVAL
		return
	_refresh_ctx_refs()
	var sh = _cached_combat.get("spatial_hash") if _cached_combat != null and is_instance_valid(_cached_combat) else null
	var nodes: Array = sh.all() if (sh != null and sh.size() > 24) else get_tree().get_nodes_in_group("enemy")
	if nodes.size() <= 24:
		_sync_left = SYNC_INTERVAL
		_slice_idx = 0
		sync_all()
		return
	_sync_left = SYNC_INTERVAL * 0.25
	var slice := _slice_idx % 4
	_slice_idx = (_slice_idx + 1) % 4
	for i in range(slice, nodes.size(), 4):
		var node = nodes[i]
		if not is_instance_valid(node):
			continue
		if node is EnemyBase:
			var eb := node as EnemyBase
			if eb.lod_tier == EnemyBase.LodTier.FAR or (eb.lod_tier != EnemyBase.LodTier.NEAR and eb.is_proxy_rendered()):
				continue
			sync_enemy(eb)
		elif node is Node3D:
			var enemy := node as Node3D
			if "lod_tier" in enemy and int(enemy.lod_tier) == 2:
				continue
			sync_enemy(enemy)
	if slice == 0:
		for id in _persistent.keys():
			if not is_instance_valid(instance_from_id(id)):
				_persistent.erase(id)
		for id in _pushed.keys():
			if not is_instance_valid(instance_from_id(id)):
				_pushed.erase(id)


func _refresh_ctx_refs() -> void:
	var build = ctx.get("build") if ctx != null else null
	_cached_field = build.get("field") if build != null else null
	_cached_combat = ctx.get("spawner") if ctx != null else null


func marked(enemy: Node3D) -> bool:
	var id := enemy.get_instance_id()
	if _persistent.has(id) and not (_persistent[id] as Dictionary).is_empty():
		return true
	return _last.has(id) and _clock - float(_last[id]) < SHOWN_SECONDS


func active_statuses(enemy: Node3D) -> Dictionary:
	if not is_instance_valid(enemy):
		return {}
	return (_persistent.get(enemy.get_instance_id(), {}) as Dictionary).duplicate()


func persistent_count() -> int:
	return _persistent.size()


func sync_all() -> void:
	if not is_inside_tree():
		return
	_refresh_ctx_refs()
	var seen := {}
	var nodes := get_tree().get_nodes_in_group("enemy")
	var horde := nodes.size() > 24
	for node in nodes:
		if node is Node3D and is_instance_valid(node):
			var enemy := node as Node3D
			seen[enemy.get_instance_id()] = true
			if horde and "lod_tier" in enemy and int(enemy.lod_tier) == 2:
				continue
			sync_enemy(enemy)
	for id in _persistent.keys():
		if not seen.has(id):
			_persistent.erase(id)
	for id in _pushed.keys():
		if not seen.has(id):
			_pushed.erase(id)


func sync_enemy(enemy: Node3D) -> Dictionary:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return {}
	var id := enemy.get_instance_id()
	if enemy.has_method("is_dead") and enemy.is_dead():
		_persistent.erase(id)
		if enemy.has_method("set_diegetic_statuses"):
			enemy.set_diegetic_statuses({})
		return {}
	var active := _read_statuses(enemy)
	if active.is_empty():
		_persistent.erase(id)
	else:
		_persistent[id] = active
	var dense := Density.live().value >= 0.7
	var prev = _pushed.get(id)
	if prev != null and prev[1] == dense and prev[0] == active:
		return active
	_pushed[id] = [active, dense]
	if enemy.has_method("set_diegetic_statuses"):
		enemy.set_diegetic_statuses(active, dense)
	return active


func _read_statuses(enemy: Node3D) -> Dictionary:
	if _cached_field == null and _cached_combat == null:
		_refresh_ctx_refs()
	if _cached_field != null and _cached_field.has_method("enemy_statuses"):
		return _cached_field.enemy_statuses(enemy, _cached_combat)
	return ElementField.query_enemy_statuses(enemy, _cached_combat, _cached_field)


func _on_spawned(enemy: Node3D, _kind: String) -> void:
	if enemy.has_signal("attack_phase"):
		enemy.attack_phase.connect(_on_phase.bind(enemy))
	enemy.tree_exiting.connect(_forget.bind(enemy.get_instance_id()))


func _forget(id: int) -> void:
	_last.erase(id)
	_wound.erase(id)
	_persistent.erase(id)
	_pushed.erase(id)


func _on_phase(facts: Dictionary, enemy: Node3D) -> void:
	var phase: String = facts.get("phase", "")
	if phase == "windup" and is_instance_valid(enemy):
		_wound[enemy.get_instance_id()] = int(enemy.knocks)
		return
	if phase != "cancelled":
		return
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or enemy.is_dead() or enemy.is_queued_for_deletion():
		return
	var id := enemy.get_instance_id()
	if not _wound.has(id) or int(enemy.knocks) <= int(_wound[id]):
		return
	_wound.erase(id)
	if _last.has(id) and _clock - float(_last[id]) < COOLDOWN_SECONDS:
		return
	_last[id] = _clock
	var row := EventKinds.state_row("interrupted")
	var contact := ImpactSpray.contact_point(enemy, ctx.player.shown_position())
	var slot: Dictionary = vfx.glyph("interrupted", contact, SIZE_FROM, SIZE_TO, SHOWN_SECONDS,
		Vector3.ZERO, String(row["shape"]), EventKinds.state_color("interrupted"))
	if not slot.is_empty():
		drawn += 1
