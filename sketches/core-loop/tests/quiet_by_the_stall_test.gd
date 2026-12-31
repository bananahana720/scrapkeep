# smoke: solo fixed-fps=60 timeout=180s
extends SceneTree

# After a win a strike ends the quiet at once. By an open stall it comes back once nobody was struck for five seconds,
# no sooner, and the machines leave the stall's room. A touch at walking pace ends no quiet, a ram at speed or by a tool does. The
# stall is a stand-in, so nothing has to be hung or bought; that the racks answer in the real game is checked first.
# A machine that hits its own crew ends no quiet either, unless a ram made it. `--hz=60` plays at one tick rate only.
# PLANT --plant-unwired -> [the racks tell the fight where a stall is open]
# PLANT --plant-no-stall -> [60 Hz: the quiet comes back by the stall], [60 Hz: a touch at walking pace ends no quiet]
# PLANT --plant-bump-ends -> [60 Hz: a touch at walking pace ends no quiet]
# PLANT --plant-lasting-quiet -> [60 Hz: a ram at speed ends the quiet at once], [60 Hz: it does not come back sooner]
# PLANT --plant-crowded -> [60 Hz: the machine leaves the stall's room]
# PLANT --plant-hasty -> [60 Hz: it goes round the ball], [60 Hz: it starts without a jerk]
# PLANT --plant-heap -> [60 Hz: no machine stands in another at the edge]
# PLANT --plant-strolls -> [60 Hz: none slides along the edge]
# PLANT --plant-crew-is-yours -> [a machine that hits its own crew ends no quiet]
# PLANT --plant-kit-bumps -> [60 Hz: a tool that rams from a ball at rest ends the quiet]
const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const Combat := preload("res://src/combat/combat.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Terrain := preload("res://src/world/terrain.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const RAM_MPS := 20.0
const SOONER_S := 4.5
const BACK_S := 1.0
const WALKS_S := 4.0
const FROM_M := 9.0
# A little less than the room the machines leave.
const ROOM_M := 14.0
const PASSES_M := 4.6
const JERK_MPS2 := 40.0
const LUNGE_MPS := 30.0
const WALKS_MPS := 6.0
const GROUP: Array[String] = ["chaser", "chaser", "chaser", "boom_tender", "ramp_flipper", "chaser"]
const SETTLES_S := 10.0
const CREEPS_MPS := 0.5

var t := T.new("quiet_by_the_stall_test")
var game: Game
var flow: Flow
var combat: Combat
var ball: PlayerBall
var ground: Terrain
var foe: EnemyBase
var ours: Array[EnemyBase] = []
var spot := Vector3.ZERO


func _initialize() -> void:
	if t.refused:
		return
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	ball = game.player
	ball.source = Intent.Scripted.new()
	flow = game.flow
	combat = game.combat
	ground = game.ctx.terrain
	if T.plant_active("--plant-unwired"):
		combat.stall_near = Callable()
	var racks: HookRacks = game.build.racks
	_check("the racks tell the fight where a stall is open", combat.stall_near == racks.open_near)
	combat.stall_near = func(_at: Vector3, _reach: float) -> Vector3: return Vector3.INF if T.plant_active("--plant-no-stall") else spot
	flow.press_start()
	flow.choose_class(1)
	await _wait(0.5)
	flow.unseal()
	await _wait(2.0)
	spot = ball.ball_position()
	for hz: int in RATES:
		if not _asked(hz):
			continue
		Engine.physics_ticks_per_second = hz
		await _shops("%d Hz: " % hz)
	await _crew_hits_crew()
	game.free()
	quit(t.verdict())


func _asked(hz: int) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			return int(arg.trim_prefix("--hz=")) == hz
	return true


func _check(what: String, good: bool, note := "") -> void:
	var _passed := t.check(what, good, note)


func _shops(label: String) -> void:
	ours.clear()
	await _wait(0.1)
	foe = combat.spawn_enemy("chaser", ground.drop_point(spot.x + FROM_M, spot.z, 1.5))
	ours.append(foe)
	foe.max_hp = 1.0e6
	foe.hp = 1.0e6
	if T.plant_active("--plant-crowded"):
		foe.set_physics_process(false)
	await _wait(0.1)
	await _touches(RAM_MPS)
	if T.plant_active("--plant-lasting-quiet"):
		AttackBudget.make_peace(60.0)
	_check(label + "a ram at speed ends the quiet at once", not AttackBudget.at_peace())
	await _wait(SOONER_S)
	_check(label + "it does not come back sooner", not AttackBudget.at_peace())
	await _wait(BACK_S)
	_check(label + "the quiet comes back by the stall", AttackBudget.at_peace())
	await _touches(RAM_MPS if T.plant_active("--plant-bump-ends") else 0.0)
	_check(label + "a touch at walking pace ends no quiet", AttackBudget.at_peace())
	await _wait(WALKS_S)
	await _backs_off(label)
	var far := Vector2(foe.global_position.x - spot.x, foe.global_position.z - spot.z).length()
	_check(label + "the machine leaves the stall's room", far > ROOM_M, "%.1f m" % far)
	await _breaks_off(label)
	await _each_its_place(label)
	ball.reset_to(spot, Vector3.ZERO)
	combat.strike(foe, "ram", RAM_MPS, "", "" if T.plant_active("--plant-kit-bumps") else "special")
	await physics_frame
	_check(label + "a tool that rams from a ball at rest ends the quiet", not AttackBudget.at_peace())


# After the last strike the quiet comes back by the stall, long after the gates came up.
func _crew_hits_crew() -> void:
	var bell: EnemyBase = combat.spawn_enemy("toller", ground.drop_point(spot.x + FROM_M, spot.z + FROM_M, 1.8))
	ours.append(bell)
	await _wait(SOONER_S + BACK_S)
	var quiet := AttackBudget.at_peace()
	var before := foe.hp
	var _own: Variant = bell.call(&"_hit_crew", foe, RAM_MPS, Vector3.ZERO, 0.0, T.plant_active("--plant-crew-is-yours"))
	_check("a machine that hits its own crew ends no quiet", quiet and foe.hp < before and AttackBudget.at_peace())
	before = foe.hp
	var _yours: Variant = bell.call(&"_hit_crew", foe, RAM_MPS, Vector3.ZERO, 0.0, true)
	_check("a crew hit that a ram made ends it", foe.hp < before and not AttackBudget.at_peace())


# With the ball right on its way out it backs off without a jerk, and goes round the ball.
func _backs_off(label: String) -> void:
	var stall := spot
	foe.global_position = ground.drop_point(stall.x + 2.0, stall.z, 1.5)
	foe.velocity = Vector3.ZERO
	ball.reset_to(ground.drop_point(stall.x + 7.0, stall.z, ball.tuning.RADIUS + 0.05))
	var place := ball.ball_position()
	# The rest of its last drive is let go of first.
	await _ticks(Engine.physics_ticks_per_second >> 1)
	var least := INF
	var jerk := 0.0
	var went := foe.velocity
	for i in roundi(WALKS_S * Engine.physics_ticks_per_second):
		if T.plant_active("--plant-hasty"):
			spot = Vector3.INF
			foe.keep_off(stall, ROOM_M)
		# It lies on a slope, and rolling away it would ram somebody.
		ball.reset_to(place, Vector3.ZERO)
		_alone()
		await physics_frame
		jerk = maxf(jerk, ((foe.velocity - went) * Vector3(1.0, 0.0, 1.0)).length() * Engine.physics_ticks_per_second)
		went = foe.velocity
		least = minf(least, Vector2(foe.global_position.x - ball.ball_position().x, foe.global_position.z - ball.ball_position().z).length())
	spot = stall
	_check(label + "it goes round the ball", least > PASSES_M, "%.1f m" % least)
	_check(label + "it starts without a jerk", jerk < JERK_MPS2, "%.0f m/s2" % jerk)


# The quiet finds it in the middle of a lunge at the ball.
func _breaks_off(label: String) -> void:
	foe.global_position = ground.drop_point(spot.x + 2.0, spot.z, 1.5)
	foe.stand_back(Vector3.INF, 0.0)
	foe.velocity = Vector3.RIGHT * LUNGE_MPS
	await _ticks(3)
	var speed := Vector2(foe.velocity.x, foe.velocity.z).length()
	_check(label + "a lunge the quiet breaks off is not carried on", speed < WALKS_MPS, "%.1f m/s" % speed)


# A group that starts in one heap ends with nobody inside another, and nobody slides along the edge.
func _each_its_place(label: String) -> void:
	var group: Array[EnemyBase] = []
	var hulls: Array[float] = []
	var racks := combat.stall_near
	if T.plant_active("--plant-strolls"):
		combat.stall_near = func(_at: Vector3, _reach: float) -> Vector3: return Vector3.INF
	for i in GROUP.size():
		var one: EnemyBase = combat.spawn_enemy(GROUP[i], ground.drop_point(spot.x + 8.0 + 0.7 * i, spot.z + 0.5 * i, 1.5))
		one.max_hp = 1.0e6
		one.hp = 1.0e6
		group.append(one)
		ours.append(one)
		hulls.append(one.quiet_hull())
		if T.plant_active("--plant-heap"):
			one.body_reach = -4.0
			one.radius = -4.0
	await _wait(SETTLES_S)
	var from: Array[Vector3] = []
	for one in group:
		from.append(one.global_position)
	await _wait(1.0)
	var least := INF
	var creep := 0.0
	for i in group.size():
		creep = maxf(creep, ((group[i].global_position - from[i]) * Vector3(1.0, 0.0, 1.0)).length())
		for j in i:
			var gap := ((group[i].global_position - group[j].global_position) * Vector3(1.0, 0.0, 1.0)).length()
			least = minf(least, gap - hulls[i] - hulls[j])
	_check(label + "no machine stands in another at the edge", least > 0.0, "%.1f m between hulls" % least)
	_check(label + "none slides along the edge", creep < CREEPS_MPS, "%.1f m in a second" % creep)
	combat.stall_near = racks
	for one in group:
		ours.erase(one)
		one.queue_free()
	await _ticks(2)


# The park's own machines keep arriving, and a blow at one of them ends the quiet.
func _alone() -> void:
	for node: Node in get_nodes_in_group("enemy"):
		var other := node as EnemyBase
		if other != null and other not in ours:
			other.queue_free()


func _ticks(count: int) -> void:
	for i in count:
		_alone()
		await physics_frame


# The blow a ball of this speed gives, by the way every blow goes.
func _touches(speed: float) -> void:
	ball.reset_to(spot, Vector3.RIGHT * speed)
	combat.strike(foe, "ram", maxf(speed, 1.0))
	await physics_frame


# The ball is put back twice a second, so it strikes nobody by itself.
func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if spot != Vector3.ZERO and i % maxi(1, Engine.physics_ticks_per_second >> 1) == 0:
			ball.reset_to(spot, Vector3.ZERO)
			_alone()
		await physics_frame
