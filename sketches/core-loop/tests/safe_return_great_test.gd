extends "res://tests/support/safe_return_case.gd"
# smoke: fixed-fps=90
# guards: src/boss/safe_return.gd place way
# guards: src/presentation/great_fight.gd shadow
# guards: src/presentation/great_boss.gd rescue_point rescue_velocity may_set_down

# PLANT --plant-no-shadow -> [the last boss: never in the shadow ahead of the stone, phase 2]

# The last boss, in its bowl and on its climb.

const SHADOW_S := 4.0
const ASKED_EACH_S := 0.1
const FROM_R := 88.0
const PUSHED_MPS := 40.0
const GreatBoss := preload("res://src/presentation/great_boss.gd")


func _suite() -> String:
	return "safe_return_great_test"


func _table() -> String:
	return "beyond"


func _cases() -> void:
	await _great()


func _great() -> void:
	_flow.enter_stage(8, Vector3.ZERO, false)
	await physics_frame
	_flow.enter_boss(Vector3(0.0, 0.0, 20.0))
	await physics_frame
	var boss: GreatBoss = _game.ctx.boss
	for phase: int in [1, 2, 3, 4]:
		if phase > 1:
			boss.fight.begin(phase - 1)
		await physics_frame
		var _in := _t.check("the last boss is in phase %d" % phase, boss.active() and boss.phase == phase, str(boss.phase))
		var start := boss.fight.start(phase - 1, true)
		var place: Vector3 = start[0]
		var way: Vector3 = start[1]
		await _lay_block(place)
		await _back("the last boss, phase %d" % phase, place, place + Vector3.DOWN * 100.0, -way)
		_drop_block()
		if phase in [2, 3]:
			_shadow(boss, phase, place)


# The one way its shadow gets there: pushed hard from the ring straight towards the way in. The stone itself turns round far
# before it.
func _shadow(boss: GreatBoss, phase: int, usual: Vector3) -> void:
	var bout := boss.fight.bout
	var out := bout.to_local(usual).slide(Vector3.UP).normalized()
	bout.at = out * FROM_R
	bout.speed = out * PUSHED_MPS
	var met := 0
	var bad := 0
	for i in roundi(SHADOW_S / ASKED_EACH_S):
		bout.step(ASKED_EACH_S)
		met += int(not bout.telegraphs(usual).is_empty())
		var at := usual if T.plant_active("--plant-no-shadow") else boss.rescue_point()
		bad += int(not bout.telegraphs(at).is_empty() or not at.is_finite())
	var _clear := _t.check("the last boss: never in the shadow ahead of the stone, phase %d" % phase, met > 0 and bad == 0,
		"%d times, the usual place %d times" % [bad, met])
