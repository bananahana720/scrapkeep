extends "res://src/combat/creature_counter.gd"
# What the machines share that are built whole in tools/blender/machines and hit their own crew with what they do.

const Foe := preload("res://src/combat/enemy.gd")
const Mark := preload("res://src/combat/telegraph.gd")

var body: EnemyClips.MachineBody
# Seconds since its last step. In a crowd it is not stepped on every tick.
var passed := 0.0


func _step_counter(delta: float, tick_dt: float) -> void:
	passed = delta
	super(delta, tick_dt)


func _build_tool() -> void:
	_crew.free()
	_crew = null
	body = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI) as EnemyClips.MachineBody
	machine = body


# The flat way to where the ball will be: so many seconds on, and so far at most.
func _aim(seconds: float, most: float) -> Vector3:
	var ball: Object = target
	var speed: Vector3 = ball.call(&"planar_velocity") if ball != null else Vector3.ZERO
	var way := (_ball() + (speed * seconds).limit_length(most) - global_position) * Vector3(1.0, 0.0, 1.0)
	return way.normalized() if way.length() > 0.5 else global_basis.orthonormalized().z


func _mark() -> Mark:
	return telegraph() as Mark


# Every other machine near a place that is still standing.
func _crew_near(at: Vector3, reach: float) -> Array[Foe]:
	var out: Array[Foe] = []
	for unit: Node3D in AttackBudget.nearby_units(at, reach, get_tree(), "enemy"):
		var foe := unit as Foe
		if foe != null and foe != self and not foe.is_dead():
			out.append(foe)
	return out


# What it does to its own crew counts as a hit of a shell. No way: it only burns. It is the player's blow, which ends the
# quiet at the gates, only `by_ball`: a ram made it happen.
func _hit_crew(foe: Foe, damage: float, way := Vector3.ZERO, force := 0.0, by_ball := false) -> void:
	if way != Vector3.ZERO:
		foe.knock(way, force)
	var crews: Node = fleet
	if crews == null:
		return
	var combat: Node = crews.get("combat")
	if combat != null:
		combat.call(&"strike", foe, "shell", damage, "", "" if by_ball else "persistent_actor")


func _discover(id: String, at: Vector3) -> void:
	var crews: Node = fleet
	if crews != null:
		crews.call(&"discover", id, at)
