extends Node

# A hit that changes nothing at all answers "no", once: a little grey dust thrown back from where it struck, and the
# dull sound of every deflected hit. A heavy blow adds one weak bump, because it did hit something heavy.

const EventKinds := preload("res://src/core/event_kinds.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const Palette := preload("res://src/core/palette.gd")

# A puff to each side of the contact, which the ball itself hides from the lens.
const DUST := 8
const ASIDE := 0.8
# Of the full kick of its kind. A blow that counts gives about two thirds of that, so this stays under a third of it.
const BUMP := 0.2

var _ctx
var _juice
var _vfx


## Whether the blow on `enemy` costs it nothing, so nothing may show that it counted. While the blow is being told of
## its verdict is read; once that is over the machine itself is asked.
static func futile(ctx, enemy) -> bool:
	if not is_instance_valid(enemy) or not enemy.has_method("hit_is_futile"):
		return false
	var spawner = ctx.get("spawner")
	return enemy.hit_is_futile({} if spawner == null else spawner.pending_strike_result(enemy))


func setup(ctx, juice, vfx) -> void:
	_ctx = ctx
	_juice = juice
	_vfx = vfx
	ctx.events.strike_deflected.connect(_on_deflected)


func _on_deflected(enemy: Node3D, kind: String, _punch: float, _plating: float) -> void:
	if not futile(_ctx, enemy):
		return
	var ball: Vector3 = _ctx.player.shown_position()
	var at: Vector3 = ImpactLook.current(enemy).get("at", ImpactLook.contact_point(enemy, ball))
	var back := at.direction_to(ball)
	var aside := back.cross(Vector3.UP).normalized()
	for side in [-1.0, 1.0]:
		_vfx.burst_back("dust", at + aside * side * ASIDE, (back + aside * side).normalized(), Palette.STEEL_RIM, DUST)
	if _ctx.camera != null and EventKinds.impact(kind).stop == "heavy":
		var kick := float(EventKinds.weigh("enemy_struck", {"kind": kind, "strength": 1.0}).kick)
		_ctx.camera.kick(ball.direction_to(at), kick * float(_juice.punch_preset().bump_kick) * BUMP)
