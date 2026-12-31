extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# A shot let go at speed knocks an ordinary machine loose for a moment. A ram then goes through that machine, light or
# heavy, without costing speed, and throws it at the next one. A slow shot knocks nothing loose, and a Warden stands.
# PLANT --plant-firm -> [90 Hz, a loose ballast_heavy: the ball keeps its speed]: nothing comes loose

const Scripted := preload("res://src/movement/intent.gd")
const Weapons := preload("res://src/combat/weapons.gd")

const KINDS := ["chaser", "lobber", "ballast_heavy"]
const RAM_MPS := 24.0
const KEEPS := 0.95
const SETTLE := 80
# The next machine: this far beside the ball's way and this far behind the first.
const NEXT := Vector3(3.5, 0.0, 7.0)


func _suite() -> String:
	return "loose_machine_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.player.heft_of = func() -> float: return 1.0
	var slow := await _shot(3.0)
	var fast := await _shot(20.0)
	if T.plant_active("--plant-firm"):
		fast = slow
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		for kind: String in KINDS:
			await _goes_through(kind, fast, hz)
		await _firm(slow, fast, hz)
		await _in_time(fast, hz)


# A bolt as the pilot's gun fires it from a ball at this speed.
func _shot(speed: float) -> Dictionary:
	var source := Scripted.Scripted.new()
	var before: Variant = _game.player.source
	_game.player.source = source
	var seen := {}
	var told: Callable = _game.combat.bolts.on_flight
	_game.combat.bolts.on_flight = func(bolt: Dictionary, _from: Vector3, _to: Vector3) -> void:
		if seen.is_empty():
			seen.merge(bolt)
	for i in SETTLE + 180:
		_game.player.set_velocity_now(Vector3.BACK * speed)
		source.press = {"fire_pressed": true} if i > SETTLE and i % 8 == 0 else {}
		if i == SETTLE:
			seen.clear()
		await physics_frame
		if i > SETTLE and not seen.is_empty():
			break
	_game.combat.bolts.on_flight = told
	_game.player.source = before
	_t.check("a ball at %.0f m/s fires" % speed, not seen.is_empty())
	return seen


func _still(kind: String, at: Vector3) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy(kind, at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	enemy.max_hp = 100000.0
	enemy.hp = enemy.max_hp
	_stand(enemy, at.x, at.z)
	return enemy


func _lands(shot: Dictionary, enemy: Node3D) -> void:
	_game.combat.bolts.on_hit.call(shot.duplicate(), enemy, enemy.global_position, "")


func _goes_through(kind: String, shot: Dictionary, hz: int) -> void:
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var enemy := _still(kind, spot + Vector3(0.0, 0.0, 9.0))
	var next := _still("chaser", spot + Vector3(0.0, 0.0, 9.0) + NEXT)
	for i in 2:
		await physics_frame
	_lands(shot, enemy)
	var hurt: float = enemy.hp
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	var least := INF
	var met := false
	for i in hz:
		await physics_frame
		least = minf(least, _game.player.state.velocity.z)
		if not met and enemy.hp < hurt:
			met = true
			enemy.set_physics_process(true)
	var label := "%d Hz, a loose %s: " % [hz, kind]
	_t.check(label + "the ball keeps its speed", met and least >= RAM_MPS * KEEPS, "%s, %.1f m/s at least of %.0f" % ["met" if met else "not met", least, RAM_MPS])
	_t.check(label + "it flies into the next one", next.hp < next.max_hp, "%.0f lost" % (next.max_hp - next.hp))
	_t.check(label + "one ram spends it", _game.combat.loose_throw(enemy, Vector3.BACK) == Vector3.ZERO)


func _firm(slow: Dictionary, fast: Dictionary, hz: int) -> void:
	_clear_away()
	var spot := _spot("open")
	for row: Array in [["a slow shot on a lobber", "lobber", slow], ["a fast shot on a Warden", "warden", fast]]:
		var enemy := _still(row[1], spot + Vector3(0.0, 0.0, 9.0))
		_lands(row[2], enemy)
		_t.check("%d Hz, %s knocks nothing loose" % [hz, row[0]], _game.combat.loose_throw(enemy, Vector3.BACK) == Vector3.ZERO)
		enemy.free()


func _in_time(fast: Dictionary, hz: int) -> void:
	_clear_away()
	var enemy := _still("lobber", _spot("open") + Vector3(0.0, 0.0, 9.0))
	_lands(fast, enemy)
	var stood := 0
	for i in 3 * hz:
		if _game.combat.loose_throw(enemy, Vector3.BACK) != Vector3.ZERO:
			stood += 1
		await physics_frame
	_t.check("%d Hz, it stands firm again after its time" % hz, absf(float(stood) / hz - Weapons.LOOSE_S) < 0.05, "%.2f s" % (float(stood) / hz))
