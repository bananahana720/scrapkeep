extends Node

# A hit that changes nothing at all answers "no", once: a puff and a scrape where it struck (no_marks.gd) and the dull
# sound of every deflected hit. A heavy blow adds one weak bump, because it did hit something heavy.

const EventKinds := preload("res://src/core/event_kinds.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const Thunder := preload("res://src/core/thunder.gd")
const NoMarks := preload("res://src/presentation/no_marks.gd")

# A shot's puff is half as wide as a ball's.
const SHOT_SHARE := 0.5
# Of the full kick of its kind. `dull` in thunder.gd takes its share of that too, so this stays under a seventh of a
# blow that counts.
const BUMP := 0.18

var marks := NoMarks.new()
var _ctx
var _juice


## Whether the blow on `enemy` costs it nothing, so nothing may show that it counted. While the blow is being told of
## its verdict is read; once that is over the machine itself is asked.
static func futile(ctx, enemy) -> bool:
	if not is_instance_valid(enemy) or not enemy.has_method("hit_is_futile"):
		return false
	var spawner = ctx.get("spawner")
	return enemy.hit_is_futile({} if spawner == null else spawner.pending_strike_result(enemy))


func setup(ctx, juice) -> void:
	_ctx = ctx
	_juice = juice
	marks.ball_at = func() -> Vector3: return ctx.player.shown_position()
	add_child(marks)
	ctx.events.strike_deflected.connect(_on_deflected)


func _on_deflected(enemy: Node3D, kind: String, _punch: float, _plating: float) -> void:
	if not futile(_ctx, enemy):
		return
	var ball: Vector3 = _ctx.player.shown_position()
	var at: Vector3 = ImpactLook.current(enemy).get("at", ImpactLook.contact_point(enemy, ball))
	var heavy: bool = EventKinds.impact(kind).stop == "heavy"
	marks.stamp(enemy, at, at.direction_to(ball), 1.0 if heavy else SHOT_SHARE)
	if _ctx.camera != null and heavy:
		var kick := float(EventKinds.weigh("enemy_struck", {"kind": kind, "strength": 1.0}).kick)
		_ctx.camera.kick(ball.direction_to(at), kick * float(_juice.punch_preset().bump_kick) * BUMP * Thunder.share(false, "dull"))
