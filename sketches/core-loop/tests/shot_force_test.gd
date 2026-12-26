extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Foreman := preload("res://src/combat/foreman.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const T := preload("res://tests/support/t.gd")

# The force of a shot (EventKinds.SHOT_FORCE and FORCE_CLASS) on real machines that are hunting the ball, at
# 60, 90 and 120 Hz: held fire walks a light machine backwards and one shot does not; it can still attack, and
# its attack is not broken; a heavy machine tips, turns and loses a step to a blast but keeps its feet down and
# slides no further than its old shove; a hooked machine and a Warden are left alone; a ram stays far stronger. A
# player who stands still and fires without a pause, aiming at whichever machine is nearest, is still reached.

const RATES := [60, 90, 120]
const FIRE_GAP := 0.3
# Shots as the guns really send them: Sable taps an arc, Rivet empties one magazine.
const VOLLEYS := {
	"none": {"hit": "arc", "gap": 1.0, "shots": 0, "seconds": 2.0},
	"one tap": {"hit": "arc", "gap": 1.0, "shots": 1, "seconds": 2.0},
	"Sable": {"hit": "arc", "gap": 0.3, "shots": 7, "seconds": 2.0},
	"Rivet": {"hit": "runner", "gap": 0.2, "shots": 6, "seconds": 1.2},
}
const TAP_S := 0.1
const STAND_S := 20.0
const STAND_REACHED := 2
# Sable and Rivet: what a heavy machine keeps of its walk under either gun, shove and slowing together. Less, and a
# gun from a distance pins it better than rolling into it does; more, and the hits are not seen in its step.
const WALK_PILOTS := [0, 1]
const WALK_KEPT := [0.40, 0.55]
const WALK_HITS := 5
const WALK_PAUSE := 0.5

var _game
var _t: T
var _at := Vector3.ZERO
var _shaded := false
var _pinned := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_t = T.new(_suite())
	physics_frame.connect(_pin)
	await _cases()
	quit(_t.verdict())


func _suite() -> String:
	return "shot_force_test"


# Each part fits the runner's time limit on its own. Read one after the other they are the whole order: this file,
# then shot_force_90, _120, _sable, _rivet and _patch.
func _cases() -> void:
	_rows()
	await _boot(0)
	await _first_tap("the first shot of a run", 0)
	await _machines(60)
	_game.free()


func _machines(rate: int) -> void:
	var original := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = rate
	await _held_fire(rate)
	await _attacks_go_on(rate)
	await _poses(rate)
	await _heavy(rate)
	await _light(rate)
	await _braced(rate)
	await _heavy_held(rate)
	await _left_alone(rate)
	for i in 3:
		_spawn("plated_brute", 13.0)
		await _first_tap("%d Hz, straight after the ball was moved" % rate, 0, get_first_node_in_group("enemy"))
	Engine.physics_ticks_per_second = original


func _gun(pilot: int) -> void:
	var original := Engine.physics_ticks_per_second
	await _boot(pilot)
	await _first_tap("the first shot of a run", pilot)
	if pilot in WALK_PILOTS:
		for rate in RATES:
			Engine.physics_ticks_per_second = rate
			await _walk_under_fire(pilot, rate)
		Engine.physics_ticks_per_second = original
	await _standing(pilot)
	_game.free()


# While a machine's walk is measured the ball does not roll.
func _pin() -> void:
	if _pinned and is_instance_valid(_game):
		_game.player.body().set_velocity_now(Vector3.ZERO)


func _boot(pilot: int) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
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
	# Open, level ground in the first park: a machine walks its 28 m to the ball here with nothing in its way.
	_at = _game.ctx.terrain.spawn_point(1) + Vector3(60.0, 0.0, 40.0)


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


# Gap to the ball gained by a chaser that wants to close it, while a VOLLEYS row lands on it.
func _drift(id: String) -> float:
	var row: Dictionary = VOLLEYS[id]
	var enemy := _spawn("chaser", 26.0)
	await _wait(0.8)
	var from := _away(enemy).length()
	var next := 0.0
	var fired := 0
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(float(row["seconds"]) / dt):
		if fired < int(row["shots"]) and i * dt >= next - 0.0001:
			_hit(enemy, row["hit"])
			fired += 1
			next += float(row["gap"])
		await physics_frame
	return _away(enemy).length() - from


func _held_fire(rate: int) -> void:
	var free_run := await _drift("none")
	var one := await _drift("one tap")
	_t.check("%d Hz a hunting chaser closes in" % rate, free_run < -4.0, "%.2f m" % free_run)
	_t.check("%d Hz one tap does not turn it" % rate, one < -2.0 and one > free_run, "%.2f m" % one)
	for id in ["Sable", "Rivet"]:
		var held := await _drift(id)
		_t.check("%d Hz %s walks it backwards" % [rate, id], held > 0.5 and held < 6.0, "%.2f m in %.1f s" % [held, VOLLEYS[id]["seconds"]])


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


func _aim_at(enemy: Node3D) -> void:
	var to: Vector3 = enemy.global_position - _game.ctx.aim_origin()
	_game.camera.yaw = atan2(-to.x, -to.z)
	_game.camera.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.2, 1.2)


