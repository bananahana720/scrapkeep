# smoke: solo fixed-fps=60 timeout=180s
extends "res://tests/support/high_throw_rig.gd"

# In a cave the high throw out of the park stays under the rock roof. The roof is only drawn, so nothing stops a ball there.
#
# guards: src/core/flow.gd begin_throw
# guards: src/world/launch.gd lift_for

const ParkDefs := preload("res://src/core/park_defs.gd")
const Highdraft := preload("res://src/presentation/highdraft_scenery.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")
const DigFx := preload("res://src/presentation/dig_fx.gd")

const UNDER_ROOF_M := 4.0
# The ball's own half is 0.9 m.
const DASH_UNDER_ROOF_M := 2.0
# As soon as the launch lets go of the ball: a dash lifts it the most then.
const DASH_S := 0.63
const FAST := 44.0
const BUILT_FRAMES := 1200


func _suite() -> String:
	return "high_throw_roof_test"


func _parts() -> Dictionary:
	return {"roof": _under_roofs}


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "return_value_discarded")
func _under_roofs() -> void:
	Highdraft.hook(_game.ctx, false)
	var caves := 0
	for i in ParkDefs.COUNT:
		var row: Dictionary = ParkDefs.of(i + 1)
		if row.has("throw_s") and CaveVault.PARKS.has(row.map):
			caves += 1
			for pace: float in [PACE, FAST]:
				for side: float in [0.0, -1.0, 1.0]:
					await _flies_under(i + 1, pace, side)
				await _flies_under(i + 1, pace, 0.0, true)
	_t.check("there is a cave to throw in", caves > 0)


func _roof(at: Vector3) -> float:
	var low := INF
	for node in get_nodes_in_group(DigFx.ROOF_GROUP):
		low = minf(low, node.roof_at(at.x, at.z))
	return low


func _flies_under(stage: int, pace: float, side: float, dashes := false) -> void:
	_game.flow.in_arena = false
	_game.flow.boss_active = false
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var label := "park %d, %.0f m/s, stick %.0f%s" % [stage, pace, side, ", a dash" if dashes else ""]
	var waits := 0
	while _roof(_game.player.ball_position()) == INF and waits < BUILT_FRAMES:
		await process_frame
		waits += 1
	if not await _throw(stage, pace):
		return
	_game.player.source.hold = {"move": Vector2(side, 0.0)}
	var gap := INF
	var seen := 0
	var ticks := 0
	while not _gone(stage) and ticks < 8 * _hz:
		var at: Vector3 = _game.player.ball_position()
		var roof := _roof(at)
		seen += int(roof < INF)
		gap = minf(gap, roof - at.y)
		if dashes:
			_game.player.source.hold = {"boost_pressed": ticks == roundi(DASH_S * _hz)}
		await physics_frame
		ticks += 1
	_t.check(label + ": the ball stays under the roof", seen > ticks >> 1 and gap >= (DASH_UNDER_ROOF_M if dashes else UNDER_ROOF_M), "%.1f m, roof over %d of %d ticks" % [gap, seen, ticks])
@warning_ignore_restore("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "return_value_discarded")
