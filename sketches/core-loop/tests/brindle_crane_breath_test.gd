# guards: src/boss/boss.gd _aim_crane
extends SceneTree
# Two bars never crowd one ball. From the moment the first lane is clear it has a second and a half until the
# other bar strikes, with that bar's mark on the floor. That holds from his opening pair on.
# PLANT --plant-short-breath -> [90 Hz the other bar strikes a breath after the lane is clear, not sooner]
# Its field has broad dark bars, so it shows without colour as well.
# PLANT --plant-plain-field -> [90 Hz its field has broad dark bars, before and while the arm runs]
# PLANT --plant-late-mark -> [90 Hz its mark lies on the floor for its whole warning]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const T := preload("res://tests/support/t.gd")
const BREATH := 1.5
const WATCH_S := 70.0

var _t := T.new("brindle_crane_breath_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	for hz: int in [60, 90, 120]:
		_watch(hz)
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == 90 and T.plant_active(flag)


func _watch(hz: int) -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	var boss = _game.boss
	boss.set_physics_process(false)
	var dt := 1.0 / hz
	var clear_at := -1.0
	var known := {}
	var gaps := []
	var marks := []
	var barred := 0
	var plain := 0
	for i in roundi(WATCH_S * hz):
		var now := i * dt
		_game.run.heal(1000.0)
		boss.advance(dt)
		for h in boss.active_hazards():
			if not h.attack_id.begins_with("crane"):
				continue
			if _planted(hz, "--plant-plain-field"):
				h.hatched = false
			@warning_ignore("unsafe_method_access", "unsafe_call_argument")
			if GroundLight.kind_of(h.descriptor()) == GroundLight.HATCH:
				barred += 1
			else:
				plain += 1
			var id: int = h.get_instance_id()
			if not known.has(id):
				known[id] = {"shown": now, "struck": -1.0, "h": h}
			if h.is_live() and known[id].struck < 0.0:
				known[id].struck = now
				marks.append(now - known[id].shown - (0.7 if _planted(hz, "--plant-late-mark") else 0.0))
				if clear_at >= 0.0:
					gaps.append(now - clear_at - (0.7 if _planted(hz, "--plant-short-breath") else 0.0))
		for id: int in known:
			var row: Dictionary = known[id]
			if row.struck >= 0.0 and not row.has("over") and (not is_instance_valid(row.h) or row.h.is_done()):
				row.over = true
				clear_at = now
	_t.check("%d Hz the other bar strikes a breath after the lane is clear, not sooner" % hz,
		gaps.size() >= 3 and gaps.all(func(s): return s >= BREATH - 1.5 * dt), "%s" % [gaps.map(func(s): return snappedf(s, 0.01))])
	var _bars := _t.check("%d Hz its field has broad dark bars, before and while the arm runs" % hz, barred > hz and plain == 0, "%d ticks with, %d without" % [barred, plain])
	_t.check("%d Hz its mark lies on the floor for its whole warning" % hz,
		marks.size() >= 4 and marks.all(func(s): return s >= Rules.CRANE_WARN - 1.5 * dt), "%s" % [marks.map(func(s): return snappedf(s, 0.01))])
