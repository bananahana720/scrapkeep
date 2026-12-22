extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Foreman := preload("res://src/combat/foreman.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const T := preload("res://tests/support/t.gd")

# The force of a shot (EventKinds.SHOT_FORCE and FORCE_CLASS) on real machines that are hunting the ball, at
# 60, 90 and 120 Hz: held fire walks a light machine backwards and one shot does not; it can still attack, and
# its attack is not broken; a heavy machine tips, turns and loses a step to a blast but keeps its feet down and
# slides no further than its old shove; a hooked machine and a Warden are left alone; a ram stays far stronger.

const RATES := [60, 90, 120]
const FIRE_GAP := 0.29
const HELD_S := 2.0

var _game
var _t := T.new("shot_force_test")
var _at := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rows()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_at = _game.ctx.terrain.spawn_point(1) + Vector3(20.0, 0.0, 40.0)
	var original := Engine.physics_ticks_per_second
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await _held_fire(rate)
		await _attacks_go_on(rate)
		await _heavy(rate)
		await _left_alone(rate)
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(_t.verdict())


func _rows() -> void:
	var ids := []
	for row in EventKinds.FORCE_CLASS:
		ids.append(row["id"])
	_t.eq("weight classes, lightest first", ids, ["light", "middle", "heavy"])
	_t.eq("chaser is light, lobber and plated brute are heavy",
		[EventKinds.force_class(1.0)["id"], EventKinds.force_class(3.0)["id"]], ["light", "heavy"])
	var strays := EventKinds.SHOT_FORCE.keys().filter(func(kind): return not EventKinds.IMPACT.has(kind))
	_t.eq("every force row is a known hit", strays, [])
	var breaks := minf(Chaser.INTERRUPT, minf(EnemyBase.RALLY_INTERRUPT_KNOCK, minf(Foreman.OVERTIME_INTERRUPT_KNOCK, Weapons.PIN_MIN_SPEED)))
	_t.check("added-up shots stay under every breaking speed", EventKinds.PRESS_CAP < breaks,
		"cap %.1f m/s, weakest break %.1f m/s" % [EventKinds.PRESS_CAP, breaks])
	_t.check("a ram is far stronger than held fire", float(EventKinds.IMPACT["ram"]["knock"]) >= 5.0 * EventKinds.PRESS_CAP,
		"ram %.1f m/s, held fire %.1f m/s" % [EventKinds.IMPACT["ram"]["knock"], EventKinds.PRESS_CAP])


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _spawn(kind: String, ahead: float) -> Node3D:
	_clear()
	_game.player.reset_to(_game.ctx.terrain.drop_point(_at.x, _at.z, 1.0))
	var enemy: Node3D = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(_at.x + ahead, _at.z, 1.6))
	enemy.hp = 100000.0
	return enemy


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _away(enemy: Node3D) -> Vector3:
	var to: Vector3 = enemy.global_position - _game.player.ball_position()
	return Vector3(to.x, 0.0, to.z)


func _hit(enemy: Node3D, kind: String) -> void:
	_game.combat.deal_proc_hit(enemy, kind, 1.0, _away(enemy), float(EventKinds.impact(kind)["knock"]), "", "weapon")


# Gap to the ball gained over HELD_S by a chaser that wants to close it, under `volleys` double shots.
func _drift(volleys: int) -> Dictionary:
	var enemy := _spawn("chaser", 26.0)
	await _wait(0.8)
	var from := _away(enemy).length()
	var top := 0.0
	var next := 0.0
	var fired := 0
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(HELD_S / dt):
		if fired < volleys and i * dt >= next:
			_hit(enemy, "arc")
			_hit(enemy, "arc")
			fired += 1
			next += FIRE_GAP
		await physics_frame
		top = maxf(top, enemy.velocity.length())
	return {"gain": _away(enemy).length() - from, "top": top}


func _held_fire(rate: int) -> void:
	var free_run := await _drift(0)
	var one := await _drift(1)
	var held := await _drift(99)
	_t.check("%d Hz a hunting chaser closes in" % rate, float(free_run["gain"]) < -4.0, "%.2f m" % free_run["gain"])
	_t.check("%d Hz one volley does not turn it" % rate, float(one["gain"]) < -2.0 and float(one["gain"]) > float(free_run["gain"]), "%.2f m" % one["gain"])
	_t.check("%d Hz held fire walks it backwards" % rate, float(held["gain"]) > 0.5 and float(held["gain"]) < 8.0,
		"%.2f m in %.1f s" % [held["gain"], HELD_S])


# Fire held on a chaser in lunge range: it still winds up, and the wind-up still becomes a lunge.
func _attacks_go_on(rate: int) -> void:
	var enemy := _spawn("chaser", 4.0)
	var wound := false
	var lunged := false
	var next := 0.0
	var dt := 1.0 / rate
	for i in roundi(5.0 / dt):
		if i * dt >= next:
			_hit(enemy, "arc")
			next += FIRE_GAP
		await physics_frame
		wound = wound or enemy.state == Chaser.State.WINDUP
		lunged = lunged or enemy.state == Chaser.State.LUNGE
		if lunged:
			break
	_t.check("%d Hz a chaser under fire still attacks" % rate, wound and lunged, "wound up %s, lunged %s" % [wound, lunged])


func _heavy(rate: int) -> void:
	var enemy := _spawn("plated_brute", 24.0)
	await _wait(0.8)
	var from := enemy.global_position
	var foot := from.y
	_hit(enemy, "sticky")
	var tip := 0.0
	var turn := 0.0
	var rise := 0.0
	for i in roundi(0.7 * rate):
		await physics_frame
		rise = maxf(rise, enemy.global_position.y - foot)
		if enemy.reaction_pivot != null:
			var pose: Basis = enemy.reaction_pivot.basis.orthonormalized()
			tip = maxf(tip, rad_to_deg(pose.y.angle_to(Vector3.UP)))
			turn = maxf(turn, absf(rad_to_deg(Vector2(pose.z.z, pose.z.x).angle())))
	var slid := Vector2(enemy.global_position.x - from.x, enemy.global_position.z - from.z).length()
	_t.check("%d Hz a blast tips a heavy machine" % rate, tip > 10.0 and tip < 35.0, "%.1f degrees" % tip)
	_t.check("%d Hz a blast turns it" % rate, turn > 2.0, "%.1f degrees" % turn)
	_t.check("%d Hz it keeps its feet down" % rate, rise < 0.35, "%.2f m up" % rise)
	_t.check("%d Hz it staggers a step, it does not fly" % rate, slid > 0.5 and slid < 3.5, "%.2f m" % slid)


func _left_alone(rate: int) -> void:
	var hooked := _spawn("chaser", 24.0)
	_game.events.line_state_changed.emit("latched_body", hooked, hooked.global_position, "")
	_hit(hooked, "arc")
	_t.check("%d Hz a hooked machine answers to the rope" % rate, not hooked.is_pressed(), "")
	_game.events.line_state_changed.emit("let_go", null, Vector3.ZERO, "")
	_hit(hooked, "arc")
	_t.check("%d Hz let go, it answers to shots again" % rate, hooked.is_pressed(), "")
	var warden := _spawn("warden", 24.0)
	await _wait(0.2)
	_hit(warden, "arc")
	_t.check("%d Hz a Warden is not shoved" % rate, not warden.is_pressed(), "")
	_clear()
