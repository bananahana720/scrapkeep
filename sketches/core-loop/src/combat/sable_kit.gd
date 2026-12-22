extends Node

const DamageDoor := preload("res://src/combat/damage_door.gd")
const Palette := preload("res://src/core/palette.gd")
const Weapons := preload("res://src/combat/weapons.gd")

# Sable's second turn.
# - "live_fence": a wire runs between the last two places the pilot launched from or stood a pole.
#   Machines that touch it are shocked, again and again while they stay.
# - "storm_drum": rolling charges the ball, and the first hard hit lets all of it go. It runs out
#   when the ball is slow, so it cannot be saved up.

var ctx
var combat
var _walls: Array[Vector3] = []
var _shocked := {}
var _flicker := 0.0
var _drum := 0.0


func setup(ctx_ref, combat_ref) -> void:
	name = "SableKit"
	ctx = ctx_ref
	combat = combat_ref
	ctx.events.enemy_struck.connect(func(enemy: Node3D, kind: String, _force: float):
		if kind == "ram" and is_instance_valid(enemy):
			_let_go(enemy.global_position))
	ctx.events.harpoon_smashed.connect(func(_enemy: Node3D, at: Vector3, _speed: float): _let_go(at))
	ctx.events.slammed.connect(func(at: Vector3, _strength: float, _flatness: float): _let_go(at))
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): reset())
	ctx.events.stage_content_cleared.connect(func(_reason: String): reset())
	ctx.events.player_died.connect(reset)


func reset() -> void:
	_walls.clear()
	_shocked.clear()
	_drum = 0.0
	if ctx != null and ctx.player.indicator != null:
		ctx.player.indicator.clear("sable_fence")


# How full the drum is, 0 to 1.
func charge() -> float:
	return _drum


# What the button for the discharge is worth beside the turn.
func by_hand() -> float:
	return Weapons.TURN_BY_HAND if ctx.player.tree.knob("live_fence") or ctx.player.tree.knob("storm_drum") else 1.0


func launched_from(at: Vector3) -> void:
	_walls.append(at)
	if _walls.size() > 2:
		_walls.pop_front()


# The two ends of the wire, or nothing.
func fence() -> Array[Vector3]:
	var ends: Array[Vector3] = []
	if not ctx.player.tree.knob("live_fence"):
		return ends
	if ctx.player.tree.knob("throw_poles"):
		for pole in combat.poles.nodes.slice(-2):
			ends.append(pole.global_position)
	else:
		ends.append_array(_walls)
	return ends if ends.size() == 2 else ([] as Array[Vector3])


func step(delta: float) -> void:
	_step_fence(delta)
	if not ctx.player.tree.knob("storm_drum"):
		return
	var speed: float = ctx.player.planar_velocity().length()
	if speed < Weapons.DRUM_SLOW:
		_drum = maxf(0.0, _drum - delta / Weapons.DRUM_RUNS_OUT)
	else:
		_drum = minf(1.0, _drum + speed * delta / Weapons.DRUM_METRES)


func _step_fence(delta: float) -> void:
	var ends := fence()
	if ends.is_empty():
		ctx.player.indicator.clear("sable_fence")
		return
	var from: Vector3 = combat.floor_at(ends[0])
	var to: Vector3 = combat.floor_at(ends[1])
	ctx.player.indicator.set_shape("sable_fence", ctx.player.yours({"kind": "line", "from": from, "to": to, "width": Weapons.FENCE_WIDTH}))
	_flicker -= delta
	if _flicker <= 0.0:
		_flicker = Weapons.FENCE_TICK
		combat.effects.arc(ends[0], ends[1], Palette.ARC)
	var now: float = combat.sim_clock()
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var damage: float = Weapons.FENCE_DAMAGE * combat.damage_mod(Weapons.PYLON_TURRET)
	for enemy in combat.nearest_enemies((from + to) * 0.5, from.distance_to(to) * 0.5 + 6.0, 24):
		var at := Vector2(enemy.global_position.x, enemy.global_position.z)
		var gap := at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b))
		if DamageDoor.dead(enemy) or gap > Weapons.FENCE_WIDTH * 0.5 + combat.enemy_hull(enemy) or now < float(_shocked.get(enemy.get_instance_id(), -INF)):
			continue
		_shocked[enemy.get_instance_id()] = now + Weapons.FENCE_TICK
		combat.effects.arc(enemy.global_position + Vector3.UP * 2.0, enemy.global_position, Palette.ARC)
		combat.apply_kit_hit(enemy, "arc", damage, Vector3.UP, {"knock": 0.0, "source": "special", "impact": "arc"})
		ctx.player.keep_chain()


func _let_go(at: Vector3) -> void:
	if not ctx.player.tree.knob("storm_drum") or _drum < Weapons.DRUM_LEAST:
		return
	var full := _drum
	_drum = 0.0
	combat.discharge_at(at, full * Weapons.DRUM_FORCE * Weapons.DISCHARGE_FULL_SPEED)
	ctx.player.keep_chain()
