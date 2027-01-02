extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/ram_mark.gd shot_hit
# guards: src/combat/ram_mark.gd take
# guards: src/combat/combat.gd note_shots

# A timed shot of any gun marks the machine it hits, and the next ram sends lightning from it to the machines around.
# A plain shot marks nothing, so the gun alone never earns it, and the ball keeps the speed it has without the mark.
# PLANT --plant-off -> [a timed shot marks its machine]: a shot has no time to land
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const Driver := preload("res://src/combat/weapon_driver.gd")
const Mark := preload("res://src/combat/ram_mark.gd")
const RAM_MPS := 24.0
const TIMED := [Driver.SHOT_SNAP, Driver.SHOT_BEAT_3, Driver.SHOT_STAMP, Driver.SHOT_RAIL]

var _told: Array[bool] = []
var _marked: Node3D
var _others: Array[Node3D] = []


func _suite() -> String:
	return "ram_mark_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.events.ram_marked.connect(func(_at: Vector3, set_off: bool) -> void: _told.append(set_off))
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		await _shots(hz)
		await _rams(hz)
		await _ends(hz)
		await _rolled(hz)


func _still(at: Vector3, kind := "chaser") -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy(kind, at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	_stand(enemy, at.x, at.z)
	enemy.max_hp = 9000.0
	enemy.hp = 9000.0
	return enemy


func _yard() -> void:
	_game.combat.ram_mark.clear()
	_clear_away()
	var spot := _spot("open")
	_game.player.reset_to(spot)
	_marked = _still(spot + Vector3(0.0, 0.0, 16.0))
	_others = [_still(spot + Vector3(5.0, 0.0, 16.0)), _still(spot + Vector3(9.0, 0.0, 16.0))]
	for i in 2:
		await physics_frame
	_told.clear()


func _shoot(shots: Array, source := "weapon", enemy := _marked) -> void:
	_game.combat.note_shots(shots)
	if T.plant_active("--plant-off"):
		_game.combat.ram_mark.clear()
	_game.combat.apply_kit_hit(enemy, "arc", 2.0, Vector3.BACK, {"source": source})


func _timed_shot() -> void:
	_shoot([{"kind": Driver.SHOT_STAMP}])


func _ram(enemy: Node3D, force: float) -> float:
	var before := _hp()
	_game.combat.strike(enemy, "ram", force)
	return before - _hp() if enemy == _marked else 0.0


func _hp() -> float:
	return _others.reduce(func(sum: float, e: Node3D) -> float: return sum + float(e.hp), 0.0)


func _left(enemy := _marked) -> float:
	return _game.combat.ram_mark.left(enemy)


# A planted fault shows at one rate already.
func _rates() -> Array:
	return [60] if "--plant" in " ".join(OS.get_cmdline_user_args()) else rates


func _shots(hz: int) -> void:
	var label := "%d Hz: " % hz
	await _yard()
	for kind: String in TIMED:
		_game.combat.ram_mark.clear()
		_shoot([{"kind": kind}])
		_t.check(label + "a timed shot marks its machine (%s)" % kind, _left() > 2.9, "%.2f s" % _left())
	_game.combat.ram_mark.clear()
	_shoot([{"kind": "overcharge", "overclock_skilled": true}])
	_t.check(label + "a timed shot marks its machine (hot rounds)", _left() > 2.9)
	_game.combat.ram_mark.clear()
	_shoot([{"kind": Driver.SHOT_PLAIN}])
	_t.check(label + "a plain shot marks nothing", _left() == 0.0)
	_shoot([{"kind": Driver.SHOT_CHARGED, "charge": 0.5}])
	_t.check(label + "nor does half a charge", _left() == 0.0)
	_shoot([{"kind": Driver.SHOT_STAMP}], "item_proc")
	_t.check(label + "what an item strikes takes no mark", _left() == 0.0)
	_game.combat.apply_kit_hit(_others[0], "arc", 2.0, Vector3.BACK, {"source": "weapon"})
	_game.combat.apply_kit_hit(_marked, "arc", 2.0, Vector3.BACK, {"source": "weapon"})
	_t.check(label + "one shot marks one machine, the first it hits", _left(_others[0]) > 2.9 and _left() == 0.0)
	_game.combat.ram_mark.clear()
	_game.combat.note_shots([{"kind": Driver.SHOT_STAMP}])
	for i in ceili((Mark.SHOT_S + 0.1) * hz):
		await physics_frame
	_shoot([{"kind": Driver.SHOT_PLAIN}])
	_t.check(label + "a shot long after it marks nothing", _left() == 0.0)


func _rams(hz: int) -> void:
	var label := "%d Hz: " % hz
	await _yard()
	_t.check(label + "a ram without a mark stays on its machine", _ram(_marked, 24.0) == 0.0)
	_timed_shot()
	var soft := _ram(_marked, 14.0)
	_t.check(label + "the ram on a marked machine strikes those around", soft > 0.0, "%.1f" % soft)
	_t.check(label + "it is told once as set and once as set off", _told == [false, true], str(_told))
	_t.check(label + "one mark serves one ram", _ram(_marked, 24.0) == 0.0)
	_timed_shot()
	var hard := _ram(_marked, 28.0)
	_t.check(label + "a harder ram sends more", hard > soft * 1.2, "%.1f and %.1f" % [soft, hard])
	_shoot([{"kind": Driver.SHOT_CHARGED, "charge": 1.0}])
	var full := _ram(_marked, 28.0)
	_t.check(label + "a full charge sends less than good timing", full > 0.0 and hard > full * 1.3, "%.1f and %.1f" % [full, hard])
	_timed_shot()
	_ram(_others[0], 24.0)
	_t.check(label + "a ram beside the marked machine sets it off too", _left() == 0.0)
	_timed_shot()
	_others[1].global_position = _marked.global_position + Vector3(Mark.REACH_M + 2.0, 0.0, 0.0)
	_ram(_others[1], 24.0)
	_t.check(label + "a ram further off leaves it standing", _left() > 2.9)
	_game.combat.ram_mark.clear()
	# A rogue on its way out can no longer be hurt.
	var gone := _still(_spot("open") + Vector3(-8.0, 0.0, 16.0), "rogue_crane")
	gone.leaving = true
	_shoot([{"kind": Driver.SHOT_STAMP}], "weapon", gone)
	_t.check(label + "what nothing can hurt takes no mark", _left(gone) == 0.0)
	_timed_shot()
	_ram(gone, 24.0)
	_t.check(label + "and a ram on it sets none off", _left() > 2.9)


func _ends(hz: int) -> void:
	var label := "%d Hz: " % hz
	await _yard()
	_timed_shot()
	var wide: float = _ring().global_basis.get_scale().x
	for i in hz:
		await physics_frame
	_t.check(label + "the ring closes in", _ring().visible and _ring().global_basis.get_scale().x < wide * 0.9, "%.2f to %.2f" % [wide, _ring().global_basis.get_scale().x])
	for i in ceili((Mark.SECONDS - 0.9) * hz):
		await physics_frame
	_t.check(label + "the mark is over after its time", _left() == 0.0 and not _ring().visible and _ram(_marked, 24.0) == 0.0)
	_timed_shot()
	_marked.take_damage(99999.0)
	_t.check(label + "a machine that dies hands its mark on", _left(_others[0]) > 2.9)
	_others[0].hp = 1.0
	_game.combat.ram_mark.clear()
	_told.clear()
	_shoot([{"kind": Driver.SHOT_STAMP}], "weapon", _others[0])
	_t.check(label + "so does one that the timed shot itself kills", _others[0].is_dead() and _left(_others[1]) > 2.9)
	_t.check(label + "and that is told once", _told == [false], str(_told))


func _ring() -> Node3D:
	return _game.combat.get_node("RamMark")


# The ball rolls into the machine, with the mark and without it.
func _rolled(hz: int) -> void:
	var out: Array[float] = []
	var struck: Array[float] = []
	for marks: bool in [false, true]:
		await _yard()
		var spot := _spot("open")
		_marked.global_position = spot + Vector3(0.0, _marked.global_position.y - spot.y, 9.0)
		_marked.set_physics_process(true)
		_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
		if marks:
			_timed_shot()
		var before := _hp()
		for i in hz:
			await physics_frame
		struck.append(before - _hp())
		out.append(_game.player.planar_velocity().length())
	_t.check("%d Hz: the ball rolls in and sets the mark off" % hz, _left() == 0.0 and struck[1] > struck[0], "%.1f and %.1f" % [struck[0], struck[1]])
	_t.check("%d Hz: the mark does not touch the ball" % hz, absf(out[0] - out[1]) < 0.3, "%.2f and %.2f m/s" % [out[0], out[1]])
