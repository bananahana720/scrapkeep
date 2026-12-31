extends SceneTree

@warning_ignore_start("return_value_discarded", "unsafe_method_access")

# smoke: fixed-fps=120 timeout=300s (every wait is counted in physics frames)
# Machines that set each other off keep their promises: only a wind-up goes off, what was drawn is what happens, a chain
# ends, the ball feels nothing and is never hurt by it, and switched off it leaves nothing behind.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SetOff := preload("res://src/combat/set_off.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Rows := preload("res://src/combat/set_off_rows.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]

var _t := T.new("set_off_test")
var _game: Game
var _source := Intent.Scripted.new()
var _base := Vector3.ZERO
var _rule: SetOff
var _hurt := 0
var _at := ""
var _order: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(8)
	_game.ctx.calm = true
	# The game has one of its own. The checks switch theirs off and on.
	_game.combat.get_node("SetOff").free()
	_base = _game.player.ball_position()
	_rows()
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		_at = "%d Hz, " % rate
		_rule = SetOff.new()
		_game.add_child(_rule)
		_rule.setup(_game.ctx)
		_rule.went_off.connect(func(_kind: String, link: int) -> void: _order.append(link))
		await _quiet_one()
		await _early_and_late()
		await _late_finds_all()
		await _row_of_them()
		await _by_a_real_ram()
		await _in_the_blow()
		await _every_form()
		await _tough_one()
		await _walls()
		await _heavy_ram()
		await _switched_off()
		await _let_go()
	# Last of all: the end of a stage opens the ground, and whatever comes after it falls.
	_rule = SetOff.new()
	_game.add_child(_rule)
	_rule.setup(_game.ctx)
	await _content_cleared()
	Engine.physics_ticks_per_second = usual
	_t.eq("nobody who was set off struck at the ball", _hurt, 0)
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _rows() -> void:
	for kind: String in Rows.KINDS:
		_t.check("%s is a kind and has a form" % kind, (Roster.CHASSIS.has(kind) or Roster.ROWS.has(kind)) and Rows.FORMS.has(Rows.KINDS[kind]), "")
	for kind: String in ["warden", "miniboss", "vault", "rogue_crane", "swarm_remnant"]:
		_t.eq("%s is never set off" % kind, Rows.row(kind), {})


func _quiet_one() -> void:
	var pack := _line(3, 45.0)
	await _ticks(6)
	_strike(pack[0])
	_t.eq(_at + "a machine that does not wind up is only hit", _rule.chains, 0)
	await _roll(1.3)
	_strike(pack[1])
	_t.eq(_at + "a fast ball sets it off all the same", _rule.chains, 1)
	await _roll(0.0)
	await _clear(pack)


func _early_and_late() -> void:
	for late: bool in [false, true]:
		_order.clear()
		var before: int = _rule.blows
		var pack := _line(12)
		await _ticks(6)
		pack[0].begin_lunge(_base - pack[0].global_position)
		pack[0].telegraph().set_progress(0.97 if late else 0.0)
		_strike(pack[0])
		await _seconds(3.0)
		var most := int(Rows.LINKS.y if late else Rows.LINKS.x)
		_t.check(_at + "hit %s: no more than %d go off" % ["late" if late else "early", most], _rule.blows - before <= most and _rule.blows - before >= mini(most, 4), "%d" % (_rule.blows - before))
		_t.check(_at + "they go off one after the other", _order == _sorted(_order), str(_order))
		_t.eq(_at + "the chain ends", _rule.busy(), 0)
		await _clear(pack)


# Only in a chain that began late in a wind-up do the machines turn right round to whoever is left.
func _late_finds_all() -> void:
	_t.check("one part of the wind-up is worth the most", not SetOff.late(Rows.LATE - 0.01) and SetOff.late(Rows.LATE), "")
	for late: bool in [false, true]:
		var pack := _line(3)
		var at: Vector3 = pack[0].global_position + Vector3(1.0, 0, -5.0)
		var behind: EnemyBase = _game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.z, 1.5))
		pack.append(behind)
		var its := behind.get_instance_id()
		await _ticks(6)
		pack[0].begin_lunge(_base - pack[0].global_position)
		pack[0].telegraph().set_progress(0.97 if late else 0.0)
		var met: Array[int] = []
		var note := func(enemy: EnemyBase, _link: int) -> void: met.append(enemy.get_instance_id())
		_rule.was_met.connect(note)
		_strike(pack[0])
		await _seconds(1.5)
		_t.eq(_at + "hit %s, the one behind it is met" % ("late" if late else "early"), met.has(its), late)
		_rule.was_met.disconnect(note)
		await _clear(pack)


