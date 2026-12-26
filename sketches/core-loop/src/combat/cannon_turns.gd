extends Node

const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Weapons := preload("res://src/combat/weapons.gd")

# The Cannon's later turns. They live from the shot and from the recoil that throws the ball on.
# - "lane_back": every shot fires a second lane behind the ball. Both are narrower.
# - "kick_loads": the shot after a recoil hits far harder and wider, any other one a little less.
# - "lane_row": a shot gets harder with every machine that stands in its lane.
# - "kick_again": a recoil whose own lanes hit something is ready again at once. The lanes hit half as hard.
# - "lane_twice": every shot strikes its place a second time.
# - "kick_ahead": the recoil fires one broad lane along the way of the ball instead of two behind it.

var ctx
var combat
var _kicked_until := -INF
var _again_at := -INF
var _echoes: Array[Dictionary] = []


func setup(ctx_ref, combat_ref) -> void:
	name = "CannonTurns"
	ctx = ctx_ref
	combat = combat_ref
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): reset())
	ctx.events.stage_content_cleared.connect(func(_reason: String): reset())
	ctx.events.player_died.connect(reset)


func reset() -> void:
	_kicked_until = -INF
	_again_at = -INF
	_echoes.clear()


func echoes() -> int:
	return _echoes.size()


# Whether the last recoil still loads the next shot.
func loaded() -> bool:
	return _on("kick_loads") and combat.sim_clock() <= _kicked_until


func step() -> void:
	while not _echoes.is_empty() and combat.sim_clock() >= float(_echoes[0]["at"]):
		var echo: Dictionary = _echoes.pop_front()
		_lane(echo["centre"], echo["heading"], echo["radius"], echo["half"], echo["damage"], true)


# What these turns make of the next shot: damage, width and reach. The painted lane uses the same.
func shot_factor() -> Vector3:
	var out := Vector3.ONE
	if _on("lane_back"):
		out.y *= Weapons.BACK_WIDTH
	if loaded():
		out *= Vector3(Weapons.KICKED_SHOT.x, Weapons.KICKED_SHOT.y, 1.0)
	elif _on("kick_loads"):
		out.x *= Weapons.UNKICKED_DAMAGE
	if _on("lane_twice"):
		out.x *= Weapons.TWICE_DAMAGE
	return out


func row_factor(machines: int) -> float:
	return minf(Weapons.ROW_MOST, Weapons.ROW_FIRST + Weapons.ROW_MORE * maxi(0, machines - 1)) if _on("lane_row") else 1.0


func recoil_factor() -> float:
	return Weapons.AGAIN_DAMAGE if _on("kick_again") else 1.0


# A recoil that gives itself back strikes as fast as a shot does.
func recoil_marks() -> Dictionary:
	return {"recoil": true, "warn": Weapons.LANE_SHOT_WARN} if _on("kick_again") else {"recoil": true}


# A shot has left the gun. `plan` is the lane it took, `damage` what it carries.
func shot(plan: Dictionary, damage: float) -> void:
	_kicked_until = -INF
	_follow(plan["centre"], plan["heading"], plan["radius"], plan["half"], damage)
	if _on("lane_back"):
		var behind: Vector3 = combat.floor_at(plan["ball"])
		_lane(behind, -plan["heading"], plan["radius"], plan["half"], damage, true)
		_follow(behind, -plan["heading"], plan["radius"], plan["half"], damage)


# The recoil threw the ball along `way`; `half` is half the breadth of a plain lane. True when its lane goes ahead, so that none goes back.
func kicked(way: Vector3, centre: Vector3, half: float) -> bool:
	_kicked_until = combat.sim_clock() + Weapons.KICKED_S
	if not _on("kick_ahead"):
		return false
	_lane(centre, way, Weapons.AHEAD_REACH, half * Weapons.AHEAD_WIDTH, Weapons.AHEAD_DAMAGE * recoil_factor(), false)
	return true


func recoil_hit() -> void:
	if not _on("kick_again") or combat.sim_clock() < _again_at:
		return
	_again_at = combat.sim_clock() + Weapons.AGAIN_GAP_S
	ctx.player.abilities.grant(AbilityState.MOVEMENT)
	ctx.player.keep_chain()
	combat.effects.ring(ctx.player.ball_position(), 2.4, ClassDef.CANNON_COLOR)


func _on(knob: String) -> bool:
	return ctx.player.tree.knob(knob)


func _follow(centre: Vector3, heading: Vector3, radius: float, half: float, damage: float) -> void:
	if _on("lane_twice"):
		_echoes.append({"at": combat.sim_clock() + Weapons.TWICE_S, "centre": centre, "heading": heading, "radius": radius, "half": half, "damage": damage})


func _lane(centre: Vector3, heading: Vector3, radius: float, half: float, damage: float, is_shot: bool) -> void:
	combat.fire_cannon_family("lane", centre + heading * 10.0, centre, radius, damage,
		{"warn": Weapons.LANE_SHOT_WARN, "ahead": maxf(1.0, radius - half), "half": half, "shot": is_shot, "recoil": not is_shot})
