extends SceneTree
# guards: src/combat/jolt_layer.gd _live_whip

# The wave of the cable whip reaches wider than its red lane, so that a boost can turn it from beside the lane. The blow does
# not: a slow ball on the ground is hurt in the lane and safe next to it.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const Game := preload("res://src/game.gd")
const JoltLayer := preload("res://src/combat/jolt_layer.gd")
const Intent := preload("res://src/movement/intent.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const T := preload("res://tests/support/t.gd")
const LONGEST_TICKS := 360

var _t := T.new("cable_whip_mark_test")
var _game: Game
var _hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"  # old map: an even floor with nothing in the lane, and the rule is the same on every floor
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	for i in 3:
		await physics_frame
	for beside: float in [JoltLayer.WHIP_WIDTH * 0.25, JoltLayer.WHIP_WIDTH * 0.75]:
		await _whipped(beside)
	_game.free()
	quit(_t.verdict())


func _whipped(beside: float) -> void:
	for group: String in ["enemy", "enemy_shot", "telegraph"]:
		for node in get_nodes_in_group(group):
			node.free()
	var land: Object = _game.ctx.terrain
	var start: Vector3 = land.spawn_point(1)
	_game.player.reset_to(land.drop_point(start.x, start.z, 1.05))
	var unit := _game.combat.spawn_enemy("jolt_layer", land.drop_point(start.x + 8.0, start.z, 1.5)) as JoltLayer
	_hits = 0
	unit.hit_player.connect(func(_damage: float, _shove: Vector3) -> void: _hits += 1)
	# As if the ball had stayed on the mat's rim long enough.
	unit.set(&"_whip_primed", true)
	var until := Engine.get_physics_frames() + LONGEST_TICKS
	while Engine.get_physics_frames() < until and unit.phase != unit.Phase.WARN:
		await physics_frame
	var lane := unit.telegraph() as Telegraph
	if not _t.check("the whip is announced", lane != null and unit.phase == unit.Phase.WARN, "phase %d" % unit.phase):
		return
	var to := lane.center + lane.dir * 8.0 + lane.dir.cross(Vector3.UP) * beside
	_game.player.reset_to(land.drop_point(to.x, to.z, 1.05))
	_hits = 0
	var met := false
	while unit.phase == unit.Phase.WARN or unit.phase == unit.Phase.LIVE:
		_game.player.body().linear_velocity = Vector3.ZERO
		await physics_frame
		var wave: Vector3 = unit.whip_wave_position() - _game.player.ball_position()
		met = met or (unit.phase == unit.Phase.LIVE and Vector2(wave.x, wave.z).length() < JoltLayer.WHIP_WAVE_REACH and _game.player.state.on_floor())
	var inside := beside < JoltLayer.WHIP_WIDTH * 0.5
	_t.check("a slow ball %.1f m from the middle of the lane is %s" % [beside, "hurt once" if inside else "safe"], met and _hits == int(inside),
		"the wave went by it %s, hit %d times" % [met, _hits])
