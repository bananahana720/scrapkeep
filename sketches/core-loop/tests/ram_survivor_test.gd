extends SceneTree

# A rolling ball is never stopped by a light machine. One that survives the ram is thrown out of
# the way, to the side and ahead, and lies for a moment; the ball keeps four fifths of its speed
# or more. A heavy machine stays hard. A straight ram from 22 m/s on breaks a light machine outright,
# but not a strong one: an elite, the leader of a pack or a machine with plates has to be worn down.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LevelGround := preload("res://tests/support/level_ground.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Grip := preload("res://src/movement/grip.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const T := preload("res://tests/support/t.gd")

const KEPT := 0.8
# Far enough off the ball's line that the ball has rolled clear.
const ASIDE_M := 1.5
const RUN_UP_M := 6.0
# More than any ram's own damage.
const TOUGH := 1.0e6
const STRONG := ["elite", "elite pack", "leader", "plated"]

var _t := T.new("ram_survivor_test")
var _game
var _spot := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _boot()
	for speed in [8.5, 11.0, 15.0, 20.0]:
		await _case("chaser", speed, true)
	await _case("lobber", 11.0, true)
	await _case("plated_brute", 11.0, false)
	await _pair(10.0)
	await _breaking("chaser", 21.0, 0.0, false, TOUGH)
	await _breaking("chaser", 23.0, 0.0, true)
	await _breaking("chaser", 23.0, 1.0, true)
	await _breaking("chaser", 23.0, 1.8, false, TOUGH)
	await _breaking("lobber", 23.0, 0.0, true)
	await _breaking("splitter", 23.0, 0.0, true)
	await _breaking("plated_brute", 30.0, 0.0, false)
	# So light that the ball's bow meets them before its body does.
	for kind in ["splitter_pod", "pit_jaw"]:
		await _breaking(kind, 23.0, 0.0, true, TOUGH)
		await _breaking(kind, 21.0, 0.0, false, TOUGH)
	await _breaking("chaser", 23.0, 0.0, true, TOUGH)
	await _breaking("chaser", 23.0, 0.0, true, TOUGH, "lone")
	for strong: String in STRONG:
		await _breaking("chaser", 23.0, 0.0, false, TOUGH, strong)
	await _breaking("miniboss", 30.0, 0.0, false, TOUGH)
	_never_light()
	await _from_afar()
	quit(_t.verdict())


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


# The machine stands without thinking, with more health than any ram takes, and the ball rolls
# into it a little off its middle.
func _case(kind: String, speed: float, gives_way: bool) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = _game.player
	player.reset_to(_spot)
	for i in 90:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x, at.z + 8.0, 3.5))
	enemy.live = func(): return false
	enemy.hp = 100000.0
	for i in 90:
		player.reset_to(at)
		await physics_frame
	var toward: Vector3 = enemy.global_position - at
	var line := Vector3(toward.x, 0.0, toward.z).normalized()
	var side := line.cross(Vector3.UP)
	var from: Vector3 = enemy.global_position - line * RUN_UP_M + side * 0.3
	from.y = _game.ctx.terrain.drop_point(from.x, from.z, 1.05).y
	player.reset_to(from, line * speed)
	var rams: Array[float] = []
	var note := func(_body, how: String, force: float):
		if how == "ram":
			rams.append(force)
	player.struck.connect(note)
	var events = _game.run.events
	var paid: Array[bool] = []
	var heard := func(_enemy, _speed: float): paid.append(events.rebound_unfelt)
	events.enemy_rebounded.connect(heard)
	var cues: int = _game.presentation.juice.hook_log.size()
	var began: Vector3 = enemy.global_position
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if not rams.is_empty():
			break
	var name := "%s at %.1f m/s" % [kind, speed]
	_t.check("%s: one ram" % name, rams.size() == 1, "rams %s" % [rams])
	var down := false
	for i in Engine.physics_ticks_per_second / 2:
		down = down or enemy.is_knocked_down()
		await physics_frame
	player.struck.disconnect(note)
	events.enemy_rebounded.disconnect(heard)
	var bounced: bool = _game.presentation.juice.hook_log.slice(cues).has(["kick", "enemy_rebounded"])
	var kept: float = player.planar_velocity().dot(line) / speed
	var moved: Vector3 = enemy.global_position - began
	var aside := absf(moved.dot(side))
	if gives_way:
		_t.check("%s: the ball keeps four fifths of its speed" % name, kept >= KEPT, "kept %.2f half a second on" % kept)
		_t.check("%s: the machine is thrown out of the way" % name, down and aside >= ASIDE_M,
			"down %s, %.1f m aside, %.1f m ahead" % [down, aside, moved.dot(line)])
		_t.check("%s: nothing sounds or shakes like a bounce" % name, not bounced and not paid.has(false),
			"bounce cue %s, rebounds unfelt %s" % [bounced, paid])
		if kind == "lobber":
			_t.check("%s: what hangs on a rebound is still paid, once" % name, paid.size() == 1, "%d" % paid.size())
	else:
		_t.check("%s: a heavy machine stays hard" % name, kept < KEPT and aside < ASIDE_M,
			"kept %.2f, %.1f m aside" % [kept, aside])
	enemy.free()


