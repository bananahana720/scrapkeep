extends RefCounted
# The bot's slam on ordinary machines. Where two stand close together it jumps in among them and slams as soon as it is
# high enough. One is enough for a ball that is in the air anyway, and for a gun that runs on pressure and has none, because
# a slam can fill it. In a boss fight, near a Warden, and wherever another hand of the bot has a use for the air, it stands
# down.

const AbilityState := preload("res://src/core/ability_state.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")

const CROWD := 2
const WARDEN_M := 14.0
# The machines have to stand well inside the reach of the slam, for they move while the ball falls.
const REACH_SHARE := 0.85
# A machine on a ledge above or below is not hit.
const LEVEL_M := 4.0
const EVERY_S := 4.0
const LEAST_UP_M := 2.0
# From the jump to the landing, and from the slam to the landing.
const JUMP_LEAD_S := 0.35
const SLAM_LEAD_S := 0.12
const RETRY_S := 1.0

var _wait := 0.0
var _jumped_s := INF


# The driver owns this hand and is only lent to it: kept here, the two would hold each other for ever.
func step(driver: BotDriver, delta: float) -> void:
	_wait -= delta
	_jumped_s += delta
	var player: PlayerBall = driver.game.player
	if driver.fights_boss() or driver.air_is_taken() or _at_warden(driver) or player.kit.hooked or player.kit.mounted or player.frozen() or player.in_set_piece() \
			or player.kit.slamming or player.abilities.casting != AbilityState.UNSTARTED:
		return
	var for_this := _jumped_s < RETRY_S
	if _wait > 0.0 and not for_this:
		return
	var ball := player.ball_position()
	if player.state.grounded:
		if not for_this and player.verb_ready("jump") and _crowd_at(driver, ball + player.planar_velocity() * JUMP_LEAD_S) >= (1 if _dry(driver) else CROWD):
			driver.source.press["jump_pressed"] = true
			_jumped_s = 0.0
			_wait = RETRY_S
		return
	var up := ball.y - driver.ground_under(ball).y
	if up < LEAST_UP_M or _crowd_at(driver, ball + player.planar_velocity() * SLAM_LEAD_S) < 1:
		return
	driver.source.hold["brake_held"] = true
	_jumped_s = INF
	_wait = EVERY_S


# A gun that lives on pressure and has too little for a shot.
func _dry(driver: BotDriver) -> bool:
	var player: PlayerBall = driver.game.player
	var abilities: AbilityState = player.abilities
	return abilities.cap(AbilityState.WEAPON, "pressure", null) != null and not abilities.ready(AbilityState.WEAPON)


func _crowd_at(driver: BotDriver, at: Vector3) -> int:
	var player: PlayerBall = driver.game.player
	var reach := player.slam_radius() * REACH_SHARE
	var floor_y := driver.ground_under(at).y
	var near := 0
	for machine: Node3D in player.get_tree().get_nodes_in_group("enemy"):
		if machine.has_method("is_dead") and bool(machine.call("is_dead")):
			continue
		var gap := machine.global_position - at
		if Vector2(gap.x, gap.z).length() <= reach and absf(machine.global_position.y - floor_y) <= LEVEL_M:
			near += 1
	return near


# Whatever the bot drives at just then: on its way past a Warden's own machines it names no target.
func _at_warden(driver: BotDriver) -> bool:
	var player: PlayerBall = driver.game.player
	var warden: Node3D = driver.game.flow.warden if is_instance_valid(driver.game.flow.warden) else null
	return warden != null and warden.global_position.distance_to(player.ball_position()) < WARDEN_M
