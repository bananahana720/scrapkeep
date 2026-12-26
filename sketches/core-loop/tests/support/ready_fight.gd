extends RefCounted

# Ten seconds of a real fight in the first park, for tests/support/ready_play.gd: one machine of every kind stands round
# the ball, and the ball is thrown at them in turn, shoots, jumps and boosts. With --fixed-fps the ten seconds are the
# game's and not the clock's; then the same code gives the same fight, and its last line names how it ended.

const ReadyGame := preload("res://tests/support/ready_game.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")

const RING := 26.0
const THROW_EVERY_S := 0.5
const JUMP_AFTER_S := 1.0 / 3.0
const THROW_FROM := 9.0
const THROW_SPEED := 30.0
const HP := 99999.0
# A Warden is part of his place and has no body without it (tests/enemy_contact_fit_test.gd).
const NOT_IN_A_WAVE := ["warden"]

var ready: ReadyGame
var wave: Array = []


func _init(shared: ReadyGame) -> void:
	ready = shared


func play(seconds: int) -> void:
	_spawn_wave()
	await _fight(seconds * Engine.physics_ticks_per_second)


func _spawn_wave() -> void:
	var game = ready.game
	var kinds: Array = Roster.ROWS.keys() + Rogue.ROWS.keys()
	kinds = kinds.filter(func(kind): return not kind in NOT_IN_A_WAVE)
	var middle: Vector3 = game.player.shown_position()
	for i in kinds.size():
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / kinds.size())
		var at := middle + way * RING * (1.0 + 0.5 * (i % 3))
		at.y = game.ctx.terrain.height(at.x, at.z) + 1.5
		var enemy = game.ctx.spawner.spawn_enemy(kinds[i], at)
		if enemy == null or enemy.kind != kinds[i]:
			ready.check("%s spawns" % kinds[i], false, "nothing came" if enemy == null else "came as %s" % enemy.kind)
			continue
		wave.append(enemy)
	ready.check("a wave of every kind spawns", wave.size() == kinds.size(), "%d of %d" % [wave.size(), kinds.size()])


func _alive() -> Array:
	return wave.filter(func(enemy): return is_instance_valid(enemy) and not enemy.is_dead())


func _fight(ticks: int) -> void:
	var player = ready.game.player
	var throw_every := roundi(THROW_EVERY_S * Engine.physics_ticks_per_second)
	var from: Vector3 = player.shown_position()
	var far := 0.0
	var course := 0
	ready.source.hold = {"move": Vector2(0.0, 1.0), "fire_held": true}
	var jump_at := roundi(JUMP_AFTER_S * Engine.physics_ticks_per_second)
	var turn := 0
	for tick in ticks:
		if tick % throw_every == 0:
			# A picked up part sets the hull anew.
			ready.game.run.set_max_hp(HP)
			_throw_at(_alive(), turn)
			turn += 1
		elif tick % throw_every == jump_at:
			ready.source.press = {"fire_released": true, "jump_pressed": true, "shift_pressed": true, "harpoon_pressed": true}
		await ready.tree.physics_frame
		course = hash([course, player.shown_position(), _alive().map(func(enemy): return enemy.global_position)])
		far = maxf(far, from.distance_to(player.shown_position()))
	var gone := wave.size() - _alive().size()
	ready.check("the ball moves", far > RING, "%.1f m" % far)
	ready.check("machines break", gone > 0, "%d of %d" % [gone, wave.size()])
	ready.check("the fight goes on to its end", ready.game.flow.in_stage() and ready.game.run.alive(), ready.game.flow.state_name())
	print("READY fight %d ticks, %d of %d machines gone, ball %.1f m away, course %08x" % [ticks, gone, wave.size(), far, course])


func _throw_at(living: Array, turn: int) -> void:
	if living.is_empty():
		return
	var to: Vector3 = living[turn % living.size()].global_position
	var way: Vector3 = (to - ready.game.player.shown_position()) * Vector3(1.0, 0.0, 1.0)
	way = way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	ready.game.player.reset_to(to - way * THROW_FROM + Vector3.UP, way * THROW_SPEED)
	ready.source.press = {"fire_pressed": true, "special_pressed": turn % 4 == 0, "active_pressed": true}