func _row_of_them() -> void:
	var pack := _line(6)
	await _seconds(0.4)
	var pool: Array[EnemyBase] = []
	pool.assign(pack)
	var drawn: Array = _rule.plan(pack[0], Vector3(0, 0, 1), 8, pool)
	var said := {}
	for one: SetOff.Blow in drawn:
		for hit: Dictionary in one.hits:
			said[hit.enemy.get_instance_id()] = true
	_t.check(_at + "the drawing names whom it will meet", said.size() >= 3, "%d" % said.size())
	var met := {}
	var note := func(enemy: Node3D, _damage: float) -> void: met[enemy.get_instance_id()] = true
	_game.events.enemy_pinned.connect(note)
	var speed: Vector3 = _game.player.planar_velocity()
	_rule.set_off(pack[0], Vector3(0, 0, 1), 8)
	await _ticks(2)
	_t.check(_at + "the ball feels nothing", (_game.player.planar_velocity() - speed).length() < 0.5, "")
	await _seconds(4.0)
	_game.events.enemy_pinned.disconnect(note)
	var kept := said.keys().filter(func(id: int) -> bool: return met.has(id)).size()
	_t.eq(_at + "everybody it named is met", kept, said.size())
	await _clear(pack)


func _by_a_real_ram() -> void:
	var before: int = _rule.chains
	var pack := _line(5)
	await _seconds(0.3)
	var at: Vector3 = pack[0].global_position
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z - 7.0, 1.1), Vector3(0, 0, 28))
	pack[0].begin_lunge(Vector3(0, 0, -1))
	var slowest := 99.0
	var near := 99.0
	var drawn: Array = []
	var met: Array = []
	var note := func(enemy: Node3D, _link: int) -> void: met.append(enemy.get_instance_id())
	_rule.was_met.connect(note)
	for i in ceili(0.6 * Engine.physics_ticks_per_second):
		await physics_frame
		slowest = minf(slowest, _game.player.planar_velocity().length())
		if _rule.chains == before and not _rule.shown().is_empty():
			drawn = _rule.shown().duplicate()
		if is_instance_valid(pack[0]) and _rule.chains == before:
			near = minf(near, pack[0].global_position.distance_to(_game.player.ball_position()))
	_t.check(_at + "a ram in the wind-up sets it off", _rule.chains > before, "%d more, %.1f m" % [_rule.chains - before, near])
	_t.check(_at + "the ball rolls on", slowest > 27.0, "%.1f of 28 m/s" % slowest)
	await _seconds(4.0)
	_rule.was_met.disconnect(note)
	var said: Array = []
	for one: SetOff.Blow in drawn:
		for hit: Dictionary in one.hits:
			said.append(hit.id)
	_t.check(_at + "it was drawn before the ball got there", drawn.size() > 1 and said.size() > 1, "%d blows, %d met" % [drawn.size(), said.size()])
	_t.check(_at + "who was drawn is who is met", said.filter(func(id: int) -> bool: return met.has(id)).size() >= said.size() - 1, "%d of %d" % [said.filter(func(id: int) -> bool: return met.has(id)).size(), said.size()])
	_t.check(_at + "nothing stays let through the ball", pack.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not _game.player.exceptions.holding(e)), "")
	_t.check(_at + "nobody hangs in the air", pack.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not e.hangs), "")
	_game.player.reset_to(_base)
	await _clear(pack)


