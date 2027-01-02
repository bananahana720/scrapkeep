extends Node

# Tarn's blow-out: everything round the ball flies outward. One press, one blow.
# - The claws wind up as the ball leaves the place of the last blow: WIND_M away it is whole again. So going out loads the
#   next one, and a second blow from the same place is weak in reach and in force.
# - A whole one that hits gives the claw line back, which is the way out. Else only its own long wait does.
# - With a rammed machine to throw, the same press throws it, and that machine is the middle of the blow, which then has
#   twice the force.
# It never touches the ball. The numbers of the claw sweep's pattern scale it, so the finds and cards for that weapon count.
const AbilityState := preload("res://src/core/ability_state.gd")
const Palette := preload("res://src/core/palette.gd")
const Context := preload("res://src/core/context.gd")
const Effects := preload("res://src/combat/effects.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const Pattern := preload("res://src/combat/pattern.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const Weapons := preload("res://src/combat/weapons.gd")

signal blew(at: Vector3, radius: float, wind: float, hits: int)

const WIND_M := 24.0
const RADIUS := Vector2(4.5, 13.0)
const DAMAGE := Vector2(8.0, 70.0)
const KNOCK := Vector2(8.0, 30.0)
const LIFT := 0.35
# A whole blow out of a rammed machine has this much more force.
const OUT_OF_MACHINE := 2.0
# From here on a blow counts as whole.
const WHOLE := 0.9
# A press this soon after the last blow waits for nothing and does nothing.
const AGAIN_S := 0.3
# The ring that shows its reach lies round the ball while a machine is within this.
const SHOWN_M := 26.0
const LAYER := "blow_out"

var ctx: Context
var combat: Node
var _from := Vector3.INF
var _wound := 0.0
var _far := 0.0
var _rest := 0.0


func setup(ctx_ref: Context, combat_ref: Node) -> void:
	name = "BlowOut"
	ctx = ctx_ref
	combat = combat_ref
	SignalLifetime.listen(self, ctx.events.machine_thrown, _thrown)
	SignalLifetime.listen(self, ctx.events.stage_entered, func(_stage: int, _retry: bool) -> void: reset())
	SignalLifetime.listen(self, ctx.events.stage_content_cleared, func(_reason: String) -> void: reset())
	SignalLifetime.listen(self, ctx.events.player_died, reset)


func fitted() -> bool:
	return _moves().cap(AbilityState.WEAPON, "blows_out", false)


func reset() -> void:
	_from = Vector3.INF
	_wound = 0.0
	_far = 0.0
	_rest = 0.0
	_marks().clear(LAYER)


# 0 right after a blow, 1 when the next one is whole.
func wind() -> float:
	return 1.0 if not _from.is_finite() else clampf(_wound * _share("rate") / WIND_M, 0.0, 1.0)


func radius() -> float:
	return lerpf(RADIUS.x, RADIUS.y, pow(wind(), 2.0)) + _pattern().range_m - float(Weapons.BASE[Weapons.CLAW_SWEEP]["range_m"])


func step(delta: float) -> void:
	if not fitted():
		return
	_rest = maxf(0.0, _rest - delta)
	var ball: Vector3 = ctx.player.ball_position()
	if _from.is_finite():
		var far := (ball - _from).slide(Vector3.UP).length()
		_wound += maxf(0.0, far - _far) * (Weapons.OVERDRIVE_RATE if combat.call("in_frenzy") else 1.0)
		_far = maxf(_far, far)
	if ctx.player.intent.fire_pressed:
		_blow(ball, 1.0)
	_show_reach(ball)


func _moves() -> AbilityState:
	return ctx.player.abilities


func _marks() -> Indicator:
	return ctx.player.indicator


func _pattern() -> Pattern:
	return combat.call("pattern_of", Weapons.CLAW_SWEEP)


func _share(key: String) -> float:
	return float(_pattern().get(key)) / float(Weapons.BASE[Weapons.CLAW_SWEEP].get(key, 1.0))


# The throw has taken the press, so the blow hears of it here. A throw by another move is no blow.
func _thrown(_enemy: Node3D, from: Vector3, _way: Vector3, _on_beat: bool) -> void:
	if fitted() and ctx.player.intent.fire_pressed:
		_blow(from, OUT_OF_MACHINE)


func _blow(at: Vector3, most: float) -> void:
	if _rest > 0.0:
		return
	var wound := wind()
	var reach := radius()
	# A half wound blow has a quarter of the force: two of them are no match for a whole one.
	var force: float = lerpf(DAMAGE.x, DAMAGE.y * most, wound * wound) * _share("damage") * float(_pattern().count) * float(combat.call("damage_mod", Weapons.CLAW_SWEEP))
	var knock := lerpf(KNOCK.x, KNOCK.y, wound * wound) * _share("knock")
	_rest = AGAIN_S
	_from = ctx.player.ball_position()
	_wound = 0.0
	_far = 0.0
	var hits := 0
	var throws: MachineThrow = combat.get("machine_throw")
	var near: Array[Node3D] = combat.call("nearest_enemies", at, reach, 64)
	for enemy in near:
		if throws.has(enemy.get_instance_id()) or (enemy.has_method("is_dead") and enemy.call("is_dead")):
			continue
		hits += 1
		if (enemy.has_method("fight") and enemy.call("fight") == "posture") or combat.call("target_class", enemy) == "boss":
			var _struck: Variant = combat.call("strike", enemy, "claw", force, "", "weapon")
			continue
		var away := (enemy.global_position - at).slide(Vector3.UP)
		combat.call("apply_kit_hit", enemy, "claw", force, away.normalized() + Vector3.UP * LIFT, {"knock": knock, "source": "weapon", "impact": "slam"})
	ctx.break_props(at, reach, "claw_sweep")
	var drawn: Effects = combat.get("effects")
	drawn.ring(at, reach, ctx.player.class_color())
	drawn.shockwave(at, reach, ctx.player.class_color())
	var aim: Vector3 = combat.call("flat_aim")
	ctx.events.shot_fired.emit(Weapons.CLAW_SWEEP, at, at + aim * reach)
	if hits > 0 and wound >= WHOLE:
		_moves().grant(AbilityState.MOVEMENT)
	if hits > 0:
		ctx.player.keep_chain()
	blew.emit(at, reach, wound, hits)


func _show_reach(ball: Vector3) -> void:
	var near: Array[Node3D] = combat.call("nearest_enemies", ball, SHOWN_M, 1)
	if near.is_empty():
		_marks().clear(LAYER)
		return
	_marks().set_shape(LAYER, ctx.player.yours({"kind": "ring", "centre": ball, "radius": radius(), "full_radius": RADIUS.y, "fill": wind()}))
