extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=300s
# guards: src/combat/ram_mark.gd shot_hit
# guards: src/combat/ram_mark.gd lift
# guards: src/combat/combat.gd send_shots

# A timed shot of any gun marks the machine it hits, and the next ram sends lightning from it to the machines around.
# A plain shot marks nothing, so the gun alone never earns it, and the ball keeps the speed it has without the mark.
# PLANT --plant-off -> [a timed shot marks its machine]: no shot carries its mark
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const Driver := preload("res://src/combat/weapon_driver.gd")
const Mark := preload("res://src/combat/ram_mark.gd")
const Brace := preload("res://src/combat/brace.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const RunHabit := preload("res://src/core/run_habit.gd")
const RAM_MPS := 24.0
const AWAY_M := 6.0
# What each gun hands over for a timed shot. Sable's has only the full charge, Patch's has none, Kest and Rivet follow below.
const HOT := {"kind": Driver.SHOT_PLAIN, "overclock_skilled": true}
const TIMED := {
	"pylon_engineer": {"kind": Driver.SHOT_CHARGED, "charge": 1.0},
	"tarn": {"kind": Driver.SHOT_BEAT_3, "beat": 3},
	"tally": {"kind": Driver.SHOT_STAMP, "paid": true},
	"remembered_cannon": {"kind": Driver.SHOT_RAIL},
}


class Forgets extends Mark:
	func shot(_jumps: int) -> Shot:
		return null


var _told: Array[bool] = []
var _marked: Node3D
var _others: Array[Node3D] = []


func _suite() -> String:
	return "ram_mark_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.events.ram_marked.connect(func(_at: Vector3, set_off: bool) -> void: _told.append(set_off))
	if T.plant_active("--plant-off"):
		var off := Forgets.new()
		off.home = _game.combat.ram_mark.home
		off.tell = _game.combat.ram_mark.tell
		off.next_machine = _game.combat.ram_mark.next_machine
		_game.combat.ram_mark = off
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		await _pilots(hz)
		await _rivet(hz)
		await _kest(hz)
		await _shots(hz)
		await _once(hz)
		await _guarded(hz)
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
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame
	var spot := _spot("open")
	_game.player.reset_to(spot)
	_marked = _still(spot + Vector3(0.0, 0.0, 16.0))
	_others = [_still(spot + Vector3(5.0, 0.0, 16.0)), _still(spot + Vector3(9.0, 0.0, 16.0))]
	for i in 2:
		await physics_frame
	_told.clear()


func _fit(pilot: String) -> void:
	var def: Resource = ClassDef.by_id(pilot)
	_game.run.class_def = def
	_game.player.fit_class(def)


# A real shot from the gun in hand, with the machine in front of it, and time to land.
func _shoot(shot: Dictionary, enemy := _marked, land := true) -> void:
	var ball: Vector3 = _game.player.ball_position()
	var ahead: Vector3 = _game.combat.flat_aim()
	_stand(enemy, ball.x + ahead.x * AWAY_M, ball.z + ahead.z * AWAY_M)
	await physics_frame
	_game.combat.send_shots(Intent.new(), 1.0 / Engine.physics_ticks_per_second, _game.combat.active_weapon(), [shot])
	if land:
		await _wait_s(0.5)


func _wait_s(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# The mark itself, for what comes after the shot.
func _timed_shot(enemy := _marked, jumps := Mark.TIMED_JUMPS) -> void:
	var marks: Mark = _game.combat.ram_mark
	var shot := Mark.Shot.new()
	shot.jumps = jumps
	marks.shot_hit(shot, enemy, _game.combat.enemy_hull)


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


func _pilots(hz: int) -> void:
	for pilot: String in TIMED:
		_fit(pilot)
		await _yard()
		await _shoot(TIMED[pilot])
		# Tarn's third blow throws him at the machine, so his mark may be set off already.
		_t.check("%d Hz: %s marks its machine (%s)" % [hz, "a full charge" if pilot == "pylon_engineer" else "a timed shot", pilot], not _told.is_empty() and not _told[0], "%s, %.0f hp" % [_told, _marked.hp])


# He empties his gun with real presses and presses again as the reload opens. His gun calls that shot a plain one.
func _rivet(hz: int) -> void:
	_fit("runner_gunner")
	for in_time: bool in [false, true]:
		await _yard()
		var ball: Vector3 = _game.player.ball_position()
		_stand(_marked, ball.x, ball.z + AWAY_M)
		var hands: Intent.Scripted = _game.player.source
		var opened := false
		for i in hz * 6:
			var window := String(_game.combat.weapon_driver.state_snapshot().get("window", ""))
			if window == Driver.WINDOW_OPEN:
				opened = true
				if in_time:
					hands.press = {"fire_pressed": true}
			elif opened:
				break
			elif window != Driver.WINDOW_WAITING and i % 2 == 0:
				hands.press = {"fire_pressed": true}
			await physics_frame
		await _wait_s(0.2)
		_t.check("%d Hz: Rivet %s" % [hz, "presses as his reload opens, and that shot marks" if in_time else "lets his reload pass, and nothing marks"],
			opened and (_left() > 2.0) == in_time and _marked.hp < 9000.0, "%.2f s, %.0f hp" % [_left(), _marked.hp])


# Her timed shot is the press that sets a lying charge off.
func _kest(hz: int) -> void:
	_fit("demolitions_caster")
	for snaps: bool in [false, true]:
		await _yard()
		var ball: Vector3 = _game.player.ball_position()
		_stand(_marked, ball.x, ball.z + AWAY_M)
		var charge: Dictionary = _game.combat.sticky.throw(ball, _marked.global_position + Vector3(2.5, 0.0, 0.0), 20.0, 4.0, 9.0, false)
		await _wait_s(0.3)
		if snaps:
			await _shoot({"kind": Driver.SHOT_SNAP})
		else:
			charge["fuse"] = 0.0
			await _wait_s(0.3)
		_t.check("%d Hz: %s" % [hz, "a charge set off in time marks a machine" if snaps else "one that goes off by itself marks none"],
			(_left() > 2.0) == snaps and _marked.hp < 9000.0, "%.2f s, %.0f hp" % [_left(), _marked.hp])


func _shots(hz: int) -> void:
	var label := "%d Hz: " % hz
	_fit("runner_gunner")
	var timed: Dictionary = HOT
	var plain := {"kind": Driver.SHOT_PLAIN}
	await _yard()
	await _shoot(plain)
	_t.check(label + "a plain shot marks nothing", _left() == 0.0 and _marked.hp < 9000.0, "%.2f s, %.0f hp" % [_left(), _marked.hp])
	await _shoot({"kind": Driver.SHOT_CHARGED, "charge": 0.5})
	_t.check(label + "nor does half a charge", _left() == 0.0)
	# The timed shot goes by, and a plain one hits right after it.
	_stand(_marked, _marked.global_position.x + 30.0, _marked.global_position.z)
	await physics_frame
	_game.combat.send_shots(Intent.new(), 1.0 / hz, _game.combat.active_weapon(), [timed])
	await _wait_s(0.2)
	await _shoot(plain)
	_t.check(label + "a plain shot never takes the mark of a timed one that missed", _left() == 0.0)
	await _shoot(timed)
	await _shoot({"kind": Driver.SHOT_CHARGED, "charge": 1.0})
	_t.check(label + "a full charge takes nothing from a better mark", _jumps(_marked) == Mark.TIMED_JUMPS, "%.2f s, %.0f hp" % [_left(), _marked.hp])
	# A rogue on its way out can no longer be hurt.
	var gone := _still(_spot("open") + Vector3(-8.0, 0.0, 16.0), "rogue_crane")
	gone.leaving = true
	await _shoot(timed, gone)
	_t.check(label + "what nothing can hurt takes no mark", _left(gone) == 0.0)
	_timed_shot()
	_stand(gone, _marked.global_position.x + 3.0, _marked.global_position.z)
	_ram(gone, 24.0)
	_t.check(label + "and a ram on it sets none off", _left() > 2.0)
	await _yard()
	_others[0].hp = 1.0
	_told.clear()
	await _shoot(timed, _others[0], false)
	await _wait_s(0.5)
	_t.check(label + "a machine that the timed shot kills hands the mark on",
		(not is_instance_valid(_others[0]) or _others[0].is_dead()) and maxf(_left(), _left(_others[1])) > 2.0)
	_t.check(label + "and that is told once", _told == [false], str(_told))


# The cannon's lane goes through both machines.
func _once(hz: int) -> void:
	_fit("remembered_cannon")
	await _yard()
	var ball: Vector3 = _game.player.ball_position()
	_stand(_others[0], ball.x, ball.z + AWAY_M + 4.0)
	await _shoot(TIMED["remembered_cannon"])
	_t.check("%d Hz: one shot marks one machine" % hz, _told == [false] and _marked.hp < 9000.0 and _others[0].hp < 9000.0, str(_told))
	# The lane is over before the next yard stands.
	await _wait_s(0.5)


# Steel that stops a blow leaves the mark as it was.
func _guarded(hz: int) -> void:
	var label := "%d Hz: " % hz
	_fit("runner_gunner")
	await _yard()
	Brace.fit(_marked, _game.combat, _game.player, RunHabit.RAM, false)
	_marked.crowd_model_root().look_at(_game.player.ball_position(), Vector3.UP, true)
	_timed_shot()
	await _wait_s(0.5)
	var left := _left()
	_told.clear()
	_t.check(label + "a ram on steel sets nothing off", _ram(_marked, 24.0) == 0.0 and _told.is_empty() and _marked.hp == 9000.0, str(_told))
	_t.near(label + "and the mark stands as before", _left(), left, 0.001)
	await _yard()
	Brace.fit(_marked, _game.combat, _game.player, RunHabit.SHOT, false)
	_marked.crowd_model_root().look_at(_game.player.ball_position(), Vector3.UP, true)
	await _shoot(HOT)
	# The run's own sparks may take 2 from it, the shot would take 12.
	_t.check(label + "a shot on steel marks nothing", _left() == 0.0 and _marked.hp > 8990.0, "%.0f hp" % _marked.hp)


# How many machines its lightning would leap to.
func _jumps(enemy: Node3D) -> int:
	var lifted: Mark.Mark = _game.combat.ram_mark.lift(enemy)
	if lifted == null:
		return 0
	_game.combat.ram_mark.lay_back(lifted)
	return lifted.jumps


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
	_timed_shot(_marked, Mark.CHARGED_JUMPS)
	var full := _ram(_marked, 28.0)
	_t.check(label + "a full charge sends less than good timing", full > 0.0 and hard > full * 1.3, "%.1f and %.1f" % [full, hard])
	_timed_shot()
	_ram(_others[0], 24.0)
	_t.check(label + "a ram beside the marked machine sets it off too", _left() == 0.0)
	_timed_shot()
	_others[1].global_position = _marked.global_position + Vector3(Mark.REACH_M + 2.0, 0.0, 0.0)
	_ram(_others[1], 24.0)
	_t.check(label + "a ram further off leaves it standing", _left() > 2.9)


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
	_timed_shot(_others[1], Mark.CHARGED_JUMPS)
	_others[1].take_damage(99999.0)
	_t.check(label + "and the heir keeps the better mark that it has", _left(_others[0]) > 2.9 and _jumps(_others[0]) == Mark.TIMED_JUMPS)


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
