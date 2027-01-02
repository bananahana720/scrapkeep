extends RefCounted

const Context := preload("res://src/core/context.gd")
const Gear := preload("res://src/core/field_tools.gd")
const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Elements := preload("res://src/build/elements.gd")

@warning_ignore("unused_signal")
signal reacted(words: String, at: Vector3)

const PAIR_SECONDS := 2.0
const RESET_SECONDS := 1.5
const RELAY_BOLT := {
	"damage": 24.0, "kind": "arc", "color": Palette.ARC, "source": "item_proc",
	"chain_jumps": 3, "chain_range": 14.0, "chain_falloff": 0.75,
	"knock": EventKinds.IMPACT["proc"]["knock"],
}

var _ctx: Context
var _charged_until := -1.0
var _relay_ready := 0.0
var _first: Dictionary = {}
var _pending: Dictionary = {}
var _vent_ready := 0.0
var _reeled := false


func setup(ctx: Context) -> void:
	_ctx = ctx
	var _conn := ctx.player.swing_launched.connect(_on_swing)


func reset() -> void:
	_charged_until = -1.0
	_relay_ready = 0.0
	_first.clear()
	_pending.clear()
	_vent_ready = 0.0
	_reeled = false


func is_enabled() -> bool:
	return _ctx != null and _ctx.run != null and bool(_ctx.flow.call("in_play"))


func relay_armed_left() -> float:
	if not is_enabled() or _charged_until < 0.0 or not Gear.fitted(_ctx.run, Gear.RELAY):
		return 0.0
	return maxf(0.0, _charged_until - float(_ctx.run.stage_time))


func armed_buff_row() -> Dictionary:
	var armed := relay_armed_left()
	if armed <= 0.0:
		return {}
	var row: Dictionary = Gear.ROWS[Gear.RELAY]
	return {
		"id": Gear.RELAY, "icon": row["icon"], "tone": Palette.ARC, "shape": "spark",
		"filament": "chain", "kind": "timer", "duration_s": PAIR_SECONDS, "left_s": armed,
		"frac": clampf(armed / PAIR_SECONDS, 0.0, 1.0), "rail_min_s": 0.25, "label": row["name"],
	}


# The horde can reissue the same node between impacts.
static func _hull(enemy: Node3D) -> Dictionary:
	return {"body": enemy, "epoch": enemy.get("spawn_epoch"), "at": enemy.global_position}


static func _live(hull: Dictionary) -> Node3D:
	if not is_instance_valid(hull.body):
		return null
	var body: Node3D = hull.body
	if not body.is_inside_tree() or body.is_queued_for_deletion() or body.get("spawn_epoch") != hull.epoch:
		return null
	if body.has_method("is_dead") and bool(body.call("is_dead")):
		return null
	return body


func ram(enemy: Node3D) -> void:
	if not is_enabled() or not Gear.fitted(_ctx.run, Gear.RELAY) or not _pending.is_empty():
		return
	var now: float = _ctx.run.stage_time
	if now + 0.000001 < _relay_ready or String(_ctx.spawner.call("pending_strike_source")) == "disc_punt":
		return
	var hit: Dictionary = _ctx.spawner.call("pending_strike_result", enemy)
	if hit.get("guarded", false) or (hit.get("contact", false) and float(hit.get("gain", 0.0)) <= 0.0):
		return
	if now > _charged_until + 0.000001:
		_charged_until = now + PAIR_SECONDS
		_first = _hull(enemy)
		var fx: Object = _ctx.spawner.get("effects")
		fx.call("spark", _first.at + Vector3.UP * 0.5, Palette.ARC)
		_ctx.events.field_tool.emit(Gear.RELAY, "armed", _first.at)
	elif not is_instance_valid(_first.body) or _first.body != enemy or _first.epoch != enemy.get("spawn_epoch"):
		_pending = _hull(enemy)
		_relay_ready = now + RESET_SECONDS
		_charged_until = -1.0


func discharge() -> void:
	if _pending.is_empty():
		return
	var pair: Array[Dictionary] = [_pending, _first]
	_first = {}
	var at: Vector3 = pair[0].at
	var line: Vector3 = at - pair[1].at
	var spawner: Node = _ctx.spawner
	var fx: Object = spawner.get("effects")
	fx.call("arc", pair[1].at, at, Palette.ARC)
	var struck: Array = []
	for hull: Dictionary in pair:
		var enemy := _live(hull)
		if enemy != null:
			struck.append(enemy)
			spawner.call("apply_kit_hit", enemy, RELAY_BOLT.kind, RELAY_BOLT.damage, line,
				{"knock": RELAY_BOLT.knock * 0.5, "part": Gear.RELAY, "source": RELAY_BOLT.source})
			if _pending.is_empty():
				return
		line = -line
	var bolt := RELAY_BOLT.duplicate()
	bolt.chain_jumps -= struck.size()
	bolt.exclude = struck
	spawner.call("chain_from", null, at, bolt)
	if _pending.is_empty():
		return
	_pending = {}
	_ctx.build.call("apply_element", "arc", at, Gear.RELAY)
	_ctx.events.field_tool.emit(Gear.RELAY, "active", at)


func slam(at: Vector3) -> void:
	if not is_enabled() or not Gear.fitted(_ctx.run, Gear.BELLOWS):
		return
	var now: float = _ctx.run.stage_time
	if now + 0.000001 < _vent_ready:
		return
	_vent_ready = now + float(Elements.resolve("heat", "water").seconds)
	var field_node: Object = _ctx.build.get("field")
	field_node.call("vent_steam", at, Gear.BELLOWS)
	_ctx.events.field_tool.emit(Gear.BELLOWS, "active", at)


func landed() -> void:
	_reeled = false


func _on_swing(at: Vector3) -> void:
	if _reeled or not is_enabled() or not Gear.fitted(_ctx.run, Gear.REEL):
		return
	if _ctx.player.bank_air_jump():
		_reeled = true
		_ctx.events.field_tool.emit(Gear.REEL, "active", at)
