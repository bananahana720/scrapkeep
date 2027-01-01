extends RefCounted
# The bot's hands in the last fight and on the climb: where to meet the great ball, and which way to push it.
# It steers by what is missing between how it rolls and how it should roll, with the stick, the camera and boost alone.

const GreatBout := preload("res://src/world/great_bout.gd")
const GreatClimb := preload("res://src/world/great_climb.gd")
const GreatBoss := preload("res://src/presentation/great_boss.gd")
const GreatFight := preload("res://src/presentation/great_fight.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const BotDriver := preload("res://tools/bot_driver.gd")

# It comes from this far behind the stone, seen from where the stone should go.
const RUN_UP_M := 14.0
const BEHIND_M := 16.0
const TOUCH_M := 9.0
const LOOK_AHEAD_S := 4.0
const FAR_M := 45.0
const NEAR_M := 14.0
const MPS := {"far": 30.0, "on_the_way": 25.0, "into_it": 32.0}
const BOOST_ON := 0.9
const RING_M := 88.0
# On the climb: beside the stone on the way back down, and the side fires that are worth a turn.
const BESIDE_M := 13.0
const DOWN_M := 10.0
const FIRE_BELOW_M := 45.0
const FIRE_HEAT := 0.6
const OUT_OF_LINE_M := 3.0

var driver: BotDriver:
	get:
		var there: BotDriver = _driver.get_ref()
		return there
# The driver holds this one, so this one only knows of it: two that hold each other are never let go.
var _driver: WeakRef
var _boost_wait := 0.0


func _init(driver_ref: BotDriver) -> void:
	_driver = weakref(driver_ref)


func step(boss: GreatBoss, delta: float) -> void:
	_boost_wait -= delta
	if not boss.active() or not is_instance_valid(boss.fight) or boss.fight.over():
		driver.set_goal("great wait")
		driver.source.hold = {}
		return
	var fight: GreatFight = boss.fight
	var player: PlayerBall = driver.game.player
	var here: Vector3 = fight.to_local(player.ball_position())
	if fight.phase == GreatBout.THROWN:
		_climb(fight, here, player.planar_velocity(), delta)
	else:
		_bout(fight, here, player.planar_velocity(), delta)


func _bout(fight: GreatFight, here: Vector3, rolling: Vector3, delta: float) -> void:
	var bout: GreatBout = fight.bout
	driver.set_goal("great phase %d" % (int(fight.phase) + 1))
	var stone := _flat(bout.centre())
	var on := _flat(bout.speed)
	var to := _push_way(bout, stone, on)
	var meet := stone
	var ahead := 0.0
	for i in 6:
		meet = stone + on * ahead
		if fight.phase == GreatBout.GROOVE:
			meet = meet.normalized() * (RING_M + bout.off)
		ahead = clampf(((meet - _flat(here)).length() - TOUCH_M) / maxf(12.0, rolling.length()), 0.0, LOOK_AHEAD_S)
	var gap := (meet - _flat(here)).length()
	if gap > BEHIND_M:
		meet -= to * minf(RUN_UP_M, gap - 10.0)
	var way := (meet - _flat(here)).normalized()
	var fast: float = MPS.far if gap > FAR_M else MPS.on_the_way if gap > NEAR_M else MPS.into_it
	_roll(way, fast, rolling, fight.to_global(bout.centre()), gap < NEAR_M, delta)


# Out of its groove, then into the mouth nearest its own way, then into the fire and into the water.
func _push_way(bout: GreatBout, stone: Vector3, on: Vector3) -> Vector3:
	var best := stone.normalized()
	var most := -INF
	for goal: Vector3 in bout.goals():
		var way := (goal - stone).normalized()
		if way.dot(on) > most:
			most = way.dot(on)
			best = way
	return best


func _climb(fight: GreatFight, here: Vector3, rolling: Vector3, delta: float) -> void:
	var climb: GreatClimb = fight.climb
	driver.set_goal("great climb")
	var stone := _flat(climb.centre())
	var up := _flat(climb.way()).normalized()
	var side := up.cross(Vector3.UP)
	var off := _flat(here) - stone
	var still := climb.speed() == 0.0
	var fire := _fire_below(fight, stone, up) if still and fight.works.glow.value < FIRE_HEAT else Vector3.INF
	var goal := stone + up * (climb.speed() * 0.4 - 4.0)
	if off.dot(up) > -4.0:
		goal = stone + side * (BESIDE_M if off.dot(side) >= 0.0 else -BESIDE_M) - up * DOWN_M
	elif fire != Vector3.INF:
		goal = fire
	elif still and absf(off.dot(side)) > OUT_OF_LINE_M and off.dot(up) > -13.0:
		goal = stone - up * BEHIND_M
	var way := goal - _flat(here)
	_roll(way.normalized(), minf(26.0, 8.0 + way.length()), rolling, fight.to_global(climb.centre() + up * 20.0), false, delta)


func _fire_below(fight: GreatFight, stone: Vector3, up: Vector3) -> Vector3:
	for row: Dictionary in fight.works.rows:
		var at := _flat(row.frame.origin)
		var below := (stone - at).dot(up)
		if row.kind == "fire" and below > 0.0 and below < FIRE_BELOW_M:
			return at
	return Vector3.INF


func _roll(way: Vector3, fast: float, rolling: Vector3, look: Vector3, boosts: bool, delta: float) -> void:
	var source := driver.source
	var player: PlayerBall = driver.game.player
	driver.look_at_point(player.ball_position(), look, false, delta)
	var missing := way * fast - _flat(rolling)
	var push := missing if missing.length() > 4.0 else way
	source.hold = {"move": driver.world_to_stick(push.normalized())}
	if not boosts or rolling.normalized().dot(way) < BOOST_ON:
		return
	source.hold["shift_held"] = true
	if _boost_wait <= 0.0 and player.verb_ready("boost"):
		_boost_wait = driver.BOOST_GAP
		source.press["shift_pressed"] = true


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