func _tilt(enemy: Node3D) -> float:
	if enemy.reaction_pivot == null:
		return 0.0
	return rad_to_deg(enemy.reaction_pivot.basis.orthonormalized().y.angle_to(Vector3.UP))


# The deepest lean over the next `seconds`, and the lean left at the end of them. `_shaded` says whether the machine
# stood on the floor with its shadow showing on every tick of them.
func _lean(enemy: Node3D, seconds: float) -> Vector2:
	var peak := 0.0
	var shadow := enemy.get_node_or_null("TreadContacts") as Node3D
	_shaded = shadow != null
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		_shaded = _shaded and shadow.visible and enemy.is_on_floor()
		peak = maxf(peak, _tilt(enemy))
	return Vector2(peak, _tilt(enemy))


# How far a body leans to each gun, on machines that stand still so that only the hit moves them.
func _poses(rate: int) -> void:
	var enemy := _spawn("chaser", 24.0)
	enemy.set_meta("clocked_out_until", Engine.get_physics_frames() + 100000)
	await _wait(0.8)
	var idle := (await _lean(enemy, 0.3)).x
	_hit(enemy, "arc")
	var tap := await _lean(enemy, 0.28)
	_t.check("%d Hz Sable's shot leans a light machine and lets it up" % rate, tap.x > 13.0 and tap.x < 24.0 + idle and tap.y < 4.0 + idle,
		"%.1f degrees, %.1f after 0.28 s, walking alone %.1f" % [tap.x, tap.y, idle])
	var kicks := PackedStringArray()
	var free := true
	for i in 6:
		_hit(enemy, "runner")
		var kick := await _lean(enemy, 0.19)
		kicks.append("%.1f>%.1f" % [kick.x, kick.y])
		free = free and kick.x > 8.0 and kick.y <= maxf(0.5 * kick.x, idle + 1.0)
	_t.check("%d Hz each of Rivet's hits is a kick of its own" % rate, free, "lean, and what is left before the next hit: %s" % ", ".join(kicks))


# Waits like a player: the trigger goes when the crosshair is on the machine. Returns the seconds that took, INF if never.
func _until_aimed(enemy: Node3D) -> float:
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	for i in 2 * Engine.physics_ticks_per_second:
		_aim_at(enemy)
		await physics_frame
		if Hitscan.aim(space, _game.ctx.aim_origin(), _game.ctx.aim_forward(), _game.player.ball_position(), 60.0)["on_enemy"]:
			return float(i + 1) / Engine.physics_ticks_per_second
	return INF


# A tap hits what the crosshair stands on, from the first moment on. Without an `enemy` one is put ahead of the ball.
func _first_tap(when: String, pilot: int, enemy: Node3D = null) -> void:
	if enemy == null:
		var ahead: Vector3 = _game.player.ball_position() + _game.ctx.heading() * 13.0
		enemy = _game.combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(ahead.x, ahead.z, 1.6))
		enemy.hp = 100000.0
	var landed := [0]
	var note := func(who: Node3D, _kind: String, _force: float) -> void: landed[0] += int(who == enemy)
	_game.events.enemy_struck.connect(note)
	var took := await _until_aimed(enemy)
	_game.player.source.press = {"fire_pressed": true}
	# Patch's gun fires while the button is down, so its tap lasts as long as a finger does.
	if pilot == 6:
		_game.player.source.hold = {"fire_held": true}
	for i in roundi(0.6 * Engine.physics_ticks_per_second):
		if i == roundi(TAP_S * Engine.physics_ticks_per_second):
			_game.player.source.hold = {}
		await physics_frame
	_game.events.enemy_struck.disconnect(note)
	_t.check("pilot %d, %s: a tap with the crosshair on the machine hits it" % [pilot, when], landed[0] >= 1,
		"%d hits, aimed after %.2f s" % [landed[0], took])
	_clear()


