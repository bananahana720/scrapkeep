# smoke: timeout=600s (every kind of machine on the hook)
extends SceneTree
# guards: src/combat/on_the_hook.gd bite holds

# An enemy on the hook does nothing but be on the hook, whatever kind it is. Each
# kind is brought to an attack, hooked through the player's own grapple, and then
# held on the hook with every rest at zero, so only the rule keeps it quiet.
# The faults: nobody hears the bite, the machines cannot tell they are hooked,
# the shell cannot tell either.
# PLANT --plant-deaf-bite -> [chaser breaks off in the frame of the bite]
# PLANT --plant-loose-hook -> [chaser starts nothing on the hook]
# PLANT --plant-ghost-shell -> [a friend's shell lands on the hooked machine]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const T := preload("res://tests/support/t.gd")

const FLIGHT_S := 1.6
const SHELF := Vector3(-45.0, 15.0, 6.0)
const START_S := 7.0
const HELD_S := 1.5
# A Warden's fight is built on being hooked, a vault never fights.
const LEFT_OUT := ["warden", "cache"]
# These two never strike at the ball: one shields a friend, the other sheds pods.
const NEVER_STRIKE := ["linker", "splitter"]

var _t := T.new("on_the_hook_test")
var _game
var _player
var _combat
var _ball := Vector3.ZERO
var _quiet: Array = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 40:
		await physics_frame
	_game.run.set_max_hp(99999.0)
	# Nobody attacks once a park is won, and without a boss the ring wins it while the ball waits here.
	_game.flow.beacon.duration = INF
	_combat = _game.ctx.spawner
	if T.plant_active("--plant-deaf-bite"):
		_game.events.harpoon_bit.disconnect(OnTheHook.bite)
	_ball = _game.ctx.terrain.drop_point(SHELF.x, SHELF.z, 1.2)
	_player.reset_to(_ball)
	_player.set_frozen(true)
	var kinds: Array = Roster.ROWS.keys().filter(func(id: String) -> bool:
		return Roster.built(id) and not Roster.row(id)["role"] in LEFT_OUT)
	for kind in kinds + Rogue.ROWS.keys():
		await _one(kind)
	await _one("chaser", String(EliteAffixes.ROWS.keys()[0]))
	await _shell(true)
	await _shell(false)
	await _pods()
	_t.eq("every kind that strikes at all attacks here while nothing holds it", _quiet, NEVER_STRIKE)
	quit(_t.verdict())


func _one(kind: String, affix := "") -> void:
	var label := kind if affix.is_empty() else "%s with %s" % [kind, affix]
	AttackBudget.reset_tree(self)
	var enemy: Node3D = _spawn(kind, affix)
	if kind == "foreman":
		_give_it_a_hurt_friend(enemy)
	for i in 20:
		await physics_frame
	var began := false if kind in NEVER_STRIKE else await _wait_for_attack(enemy, START_S)
	if not began:
		_quiet.append(label)
	if not is_instance_valid(enemy) or enemy.is_dead():
		_t.check("%s stands to be hooked" % label, false)
		return
	_hook(enemy)
	if began:
		_t.check("%s breaks off in the frame of the bite" % label, not _attacking(enemy), _busy(enemy))
	var started := ""
	for i in roundi(HELD_S * Engine.physics_ticks_per_second):
		if not is_instance_valid(enemy) or enemy.is_dead():
			break
		_no_rest(enemy)
		_player.kit.on_body = not T.plant_active("--plant-loose-hook")
		await physics_frame
		if is_instance_valid(enemy) and _player.kit.hooked and _player.kit.anchor_body == enemy and _attacking(enemy):
			started = "%s after %d ticks" % [_busy(enemy), i]
			break
	_t.check("%s starts nothing on the hook" % label, started.is_empty(), started)
	await _clear()


# A foreman blows its whistle for one of its crew that is badly hurt.
func _give_it_a_hurt_friend(foreman: Node3D) -> void:
	var friend: Node3D = _combat.spawn_enemy("chaser", foreman.global_position + Vector3(4, 0, 0), "", Vector3.INF, 50.0)
	friend.live = func(): return false
	friend.hp = friend.max_hp * 0.1


# A splitter sheds pods as long as it is free.
func _pods() -> void:
	for hooked in [true, false]:
		AttackBudget.reset_tree(self)
		var splitter: Node3D = _spawn("splitter", "")
		await physics_frame
		if hooked:
			_hook(splitter)
		for i in roundi(4.0 * Engine.physics_ticks_per_second):
			_player.kit.on_body = hooked
			await physics_frame
		var shed: int = splitter.pods().size()
		_t.check("a splitter sheds %s" % ("no pod on the hook" if hooked else "pods off the hook"), (shed == 0) == hooked, "%d pods" % shed)
		await _clear()


