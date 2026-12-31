# smoke: timeout=600s fixed-fps=90
extends SceneTree
# guards: src/core/run_state.gd fight_won consumable_grace_active
# guards: src/core/flow.gd bind_gameplay
# A won boss fight stays won. From the tick the last blow lands until the ball rolls on, nothing takes health, whatever
# hits: a marked blow, a plain one, a scripted kill. Asked of all three bosses, in the tick of the last blow and again
# while the reward plays. Then the other way round: on the next stage a hit costs again, and a ball that died before the
# last blow stays dead when the boss falls after it.
# PLANT --plant-no-shelter -> [brindle: hit in the tick of the last blow]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Arena := preload("res://tests/doubles/module_harness.gd")
const Brindle := preload("res://tools/support/boss_harness.gd")
const Boss := preload("res://src/boss/boss.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const BOSSES := {1: "brindle", 2: "waking", 3: "mind"}
const FATAL := 5000.0
const REWARD_TICKS := 45
const FIGHT_CAP := 90 * 60
# The two gates after Brindle hold the win for a ball that takes neither. After that the ride has its usual time.
const VICTORY_CAP := 90 * (int(Boss.CHOICE_LIMIT_S) + 30)

var _t := T.new("won_fight_shelter_test")
var _game
var _deaths := 0
var _falls := 0


func _initialize() -> void:
	StageLocks.active = false
	_run.call_deferred()


func _run() -> void:
	for world: int in BOSSES:
		await _won(world)
	for world: int in BOSSES:
		await _died_first(world)
	print("won_fight_shelter_test: %s (%d checks)" % ["PASS" if _t.failures == 0 else "FAIL (%d)" % _t.failures, _t.checks])
	quit(0 if _t.failures == 0 else 1)


func _enter(world: int) -> void:
	_deaths = 0
	_falls = 0
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	Brindle.install(_game)
	Arena.boot(_game)
	Arena.enter_world(_game, world)
	_game.events.player_died.connect(func(): _deaths += 1)
	_game.events.boss_defeated.connect(func(): _falls += 1)
	await _ticks(5)


func _leave() -> void:
	_game.free()
	await _ticks(2)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


# The boss is beaten by its own last blow, and does not beat the ball before that. Returns in the tick in which it fell.
func _beat(world: int, whole := false) -> void:
	if world == 1:
		Brindle.defeat(_game)
		return
	var boss := Arena.module(_game, world)
	for i in FIGHT_CAP:
		if whole:
			_game.run.hp = _game.run.max_hp
		Arena.blow(boss)
		if _falls > 0:
			return
		await physics_frame


func _hit_fatally() -> void:
	_game.run.big_hit("test")
	_game.run.damage(FATAL, "test")
	_game.run.damage(_game.run.SCRIPTED_KILL * 10.0, "test")


func _health() -> Array:
	return [_game.run.hp, _game.run.mass]


func _won(world: int) -> void:
	var who: String = BOSSES[world]
	await _enter(world)
	await _beat(world, true)
	_t.check("%s: falls to its last blow" % who, _falls == 1 and _game.flow.state_name() == "victory", "falls %d, flow %s" % [_falls, _game.flow.state_name()])
	if T.plant_active("--plant-no-shelter"):
		_game.run.won_hook = Callable()
	var whole := _health()
	_hit_fatally()
	_t.check("%s: hit in the tick of the last blow" % who, _health() == whole and _deaths == 0, "health %s of %s, deaths %d" % [_health(), whole, _deaths])
	_t.check("%s: a marked blow is refused whole" % who, _game.run.alive() and not _game.run.big_hit_open(), "")
	await _ticks(REWARD_TICKS)
	whole = _health()
	_hit_fatally()
	_t.check("%s: hit while the reward plays" % who, _game.flow.state_name() == "victory" and _health() == whole and _deaths == 0,
		"flow %s, health %s of %s, deaths %d" % [_game.flow.state_name(), _health(), whole, _deaths])
	if world < BOSSES.size():
		await _rolls_on(who)
	else:
		_rides_out(who)
	await _leave()


func _rolls_on(who: String) -> void:
	for i in VICTORY_CAP:
		if _game.flow.state_name() != "victory":
			break
		await physics_frame
	_t.eq("%s: the ball rolls on into the next stage" % who, _game.flow.state_name(), "stage")
	var whole := _health()
	_game.run.damage(5.0, "test")
	_t.check("%s: on the next stage a hit costs again" % who, _health() != whole, "health %s of %s" % [_health(), whole])
	_game.run.damage(_game.run.SCRIPTED_KILL * 10.0, "test")
	_t.check("%s: and can kill" % who, _deaths == 1 and _game.flow.state_name() != "stage", "deaths %d, flow %s" % [_deaths, _game.flow.state_name()])


# The last boss is followed by no stage: the run is over, and the ball rides out of it unhurt.
func _rides_out(who: String) -> void:
	var flow = _game.flow
	flow.physics_step(float(VICTORY_CAP))
	flow.start_lap()
	var whole := _health()
	_hit_fatally()
	_t.check("%s: hit on the ride out of a won run" % who, flow.state_name() == "lap" and flow.run_won and _health() == whole and _deaths == 0,
		"flow %s, won %s, health %s of %s, deaths %d" % [flow.state_name(), flow.run_won, _health(), whole, _deaths])


func _died_first(world: int) -> void:
	var who: String = BOSSES[world]
	await _enter(world)
	_game.run.damage(_game.run.SCRIPTED_KILL * 10.0, "test")
	await _ticks(1)
	var end: String = _game.flow.state_name()
	await _beat(world)
	await _ticks(REWARD_TICKS)
	_t.check("%s: a ball that died a tick before the last blow stays dead" % who,
		_deaths == 1 and _game.run.hp <= 0.0 and not _game.flow.run_won and end in ["dead", "summary"] and _game.flow.state_name() == end,
		"deaths %d, health %.1f, won %s, flow %s then %s, falls %d" % [_deaths, _game.run.hp, _game.flow.run_won, end, _game.flow.state_name(), _falls])
	await _leave()