# A held trigger, for real: the shot that leaves on release rocks a heavy machine further than a tap does.
func _charged_shot() -> void:
	var leans := []
	for hold in [0.0, 0.9]:
		var enemy := _spawn("plated_brute", 13.0)
		await _wait(0.8)
		var landed := [0]
		var note := func(who: Node3D, _kind: String, _force: float) -> void: landed[0] += int(who == enemy)
		_game.events.enemy_struck.connect(note)
		await _until_aimed(enemy)
		_game.player.source.press = {"fire_pressed": true}
		var peak := 0.0
		for i in roundi((hold + 0.6) * Engine.physics_ticks_per_second):
			_aim_at(enemy)
			_game.player.source.hold = {"fire_held": true} if i < hold * Engine.physics_ticks_per_second else {}
			await physics_frame
			peak = maxf(peak, _tilt(enemy))
		_game.player.source.hold = {}
		_game.events.enemy_struck.disconnect(note)
		leans.append(peak)
		_t.check("a shot held %.1f s lands on the heavy machine" % hold, landed[0] >= 1, "%d hits" % landed[0])
	_t.check("a charged shot rocks a heavy machine further than a tap", leans[1] > leans[0] * 1.25 and leans[1] < 22.0,
		"tap %.1f degrees, held %.1f" % leans)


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


# A gun on a heavy machine that walks at the ball: every hit rocks it to one side and is over at once, its walk loses
# at least a third while the hits come, it never stands still, and it has the whole walk back soon after.
func _heavy_held(rate: int) -> void:
	_pinned = true
	for id in ["Sable", "Rivet"]:
		var row: Dictionary = VOLLEYS[id]
		var enemy := _spawn("plated_brute", 26.0)
		await _wait(1.2)
		var free_walk := await _closing(enemy, 0.6)
		var from := enemy.global_position
		var toward := -_away(enemy).normalized()
		var rocks := PackedStringArray()
		var rocked := true
		var shaded := true
		for shot in int(row["shots"]):
			_hit(enemy, row["hit"])
			var lean := await _lean(enemy, 0.16)
			shaded = shaded and _shaded
			rocks.append("%.1f>%.1f" % [lean.x, lean.y])
			rocked = rocked and lean.x > 6.0 and lean.x < 12.0 and lean.y < 2.0
			await _wait(float(row["gap"]) - 0.16)
		var held := (enemy.global_position - from).dot(toward) / (float(row["gap"]) * int(row["shots"]))
		await _wait(EventKinds.SLOW_S)
		var after := await _closing(enemy, 0.6)
		_t.check("%d Hz each of %s's hits rocks a heavy machine and lets it up" % [rate, id], rocked, ", ".join(rocks))
		_t.check("%d Hz its shadow stays under it through %s's hits" % [rate, id], shaded, "")
		_t.check("%d Hz %s slows it by a third and never stops it" % [rate, id], held < free_walk * 0.67 and held > free_walk * 0.1,
			"%.2f m/s free, %.2f under fire" % [free_walk, held])
		_t.check("%d Hz after %s it walks on as before" % [rate, id], after > free_walk * 0.9, "%.2f m/s free, %.2f after" % [free_walk, after])
	_pinned = false


# Metres a second a machine walks towards where the ball is now. Its own way, not the gap: the ball may roll too.
func _closing(enemy: Node3D, seconds: float) -> float:
	var from := enemy.global_position
	var toward := -_away(enemy).normalized()
	await _wait(seconds)
	return (enemy.global_position - from).dot(toward) / seconds


# The real gun at its own rhythm at a plated brute walking in from outside its charge. Counted from the first to the
# last of WALK_HITS hits with no reload between them; what a reload gives back is only told.
func _walk_under_fire(pilot: int, rate: int) -> void:
	_pinned = true
	var enemy := _spawn("plated_brute", 28.0)
	await _wait(1.3)
	var free_walk := await _closing(enemy, 0.6)
	var toward := -_away(enemy).normalized()
	var hits: Array = []
	var note := func(who: Node3D, _kind: String, _force: float) -> void:
		if who == enemy:
			if hits.size() < WALK_HITS and not hits.is_empty() and Engine.get_physics_frames() - int(hits[-1][0]) > WALK_PAUSE * rate:
				hits.clear()
			hits.append([Engine.get_physics_frames(), enemy.global_position])
	_game.events.enemy_struck.connect(note)
	var attacked := false
	for i in roundi(5.0 * rate):
		_aim_at(enemy)
		if i >= 10 and i % roundi(TAP_S * rate) == 0:
			_game.player.source.press = {"fire_pressed": true}
		await physics_frame
		attacked = attacked or (enemy.winding_up() and hits.size() < WALK_HITS)
		if hits.size() > WALK_HITS * 2:
			break
	_game.events.enemy_struck.disconnect(note)
	var kept := func(last: int) -> float:
		return (hits[last][1] - hits[0][1]).dot(toward) / (float(hits[last][0] - hits[0][0]) / rate) / free_walk
	var landed := hits.size() >= WALK_HITS
	var share: float = kept.call(WALK_HITS - 1) if landed else -1.0
	_t.check("%d Hz pilot %d lands a run of hits on a walking brute" % [rate, pilot], landed and not attacked,
		"%d hits, one every %.2f s, attacked %s" % [hits.size(), float(hits[WALK_HITS - 1][0] - hits[0][0]) / rate / (WALK_HITS - 1) if landed else 0.0, attacked])
	_t.check("%d Hz it keeps about half its walk under pilot %d's gun" % [rate, pilot], share >= WALK_KEPT[0] and share <= WALK_KEPT[1],
		"%.0f %% of %.2f m/s; over %d hits with any reload %.0f %%" % [share * 100.0, free_walk, hits.size(), kept.call(-1) * 100.0 if landed else 0.0])
	_pinned = false
	await _wait(1.0)