func _shell(hooked: bool) -> void:
	AttackBudget.reset_tree(self)
	var friend: Node3D = _spawn("plated_brute", "")
	var lobber: Node3D = _spawn("lobber", "")
	for unit in [friend, lobber]:
		unit.live = func(): return false
	lobber.global_position = _ball + _open_side()
	await physics_frame
	if hooked:
		_hook(friend)
		_player.kit.on_body = not T.plant_active("--plant-ghost-shell")
	var from := lobber.global_position + Vector3.UP * 2.0
	var landing: Vector3 = _ball + Vector3(0, -1.0, 0)
	var health: float = friend.hp
	lobber.fired.emit(from, landing, FLIGHT_S)
	var shell: Node3D = get_nodes_in_group("enemy_shot").back()
	var on_the_way: Vector3 = from + shell.launch * 1.2 + Vector3.DOWN * 0.5 * shell.GRAVITY * 1.44
	var stopped_early := false
	for i in roundi(2.0 * Engine.physics_ticks_per_second):
		friend.global_position = on_the_way
		await physics_frame
		if not is_instance_valid(shell):
			stopped_early = i < roundi(1.4 * Engine.physics_ticks_per_second)
			break
	if hooked:
		_t.check("a friend's shell lands on the hooked machine", stopped_early and friend.hp < health,
			"stopped early %s, health %.0f of %.0f" % [stopped_early, friend.hp, health])
	else:
		_t.check("a friend's shell goes by a machine that is not hooked", not stopped_early and friend.hp == health,
			"stopped early %s, health %.0f of %.0f" % [stopped_early, friend.hp, health])
	await _clear()


# Where a shell can come from without a hill in its way: it bursts on the first one it meets.
func _open_side() -> Vector3:
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	for step in 16:
		var side := Vector3(0, 0, 40).rotated(Vector3.UP, TAU * step / 16.0)
		var from := _ball + side + Vector3.UP * 2.0
		var to := _ball + Vector3.DOWN
		var launch := Projectile.lob_velocity(from, to, FLIGHT_S)
		var was := from
		var open := true
		for i in range(1, 30):
			var age := FLIGHT_S * i / 30.0
			var next := from + launch * age + Vector3.DOWN * 0.5 * Projectile.GRAVITY * age * age
			open = open and space.intersect_ray(PhysicsRayQueryParameters3D.create(was, next, Projectile.COVER_MASK)).is_empty()
			was = next
		if open:
			return side
	var _none := _t.check("a shell has a free way to the ball from some side", false)
	return Vector3(0, 0, 40)


func _spawn(kind: String, affix: String) -> Node3D:
	var place := _game.ctx.terrain.drop_point(_ball.x, _ball.z - 7.0, 1.5) as Vector3
	var enemy: Node3D = _combat.spawn_enemy(kind, place, "", Vector3.INF, 50.0)
	if not affix.is_empty():
		enemy.apply_elite_cue(affix)
	return enemy


func _hook(enemy: Node3D) -> void:
	_player.grapple_to(enemy.global_position, Vector3(0, 0, 1), enemy)


func _wait_for_attack(enemy: Node3D, seconds: float) -> bool:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if not is_instance_valid(enemy) or enemy.is_dead():
			return false
		if _attacking(enemy):
			return true
		_no_rest(enemy)
		await physics_frame
	return _attacking(enemy)


func _no_rest(enemy: Node3D) -> void:
	# The line cutter goes for a ball in the air or on its hook, the diggers for one on the floor.
	_player.state.grounded = enemy.kind != "line_cutter"
	_player.state.contact_normal = Vector3.UP
	if "jack_primed" in enemy:
		enemy.jack_primed = true
	if enemy.get("fleet") != null:
		enemy.fleet.habits.add("ram")
	for field in ["_rest", "recover_left", "stun_left", "_elite_rest", "_interrupted_left"]:
		if field in enemy:
			enemy.set(field, 0.0)


func _attacking(enemy: Node3D) -> bool:
	return is_instance_valid(enemy) and not _busy(enemy).is_empty()


func _busy(enemy: Node3D) -> String:
	var out := ""
	if enemy.telegraph() != null and not enemy.telegraph().is_queued_for_deletion():
		out += "warning on the floor, "
	if enemy.elite_warning():
		out += "elite warning, "
	if enemy.is_in_group(AttackBudget.ATTACKING):
		out += "in the attack budget, "
	if not LandingBook.entry_of(enemy).is_empty():
		out += "a landing booked, "
	if float(enemy.get("charge") if "charge" in enemy else 0.0) > 0.0:
		out += "muzzle charging, "
	return out


func _clear() -> void:
	_player.release_grapple()
	for group in ["enemy", "enemy_shot"]:
		for node in get_nodes_in_group(group):
			node.queue_free()
	for i in 3:
		await physics_frame
