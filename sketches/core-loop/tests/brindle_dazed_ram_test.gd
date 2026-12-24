extends SceneTree
# While he is dazed his core is marked. One ram from a ball at speed takes what a crash takes, once for each daze.
# A slow touch, a ram while he is awake and the blow that dazed him take nothing.
# PLANT --plant-closed-core -> [90 Hz a ram at speed counts once while he is dazed]
# PLANT --plant-greedy-core -> [90 Hz a second ram in the same daze takes nothing more]
# PLANT --plant-other-end -> [90 Hz the last ram turns him to his last section as a crash does]
# PLANT --plant-soft-touch -> [90 Hz a slow touch takes nothing]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_dazed_ram_test")
var _game
var _boss
var _rams := 0
var _told := []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	_boss = _game.boss
	_game.events.enemy_struck.connect(func(who, kind, _force): _rams += int(who == _boss.ship.hull and kind == "ram"))
	_game.events.boss_phase_changed.connect(func(phase, name): _told.append(["phase", phase, name]))
	_game.events.boss_weak_point_hit.connect(func(part): _told.append(["hit", part]))
	_game.events.boss_attack_telegraphed.connect(func(id, _warn): _told.append(["warns", String(id)]))
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _awake(hz)
		await _dazed(hz)
		await _last_piece(hz)
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == 90 and T.plant_active(flag)


# Rolls the real ball into his flank and gives back what the bar lost.
func _ram(speed: float) -> int:
	var before: int = _boss.works.hits
	var side: Vector3 = _boss.ship.heading.cross(Vector3.UP)
	if (_boss.ship.global_position + side * 9.0).distance_to(_boss.arena.global_position) > 40.0:
		side = -side
	var at: Vector3 = _boss.ship.global_position + side * 7.5
	at.y = _boss.arena.ground(at) + 1.02
	Harness.put_ball(_game, at, -side * speed)
	for i in roundi(4.5 / speed * Engine.physics_ticks_per_second):
		await physics_frame
	return _boss.works.hits - before


# A new fight.
func _again() -> void:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	await physics_frame
	await physics_frame


func _awake(_hz: int) -> void:
	await _again()
	_boss.jump_to_phase(3)
	await physics_frame
	var rams := _rams
	var lost := await _ram(16.0)
	_t.check("%d Hz a ram while he is awake takes nothing" % _hz, lost == 0 and _rams > rams, "%d pieces, %d rams met him" % [lost, _rams - rams])


# He runs, and the ball stops him head on.
func _daze() -> bool:
	_boss.jump_to_phase(3)
	for i in 25 * Engine.physics_ticks_per_second:
		Harness.put_ball(_game, _boss.arena.point_at(1.75, 27.0, 1.02))
		await physics_frame
		_game.run.heal(1000.0)
		if _boss.charging():
			break
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)
	_boss.on_struck(_boss.ship.hull, "ram", "", {"punch": 200.0, "plating": 150.0, "full": true})
	return _boss.stunned()


func _dazed(hz: int) -> void:
	var says := "%d Hz" % hz
	var down := await _daze()
	_t.check("%s the blow that dazes him takes nothing by itself" % says, down and _boss.works.hits == 0, "dazed %s, %d" % [down, _boss.works.hits])
	var slow := await _ram(5.0)
	if _planted(hz, "--plant-soft-touch"):
		slow = 1
	_t.check("%s a slow touch takes nothing" % says, slow == 0 and _boss.stunned(), "%d, still dazed %s" % [slow, _boss.stunned()])
	if _planted(hz, "--plant-closed-core"):
		_boss.jump_to_phase(3)
	var rams := _rams
	var first := await _ram(16.0)
	_t.check("%s a ram at speed counts once while he is dazed" % says, first == 1 and _rams > rams, "%d pieces, %d rams met him, dazed %s" % [first, _rams - rams, _boss.stunned()])
	rams = _rams
	var second := await _ram(16.0)
	if _planted(hz, "--plant-greedy-core"):
		second = 1
	_t.check("%s a second ram in the same daze takes nothing more" % says, second == 0 and _boss.stunned() and _rams > rams,
		"%d pieces, %d rams met him, dazed %s" % [second, _rams - rams, _boss.stunned()])


# One piece is left. A third crash against the wall, then in another fight a ram in the daze: both have to tell the
# same story from there on.
func _last_piece(hz: int) -> void:
	await _again()
	_leave_one()
	_game.boss.set_physics_process(false)
	var crashed := _crash(hz)
	_game.boss.set_physics_process(true)
	var crash := await _aftermath(hz)
	await _again()
	var down := await _daze()
	_leave_one(false)
	_told.clear()
	await _ram(16.0)
	var ram := await _aftermath(hz)
	if _planted(hz, "--plant-other-end"):
		ram.told.pop_back()
	_t.check("%d Hz the last ram turns him to his last section as a crash does" % hz, crashed and down and crash == ram and ram.phase == 4,
		"crash %s, ram %s" % [crash, ram])


func _leave_one(turn := true) -> void:
	if turn:
		_boss.jump_to_phase(3)
	while _boss.works.tally(3).left > 1:
		_boss.works.score(3, _boss.ship.global_position)


# The player rolls along the bank and turns back once his lane stands still.
func _crash(hz: int) -> bool:
	var dt := 1.0 / hz
	var angle := 0.6
	var way := 1.0
	var dodged: Object = null
	for i in 60 * hz:
		for h in _boss.active_hazards():
			if h.attack_id == "charge" and not h.aiming() and h != dodged:
				dodged = h
				way = -way
		_game.player.intent.move = Vector2.RIGHT * way
		angle += way * 15.0 / 52.0 * dt
		Harness.put_ball(_game, _boss.arena.point_at(angle, 52.0, 1.05))
		_game.player.state.velocity = _boss.arena.tangent(angle) * 15.0 * way
		_game.run.heal(1000.0)
		_told.clear()
		_boss.advance(dt)
		if _boss.phase != 3:
			_game.player.intent.move = Vector2.ZERO
			return true
	return false


# What the player is told, and how he stands once the scooter is down.
func _aftermath(hz: int) -> Dictionary:
	for i in 6 * hz:
		Harness.put_ball(_game, _boss.arena.point_at(_boss.arena.angle_of(_boss.ship.global_position) + PI, 30.0, 1.05))
		_game.run.heal(1000.0)
		await physics_frame
		if _boss.scooter_landed():
			break
	var told := _told.filter(func(t): return t[0] != "warns" or t[1] == "eject")
	return {"phase": _boss.phase, "down": _boss.scooter_landed(), "told": told, "pieces": _boss.chunks_left(),
		"rider in the chair": _boss.arena.get_node("RiverIntake").chair.get_node("Signalman").visible,
		"on the ground": absf(_boss.ship.global_position.y - _boss.arena.ground(_boss.ship.global_position)) < 0.1}