func _left_alone(rate: int) -> void:
	var hooked := _spawn("chaser", 24.0)
	_game.events.line_state_changed.emit("latched_body", hooked, hooked.global_position, "")
	_hit(hooked, "arc")
	_t.check("%d Hz a hooked machine answers to the rope" % rate, not hooked.is_pressed(), "")
	_game.events.line_state_changed.emit("let_go", null, Vector3.ZERO, "")
	_hit(hooked, "arc")
	_t.check("%d Hz let go, it answers to shots again" % rate, hooked.is_pressed(), "")
	var heavy := _spawn("plated_brute", 24.0)
	_game.events.line_state_changed.emit("latched_body", heavy, heavy.global_position, "")
	_hit(heavy, "sticky")
	_t.check("%d Hz a hooked machine does not reel" % rate, not heavy.is_reeling(), "")
	_game.events.line_state_changed.emit("let_go", null, Vector3.ZERO, "")
	_hit(heavy, "sticky")
	_t.check("%d Hz let go, it reels again" % rate, heavy.is_reeling(), "")
	var warden := _spawn("warden", 24.0)
	await _wait(0.2)
	_hit(warden, "arc")
	_t.check("%d Hz a Warden is not shoved" % rate, not warden.is_pressed(), "")
	_hit(warden, "sticky")
	_t.check("%d Hz a Warden does not reel" % rate, not warden.is_reeling(), "")
	# Its flash from the hit is over before it is taken away.
	await _wait(0.5)
	_clear()


func _crewman(place: int) -> Node3D:
	var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * place / 4.0) * 15.0
	var foe: Node3D = _game.combat.spawn_enemy("plated_brute" if place == 3 else "chaser", _game.ctx.terrain.drop_point(_at.x + out.x, _at.z + out.z, 1.6))
	foe.hp = 1.0e7
	return foe


# Three chasers and a plated brute from every side at a ball that never rolls. They cannot die, so only being
# pushed off could keep them away.
func _standing(pilot: int) -> void:
	_clear()
	# Beside the ledge: on the open ground of _at the same four reach a ball at rest once in 20 s, shots or none.
	_at = _game.ctx.terrain.spawn_point(1) + Vector3(20.0, 0.0, 40.0)
	_game.player.reset_to(_game.ctx.terrain.drop_point(_at.x, _at.z, 1.0))
	var crew: Array = []
	for i in 4:
		crew.append(_crewman(i))
	var tally := {"hits": 0, "shots": 0}
	var on_hit := func(_amount: float, _source: String) -> void: tally["hits"] += 1
	var on_shot := func(_id: String, _from: Vector3, _to: Vector3) -> void: tally["shots"] += 1
	_game.events.player_hit.connect(on_hit)
	_game.events.shot_fired.connect(on_shot)
	# Patch's gun repeats while held. The others fire faster tapped: Sable's held trigger only charges.
	_game.player.source.hold = {"fire_held": true} if pilot == 6 else {}
	var tap := roundi(TAP_S * Engine.physics_ticks_per_second)
	for i in roundi(STAND_S * Engine.physics_ticks_per_second):
		if i % tap == 0:
			_game.player.source.press = {"fire_pressed": true}
		# One that fell off the park comes back in where it started.
		for k in crew.size():
			if not is_instance_valid(crew[k]) or crew[k].is_dead():
				crew[k] = _crewman(k)
		var nearest: Node3D = crew[0]
		for foe in crew:
			if _away(foe).length() < _away(nearest).length():
				nearest = foe
		_aim_at(nearest)
		await physics_frame
	_game.player.source.hold = {}
	_game.events.player_hit.disconnect(on_hit)
	_game.events.shot_fired.disconnect(on_shot)
	_t.check("pilot %d fires the whole time" % pilot, tally["shots"] >= 30, "%d shots in %.0f s" % [tally["shots"], STAND_S])
	_t.check("pilot %d standing still is not safe" % pilot, tally["hits"] >= STAND_REACHED, "reached %d times in %.0f s" % [tally["hits"], STAND_S])
	_clear()
