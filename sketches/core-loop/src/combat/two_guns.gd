extends RefCounted

# A pilot with two guns, each at a target of its own (core/class_def.gd two_guns). The right one shoots where the player
# aims. The left one looks after the machine nearest the ball, which is the one whose blow comes next.
# Unloaded they only sting. A blow that the ball lets come close and then leaves loads both: the later the ball left, the
# more shots. A loaded shot hits hard and knocks the machine down, so that the ball can ram and throw it. The load fades,
# so nobody can save it up from far away.
const AbilityState := preload("res://src/core/ability_state.gd")
const Augments := preload("res://src/movement/augments.gd")
const GameContext := preload("res://src/core/context.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Effects := preload("res://src/combat/effects.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")

const DIAL := "kit.near_miss_gunner"
enum Loads { NEVER_ON, NEAR_MISS, SPEED, NEVER }

const STING := 0.3
const HARD := 1.2
const PLAIN := 0.6
# A blow left this late loads MOST presses, one left EARLY_S before it struck loads LEAST. Earlier than that is no near miss
# for the guns, or whoever keeps far away would load them too.
const LATE_S := 0.1
const EARLY_S := 0.5
const MOST := 6
const LEAST := 2
const FADES_S := 4.0
const TIPS_S := 1.4
const HARD_KNOCK := 1.5
const BOUNCE_M := 8.0
const LEFT_REACH_M := 26.0
const LEFT_MOST := 6
const BUFF := "two_guns"

var left_shots := 0
var fades := 0.0
var loads := 0

var ctx: GameContext
var near_miss: NearMiss
var driver: WeaponDriver
# (at, reach, limit) -> the nearest machines.
var nearest: Callable
# (id, icon, tone, seconds) shows that something holds for so long, and (id) ends it.
var show_buff: Callable
var clear_buff: Callable
var effects: Effects


func setup(ctx_ref: GameContext, near_miss_ref: NearMiss, driver_ref: WeaponDriver, effects_ref: Effects) -> void:
	ctx = ctx_ref
	near_miss = near_miss_ref
	driver = driver_ref
	effects = effects_ref
	var _h1 := ctx.events.near_miss.connect(_on_near_miss)
	var _h2 := ctx.events.stage_entered.connect(func(_stage: int, _retry: bool) -> void: reset())
	var _h3 := ctx.events.player_died.connect(reset)


func on() -> bool:
	var def: ClassDef = ctx.player.class_def
	return def != null and def.two_guns


func reset() -> void:
	left_shots = 0
	fades = 0.0


static func shots_for(left_s: float) -> int:
	return 0 if left_s > EARLY_S else roundi(remap(clampf(left_s, LATE_S, EARLY_S), LATE_S, EARLY_S, MOST, LEAST))


func _on_near_miss(_kind: String, at: Vector3) -> void:
	if not on():
		return
	# The blow is past: the next sidestep is ready for the next one.
	ctx.player.kit.aside.wait = 0.0
	var shots := shots_for(near_miss.last_left_s)
	if _how() != Loads.NEAR_MISS or shots == 0:
		return
	loads += 1
	left_shots = maxi(left_shots, shots)
	fades = FADES_S * float(ctx.player.tree.knob("load_keeps"))
	var _full := driver.top_up_cylinder()
	show_buff.call(BUFF, "ab_rivet_weapon", ctx.player.class_color(), fades)
	effects.ring(at, 2.0, ctx.player.class_color())


func step(delta: float) -> void:
	if not on():
		return
	var sign_at_ball: Dictionary = near_miss.at_ball()
	ctx.player.kit.aside.hint = sign_at_ball.get("dir", Vector3.ZERO)
	if fades <= 0.0:
		return
	fades -= delta
	if fades <= 0.0 or left_shots <= 0:
		reset()
		clear_buff.call(BUFF)


# The shots of this tick, one from each gun for every one the trigger gave.
func aimed(shots: Array) -> Array:
	var out := []
	for shot: Dictionary in shots:
		var power := _power()
		var right := shot.duplicate()
		right["damage_mult"] = float(shot.get("damage_mult", 1.0)) * float(power["damage"])
		if bool(power["tips"]):
			right["tips_s"] = TIPS_S
			right["knock_mult"] = HARD_KNOCK
			right["chain_bonus"] = int(shot.get("chain_bonus", 0)) + int(ctx.player.tree.knob("load_bounces"))
			right["chain_range_bonus"] = float(shot.get("chain_range_bonus", 0.0)) + BOUNCE_M * int(ctx.player.tree.knob("load_bounces"))
		out.append(right)
		var others := 1 + (int(ctx.player.tree.knob("load_targets")) if bool(power["tips"]) else 0)
		var targets := _left_targets(others)
		for n in others:
			var left := right.duplicate()
			left["pair"] = true
			if n < targets.size():
				left["at"] = targets[n].global_position
			elif n > 0:
				break
			out.append(left)
	return out


func _how() -> int:
	return roundi(ChallengeDials.f(DIAL))


func _power() -> Dictionary:
	match _how():
		Loads.NEAR_MISS:
			if left_shots <= 0:
				return {"damage": STING, "tips": false}
			left_shots -= 1
			return {"damage": HARD, "tips": true}
		Loads.SPEED:
			var tuning: Tuning = ctx.player.tuning
			var fast: float = ctx.player.planar_velocity().length() / (1.5 * tuning.f("cruise"))
			return {"damage": lerpf(STING, HARD, clampf(fast, 0.0, 1.0)), "tips": ctx.player.speed_tier() >= SpeedTier.FAST}
	return {"damage": PLAIN, "tips": false}


# The nearest machines in the open that the player does not aim at. With none the left gun follows the aim.
func _left_targets(most: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var ball: Vector3 = ctx.player.ball_position()
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var aimed_at: Node3D = Hitscan.cast(space, ctx.aim_origin(), ctx.aim_forward(), ball, LEFT_REACH_M)["enemy"]
	for enemy: Node3D in nearest.call(ball, LEFT_REACH_M, LEFT_MOST):
		if enemy == aimed_at or DamageDoor.dead(enemy):
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, enemy.global_position, Augments.WORLD_MASK)).is_empty():
			out.append(enemy)
			if out.size() == most:
				break
	return out


static func tip(enemy: Node3D, seconds: float, way: Vector3) -> void:
	var machine := enemy as EnemyBase
	if machine != null and not machine.is_dead() and not machine.is_big_body():
		machine.knockdown(seconds, Vector3(way.x, 0.0, way.z).normalized(), 6.0)
