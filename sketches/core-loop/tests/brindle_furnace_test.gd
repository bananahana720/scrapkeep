extends SceneTree
# The furnace mouth is the goal of the crane phase and says so without words. It shows its fire while the
# view is on the ship, glows low at rest, burns brighter while a load hangs and hardest with one on the
# ball's rope, flares once when it swallows a load and shuts on it. Turned away from the lens, its one
# light stands over the crown. A player who gains nothing reads the hint after 30 s of plain time.
# PLANT --plant-shy-start -> [60 Hz it shows its fire at the start and shuts again]
# PLANT --plant-flat-fire -> [60 Hz it burns brighter for a hanging load and hardest for a hooked one]
# PLANT --plant-open-throat -> [60 Hz it flares once for a load and shuts on it]
# PLANT --plant-buried-light -> [60 Hz seen from behind its light stands over the crown]
# PLANT --plant-second-lamp -> [60 Hz it stays one light, never signal red]
# PLANT --plant-slow-clock -> [60 Hz the hint is due after 30 s, warnings or not]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_furnace_test")
var _game
var _boss
var _eye: Camera3D


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	_eye = Camera3D.new()
	root.add_child(_eye)
	_eye.far = 400.0
	for hz in [60, 90, 120]:
		_first_fight(hz)
		_hint(hz)
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == 60 and T.plant_active(flag)


func _enter() -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)


func _mouth() -> Node3D:
	return _boss.ship.get_node("FurnaceThroat")


func _lights() -> Node:
	return _boss.arena.get_node("BowlLighting")


# The lens on the side the mouth faces, or behind it.
func _look(front: bool) -> void:
	var mouth := _mouth()
	var out: Vector3 = mouth.global_basis.y.slide(Vector3.UP).normalized() * (30.0 if front else -30.0)
	_eye.make_current()
	_eye.look_at_from_position(mouth.global_position + out + Vector3.UP * 4.0, mouth.global_position)


func _step(hz: int, front := true) -> Dictionary:
	_look(front)
	_game.run.advance(1.0 / hz)
	_game.run.heal(1000.0)
	_boss.advance(1.0 / hz)
	return _lights().throat()


func _first_fight(hz: int) -> void:
	_enter()
	Harness.put_ball(_game, _boss.arena.point_at(0.6, 30.0, 1.0))
	var shown := 0.0
	var hanging := -1.0
	var rest := INF
	for i in 20 * hz:
		var now := _step(hz)
		if now.open > 0.9:
			shown += 1.0 / hz
		if i == 3 * hz:
			rest = now.fire
			if _planted(hz, "--plant-shy-start"):
				shown = 0.0
			_t.check("%d Hz it shows its fire at the start and shuts again" % hz, shown >= 1.2 and shown <= 2.2 and now.open < 0.05 and rest > 0.05,
				"open for %.2f s, then %.2f open with a glow of %.2f" % [shown, now.open, rest])
		if _boss.works.loads.any(func(l): return not l.is_dead()):
			for k in hz:
				hanging = _step(hz).fire
			break
	var load = _boss.works.loads.filter(func(l): return not l.is_dead()).front()
	if not _t.check("%d Hz (premise) a load hangs" % hz, load != null):
		return
	load.hooked = true
	var hooked: float = _pulled(hz, load)
	if _planted(hz, "--plant-flat-fire"):
		hooked = hanging
	_t.check("%d Hz it burns brighter for a hanging load and hardest for a hooked one" % hz, hanging > rest * 3.0 and hooked > hanging * 1.3 and _lights().throat().open > 0.9,
		"rest %.2f, hanging %.2f, hooked %.2f" % [rest, hanging, hooked])
	_away(hz)
	# The fault: he takes the load and his mouth never hears of it.
	if not _planted(hz, "--plant-open-throat"):
		for l in _boss.works.loads:
			l.retire()
		_boss.works.score(1, _mouth().global_position)
	var top := 0.0
	var flares := 0
	var was := 0.0
	var shut := 0.0
	for i in 2 * hz:
		for l in _boss.works.loads:
			if not _planted(hz, "--plant-open-throat"):
				l.retire()
		var now := _step(hz)
		if now.fire > 1.1 and was <= 1.1:
			flares += 1
		was = now.fire
		top = maxf(top, now.fire)
		shut += 1.0 / hz if now.open < 0.05 else 0.0
	_t.check("%d Hz it flares once for a load and shuts on it" % hz, flares == 1 and shut > 0.8 and was < 0.3,
		"%d flares up to %.2f, shut for %.2f s, then %.2f" % [flares, top, shut, was])


# A load on the rope, as the kit reports it, for half a second.
func _pulled(hz: int, load) -> float:
	var kit = _game.player.kit
	var before: Array = [kit.hooked, kit.anchor_body]
	kit.hooked = true
	kit.anchor_body = load
	var fire := 0.0
	for i in hz / 2:
		fire = _step(hz).fire
	kit.hooked = before[0]
	kit.anchor_body = before[1]
	return fire


func _away(hz: int) -> void:
	var lamps: Array = _game.find_children("BrindleThroat*", "OmniLight3D", true, false)
	if _planted(hz, "--plant-second-lamp"):
		lamps.append(lamps[0])
	var lamp := lamps[0] as OmniLight3D
	_t.check("%d Hz it stays one light, never signal red" % hz, lamps.size() == 1 and not lamp.shadow_enabled and lamp.omni_range < 3.25
		and lamp.light_color.h > 0.05 and lamp.light_color.h < 0.17, "%d lights, hue %.2f, reach %.1f m" % [lamps.size(), lamp.light_color.h, lamp.omni_range])
	for i in hz / 2:
		_step(hz)
	var inside: Vector3 = _mouth().to_local(lamp.global_position)
	for i in hz / 2:
		_step(hz, _planted(hz, "--plant-buried-light"))
	var above: Vector3 = lamp.global_position - _mouth().global_position
	_t.check("%d Hz seen from behind its light stands over the crown" % hz, inside.y < 0.0 and above.y > 3.0 and lamp.visible,
		"from the front %.1f m behind the doors, from behind %.1f m above the mouth" % [-inside.y, above.y])


# Nobody gains anything for 30 s, while the cranes keep warning.
func _hint(hz: int) -> void:
	_enter()
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)
	var due := -1.0
	var held := 0.0
	var warned := 0.0
	var first := -1.0
	for i in 40 * hz:
		# He opens the fight once the player's own view has met him, so it rests on him like the test's lens.
		_look(true)
		_game.ctx.camera.cam.global_transform = _eye.global_transform
		if i == 2 * hz:
			# His card is on the screen for two seconds. No frame passes here, so it is put away by hand.
			_game.presentation.flourish.stop_all()
		_step(hz)
		var warning: bool = _boss.active_hazards().any(func(h): return not h.is_live())
		warned += 1.0 / hz if warning else 0.0
		first = float(i) / hz if warning and first < 0.0 else first
		held += 1.0 / hz if _planted(hz, "--plant-slow-clock") and warning else 0.0
		if _boss.plate_reading().stuck:
			due = float(i + 1) / hz + held
			break
	_t.check("%d Hz the hint is due after 30 s, warnings or not" % hz, absf(due - 30.0) < 0.6 and warned > 5.0,
		"due after %.2f s, %.1f s of them under a warning, the first at %.1f s" % [due, warned, first])
