# smoke: timeout=300s fixed-fps=90
extends SceneTree

# At cruise a ram also takes the little that is left after it, wherever the ball meets the machine.
# A tougher machine keeps the rest. Either way one contact is one strike: one sound, one spark. A
# graze never takes more than a straight ram.
# "--only=chaser" runs one kind. "TABLE" lines give the numbers, to lay beside another version of the game.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Roster := preload("res://src/combat/roster.gd")
const LevelGround := preload("res://tests/support/level_ground.gd")
const T := preload("res://tests/support/t.gd")

const RUN_UP_M := 6.0
const TOUGH := 1.0e6
const SPEEDS := [14.0, 25.0]
const SLOW := 6.0
const KINDS := ["chaser", "lobber", "splitter_pod"]
# How far off the machine's middle the ball passes: straight on first, then grazes.
const ASIDE := [0.0, 1.0, 1.9]
# Health in rams: what one ram still breaks, and what it leaves standing.
const UNDER := 1.7
const OVER := 2.2

var _t := T.new("ram_finishes_test")
var _game
var _spot := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _boot()
	var kinds := KINDS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			kinds = [arg.trim_prefix("--only=")]
	for kind: String in kinds:
		# From 22 m/s a straight ram breaks a light machine at any health. That is ram_survivor_test's.
		var row: Dictionary = Roster.ROWS[kind]
		var outlasted: bool = row.get("outlasts_fast_ram", false)
		row["outlasts_fast_ram"] = true
		for speed: float in SPEEDS:
			await _grazes(kind, speed)
			for off: float in ASIDE:
				await _case(kind, speed, off)
		if not outlasted:
			row.erase("outlasts_fast_ram")
	var below: float = (await _ram("chaser", SLOW, TOUGH, 0.0)).first
	var kept := await _ram("chaser", SLOW, maxf(1.0, below * UNDER), 0.0)
	_t.check("at %.0f m/s, below cruise, the ball finishes nothing" % SLOW, kept.kills == 0 and kept.left > 0.0, "takes %.1f, %s" % [below, kept])
	quit(_t.verdict())


# A beaten machine raises the ball's damage a little, so none falls here, and the straight ram is
# measured before and after the grazes.
func _grazes(kind: String, speed: float) -> void:
	var took := []
	for off: float in ASIDE + [0.0]:
		took.append((await _ram(kind, speed, TOUGH, off)).first)
	print("TABLE %s at %.0f m/s: rams %s m off its middle take %s" % [kind, speed, ASIDE + [0.0], took])
	var straight: float = maxf(took[0], took[-1])
	for i in range(1, ASIDE.size()):
		_t.check("%s at %.0f m/s, %.1f m off its middle: a graze takes no more than a straight ram" % [kind, speed, ASIDE[i]],
			took[i] <= straight * 1.01, "%.1f, straight %.1f" % [took[i], straight])


func _case(kind: String, speed: float, off: float) -> void:
	var single: float = (await _ram(kind, speed, TOUGH, off)).first
	var under := await _ram(kind, speed, single * UNDER, off)
	var over := await _ram(kind, speed, single * OVER, off)
	var name := "%s at %.0f m/s, %.1f m off its middle" % [kind, speed, off]
	print("TABLE %s: a ram takes %.1f; health %.1f: %s; health %.1f: %s" % [name, single, single * UNDER, under, single * OVER, over])
	_t.check("%s: a ram hurts" % name, single > 1.0, "%.1f" % single)
	_t.check("%s: the ram takes the little that is left" % name, under.first >= single * UNDER and under.kills == 1, "%s" % under)
	_t.check("%s: a tougher machine pays for one ram" % name, absf(over.first - single) < single * 0.1, "%s" % over)
	_t.check("%s: one contact is one strike" % name, under.rams == 1 and over.rams == 1, "%d and %d" % [under.rams, over.rams])


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for i in 3:
		await physics_frame
	_spot = LevelGround.near_spawn(_game.ctx.terrain)


# One straight ram on a machine that stands there with this much health: what the ram itself took,
# what is left in the end, and how many strikes and kills the game told of.
func _ram(kind: String, speed: float, health: float, off: float) -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = _game.player
	player.reset_to(_spot)
	for i in 60:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x, at.z + 8.0, 3.5))
	enemy.live = func(): return false
	for i in 90:
		player.reset_to(at)
		await physics_frame
	enemy.hp = health
	var toward: Vector3 = enemy.global_position - at
	var line := Vector3(toward.x, 0.0, toward.z).normalized()
	var from: Vector3 = enemy.global_position - line * RUN_UP_M + line.cross(Vector3.UP) * off
	from.y = _game.ctx.terrain.drop_point(from.x, from.z, 1.05).y
	var got := {"rams": 0, "kills": 0, "left": health, "first": 0.0}
	var struck := func(body, how: String, _force: float):
		got.rams += int(body == enemy and how == "ram")
	var killed := func(_kind, _at, _scrap): got.kills += 1
	_game.events.enemy_struck.connect(struck)
	_game.events.enemy_killed.connect(killed)
	player.reset_to(from, line * speed)
	for i in Engine.physics_ticks_per_second * 3 / 4:
		await physics_frame
		# The first loss is the ram's. A blow that the ram sets off elsewhere comes later.
		if got.first == 0.0:
			got.first = health if not is_instance_valid(enemy) or enemy.is_dead() else health - float(enemy.hp)
	_game.events.enemy_struck.disconnect(struck)
	_game.events.enemy_killed.disconnect(killed)
	got.left = 0.0 if not is_instance_valid(enemy) or enemy.is_dead() else float(enemy.hp)
	if is_instance_valid(enemy):
		enemy.free()
	return got
