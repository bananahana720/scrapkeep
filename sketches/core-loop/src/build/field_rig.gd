extends RefCounted

const Gear := preload("res://src/core/field_tools.gd")
const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Elements := preload("res://src/build/elements.gd")

const PAIR_SECONDS := 2.0
const RESET_SECONDS := 1.5
const RELAY_BOLT := {
	"damage": 24.0, "kind": "arc", "color": Palette.ARC, "source": "item_proc",
	"chain_jumps": 3, "chain_range": 14.0, "chain_falloff": 0.75,
	"knock": EventKinds.IMPACT["proc"]["knock"],
}

var _ctx
var _charged_until := -1.0
var _relay_ready := 0.0
var _first_hull := 0
var _origin := Vector3.ZERO
var _pending := {}
var _vent_ready := 0.0
var _reeled := false


func setup(ctx) -> void:
	_ctx = ctx
	ctx.player.swing_launched.connect(_on_swing)


func reset() -> void:
	_charged_until = -1.0
	_relay_ready = 0.0
	_first_hull = 0
	_pending.clear()
	_vent_ready = 0.0
	_reeled = false


func ram(enemy: Node3D) -> void:
	if not Gear.fitted(_ctx.run, Gear.RELAY) or not _ctx.flow.in_play() or not _pending.is_empty():
		return
	var now: float = _ctx.run.stage_time
	if now + 0.000001 < _relay_ready:
		return
	if now > _charged_until + 0.000001:
		_charged_until = now + PAIR_SECONDS
		_origin = enemy.global_position
		_first_hull = enemy.get_instance_id()
		_ctx.events.field_tool.emit(Gear.RELAY, "armed", _origin)
	elif _first_hull != enemy.get_instance_id():
		_pending = {"enemy": enemy, "at": enemy.global_position}
		_relay_ready = now + RESET_SECONDS
		_charged_until = -1.0


func discharge() -> void:
	if _pending.is_empty():
		return
	var at: Vector3 = _pending.at
	var enemy: Node3D = _pending.enemy if is_instance_valid(_pending.enemy) else null
	_pending.clear()
	_ctx.spawner.effects.arc(_origin, at, Palette.ARC)
	_ctx.spawner.chain_from(enemy, at, RELAY_BOLT)
	_ctx.build.apply_element("arc", at, Gear.RELAY)
	_ctx.events.field_tool.emit(Gear.RELAY, "active", at)


func slam(at: Vector3) -> void:
	if not Gear.fitted(_ctx.run, Gear.BELLOWS) or not _ctx.flow.in_play():
		return
	var now: float = _ctx.run.stage_time
	if now + 0.000001 < _vent_ready:
		return
	_vent_ready = now + float(Elements.resolve("heat", "water").seconds)
	_ctx.build.field.vent_steam(at, Gear.BELLOWS)
	_ctx.events.field_tool.emit(Gear.BELLOWS, "active", at)


func landed() -> void:
	_reeled = false


func _on_swing(at: Vector3) -> void:
	if _reeled or not Gear.fitted(_ctx.run, Gear.REEL) or not _ctx.flow.in_play():
		return
	if _ctx.player.bank_air_jump():
		_reeled = true
		_ctx.events.field_tool.emit(Gear.REEL, "active", at)
