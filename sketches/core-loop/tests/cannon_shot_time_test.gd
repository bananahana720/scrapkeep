extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const AimPose := preload("res://tools/support/aim_pose.gd")
const LevelLane := preload("res://tests/support/level_lane.gd")
const T := preload("res://tests/support/t.gd")

# Cannon's gun answers the hand: from letting go of the trigger to the blow on a machine 12 m ahead. The Warden's own
# lane, which a player has to roll out of, keeps its long warning.

const RATES := [60, 90, 120]
const AHEAD_M := 12.0
const LATEST_S := 0.15

var _t := T.new("cannon_shot_time_test")
var _game
var _source := Intent.Scripted.new()
var _struck := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	var at := 0
	for i in _game.flow.classes.size():
		if _game.flow.classes[i].id == "remembered_cannon":
			at = i
	if not _game.flow.launch_from_title(_game.flow.classes[at]):
		_game.flow.choose_class(at)
	for i in 90:
		await physics_frame
	_t.eq("the pilot is Cannon", _game.run.class_def.id, "remembered_cannon")
	_t.near("the Warden's lane still warns 1.4 seconds", MindAttacks.LANE_WARN, 1.4, 0.0001)
	var lane := LevelLane.find(_game, 40.0)
	if _t.check("the park has level ground to fire along", not lane.is_empty()):
		for machine in get_nodes_in_group("enemy"):
			machine.remove_from_group("enemy")
			machine.process_mode = Node.PROCESS_MODE_DISABLED
		var dummy := Enemy.new()
		dummy.max_hp = 100000000.0
		dummy.hp = dummy.max_hp
		dummy.plating = 0.0
		dummy.collision_layer = 0
		dummy.collision_mask = 0
		_game.add_child(dummy)
		dummy.global_position = lane["at"] + lane["dir"] * AHEAD_M
		dummy.add_to_group("enemy")
		_game.ctx.spawner.spatial_hash.rebuild([dummy])
		_game.ctx.events.enemy_struck.connect(func(_at, _kind, _force): _struck = true)
		var usual := Engine.physics_ticks_per_second
		for rate in RATES:
			Engine.physics_ticks_per_second = rate
			for charged in [false, true]:
				var late := await _shot(lane, rate, charged)
				_t.check("%d Hz: a %s shot lands at most %.2f s after letting go" % [rate, "charged" if charged else "quick", LATEST_S],
					late >= 0.0 and late <= LATEST_S, "%.3f s" % late)
		Engine.physics_ticks_per_second = usual
	quit(_t.verdict())


# Seconds from letting go to the blow; -1 when nothing was struck.
func _shot(lane: Dictionary, rate: int, charged: bool) -> float:
	for i in rate * 2:
		await _step(lane, {}, {})
	_struck = false
	await _step(lane, {"fire_pressed": true}, {"fire_held": true})
	for i in int(rate * (1.0 if charged else 0.1)):
		await _step(lane, {}, {"fire_held": true})
	_t.check("%d Hz: nothing is struck before letting go" % rate, not _struck)
	for i in rate * 2:
		await _step(lane, {"fire_released": true} if i == 0 else {}, {})
		if _struck:
			return float(i + 1) / rate
	return -1.0


func _step(lane: Dictionary, press: Dictionary, hold: Dictionary) -> void:
	_game.player.reset_to(lane["at"])
	_source.press = press
	_source.hold = hold
	AimPose.point(_game.camera, lane["at"], lane["dir"])
	await physics_frame
