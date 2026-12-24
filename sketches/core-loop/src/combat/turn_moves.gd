extends RefCounted

const AbilityState := preload("res://src/core/ability_state.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")

# The craft turns whose move is a press nobody would guess: which of its keys (craft_turns.gd "press") make it
# happen right now, and whether it has been done. No keys: at this moment the press would do nothing.
const REACH := 26.0
# How far to the side a machine may stand and still count as ahead.
const AHEAD := 0.35
# Each with the function that names its keys now, and the one that knows it has just been done.
const HELPED := {
	"turn_s_standing": ["_pole", "_pole_thrown"], "turn_s_pass": ["_pass", "_mounted"],
	"turn_t_carry": ["_carry", "_claw_thrown"], "turn_k_wait": ["_call", "_called"],
	"turn_l_tag": ["_tag", "_tagged"], "turn_l_circuit": ["_beacon", "_track_laid"],
	"turn_p_crash": ["_tie", "_tie_thrown"], "turn_p_pin": ["_tie", "_tie_thrown"],
}

var ctx
var combat


func _init(ctx_ref, combat_ref) -> void:
	ctx = ctx_ref
	combat = combat_ref


# Whether there is a key to ask for at all. The other turns work by rolling, or by a key everybody knows.
static func helps(id: String) -> bool:
	return HELPED.has(id)


# {"id", "press", "at"} of the newest of these turns whose move would do something now. "at" is INF for a
# move of the ball, else the place it goes to.
func offer(turns: Array) -> Dictionary:
	for i in range(turns.size() - 1, -1, -1):
		var id := String(turns[i])
		var press: Array = call(HELPED[id][0]) if helps(id) else []
		if not press.is_empty():
			return {"id": id, "press": press, "at": ctx.player.kit.aim["point"] if HELPED[id][0] == "_tie" else Vector3.INF}
	return {}


# Asked many times a second, so something that lasts a moment is enough.
func done(id: String) -> bool:
	return helps(id) and bool(call(HELPED[id][1]))


func _pole_thrown() -> bool:
	return combat.poles.thrown > 0


func _mounted() -> bool:
	return ctx.player.kit.mounted


func _claw_thrown() -> bool:
	return combat.get_node("TarnClaw").thrown > 0


func _called() -> bool:
	return combat.sticky.charges.any(func(c): return c.has("called"))


func _tagged() -> bool:
	return combat.tally.tagged() != null


func _track_laid() -> bool:
	return not combat.tally.track().is_empty()


func _tie_thrown() -> bool:
	return combat.patch.throwing()


func _pole() -> Array:
	var player = ctx.player
	if player.use_taken() or not player.pole_ready() or not _ahead():
		return []
	return ["interact"] if combat.poles.can_throw(player.ball_position(), -player.drive_basis.z, player.planar_velocity().length()) else []


func _pass() -> Array:
	return ["interact"] if not ctx.player.use_taken() and ctx.player.mount_ready() else []


func _carry() -> Array:
	var claw = combat.get_node("TarnClaw")
	if claw.carrying():
		return ["fire"]
	return _tool("turn_t_carry") if claw.can_seize(_near(Weapons.CLAMP_RADIUS_MAX + 4.0)) else []


func _call() -> Array:
	var ripe: bool = combat.sticky.charges.any(func(c):
		return not c.has("called") and not combat.nearest_enemies(c["pos"], float(c["radius"]), 1).is_empty())
	return _tool("turn_k_wait") if ripe else []


func _tag() -> Array:
	return _tool("turn_l_tag") if combat.tally.tag_offered() != null else []


func _beacon() -> Array:
	return _tool("turn_l_circuit") if _ahead() and bool(combat.tally.card_aim()["valid"]) else []


func _tie() -> Array:
	return ["harpoon"] if ctx.player.verb_ready("harpoon") and combat.patch.hook_ties() else []


# A pole or a beacon goes where the player looks, so a machine behind the ball is no reason for one.
func _ahead() -> bool:
	var ball: Vector3 = ctx.player.ball_position()
	var way: Vector3 = -ctx.player.drive_basis.z
	return _near(REACH).any(func(enemy): return ball.direction_to(enemy.global_position).dot(way) > AHEAD)


func _near(reach: float) -> Array:
	return combat.nearest_enemies(ctx.player.ball_position(), reach, 8)


# First the tool, then the trigger. With the tool in hand only the trigger is left.
func _tool(id: String) -> Array:
	var abilities = ctx.player.abilities
	if not abilities.ready(AbilityState.SPECIAL):
		return []
	var press: Array = CraftTurns.press(id)
	return press.slice(1) if abilities.selected == AbilityState.SPECIAL else press
