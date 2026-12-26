# Every Warden's and every world boss's last blow starts the win's hold (screen_busy.gd WIN_S), and a boss's
# phase change does not. Worlds are read from worlds.gd, so a new one cannot be left out: its boss fails here
# until its last blow is written in the table below.
# smoke: fixed-fps=60
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Worlds := preload("res://src/core/worlds.gd")

# The table with every world's parks in it, the held one's too.
const TABLE := "beyond"
# The later phases a fight goes through before its last blow.
const PHASES := {"brindle": [2, 3, 4], "waking": [2, 3, 4], "mind": [2, 3, 4], "great": []}

var _t := T.new("card_win_every_test")
var _game


func _initialize() -> void:
	if _t.refused:
		return
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


# The last blow of each boss, as its own fight reports it.
func _last_blow(id: String, boss) -> void:
	match id:
		"waking", "mind":
			boss.warden.give_out()
		"great":
			boss.fight.gone_up.emit()
		"brindle":
			await _catch_rider(boss)


# The rider is caught by a touch once his scooter is down; a case still on it bursts first.
func _catch_rider(boss) -> void:
	for i in 20 * Engine.physics_ticks_per_second:
		if boss.scooter_landed():
			break
		boss.advance(1.0 / Engine.physics_ticks_per_second)
		await physics_frame
	for attempt in 12:
		if _game.ctx.screen_busy.win_held():
			return
		_game.player.reset_to(boss.scooter.global_position + Vector3.BACK * 1.0, Vector3.FORWARD * 55.0)
		_game.player.touch_body(boss.scooter, Vector3.BACK)
		for i in 3 * Engine.physics_ticks_per_second:
			if _game.ctx.screen_busy.win_held() or not boss.scooter_landed():
				break
			boss.advance(1.0 / Engine.physics_ticks_per_second)
			await physics_frame


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = TABLE
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	Harness.boot(_game)
	await _frames(2)
	var first := 1
	var wardens := 0
	for row: Dictionary in Worlds.ROWS + Worlds.HELD_ROWS:
		var last: int = _game.ctx.stages.last_of(int(row["id"]))
		_t.check("planted control: %s has parks" % row["name"], last >= first, "stages %d to %d" % [first, last])
		for stage in range(first, last + 1):
			wardens += await _warden_of(stage)
		await _boss_of(row)
		first = last + 1
	_t.check("planted control: the walk met Wardens", wardens >= 6, "%d" % wardens)
	quit(_t.verdict())


# Returns 1 for a park that has a Warden.
func _warden_of(stage: int) -> int:
	var flow = _game.flow
	# A calm walk, but with the park's Warden in it.
	_game.ctx.calm = true
	flow.force_warden = true
	flow.enter_stage(stage, Vector3.ZERO, false)
	await _frames(30)
	if not flow.sealed or not is_instance_valid(flow.warden):
		print("stage %d has no Warden" % stage)
		return 0
	var busy = _game.ctx.screen_busy
	busy.drop_all()
	_game.events.enemy_struck.emit(flow.warden, "arc", 1.0)
	await _frames(5)
	_t.check("stage %d: a Warden only engaged holds nothing back" % stage, not busy.win_held(), "")
	flow.warden.give_out()
	await _frames(30)
	_t.check("stage %d: its Warden's last blow starts the hold" % stage, busy.win_held() and not flow.sealed, "sealed %s" % flow.sealed)
	return 1


func _boss_of(row: Dictionary) -> void:
	var id := String(row["boss"])
	var world := int(row["id"])
	_t.check("world %d: the boss '%s' has its last blow in this test's table" % [world, id], PHASES.has(id), "")
	if not PHASES.has(id):
		return
	var flow = _game.flow
	var busy = _game.ctx.screen_busy
	Harness.enter_world(_game, world)
	await _frames(60)
	var boss = _game.ctx.boss
	busy.drop_all()
	for phase: int in PHASES[id]:
		boss.jump_to_phase(phase)
		await _frames(30)
		_t.check("world %d: phase %d is not a last blow" % [world, phase], not busy.win_held() and flow.state == flow.BOSS, flow.state_name())
	if id == "great":
		boss.fight.bout.band_burst.emit(1, Vector3.ZERO)
		await _frames(30)
		_t.check("world %d: a band that bursts is not a last blow" % world, not busy.win_held() and flow.state == flow.BOSS, flow.state_name())
	await _last_blow(id, boss)
	await _frames(5)
	_t.check("world %d: the boss's last blow starts the hold" % world, busy.win_held(), flow.state_name())
