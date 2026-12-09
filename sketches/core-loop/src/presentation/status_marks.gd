extends Node

const EventKinds := preload("res://src/core/event_kinds.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const Density := preload("res://src/presentation/density.gd")


const SHOWN_SECONDS := 0.55
const COOLDOWN_SECONDS := 1.0
const MARK_HEIGHT := 2.6
const SIZE_FROM := 0.95
const SIZE_TO := 1.75
const SYNC_INTERVAL := 0.05

var ctx
var vfx
var drawn := 0

var _clock := 0.0
var _sync_left := 0.0
var _last := {}
var _wound := {}
var _persistent := {}
var _pushed := {}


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
		_sync_left = SYNC_INTERVAL
		sync_all()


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
	var seen := {}
	for node in get_tree().get_nodes_in_group("enemy"):
		if node is Node3D and is_instance_valid(node):
			var enemy := node as Node3D
			seen[enemy.get_instance_id()] = true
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
	var out := {}
	if enemy.has_method("wet") and bool(enemy.wet()):
		out["frost"] = true
	var stun = enemy.get("stun_left")
	if stun != null and float(stun) > 0.0:
		out["stagger"] = true
	if enemy.has_method("staggered") and bool(enemy.staggered()):
		out["stagger"] = true
	if enemy.has_method("is_line_held") and bool(enemy.is_line_held()):
		out["stagger"] = true
	var arc_mark := enemy.get_node_or_null("ArcMark")
	if arc_mark != null and not arc_mark.is_queued_for_deletion():
		out["arc"] = true
	if ctx != null:
		var build = ctx.get("build")
		var field = build.get("field") if build != null else null
		if field != null:
			if field.has_method("status_of"):
				var elem := String(field.status_of(enemy))
				if elem == "frost":
					out["frost"] = true
				elif elem == "arc":
					out["arc"] = true
				elif elem == "heat":
					out["slag"] = true
			if field.has_method("is_held") and bool(field.is_held(enemy)):
				out["stagger"] = true
		var combat = ctx.get("combat")
		if combat != null:
			if combat.has_method("heated") and bool(combat.heated(enemy)):
				out["slag"] = true
			var consumables = combat.get("consumables")
			if consumables != null and consumables.has_method("memo_exposed") and bool(consumables.memo_exposed(enemy)):
				out["slag"] = true
			if combat.has_method("primed") and bool(combat.primed(enemy)):
				out["arc"] = true
			if combat.has_method("prow_staggered") and bool(combat.prow_staggered(enemy)):
				out["stagger"] = true
	if enemy.has_meta("diegetic_status_override"):
		var extra = enemy.get_meta("diegetic_status_override")
		if extra is Dictionary:
			for key in extra:
				if bool(extra[key]):
					out[String(key)] = true
	return out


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
	var slot: Dictionary = vfx.glyph("interrupted", enemy.global_position + Vector3.UP * MARK_HEIGHT, SIZE_FROM, SIZE_TO, SHOWN_SECONDS,
		Vector3.ZERO, String(row["shape"]), EventKinds.state_color("interrupted"))
	if not slot.is_empty():
		drawn += 1