# A lunge that is on its way is no wind-up: a slow ball that rams it then gives it the ordinary ram.
func _in_the_blow() -> void:
	var before: int = _rule.chains
	var pack := _line(3, 45.0)
	await _ticks(6)
	pack[0].begin_lunge(_base - pack[0].global_position)
	for i in ceili(1.2 * Engine.physics_ticks_per_second):
		if pack[0].state_name() == "lunge" or pack[0].state == pack[0].State.LUNGE:
			break
		await physics_frame
	_t.eq(_at + "it is in its lunge", pack[0].state, pack[0].State.LUNGE)
	await _roll(0.8)
	_strike(pack[0])
	_t.eq(_at + "a machine in its blow is only hit", _rule.chains, before)
	await _clear(pack)


func _every_form() -> void:
	for kind: String in ["plated_brute", "hooker", "lobber", "ramp_flipper"]:
		var pack := _line(6, 16.0, kind)
		await _seconds(0.3)
		var met: Array = []
		var note := func(enemy: Node3D, link: int) -> void: met.append([enemy, link])
		_rule.was_met.connect(note)
		_rule.set_off(pack[0], Vector3(0, 0, 1), 1)
		await _seconds(1.6)
		_rule.was_met.disconnect(note)
		_t.check(_at + "a %s goes off into the others" % kind, met.size() >= 1, "%d met" % met.size())
		_t.eq(_at + "and %s is done" % kind, _rule.busy(), 0)
		await _clear(pack)


# It pays for each blow once, not again at the end.
func _tough_one() -> void:
	var pack := _line(1, 40.0, "plated_brute")
	await _ticks(6)
	pack[0].hp = 5000.0
	_rule.set_off(pack[0], Vector3(0, 0, 1), 1)
	await _ticks(3)
	_game.ctx.spawner.strike(pack[0], "pin", 300.0)
	var after: float = pack[0].hp
	await _seconds(1.6)
	var spent := float(Rows.row("plated_brute").spent)
	_t.check(_at + "a blow it survives is paid once", pack[0].hp >= after - spent * 3.0 and pack[0].hp < after, "%.0f, then %.0f" % [after, pack[0].hp])
	_t.eq(_at + "a tough one that went off does not hang", pack[0].hangs, false)
	_t.eq(_at + "and is solid for the ball again", _game.player.exceptions.holding(pack[0]), false)
	await _clear(pack)


func _content_cleared() -> void:
	var pack := _line(6, 16.0, "plated_brute")
	await _ticks(6)
	_rule.set_off(pack[0], Vector3(0, 0, 1), 8)
	await _ticks(8)
	_t.check(_at + "a chain runs", _rule.busy() > 0, "")
	_game.events.stage_content_cleared.emit("test")
	_t.eq(_at + "the end of a stage ends it", _rule.busy(), 0)
	_t.check(_at + "and nobody hangs", pack.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not e.hangs), "")
	await _clear(pack)


# A wall ends the lane, in the drawing and in the blow.
func _walls() -> void:
	var pack := _line(4, 16.0, "plated_brute")
	await _ticks(6)
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(12, 14, 1)
	box.shape = shape
	wall.add_child(box)
	_game.add_child(wall)
	wall.global_position = pack[0].global_position + Vector3(0, 0, 1.9)
	await _ticks(3)
	var others: Array[EnemyBase] = []
	others.assign(pack)
	var one: SetOff.Blow = _rule.plan(pack[0], Vector3(0, 0, 1), 8, others)[0]
	_t.check(_at + "a wall cuts the lane", one.walled and one.length < 3.0, "%.1f m" % one.length)
	_t.eq(_at + "nobody behind the wall is met", one.hits.size(), 0)
	var canister: EnemyBase = _game.ctx.spawner.spawn_enemy("bola_thrower", pack[0].global_position + Vector3(0, 0, -13.0))
	await _ticks(2)
	one = _rule.plan(canister, Vector3(0, 0, 1), 1, others)[0]
	var through := 0
	for hit: Dictionary in one.hits:
		through += int(hit.enemy.global_position.z > wall.global_position.z)
	_t.eq(_at + "a blast meets nobody behind the wall", through, 0)
	canister.queue_free()
	wall.queue_free()
	await _clear(pack)