# Two machines side by side, each at full health: the ball meets both and rolls on.
func _pair(speed: float) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = _game.player
	player.reset_to(_spot)
	for i in 90:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var units: Array[Node3D] = []
	for x in [-1.1, 1.1]:
		var enemy = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x + x, at.z + 8.0, 3.5))
		enemy.live = func(): return false
		units.append(enemy)
	for i in 90:
		player.reset_to(at)
		await physics_frame
	var mid: Vector3 = (units[0].global_position + units[1].global_position) * 0.5
	var line := Vector3(mid.x - at.x, 0.0, mid.z - at.z).normalized()
	var from: Vector3 = mid - line * RUN_UP_M
	from.y = _game.ctx.terrain.drop_point(from.x, from.z, 1.05).y
	var rams := []
	var note := func(body, kind: String, _force: float):
		if kind == "ram":
			rams.append(body.get_instance_id())
	player.struck.connect(note)
	player.reset_to(from, line * speed)
	var past := 0
	var slowest := speed
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		slowest = minf(slowest, player.planar_velocity().dot(line))
		if (player.ball_position() - mid).dot(line) > 3.0:
			past = i
			break
	player.struck.disconnect(note)
	var name := "two chasers at %.0f m/s" % speed
	_t.check("%s: both are rammed, once each" % name, rams.size() == 2 and rams[0] != rams[1], "rams on %s" % [rams])
	_t.check("%s: the ball rolls on past them" % name, past > 0 and slowest >= speed * KEPT,
		"past after %d steps, slowest %.1f m/s" % [past, slowest])
	for enemy in units:
		if is_instance_valid(enemy):
			enemy.free()


# A machine at full health, and one ram from `speed` that passes its middle `aside` metres off.
func _breaking(kind: String, speed: float, aside: float, breaks: bool, health := 0.0, strong := "") -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = _game.player
	player.reset_to(_spot)
	for i in 90:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x, at.z + 8.0, 3.5))
	enemy.live = func(): return false
	for i in 90:
		player.reset_to(at)
		await physics_frame
	var toward: Vector3 = enemy.global_position - at
	var line := Vector3(toward.x, 0.0, toward.z).normalized()
	var from: Vector3 = enemy.global_position - line * RUN_UP_M + line.cross(Vector3.UP) * aside
	from.y = _game.ctx.terrain.drop_point(from.x, from.z, 1.05).y
	match strong:
		"elite":
			EliteAffixes.apply_to_enemy(enemy, EliteAffixes.for_world(1, 0))
		"elite pack":
			enemy.set_meta("elite_pack", true)
		"leader":
			enemy.take_rank(PackMuster.ranks(["chaser", "chaser"])[0])
		"lone":
			enemy.take_rank(PackMuster.ranks(["chaser"])[0])
		"plated":
			enemy.plating = 1.0
	if health > 0.0:
		enemy.hp = health
	var full: float = enemy.hp
	player.reset_to(from, line * speed)
	for i in Engine.physics_ticks_per_second / 2:
		await physics_frame
	var dead: bool = not is_instance_valid(enemy) or enemy.is_dead()
	_t.check("%s at %.0f m/s, %.1f m off its middle: %s" % [(strong + " " + kind).strip_edges(), speed, aside, "breaks" if breaks else "stands"],
		dead == breaks, "dead %s, health %s of %.0f" % [dead, "0" if dead else "%.0f" % enemy.hp, full])
	if is_instance_valid(enemy):
		enemy.free()


# Only a light machine breaks outright. Neither a Warden nor a rival is one.
func _never_light() -> void:
	var enemy = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(_spot.x, _spot.z + 8.0, 3.5))
	_t.check("a chaser is a light machine", Grip.light(enemy))
	for kind: String in ["warden"] + Rogue.ROWS.keys():
		enemy.kind = kind
		_t.check("%s is no light machine" % kind, not Grip.light(enemy))
	enemy.kind = "chaser"
	enemy.free()


# A hit counted as a ram that the ball's own body does not deal takes only its own damage.
func _from_afar() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var player = _game.player
	player.reset_to(_spot)
	for i in 90:
		await physics_frame
	var at: Vector3 = player.shown_position()
	var enemy = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.z + 14.0, 3.5))
	enemy.live = func(): return false
	for i in 90:
		player.reset_to(at)
		await physics_frame
	var toward: Vector3 = enemy.global_position - at
	player.reset_to(at, Vector3(toward.x, 0.0, toward.z).normalized() * 30.0)
	var full: float = enemy.hp
	_game.combat.strike(enemy, "ram", 10.0, "", "special")
	_t.check("a special ram on a machine the ball has not reached takes its own damage only",
		is_instance_valid(enemy) and not enemy.is_dead() and enemy.hp < full,
		"health %.0f of %.0f" % [enemy.hp, full])
	enemy.free()
