extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const T := preload("res://tests/support/t.gd")

# The force of a charge (EventKinds.SHOT_FORCE and FORCE_CLASS) on real machines, at 60, 90 and 120 Hz: a heavy machine
# tips, turns and loses a step, keeps its feet and its shadow down and slides no further than its old shove; its
# attack is not broken; a light one still flies; a hooked machine and a Warden are left alone.

const RATES := [60, 90, 120]

var _game
var _t := T.new("shot_force_test")
var _at := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rows()
	await _boot(0)
	var original := Engine.physics_ticks_per_second
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await _heavy(rate)
		await _light(rate)
		await _braced(rate)
		await _left_alone(rate)
	Engine.physics_ticks_per_second = original
	_game.free()
	quit(_t.verdict())


func _boot(pilot: int) -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	# No crews of the world's own: every hit counted here comes from a machine this test placed.
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(pilot)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_at = _game.ctx.terrain.spawn_point(1) + Vector3(20.0, 0.0, 40.0)


func _rows() -> void:
	_t.eq("weight classes, lightest first", EventKinds.FORCE_CLASS.map(func(row): return row["id"]), ["light", "middle", "heavy"])
	_t.eq("chaser is light, lobber and plated brute are heavy",
		[EventKinds.force_class(1.0)["id"], EventKinds.force_class(3.0)["id"]], ["light", "heavy"])
	_t.eq("every force row is a known hit", EventKinds.SHOT_FORCE.keys().filter(func(kind): return not EventKinds.IMPACT.has(kind)), [])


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


func _tilt(enemy: Node3D) -> float:
	if enemy.reaction_pivot == null:
		return 0.0
	return rad_to_deg(enemy.reaction_pivot.basis.orthonormalized().y.angle_to(Vector3.UP))


func _heavy(rate: int) -> void:
	var enemy := _spawn("plated_brute", 24.0)
	await _wait(0.8)
	var from := enemy.global_position
	_hit(enemy, "sticky")
	var tip := 0.0
	var shaded := true
	var shadow := enemy.get_node("TreadContacts") as Node3D
	var turn := 0.0
	var rise := 0.0
	for i in roundi(1.0 * rate):
		await physics_frame
		shaded = shaded and shadow.visible
		var ground: float = _game.ctx.terrain.height(enemy.global_position.x, enemy.global_position.z)
		rise = maxf(rise, enemy.global_position.y - enemy.half_height - ground)
		if enemy.reaction_pivot != null:
			var pose: Basis = enemy.reaction_pivot.basis.orthonormalized()
			tip = maxf(tip, rad_to_deg(pose.y.angle_to(Vector3.UP)))
			turn = maxf(turn, absf(rad_to_deg(Vector2(pose.z.z, pose.z.x).angle())))
	var slid := Vector2(enemy.global_position.x - from.x, enemy.global_position.z - from.z).length()
	_t.check("%d Hz a blast tips a heavy machine" % rate, tip > 18.0 and tip < 34.0, "%.1f degrees" % tip)
	_t.check("%d Hz it has caught itself a second later" % rate, _tilt(enemy) < 5.0, "%.1f degrees left" % _tilt(enemy))
	_t.check("%d Hz its shadow stays under it" % rate, shaded, "")
	_t.check("%d Hz a blast turns it" % rate, turn > 2.0, "%.1f degrees" % turn)
	_t.check("%d Hz it keeps its feet down" % rate, rise < 0.35, "%.2f m up" % rise)
	_t.check("%d Hz it staggers a step, it does not fly" % rate, slid > 0.5 and slid < 3.5, "%.2f m" % slid)


func _light(rate: int) -> void:
	var enemy := _spawn("chaser", 24.0)
	await _wait(0.8)
	var from := enemy.global_position
	_hit(enemy, "sticky")
	var rise := 0.0
	for i in rate:
		await physics_frame
		rise = maxf(rise, enemy.global_position.y - from.y)
	var slid := Vector2(enemy.global_position.x - from.x, enemy.global_position.z - from.z).length()
	_t.check("%d Hz a light machine still flies" % rate, slid > 4.0 and rise > 0.8, "%.1f m and %.1f m up" % [slid, rise])


# A brute that has begun its warning when the charge goes off still strikes.
func _braced(rate: int) -> void:
	var enemy := _spawn("plated_brute", 5.0)
	var warned := false
	var struck := false
	for i in 6 * rate:
		await physics_frame
		if not warned and enemy.winding_up():
			warned = true
			_hit(enemy, "sticky")
		struck = struck or (warned and enemy.phase == enemy.Phase.LIVE)
		if struck:
			break
	_t.check("%d Hz a bomb does not break an attack that has begun" % rate, warned and struck, "warned %s, struck %s" % [warned, struck])


func _left_alone(rate: int) -> void:
	var hooked := _spawn("plated_brute", 24.0)
	_game.events.line_state_changed.emit("latched_body", hooked, hooked.global_position, "")
	_hit(hooked, "sticky")
	_t.check("%d Hz a hooked machine answers to the rope" % rate, not hooked.is_reeling(), "")
	_game.events.line_state_changed.emit("let_go", null, Vector3.ZERO, "")
	_hit(hooked, "sticky")
	_t.check("%d Hz let go, it reels again" % rate, hooked.is_reeling(), "")
	var warden := _spawn("warden", 24.0)
	await _wait(0.2)
	_hit(warden, "sticky")
	_t.check("%d Hz a Warden does not reel" % rate, not warden.is_reeling(), "")
	_clear()