# The heavy one gives way like the others, at every speed the ball comes with.
func _heavy_ram() -> void:
	for speed: float in [18.0, 34.0]:
		var pack := _line(4, 16.0, "plated_brute")
		await _seconds(0.3)
		var before: int = _rule.chains
		var at: Vector3 = pack[0].global_position
		_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z - 6.0, 1.1), Vector3(0, 0, speed))
		pack[0].begin_charge(Vector3(0, 0, -1))
		var slowest := 99.0
		for i in ceili(0.55 * Engine.physics_ticks_per_second):
			await physics_frame
			slowest = minf(slowest, _game.player.planar_velocity().length())
		_t.check(_at + "a heavy one goes off at %d m/s" % speed, _rule.chains > before, "")
		_t.check(_at + "and costs no speed at %d m/s" % speed, slowest > speed * 0.94, "%.1f" % slowest)
		_game.player.reset_to(_base)
		await _clear(pack)


# Switched off while the ball stands in a machine that goes off: nobody moves the ball, however long it stays there.
func _switched_off() -> void:
	var pack := _line(1, 16.0, "plated_brute")
	await _seconds(1.0)
	var rule := SetOff.new()
	_game.add_child(rule)
	rule.setup(_game.ctx)
	rule.set_off(pack[0], Vector3(0, 0, 1), 1)
	rule._physics_process(1.0 / Engine.physics_ticks_per_second)
	_game.remove_child(rule)
	rule.free()
	var most := 0.0
	for i in ceili(2.0 * Engine.physics_ticks_per_second):
		pack[0].hp = 500.0
		pack[0].global_position = _game.player.ball_position() + Vector3(0.3, 0, 0)
		var was: Vector3 = _game.player.ball_position()
		await physics_frame
		most = maxf(most, _game.player.ball_position().distance_to(was))
	_t.check(_at + "switched off inside a machine, the ball is not thrown", most < 1.0, "%.2f m in a step" % most)
	_game.player.reset_to(_base)
	await _seconds(0.2)
	_t.eq(_at + "and it is solid again", _game.player.exceptions.holding(pack[0]), false)
	await _clear(pack)


func _let_go() -> void:
	var pack := _line(8)
	await _ticks(6)
	_rule.set_off(pack[0], Vector3(0, 0, 1), 8)
	await _ticks(8)
	_rule.free()
	_game.player.reset_to(_base - Vector3(0, 0, 4))
	await _seconds(1.0)
	_t.check(_at + "switched off in the middle of a chain it lets everybody go", pack.all(func(e: Variant) -> bool: return not is_instance_valid(e) or (not e.hangs and not _game.player.exceptions.holding(e))), "")
	await _clear(pack)


# As the ball does it: the blow is told before it counts.
# The ball rolls away from everybody at this many times its cruising speed.
func _roll(share: float) -> void:
	_game.player.set_velocity_now(Vector3(0, 0, -share * _game.player.tuning.tier_cruise()))
	await _ticks(1)


func _strike(enemy: Node3D) -> void:
	_game.ctx.spawner.strike(enemy, "ram", 24.0)


# A row away from the ball, to +z, each a little to the side of the last.
func _line(count: int, out := 16.0, first := "chaser") -> Array:
	_game.player.reset_to(_base)
	var pack := []
	for i in count:
		var at := _base + Vector3(1.2 * (i % 2), 0, out + 3.0 * i)
		var enemy: EnemyBase = _game.ctx.spawner.spawn_enemy(first if i == 0 else "chaser", _game.ctx.terrain.drop_point(at.x, at.z, 1.5))
		enemy.hit_player.connect(func(_amount: float, _shove: Vector3) -> void: _hurt += int(is_instance_valid(_rule) and _rule.holds(enemy)))
		pack.append(enemy)
	return pack


func _clear(pack: Array) -> void:
	for enemy: Variant in pack:
		if is_instance_valid(enemy):
			enemy.queue_free()
	await _ticks(4)


static func _sorted(order: Array[int]) -> Array[int]:
	var out := order.duplicate()
	out.sort()
	return out


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(count: float) -> void:
	await _ticks(ceili(count * Engine.physics_ticks_per_second))
