extends SceneTree

# Holds the simulator against real play: a bot rolls through the first park with one loadout while machines
# that never fall keep coming, and the damage a second is written down. scripts/balance-sim.mjs --check compares
# the two. Run: -s res://tests/balance_sim/rolling_check.gd -- --parts=a,b --seed=1 --seconds=60 --out=<file>

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")

const PILOT := 1
const MACHINES := 4
const HEALTH := 1e9
const AHEAD := 16.0
const LET_GO := 70.0

var _game
var _driver
var _parts: PackedStringArray = []
var _seed := 1
var _seconds := 60.0
var _out := ""
var _clock := 0.0
var _fitted := false
var _machines: Array = []
var _dealt := 0.0
var _speeds := 0.0
var _rams := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--parts="):
			_parts = arg.trim_prefix("--parts=").split(",", false)
		elif arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	seed(_seed)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _physics_process(delta: float) -> bool:
	if _game == null or _game.flow == null:
		return false
	if _driver == null:
		_driver = BotDriver.new(_game, "skipper", _seed)
		_driver.class_index = PILOT
		_driver.start()
		return false
	var ended: bool = _driver.tick(delta)
	if _game.flow.in_stage() and not _fitted:
		_fitted = true
		for id in _parts:
			_game.run.add_part(id, "balance_sim")
		_game.ctx.events.enemy_struck.connect(func(_enemy: Node3D, kind: String, _force: float): _rams += int(kind == "ram"))
	if not _fitted:
		return false
	_game.run.hp = _game.run.max_hp
	_keep_machines()
	_clock += delta
	_speeds += _game.player.planar_velocity().length() * delta
	if ended or _clock >= _seconds:
		_close()
		return true
	return false


func _keep_machines() -> void:
	var ball: Vector3 = _game.player.ball_position()
	for machine in _machines.duplicate():
		if not is_instance_valid(machine):
			_machines.erase(machine)
			continue
		_dealt += machine.get_meta("full") - machine.hp
		machine.hp = machine.get_meta("full")
		if machine.global_position.distance_to(ball) > LET_GO:
			_machines.erase(machine)
			machine.queue_free()
	if _machines.size() >= MACHINES or not _game.flow.in_stage():
		return
	var heading: Vector3 = _game.player.planar_velocity()
	heading = heading.normalized() if heading.length() > 2.0 else -_game.camera.yaw_basis().z
	var spot: Vector3 = ball + heading * (AHEAD + 2.0 * _machines.size())
	var machine: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(spot.x, spot.z, 2.4))
	if machine == null:
		return
	machine.max_hp = HEALTH
	machine.hp = HEALTH
	machine.set_meta("full", HEALTH)
	_machines.append(machine)


func _close() -> void:
	var file := FileAccess.open(_out, FileAccess.WRITE)
	file.store_string(JSON.stringify({"parts": _parts, "seed": _seed, "seconds": _clock, "dps": _dealt / _clock,
		"speed": _speeds / _clock, "rams_per_second": _rams / _clock,
		"by_action": _game.ctx.spawner.delivered_damage()["by_action"]}))
	file.close()
	_game.free()
	quit(0)
