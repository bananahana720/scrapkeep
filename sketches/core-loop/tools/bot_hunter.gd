extends "res://tools/bot_driver.gd"

# The self-play bot as a player who looks for a fight: it goes for the nearest machine it can see, else along the road
# to the nearest camp that still stands, and never waits. It only says where to go and what to hit; rolling, dodging and
# striking are bot_driver.gd's own.
const SEES_M := 120.0
const FOE_S := 14.0
const FOE_REST_S := 20.0
const CAMP_S := 40.0
# A camp counts as visited once the ball has rolled through it.
const THROUGH_M := 8.0
const AT_CAMP_M := 45.0

var _foe: Node3D = null
var _foe_since := 0.0
var _left_alone := {}
var _camp := ""
var _camp_since := 0.0
var _camps_done := {}


func _init(game_ref, policy_name: String, seed_number: int) -> void:
	super(game_ref, policy_name, seed_number)


func _completionist(_warden: Node3D, delta: float) -> void:
	var now: float = _play_clock
	if _foe != null and (not is_instance_valid(_foe) or _foe.is_dead() or not _in_sight(_foe) or now - _foe_since > FOE_S):
		if is_instance_valid(_foe):
			_left_alone[_foe.get_instance_id()] = now + FOE_REST_S
		_foe = null
	if _foe == null:
		_foe = _nearest_foe(now)
		_foe_since = now
	if _foe != null:
		_fight(_foe, delta)
		return
	_to_camp(now, delta)


func _nearest_foe(now: float) -> Node3D:
	var ball: Vector3 = game.player.ball_position()
	var best: Node3D = null
	for node in game.get_tree().get_nodes_in_group("enemy"):
		if node == game.flow.warden or node.get("kind") == "vault" or node.is_dead() or float(_left_alone.get(node.get_instance_id(), 0.0)) > now:
			continue
		if (best == null or ball.distance_to(node.global_position) < ball.distance_to(best.global_position)) and _in_sight(node):
			best = node
	return best


func _in_sight(node: Node3D) -> bool:
	var ball: Vector3 = game.player.ball_position()
	return ball.distance_to(node.global_position) <= SEES_M and _way_clear(ball + Vector3.UP * 3.0, node.global_position + Vector3.UP * 1.5)


func _to_camp(now: float, delta: float) -> void:
	var ball: Vector3 = game.player.ball_position()
	var at := Vector3.INF
	var next := ""
	for home in game.world.director.live_homes():
		var spot := _ground_point(home.at.x, home.at.y)
		if String(home.id) == _camp:
			at = spot
			break
		if not _camps_done.has(home.id) and (at == Vector3.INF or _flat(ball, spot) < _flat(ball, at)):
			at = spot
			next = String(home.id)
	if at == Vector3.INF:
		_camps_done.clear()
		_camp = ""
		_goal = "beacon road"
		if not _leg_to("beacon road", ball, game.flow.beacon.global_position, delta):
			_act(game.flow.beacon.global_position, _nearest_enemy(), delta)
		return
	if next != "":
		_camp = next
		_camp_since = now
	if now - _camp_since > CAMP_S or _flat(ball, at) < THROUGH_M:
		_camps_done[_camp] = true
		_camp = ""
		return
	_goal = "camp " + _camp
	if _flat(ball, at) < AT_CAMP_M or not _leg_to(_camp, ball, at, delta):
		_act(at, _nearest_enemy(), delta)
